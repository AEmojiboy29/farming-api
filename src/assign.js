// Next-kill chance is proportional to weight / (kills + 1).
// Alts have weight 1. The main has weight 1 + bias.
// At equal kill counts the main is more likely to be picked.
// An account that falls behind has a higher score until its kills catch up,
// so the long-run totals stay on those weights instead of drifting.
//
// Full party (main + 7 alts), bias 1.5:
//   main share = 2.5 / 9.5 ≈ 26.32%
//   each alt   = 1 / 9.5   ≈ 10.53%
//
// Party of 6 (main + 5 alts), bias 1.5:
//   main share = 2.5 / 7.5 = 33.33%
//   each alt   = 1 / 7.5   = 13.33%

export const DEFAULT_BIAS = 1.25;

export function memberWeight(role, bias = DEFAULT_BIAS) {
  return role === "main" ? 1 + bias : 1;
}

export function expectedShare(role, roster, bias = DEFAULT_BIAS) {
  const total = roster.reduce((sum, member) => sum + memberWeight(member.role, bias), 0);
  if (total <= 0) return 0;
  return memberWeight(role, bias) / total;
}

export function pickAssignee(members, { bias = DEFAULT_BIAS, rng = Math.random, excludeNames = new Set() } = {}) {
  const eligible = members.filter((member) => !excludeNames.has(member.name.toLowerCase()));
  if (eligible.length === 0) return null;

  const scored = eligible.map((member) => {
    const weight = memberWeight(member.role, bias);
    return {
      member,
      weight,
      score: weight / (member.kills + 1),
    };
  });

  const total = scored.reduce((sum, row) => sum + row.score, 0);
  let roll = rng() * total;
  let chosen = scored[scored.length - 1];

  for (const row of scored) {
    roll -= row.score;
    if (roll <= 0) {
      chosen = row;
      break;
    }
  }

  return {
    member: chosen.member,
    chances: scored.map((row) => ({
      userId: row.member.userId,
      name: row.member.name,
      role: row.member.role,
      kills: row.member.kills,
      weight: row.weight,
      chance: row.score / total,
    })),
  };
}