import test from "node:test";
import assert from "node:assert/strict";
import { expectedShare, pickAssignee } from "../src/assign.js";

function mulberry32(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) | 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function party() {
  const members = [{ userId: "1", name: "MainAcc", role: "main", kills: 0 }];
  for (let i = 0; i < 7; i += 1) {
    members.push({ userId: String(i + 2), name: `Alt${i + 1}`, role: "alt", kills: 0 });
  }
  return members;
}

test("chances sum to 1 and a lagging account is favored", () => {
  const members = party();
  members[0].kills = 10;
  members[2].kills = 0;
  for (const member of members) {
    if (member !== members[2] && member.kills === 0) member.kills = 10;
  }

  const result = pickAssignee(members, { bias: 0.03, rng: () => 0.2 });
  const sum = result.chances.reduce((total, row) => total + row.chance, 0);
  assert.ok(Math.abs(sum - 1) < 1e-9);

  const behind = result.chances.find((row) => row.name === "Alt2");
  assert.ok(behind.chance > 0.5);
  assert.equal(result.member.name, "Alt2");
});

test("the current target is not assigned their own kill", () => {
  const result = pickAssignee(party(), {
    bias: 0.03,
    rng: () => 0.999999,
    excludeNames: new Set(["mainacc"]),
  });
  assert.notEqual(result.member.name.toLowerCase(), "mainacc");
  assert.equal(result.chances.some((row) => row.name === "MainAcc"), false);
});

test("long run stays even with a slight edge for the main", () => {
  const bias = 0.03;
  const members = party();
  const rng = mulberry32(0x5eed);
  const rounds = 20_000;

  for (let i = 0; i < rounds; i += 1) {
    const result = pickAssignee(members, { bias, rng });
    result.member.kills += 1;
  }

  const mainShare = members[0].kills / rounds;
  const goal = expectedShare("main", members, bias);
  assert.ok(Math.abs(mainShare - goal) < 0.01, `main share ${mainShare} goal ${goal}`);
  assert.ok(mainShare > 1 / 8);

  const altShares = members.slice(1).map((member) => member.kills / rounds);
  const altGoal = expectedShare("alt", members, bias);
  for (const share of altShares) {
    assert.ok(Math.abs(share - altGoal) < 0.01, `alt share ${share} goal ${altGoal}`);
  }

  const lowestAlt = Math.min(...members.slice(1).map((member) => member.kills));
  assert.ok(members[0].kills > lowestAlt);
});
