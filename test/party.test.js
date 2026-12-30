import test from "node:test";
import assert from "node:assert/strict";
import { PartyError, PartyStore } from "../src/party.js";

function clock(start = 0) {
  let time = start;
  return {
    now: () => time,
    set: (value) => {
      time = value;
    },
  };
}

function storeWith(rng, time = clock()) {
  return new PartyStore({ bias: 0.03, rng, now: time.now, assignmentTtlMs: 1_000, staleMs: 5_000 });
}

const main = { key: "k", userId: "1", name: "MainAcc", role: "main" };
const alt = (n) => ({ key: "k", userId: String(n + 1), name: `Alt${n}`, role: "alt" });

test("one main and seven alts is the cap", () => {
  const store = storeWith(() => 0);
  store.join(main);
  for (let i = 1; i <= 7; i += 1) store.join(alt(i));

  assert.throws(() => store.join(alt(8)), (error) => error instanceof PartyError && error.code === "full");
  assert.throws(
    () => store.join({ key: "k", userId: "99", name: "OtherMain", role: "main" }),
    (error) => error.code === "main-taken",
  );
});

test("only the named account can submit a target, and the roll sticks", () => {
  let rolls = 0;
  const store = storeWith(() => {
    rolls += 1;
    return 0;
  });
  store.join({ ...main, reporter: "Spotter" });
  store.join({ key: "k", userId: "4", name: "Spotter", role: "alt" });
  store.join(alt(1));
  store.join(alt(2));

  assert.throws(
    () => store.setTarget({ key: "k", userId: "2", target: "Enemy" }),
    (error) => error.code === "not-reporter",
  );

  const first = store.setTarget({ key: "k", userId: "4", target: "Enemy" });
  assert.equal(first.assignment.assignee.name, "MainAcc");
  assert.equal(first.assignment.rollId, 1);

  const second = store.setTarget({ key: "k", userId: "4", target: "Enemy" });
  assert.equal(second.assignment.rollId, 1);
  assert.equal(rolls, 1);
});

test("a confirmed kill counts once and the next target rolls again", () => {
  let rolls = 0;
  const store = storeWith(() => {
    rolls += 1;
    return 0.999999;
  });
  store.join(main);
  store.join(alt(1));

  const assigned = store.setTarget({ key: "k", userId: "1", target: "Enemy" });
  const assigneeId = assigned.assignment.assignee.userId;
  assert.notEqual(assigneeId, "1");

  assert.throws(
    () => store.confirmKill({ key: "k", userId: "1", target: "Enemy" }),
    (error) => error.code === "not-assignee",
  );

  const after = store.confirmKill({ key: "k", userId: assigneeId, target: "Enemy" });
  assert.equal(after.assignment, null);
  assert.equal(after.roster.find((member) => member.userId === assigneeId).kills, 1);

  assert.throws(
    () => store.confirmKill({ key: "k", userId: assigneeId, target: "Enemy" }),
    (error) => error.code === "not-assignee",
  );

  store.setTarget({ key: "k", userId: "1", target: "Enemy" });
  assert.equal(rolls, 2);
});

test("sync keeps kill totals and will not assign the target to itself", () => {
  const store = storeWith(() => 0);
  const accounts = [
    { userId: "1", name: "MainAcc", role: "main" },
    { userId: "2", name: "Alt1", role: "alt" },
  ];

  const first = store.sync({ key: "k", reporter: "MainAcc", accounts, target: "Alt1" });
  assert.equal(first.assignment.assignee.name, "MainAcc");
  assert.equal(first.reporter, "MainAcc");

  const withoutTarget = store.sync({ key: "k", reporter: "MainAcc", accounts });
  assert.equal(withoutTarget.assignment.assignee.name, "MainAcc");

  const credited = store.sync({
    key: "k",
    reporter: "MainAcc",
    accounts,
    target: "Stranger",
    creditUserId: "1",
  });
  assert.equal(credited.roster.find((member) => member.userId === "1").kills, 1);
  assert.equal(credited.assignment.target, "Stranger");
  assert.notEqual(credited.assignment.rollId, first.assignment.rollId);
});

test("stale accounts drop out of the party", () => {
  const time = clock(0);
  const store = storeWith(() => 0, time);
  store.join(main);
  store.join(alt(1));
  time.set(5_001);
  store.state({ key: "k", userId: "1" });
  store.sweep();

  const snap = store.snapshot("k");
  assert.deepEqual(snap.roster.map((member) => member.name), ["MainAcc"]);
});
