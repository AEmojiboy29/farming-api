import test from "node:test";
import assert from "node:assert/strict";
import WebSocket from "ws";
import { createApp } from "../src/server.js";

async function listen() {
  const { server } = createApp({ keys: ["dev-key"], bias: 0.03, rng: () => 0 });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const { port } = server.address();
  return {
    server,
    base: `http://127.0.0.1:${port}`,
    wsBase: `ws://127.0.0.1:${port}`,
  };
}

async function post(base, path, body) {
  const response = await fetch(`${base}${path}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}

test("http party assigns the main on the first roll and credits the kill", async () => {
  const { server, base } = await listen();
  try {
    const denied = await post(base, "/join", { key: "nope", userId: "1", name: "MainAcc", role: "main" });
    assert.equal(denied.status, 401);

    const joined = await post(base, "/join", {
      key: "dev-key",
      userId: "1",
      name: "MainAcc",
      role: "main",
      reporter: "MainAcc",
    });
    assert.equal(joined.status, 200);
    assert.equal(joined.body.established, true);

    await post(base, "/join", { key: "dev-key", userId: "2", name: "Alt1", role: "alt" });

    const blocked = await post(base, "/target", { key: "dev-key", userId: "2", target: "Enemy" });
    assert.equal(blocked.status, 403);
    assert.equal(blocked.body.error, "not-reporter");

    const assigned = await post(base, "/target", { key: "dev-key", userId: "1", target: "Enemy" });
    assert.equal(assigned.body.assignment.assignee.name, "MainAcc");
    assert.equal(assigned.body.assignment.target, "Enemy");

    const killed = await post(base, "/kill", { key: "dev-key", userId: "1", target: "Enemy" });
    assert.equal(killed.body.assignment, null);
    assert.equal(killed.body.roster.find((member) => member.name === "MainAcc").kills, 1);
  } finally {
    await new Promise((resolve, reject) => server.close((error) => (error ? reject(error) : resolve())));
  }
});

test("websocket roster follows a target from the reporter", async () => {
  const { server, wsBase } = await listen();
  const main = new WebSocket(`${wsBase}/party?key=dev-key&userId=1&name=MainAcc&role=main&reporter=MainAcc`);
  const alt = new WebSocket(`${wsBase}/party?key=dev-key&userId=2&name=Alt1&role=alt`);

  try {
    const opened = await Promise.all([once(main, "message"), once(alt, "message")]);
    assert.equal(JSON.parse(opened[0].data).established, true);

    const next = once(alt, "message");
    main.send(JSON.stringify({ t: "target", target: "Enemy" }));
    const message = JSON.parse((await next).data);
    assert.equal(message.t, "roster");
    assert.equal(message.assignment.assignee.name, "MainAcc");
    assert.equal(message.assignment.target, "Enemy");
  } finally {
    main.close();
    alt.close();
    await new Promise((resolve, reject) => server.close((error) => (error ? reject(error) : resolve())));
  }
});

function once(socket, event) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`timed out waiting for ${event}`)), 3000);
    socket.once(event, (data) => {
      clearTimeout(timer);
      resolve({ data });
    });
    socket.once("error", (error) => {
      clearTimeout(timer);
      reject(error);
    });
  });
}
