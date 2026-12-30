import { EventEmitter } from "node:events";
import { DEFAULT_BIAS, expectedShare, pickAssignee } from "./assign.js";

export const MAX_MEMBERS = 8;
export const MAX_ALTS = 7;
export const MAX_BIAS = 5;
const NAME_RE = /^[A-Za-z0-9_]{1,20}$/;

export class PartyError extends Error {
  constructor(code, status = 400) {
    super(code);
    this.name = "PartyError";
    this.code = code;
    this.status = status;
  }
}

function normId(value) {
  const id = String(value ?? "").trim();
  if (!/^\d{1,20}$/.test(id)) throw new PartyError("bad-request");
  return id;
}

function normName(value) {
  const name = String(value ?? "").trim();
  if (!NAME_RE.test(name)) throw new PartyError("bad-request");
  return name;
}

function normRole(value) {
  if (value === "main" || value === "alt") return value;
  throw new PartyError("bad-request");
}

function publicMember(member, roster, bias, totalKills) {
  return {
    userId: member.userId,
    name: member.name,
    role: member.role,
    kills: member.kills,
    weight: member.role === "main" ? 1 + bias : 1,
    expectedShare: expectedShare(member.role, roster, bias),
    actualShare: totalKills > 0 ? member.kills / totalKills : 0,
    paused: member.paused === true,
    satisfied: member.satisfied === true,
  };
}

export class PartyStore extends EventEmitter {
  constructor({
    bias = DEFAULT_BIAS,
    rng = Math.random,
    now = () => Date.now(),
    staleMs = 60_000,
    assignmentTtlMs = 30_000,
  } = {}) {
    super();
    if (!Number.isFinite(bias) || bias < 0 || bias > MAX_BIAS) {
      throw new PartyError("bad-request");
    }
    this.bias = bias;
    this.rng = rng;
    this.now = now;
    this.staleMs = staleMs;
    this.assignmentTtlMs = assignmentTtlMs;
    this.parties = new Map();
  }

  snapshot(key) {
    const party = this.parties.get(key);
    if (!party) return null;
    const members = [...party.members.values()];
    const totalKills = members.reduce((sum, member) => sum + member.kills, 0);
    const roster = members
      .map((member) => publicMember(member, members, this.bias, totalKills))
      .sort((a, b) => {
        if (a.role !== b.role) return a.role === "main" ? -1 : 1;
        return a.name.localeCompare(b.name);
      });
    const assignment = this.#liveAssignment(party);
    return {
      reporter: party.reporterName,
      established: members.some((member) => member.role === "main"),
      bias: this.bias,
      memberCount: roster.length,
      maxMembers: MAX_MEMBERS,
      roster,
      assignment: assignment
        ? {
            rollId: assignment.rollId,
            target: assignment.target,
            assignee: roster.find((member) => member.userId === assignment.assigneeId) ?? null,
            expiresAt: assignment.expiresAt,
            chances: assignment.chances,
          }
        : null,
    };
  }

  join(input) {
    const key = this.#key(input.key);
    const userId = normId(input.userId);
    const name = normName(input.name);
    const role = normRole(input.role ?? "alt");
    const party = this.#ensure(key);
    const existing = party.members.get(userId);
    if (!existing) {
      const altCount = this.#altCount(party);
      if (role === "alt" && altCount >= MAX_ALTS) throw new PartyError("full", 409);
      if (party.members.size >= MAX_MEMBERS) throw new PartyError("full", 409);
    }
    if (role === "main") {
      const main = this.#main(party);
      if (main && main.userId !== userId) throw new PartyError("main-taken", 409);
    }
    this.#assertNameFree(party, name, userId);
    const member = existing ?? { userId, kills: 0, generation: 0, paused: false, satisfied: false };
    member.name = name;
    member.role = role;
    member.lastSeen = this.now();
    party.members.set(userId, member);
    if (role === "main") {
      if (input.reporter != null && String(input.reporter).trim() !== "") {
        party.reporterName = normName(input.reporter);
      } else if (!party.reporterName) {
        party.reporterName = name;
      }
    }
    return this.#changed(key);
  }

  state(input) {
    const key = this.#key(input.key);
    const party = this.#mustParty(key);
    const userId = normId(input.userId);
    const member = this.#mustMember(party, userId);
    member.lastSeen = this.now();
    let changed = false;
    if (input.name != null && String(input.name).trim() !== "") {
      const name = normName(input.name);
      this.#assertNameFree(party, name, userId);
      if (name !== member.name) {
        member.name = name;
        changed = true;
      }
    }
    if (input.reporter != null && String(input.reporter).trim() !== "") {
      if (member.role !== "main") throw new PartyError("not-reporter", 403);
      const reporter = normName(input.reporter);
      if (reporter !== party.reporterName) {
        party.reporterName = reporter;
        changed = true;
      }
    }
    if (input.paused !== undefined && member.paused !== (input.paused === true)) {
      member.paused = input.paused === true;
      changed = true;
    }
    if (input.satisfied !== undefined && member.satisfied !== (input.satisfied === true)) {
      member.satisfied = input.satisfied === true;
      changed = true;
    }
    if (!changed) return this.snapshot(key);
    return this.#changed(key);
  }

  setTarget(input) {
    const key = this.#key(input.key);
    const party = this.#mustParty(key);
    const userId = normId(input.userId);
    const member = this.#mustMember(party, userId);
    member.lastSeen = this.now();
    this.#assertReporter(party, member);
    if (input.target == null || String(input.target).trim() === "") {
      party.assignment = null;
      for (const m of party.members.values()) m.satisfied = false;
      return this.#changed(key);
    }
    this.#assign(party, normName(input.target));
    return this.#changed(key);
  }

  confirmKill(input) {
    const key = this.#key(input.key);
    const party = this.#mustParty(key);
    const userId = normId(input.userId);
    const member = this.#mustMember(party, userId);
    member.lastSeen = this.now();
    const target = input.target == null ? null : normName(input.target);
    const credited = this.#credit(party, userId, target);
    if (!credited) throw new PartyError("not-assignee", 409);
    return this.#changed(key);
  }

  leave(input) {
    const key = this.#key(input.key);
    const party = this.parties.get(key);
    if (!party) return null;
    const userId = normId(input.userId);
    if (!party.members.has(userId)) return this.snapshot(key);
    party.members.delete(userId);
    if (party.assignment?.assigneeId === userId) party.assignment = null;
    if (this.#main(party) == null) party.reporterName = null;
    return this.#changed(key);
  }

  // One call from the game server: the accounts in the server right now,
  // plus the target read from the named reporter account.
  sync(input) {
    const key = this.#key(input.key);
    if (!Array.isArray(input.accounts)) throw new PartyError("bad-request");
    const accounts = input.accounts.map((account) => ({
      userId: normId(account?.userId),
      name: normName(account?.name),
      role: normRole(account?.role ?? "alt"),
    }));
    if (accounts.length > MAX_MEMBERS) throw new PartyError("full", 409);
    const mains = accounts.filter((account) => account.role === "main");
    if (mains.length !== 1) throw new PartyError("one-main");
    if (accounts.length - 1 > MAX_ALTS) throw new PartyError("full", 409);
    const ids = new Set();
    const names = new Set();
    for (const account of accounts) {
      if (ids.has(account.userId) || names.has(account.name.toLowerCase())) {
        throw new PartyError("bad-request");
      }
      ids.add(account.userId);
      names.add(account.name.toLowerCase());
    }
    const reporter = normName(input.reporter ?? mains[0].name);
    if (!names.has(reporter.toLowerCase())) throw new PartyError("not-reporter", 403);
    const party = this.#ensure(key);
    const next = new Map();
    for (const account of accounts) {
      const prev = party.members.get(account.userId);
      next.set(account.userId, {
        userId: account.userId,
        name: account.name,
        role: account.role,
        kills: prev?.kills ?? 0,
        paused: prev?.paused ?? false,
        satisfied: prev?.satisfied ?? false,
        lastSeen: this.now(),
        generation: prev?.generation ?? 0,
      });
    }
    party.members = next;
    party.reporterName = reporter;

    // Per-reporter flags so the Lua's FarmerPaused / satisfied logic works
    const reporterId = String(input.userId ?? "").trim();
    if (reporterId && next.has(reporterId)) {
      const member = next.get(reporterId);
      member.paused = input.paused === true;
      member.satisfied = input.satisfied === true;
    }

    // Credit BEFORE target: a round-end sync (target "" + credit) must still land the kill
    if (input.creditUserId != null && String(input.creditUserId).trim() !== "") {
      this.#credit(party, normId(input.creditUserId), null);
    }
    if (input.target === null) {
      party.assignment = null;
      for (const m of party.members.values()) m.satisfied = false;
    } else if (input.target !== undefined) {
      const target = String(input.target).trim();
      if (target === "") {
        party.assignment = null;
        for (const m of party.members.values()) m.satisfied = false;
      } else {
        this.#assign(party, normName(target));
      }
    }
    return this.#changed(key);
  }

  sweep() {
    const cutoff = this.now() - this.staleMs;
    let changed = false;
    for (const [key, party] of this.parties) {
      let removed = false;
      for (const [userId, member] of party.members) {
        if (member.lastSeen < cutoff) {
          party.members.delete(userId);
          if (party.assignment?.assigneeId === userId) party.assignment = null;
          removed = true;
        }
      }
      if (removed) {
        if (this.#main(party) == null) party.reporterName = null;
        this.#changed(key);
        changed = true;
      }
    }
    return changed;
  }

  #assign(party, target) {
    const current = this.#liveAssignment(party);
    if (current && current.target.toLowerCase() === target.toLowerCase()) {
      const assignee = party.members.get(current.assigneeId);
      if (assignee && assignee.name.toLowerCase() !== target.toLowerCase()) {
        current.expiresAt = this.now() + this.assignmentTtlMs;
        return current;
      }
    }
    const result = pickAssignee([...party.members.values()], {
      bias: this.bias,
      rng: this.rng,
      excludeNames: new Set([target.toLowerCase()]),
    });
    if (!result) {
      party.assignment = null;
      return null;
    }
    party.rollId += 1;
    // New roll = new kill turn; clear last round's satisfied flags
    for (const member of party.members.values()) member.satisfied = false;
    party.assignment = {
      rollId: party.rollId,
      target,
      assigneeId: result.member.userId,
      chances: result.chances,
      expiresAt: this.now() + this.assignmentTtlMs,
    };
    return party.assignment;
  }

  #credit(party, userId, target) {
    const assignment = this.#liveAssignment(party);
    if (!assignment) return false;
    if (assignment.assigneeId !== userId) return false;
    if (target && assignment.target.toLowerCase() !== target.toLowerCase()) return false;
    const member = party.members.get(userId);
    if (!member) return false;
    member.kills += 1;
    party.assignment = null;
    return true;
  }

  #liveAssignment(party) {
    const assignment = party.assignment;
    if (!assignment) return null;
    if (assignment.expiresAt <= this.now()) return null;
    if (!party.members.has(assignment.assigneeId)) return null;
    return assignment;
  }

  #changed(key) {
    const party = this.parties.get(key);
    if (!party || party.members.size === 0) {
      this.parties.delete(key);
      this.emit("party", key, null);
      return null;
    }
    const snap = this.snapshot(key);
    this.emit("party", key, snap);
    return snap;
  }

  #ensure(key) {
    let party = this.parties.get(key);
    if (!party) {
      party = {
        reporterName: null,
        members: new Map(),
        assignment: null,
        rollId: 0,
      };
      this.parties.set(key, party);
    }
    return party;
  }

  #mustParty(key) {
    const party = this.parties.get(key);
    if (!party) throw new PartyError("not-member", 404);
    return party;
  }

  #mustMember(party, userId) {
    const member = party.members.get(userId);
    if (!member) throw new PartyError("not-member", 404);
    return member;
  }

  #assertReporter(party, member) {
    if (!party.reporterName || member.name.toLowerCase() !== party.reporterName.toLowerCase()) {
      throw new PartyError("not-reporter", 403);
    }
  }

  #assertNameFree(party, name, userId) {
    for (const member of party.members.values()) {
      if (member.userId !== userId && member.name.toLowerCase() === name.toLowerCase()) {
        throw new PartyError("name-taken", 409);
      }
    }
  }

  #main(party) {
    for (const member of party.members.values()) {
      if (member.role === "main") return member;
    }
    return null;
  }

  #altCount(party) {
    let count = 0;
    for (const member of party.members.values()) {
      if (member.role === "alt") count += 1;
    }
    return count;
  }

  #key(value) {
    const key = String(value ?? "").trim();
    if (key === "") throw new PartyError("bad-request");
    return key;
  }
}