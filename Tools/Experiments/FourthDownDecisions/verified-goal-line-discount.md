# Fourth-and-goal kick premium comparison

The released engine 61fd5545 and the first candidate f77c5bc9 played the same 2,176 scheduled games per arm across eight opening leagues. Both hosted jobs passed their focused suites and the unchanged pressure references. The new goal-line regression fails on the released decision rule and passes with the candidate. Each arm repeated the first schedule byte for byte.

Both artifact ZIP hashes were verified before extraction, and each enclosed game ledger matched its own SHA-256. The goal-line reducer checked that both ledgers contain the same unique seed and fixture pairs.

| Situation | Released tries and snaps | Discounted premium tries and snaps | Percentage point change |
| --- | ---: | ---: | ---: |
| All fourth downs | 5,929 / 33,301 | 5,953 / 33,318 | +0.06 |
| Fourth and goal from the 1 | 174 / 194 | 173 / 193 | −0.05 |
| Fourth and goal from the 2 | 154 / 252 | 153 / 251 | −0.16 |
| Fourth and goal from the 3 or 4 | 27 / 381 | 45 / 379 | +4.79 |
| Ordinary one-score fourth and goal from the 3 or 4 | 7 / 210 | 17 / 211 | +4.72 |
| Fourth and goal from the 5 to the 9 | 37 / 499 | 40 / 502 | +0.55 |

The 95% paired bootstrap intervals are +2.40 to +7.36 points for all chances from the 3 or 4, +1.62 to +8.17 for ordinary one-score chances, and −0.03 to +1.36 from the 5 to the 9. Each of 20,000 resamples draws eight whole leagues with replacement, using the same draw for both arms, before computing the difference of pooled rates. The 3- or 4-yard rate increases in seven leagues and is unchanged in the remaining league.

Scoring changes from 21.2059 to 21.1659 points per club-game. The candidate's 11.87% try rate remains below the 29.92% measured in the 2022–24 NFL sample. Its 8.06% ordinary one-score rate remains below that sample's 23.68%.

[Matched controls and trial](https://github.com/MPags02/sunday-personnel/actions/runs/48349207856) · [NFL and field-position comparison](goal-line-field-position.md)

The first candidate stays out of the release queue. The follow-up limits the premium to a kick weighed against an offensive conversion that would extend the drive. It leaves expected turnover field position, conversion probability, ordinary first-down decisions and the existing score and clock rules intact. Its hosted replay uses the same eight seeds as the verified released ledger and runs both original pressure suites.

[Follow-up review](https://github.com/MPags02/sunday-personnel/commit/789f2fb2fe) · [Hosted follow-up](https://github.com/MPags02/sunday-personnel/actions/runs/48352862842)
