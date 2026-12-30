import http from "node:http";
import { WebSocketServer } from "ws";
import { PartyError, PartyStore } from "./party.js";

const ROUTES = new Map([
  ["POST /join", "join"],
  ["POST /state", "state"],
  ["POST /target", "setTarget"],
  ["POST /kill", "confirmKill"],
  ["POST /leave", "leave"],
  ["POST /sync", "sync"],
]);

function send(res, status, body) {
  const json = JSON.stringify(body);
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "content-length": Buffer.byteLength(json),
    "cache-control": "no-store",
  });
  res.end(json);
}

async function readJson(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > 16_384) throw new PartyError("bad-request");
    chunks.push(chunk);
  }
  if (size === 0) return {};
  try {
    const parsed = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    if (parsed == null || typeof parsed !== "object" || Array.isArray(parsed)) {
      throw new PartyError("bad-request");
    }
    return parsed;
  } catch (error) {
    if (error instanceof PartyError) throw error;
    throw new PartyError("bad-request");
  }
}

export function createApp({
  keys = [],
  bias,
  rng,
  now,
  staleMs,
  assignmentTtlMs,
  sweepMs = 10_000,
} = {}) {
  const store = new PartyStore({ bias, rng, now, staleMs, assignmentTtlMs });
  const allowed = new Set(keys);
  const sockets = new Map();

  const server = http.createServer(async (req, res) => {
    try {
      const url = new URL(req.url ?? "/", "http://127.0.0.1");

      if (req.method === "GET" && url.pathname === "/health") {
        send(res, 200, { ok: true });
        return;
      }

      if (req.method === "GET" && url.pathname === "/roster") {
        const key = url.searchParams.get("key") ?? "";
        if (!allowed.has(key)) {
          send(res, 401, { ok: false, error: "bad-key" });
          return;
        }
        send(res, 200, { ok: true, ...(store.snapshot(key) ?? emptyParty(store.bias)) });
        return;
      }

      const action = ROUTES.get(`${req.method} ${url.pathname}`);
      if (!action) {
        send(res, 404, { ok: false, error: "not-found" });
        return;
      }

      const body = await readJson(req);
      if (!allowed.has(String(body.key ?? "").trim())) {
        send(res, 401, { ok: false, error: "bad-key" });
        return;
      }

      const snap = store[action](body);
      send(res, 200, { ok: true, ...(snap ?? emptyParty(store.bias)) });
    } catch (error) {
      if (error instanceof PartyError) {
        send(res, error.status, { ok: false, error: error.code });
        return;
      }
      send(res, 500, { ok: false, error: "server" });
    }
  });

  const wss = new WebSocketServer({ noServer: true });

  server.on("upgrade", (req, socket, head) => {
    const url = new URL(req.url ?? "/", "http://127.0.0.1");
    if (url.pathname !== "/party") {
      socket.destroy();
      return;
    }

    const key = url.searchParams.get("key") ?? "";
    if (!allowed.has(key)) {
      wss.handleUpgrade(req, socket, head, (ws) => {
        ws.send(JSON.stringify({ t: "reject", reason: "bad-key" }));
        ws.close();
      });
      return;
    }

    wss.handleUpgrade(req, socket, head, (ws) => {
      let joined = null;
      try {
        joined = store.join({
          key,
          userId: url.searchParams.get("userId"),
          name: url.searchParams.get("name"),
          role: url.searchParams.get("role") ?? "alt",
          reporter: url.searchParams.get("reporter"),
        });
      } catch (error) {
        const reason = error instanceof PartyError ? error.code : "server";
        ws.send(JSON.stringify({ t: "reject", reason }));
        ws.close();
        return;
      }

      ws.isAlive = true;
      ws.partyKey = key;
      ws.userId = String(url.searchParams.get("userId"));
      let bucket = sockets.get(key);
      if (!bucket) {
        bucket = new Set();
        sockets.set(key, bucket);
      }
      bucket.add(ws);
      ws.send(JSON.stringify({ t: "roster", ...joined }));

      ws.on("pong", () => {
        ws.isAlive = true;
        try {
          store.state({ key, userId: ws.userId });
        } catch {
          // Member already left.
        }
      });

      ws.on("message", (raw) => {
        let data;
        try {
          data = JSON.parse(String(raw));
        } catch {
          ws.send(JSON.stringify({ t: "error", reason: "bad-request" }));
          return;
        }
        if (data == null || typeof data !== "object") {
          ws.send(JSON.stringify({ t: "error", reason: "bad-request" }));
          return;
        }

        try {
          const payload = { ...data, key, userId: ws.userId };
          if (data.t === "target") store.setTarget(payload);
          else if (data.t === "kill") store.confirmKill(payload);
          else if (data.t === "state") store.state(payload);
          else if (data.t === "leave") {
            store.leave(payload);
            ws.close();
          } else {
            ws.send(JSON.stringify({ t: "error", reason: "bad-request" }));
          }
        } catch (error) {
          const reason = error instanceof PartyError ? error.code : "server";
          ws.send(JSON.stringify({ t: "error", reason }));
        }
      });

      ws.on("close", () => {
        bucket.delete(ws);
        if (bucket.size === 0) sockets.delete(key);
      });
    });
  });

  store.on("party", (key, snap) => {
    const bucket = sockets.get(key);
    if (!bucket) return;
    const payload = JSON.stringify(snap ? { t: "roster", ...snap } : { t: "roster", ...emptyParty(store.bias) });
    for (const ws of bucket) {
      if (snap && !snap.roster.some((member) => member.userId === ws.userId)) {
        ws.send(JSON.stringify({ t: "reject", reason: "removed" }));
        ws.close();
        continue;
      }
      ws.send(payload);
    }
  });

  const ping = setInterval(() => {
    for (const bucket of sockets.values()) {
      for (const ws of bucket) {
        if (ws.isAlive === false) {
          ws.terminate();
          continue;
        }
        ws.isAlive = false;
        ws.ping();
      }
    }
  }, 15_000);

  const sweep = setInterval(() => store.sweep(), sweepMs);
  ping.unref();
  sweep.unref();

  server.on("close", () => {
    clearInterval(ping);
    clearInterval(sweep);
    wss.close();
  });

  return { server, store };
}

function emptyParty(bias) {
  return {
    reporter: null,
    established: false,
    bias,
    memberCount: 0,
    maxMembers: 8,
    roster: [],
    assignment: null,
  };
}
