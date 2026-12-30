const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "GET, POST, OPTIONS",
  "access-control-allow-headers": "content-type",
};

const DEFAULT_BIAS = 1.25;
const MAX_BIAS = 5;

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", ...corsHeaders },
  });
}

function html(body, status = 200) {
  return new Response(body, {
    status,
    headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store", ...corsHeaders },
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
    if (request.method === "GET" && url.pathname === "/dashboard") {
      return this.dashboard();
    }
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

  async dashboard() {
    const party = await this.state.storage.get("party");
    if (!party) return json({ ok: true, party: null });
    return json({ ok: true, party: this.buildDashboard(party) });
  }

  buildDashboard(party) {
    const now = Date.now();
    const liveAssignment = party.assignment && party.assignment.expiresAt > now ? party.assignment : null;
    const target = liveAssignment?.target ?? "";
    const inRound = target !== "";
    const credited = party.credited ?? {};
    const disconnected = party.disconnected ?? {};
    const bias = party.bias ?? DEFAULT_BIAS;
    const members = Object.values(party.members ?? {});
    const totalKills = members.reduce((sum, m) => sum + m.kills, 0);
    const accounts = [];
    const seen = new Set();
    for (const member of members) {
      seen.add(member.userId);
      const memberWeight = weight(member.role, bias);
      let status;
      if (!inRound) {
        status = "in lobby";
      } else if (liveAssignment && liveAssignment.assigneeId === member.userId) {
        status = "getting kill";
      } else if (credited[member.userId] || member.satisfied === true) {
        status = "satisfied";
      } else if (member.name.toLowerCase() === target.toLowerCase()) {
        status = "target";
      } else if (member.paused === true) {
        status = "paused";
      } else {
        status = "waiting for turn";
      }
      accounts.push({
        userId: member.userId,
        name: member.name,
        role: member.role,
        kills: member.kills,
        weight: memberWeight,
        actualShare: totalKills > 0 ? member.kills / totalKills : 0,
        status,
        connected: true,
        lastSeen: member.lastSeen,
      });
    }
    for (const [id, d] of Object.entries(disconnected)) {
      if (seen.has(id)) continue;
      accounts.push({
        userId: id,
        name: d.name,
        role: d.role,
        kills: d.kills ?? 0,
        status: "disconnected",
        connected: false,
        lastSeen: d.lastSeen,
        disconnectedAt: d.disconnectedAt,
      });
    }
    accounts.sort((a, b) => {
      if (a.role !== b.role) return a.role === "main" ? -1 : 1;
      return (a.name ?? "").localeCompare(b.name ?? "");
    });
    return {
      reporter: party.reporter,
      target,
      inRound,
      lastSync: party.lastSync ?? null,
      bias,
      memberCount: members.length,
      accounts,
      chances: liveAssignment?.chances ?? null,
    };
  }

  async sync(input) {
    if (!Array.isArray(input.accounts)) throw new Error("bad-request");
    const bias = Number(input.bias ?? DEFAULT_BIAS);
    if (!Number.isFinite(bias) || bias < 0 || bias > MAX_BIAS) throw new Error("bad-request");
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
    if (!party.disconnected) party.disconnected = {};
    if (!party.credited) party.credited = {};
    const reporter = safeName(input.reporter ?? mains[0].name);
    if (!names.has(reporter.toLowerCase())) throw new Error("not-reporter");
    const now = Date.now();
    const nextMembers = {};
    for (const account of accounts) {
      const previous = party.members[account.userId] ?? party.disconnected[account.userId];
      nextMembers[account.userId] = {
        ...account,
        kills: previous?.kills ?? 0,
        paused: previous?.paused ?? false,
        satisfied: previous?.satisfied ?? false,
        lastSeen: now,
      };
    }
    for (const [id, prev] of Object.entries(party.members)) {
      if (!nextMembers[id]) {
        party.disconnected[id] = { ...prev, disconnectedAt: now };
      }
    }
    for (const id of Object.keys(nextMembers)) {
      delete party.disconnected[id];
    }
    for (const [id, d] of Object.entries(party.disconnected)) {
      if (now - d.disconnectedAt > 5 * 60 * 1000) delete party.disconnected[id];
    }
    party.members = nextMembers;
    party.reporter = reporter;
    party.lastSync = now;
    party.bias = bias;

    // Per-reporter flags so the Lua's FarmerPaused / satisfied logic works
    const reporterId = String(input.userId ?? "").trim();
    if (reporterId && nextMembers[reporterId]) {
      nextMembers[reporterId].paused = input.paused === true;
      nextMembers[reporterId].satisfied = input.satisfied === true;
    }

    // Credit BEFORE target: a round-end sync (target "" + credit) must still land the kill
    if (input.creditUserId !== undefined && String(input.creditUserId ?? "").trim() !== "") {
      const creditId = safeId(input.creditUserId);
      if (this.credit(party, creditId)) {
        party.credited[creditId] = now;
      }
    }

    if (input.target !== undefined) {
      const target = String(input.target ?? "").trim();
      if (target === "") {
        party.assignment = null;
        party.credited = {};
        for (const member of Object.values(party.members)) member.satisfied = false;
      } else {
        const previousTarget = party.assignment?.target;
        if (!previousTarget || previousTarget.toLowerCase() !== target.toLowerCase()) {
          party.credited = {};
          for (const member of Object.values(party.members)) member.satisfied = false;
        }
        party = this.assign(party, safeName(target), bias);
      }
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
    if (!assignment || assignment.expiresAt <= Date.now()) return false;
    if (assignment.assigneeId !== userId) return false;
    const member = party.members[userId];
    if (!member) return false;
    member.kills += 1;
    party.assignment = null;
    return true;
  }

  snapshot(party, bias) {
    const members = Object.values(party.members);
    const totalKills = members.reduce((sum, member) => sum + member.kills, 0);
    const totalWeight = members.reduce((sum, row) => sum + weight(row.role, bias), 0);
    const roster = members
      .map((member) => {
        const memberWeight = weight(member.role, bias);
        return {
          userId: member.userId,
          name: member.name,
          role: member.role,
          kills: member.kills,
          weight: memberWeight,
          expectedShare: totalWeight > 0 ? memberWeight / totalWeight : 0,
          actualShare: totalKills > 0 ? member.kills / totalKills : 0,
          paused: member.paused === true,
          satisfied: member.satisfied === true,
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

async function handleDashboard(request, env, url) {
  const keys = String(env.API_KEYS ?? "dev-key")
    .split(",")
    .map((key) => key.trim())
    .filter(Boolean);
  const filterKey = url.searchParams.get("key");
  const targetKeys = filterKey ? keys.filter((k) => k === filterKey) : keys;
  if (filterKey && targetKeys.length === 0) return bad("bad-key", 401);
  const sessions = [];
  for (const key of targetKeys) {
    try {
      const id = env.PARTY.idFromName(key);
      const party = env.PARTY.get(id);
      const response = await party.fetch(new Request(new URL("/dashboard", url.origin)));
      const data = await response.json();
      if (data.ok && data.party) sessions.push(data.party);
    } catch {
      // Party DO not initialised yet - skip.
    }
  }
  const format = url.searchParams.get("format");
  const accept = request.headers.get("accept") || "";
  if (format === "json" || accept.includes("application/json")) {
    return json({ ok: true, sessions });
  }
  return html(renderDashboard(sessions));
}

function renderDashboard(sessions) {
  const body = sessions.length === 0
    ? `<div class="session"><div class="empty">No active parties.</div></div>`
    : sessions.map(renderSession).join("");
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="refresh" content="3">
<title>Farming Party Dashboard</title>
<style>
:root { color-scheme: dark; font-family: system-ui, sans-serif; }
body { margin: 0; padding: 20px; background: #101418; color: #e6edf3; }
main { max-width: 1100px; margin: 0 auto; }
h1 { margin: 0 0 4px; font-size: 1.4em; }
.subtitle { color: #adb6bf; font-size: 0.9em; margin-bottom: 20px; }
.session { margin: 16px 0; padding: 20px; border: 1px solid #303840; border-radius: 16px; background: #171c21; }
.session-header { display: flex; justify-content: space-between; align-items: baseline; gap: 12px; flex-wrap: wrap; margin-bottom: 12px; }
.session-title { font-size: 1.05em; font-weight: 600; }
.session-meta { color: #adb6bf; font-size: 0.85em; }
.target { color: #8bd5ff; }
table { width: 100%; border-collapse: collapse; }
th, td { padding: 8px 12px; text-align: left; border-bottom: 1px solid #262e36; }
th { color: #8b96a0; font-weight: 500; font-size: 0.78em; text-transform: uppercase; letter-spacing: 0.05em; }
tr:last-child td { border-bottom: none; }
.status { display: inline-block; padding: 2px 10px; border-radius: 999px; font-size: 0.82em; font-weight: 500; }
.status-getting-kill { background: rgba(255, 215, 0, 0.15); color: #ffd700; }
.status-waiting-for-turn { background: rgba(138, 180, 248, 0.15); color: #8ab4f8; }
.status-satisfied { background: rgba(114, 213, 114, 0.15); color: #72d572; }
.status-in-lobby { background: rgba(173, 182, 191, 0.15); color: #adb6bf; }
.status-disconnected { background: rgba(255, 107, 107, 0.15); color: #ff6b6b; }
.status-target { background: rgba(255, 100, 100, 0.15); color: #ff6464; }
.status-paused { background: rgba(255, 165, 0, 0.15); color: #ffa500; }
.role-main { color: #ffd700; font-weight: 600; }
.empty { color: #8b96a0; font-style: italic; padding: 12px 0; }
</style>
</head>
<body>
<main>
<h1>Farming Party Dashboard</h1>
<div class="subtitle">Auto-refreshes every 3 seconds - Add <code>?format=json</code> or <code>Accept: application/json</code> for raw data</div>
${body}
</main>
</body>
</html>`;
}

function renderSession(session) {
  const now = Date.now();
  const synced = session.lastSync ? `${Math.round((now - session.lastSync) / 1000)}s ago` : "never";
  const rows = session.accounts.map((acc) => {
    const statusClass = "status-" + acc.status.split(" ").join("-");
    const lastSeen = acc.lastSeen ? `${Math.round((now - acc.lastSeen) / 1000)}s ago` : "never";
    const roleLabel = acc.role === "main" ? `<span class="role-main">main</span>` : escapeHtml(acc.role);
    return `<tr><td>${escapeHtml(acc.name || "?")}</td><td>${roleLabel}</td><td>${acc.kills}</td><td><span class="status ${statusClass}">${escapeHtml(acc.status)}</span></td><td>${lastSeen}</td></tr>`;
  }).join("");
  return `<div class="session"><div class="session-header"><div class="session-title">Party: ${escapeHtml(session.reporter || "unknown")}</div><div class="session-meta">${session.inRound ? ` Round active - Target: <span class="target">${escapeHtml(session.target)}</span>` : "In lobby"} - Last sync: ${synced}</div></div><table><thead><tr><th>Account</th><th>Role</th><th>Kills</th><th>Status</th><th>Last seen</th></tr></thead><tbody>${rows}</tbody></table></div>`;
}

function escapeHtml(s) {
  const str = String(s);
  let out = "";
  for (let i = 0; i < str.length; i++) {
    const ch = str[i];
    if (ch === "&") out += "&amp;";
    else if (ch === "<") out += "&lt;";
    else if (ch === ">") out += "&gt;";
    else if (ch === '"') out += "&quot;";
    else if (ch === "'") out += "&#39;";
    else out += ch;
  }
  return out;
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: corsHeaders });
    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/health") {
      return json({ ok: true });
    }
    if (request.method === "GET" && url.pathname === "/dashboard") {
      return handleDashboard(request, env, url);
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