const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "GET, POST, OPTIONS",
  "access-control-allow-headers": "content-type",
};

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", ...corsHeaders },
  });
}

function bad(error, status = 400) {
  return json({ ok: false, error }, status);
}

function weight(role, bias) {
  return role === "main" ? 1 + bias : 1;
}

function safeName(value) {
  const name = String(value ?? "").trim();
  if (!/^[A-Za-z0-9_]{1,20}$/.test(name)) throw new Error("bad-request");
  return name;
}

function safeId(value) {
  const id = String(value ?? "").trim();
  if (!/^\d{1,20}$/.test(id)) throw new Error("bad-request");
  return id;
}

export class PartyDurableObject {
  constructor(state) {
    this.state = state;
  }

  async fetch(request) {
    const url = new URL(request.url);
    if (request.method !== "POST" || url.pathname !== "/sync") return bad("not-found", 404);

    let input;
    try {
      input = await request.json();
    } catch {
      return bad("bad-request");
    }

    try {
      const response = await this.sync(input);
      return json({ ok: true, ...response });
    } catch (error) {
      const code = error.message || "server";
      const status = code === "full" ? 409 : code === "bad-key" ? 401 : code === "not-reporter" ? 403 : 400;
      return bad(code, status);
    }
  }

  async sync(input) {
    if (!Array.isArray(input.accounts)) throw new Error("bad-request");

    const bias = Number(input.bias ?? 0.03);
    if (!Number.isFinite(bias) || bias < 0 || bias > 1) throw new Error("bad-request");
    if (input.accounts.length > 8) throw new Error("full");

    const accounts = input.accounts.map((account) => ({
      userId: safeId(account?.userId),
      name: safeName(account?.name),
      role: account?.role === "main" ? "main" : account?.role === "alt" ? "alt" : "bad",
    }));

    if (accounts.some((account) => account.role === "bad")) throw new Error("bad-request");
    const mains = accounts.filter((account) => account.role === "main");
    if (mains.length !== 1) throw new Error("one-main");
    if (accounts.length - 1 > 7) throw new Error("full");

    const ids = new Set();
    const names = new Set();
    for (const account of accounts) {
      if (ids.has(account.userId) || names.has(account.name.toLowerCase())) throw new Error("bad-request");
      ids.add(account.userId);
      names.add(account.name.toLowerCase());
    }

    let party = await this.state.storage.get("party");
    if (!party) party = { reporter: null, members: {}, assignment: null, rollId: 0 };

    const reporter = safeName(input.reporter ?? mains[0].name);
    if (!names.has(reporter.toLowerCase())) throw new Error("not-reporter");
    party.reporter = reporter;

    const nextMembers = {};
    for (const account of accounts) {
      const previous = party.members[account.userId];
      nextMembers[account.userId] = {
        ...account,
        kills: previous?.kills ?? 0,
        lastSeen: Date.now(),
      };
    }
    party.members = nextMembers;

    if (input.target !== undefined) {
      const target = String(input.target ?? "").trim();
      if (target === "") {
        party.assignment = null;
      } else {
        party = this.assign(party, safeName(target), bias);
      }
    }

    if (input.creditUserId !== undefined && String(input.creditUserId ?? "").trim() !== "") {
      this.credit(party, safeId(input.creditUserId));
    }

    await this.state.storage.put("party", party);
    return this.snapshot(party, bias);
  }

  assign(party, target, bias) {
    const now = Date.now();
    const current = party.assignment;
    if (
      current &&
      current.expiresAt > now &&
      party.members[current.assigneeId] &&
      current.target.toLowerCase() === target.toLowerCase()
    ) {
      current.expiresAt = now + 30_000;
      return party;
    }

    const eligible = Object.values(party.members).filter(
      (member) => member.name.toLowerCase() !== target.toLowerCase(),
    );
    if (eligible.length === 0) {
      party.assignment = null;
      return party;
    }

    const scored = eligible.map((member) => {
      const memberWeight = weight(member.role, bias);
      return { member, memberWeight, score: memberWeight / (member.kills + 1) };
    });
    const total = scored.reduce((sum, row) => sum + row.score, 0);
    let roll = Math.random() * total;
    let chosen = scored[scored.length - 1];
    for (const row of scored) {
      roll -= row.score;
      if (roll <= 0) {
        chosen = row;
        break;
      }
    }

    party.rollId += 1;
    party.assignment = {
      rollId: party.rollId,
      target,
      assigneeId: chosen.member.userId,
      expiresAt: now + 30_000,
      chances: scored.map((row) => ({
        userId: row.member.userId,
        name: row.member.name,
        role: row.member.role,
        kills: row.member.kills,
        weight: row.memberWeight,
        chance: row.score / total,
      })),
    };
    return party;
  }

  credit(party, userId) {
    const assignment = party.assignment;
    if (!assignment || assignment.expiresAt <= Date.now()) return;
    if (assignment.assigneeId !== userId) return;
    const member = party.members[userId];
    if (!member) return;
    member.kills += 1;
    party.assignment = null;
  }

  snapshot(party, bias) {
    const members = Object.values(party.members);
    const totalKills = members.reduce((sum, member) => sum + member.kills, 0);
    const roster = members
      .map((member) => {
        const memberWeight = weight(member.role, bias);
        const totalWeight = members.reduce((sum, row) => sum + weight(row.role, bias), 0);
        return {
          userId: member.userId,
          name: member.name,
          role: member.role,
          kills: member.kills,
          weight: memberWeight,
          expectedShare: totalWeight > 0 ? memberWeight / totalWeight : 0,
          actualShare: totalKills > 0 ? member.kills / totalKills : 0,
        };
      })
      .sort((a, b) => {
        if (a.role !== b.role) return a.role === "main" ? -1 : 1;
        return a.name.localeCompare(b.name);
      });

    let assignment = null;
    if (party.assignment && party.assignment.expiresAt > Date.now()) {
      const assignee = roster.find((member) => member.userId === party.assignment.assigneeId) ?? null;
      if (assignee) {
        assignment = {
          rollId: party.assignment.rollId,
          target: party.assignment.target,
          assignee,
          expiresAt: party.assignment.expiresAt,
          chances: party.assignment.chances,
        };
      }
    }

    return {
      reporter: party.reporter,
      established: members.some((member) => member.role === "main"),
      bias,
      memberCount: members.length,
      maxMembers: 8,
      roster,
      assignment,
    };
  }
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: corsHeaders });

    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/health") {
      return json({ ok: true });
    }
    if (request.method !== "POST" || url.pathname !== "/sync") return bad("not-found", 404);

    let input;
    try {
      input = await request.json();
    } catch {
      return bad("bad-request");
    }

    const keys = String(env.API_KEYS ?? "dev-key")
      .split(",")
      .map((key) => key.trim())
      .filter(Boolean);
    const key = String(input.key ?? "").trim();
    if (!keys.includes(key)) return bad("bad-key", 401);

    const id = env.PARTY.idFromName(key);
    const party = env.PARTY.get(id);
    const forward = new URL("/sync", url.origin);
    const response = await party.fetch(
      new Request(forward, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(input),
      }),
    );
    return response;
  },
};
