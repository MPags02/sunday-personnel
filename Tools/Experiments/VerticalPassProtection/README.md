# What a deep-passing quarterback gains and gives up

The same quarterback faced the same opponent behind two real depth charts. Looking downfield produced more explosive completions and exposed the passer to more pressure. A stronger arm helped finish deep throws, especially for the quarterback who looked deep more often.

## Looking deep with the starting line

Average change per 100 quarterback dropbacks after moving the same player's vertical preference from 0.20 to 0.80. The last column gives an exploratory 95% interval for the difference between the two lines. [Paired results and individual club names](results/observed-vertical-preference-on-two-real-lineups.json)

| Measure | Starting line | Two reserves promoted | Extra effect with the reserves |
|---|---:|---:|---:|
| Throws traveling at least 20 air yards | +4.66 | +4.24 | −0.42 [−0.73, −0.08] |
| Pressured dropbacks | +5.60 | +5.90 | +0.30 [−0.25, +0.89] |
| Sacks | +1.55 | +1.60 | +0.05 [−0.22, +0.33] |
| Completions gaining at least 20 yards | +1.61 | +1.40 | −0.21 [−0.62, +0.14] |

The reserves reduced how many extra deep throws the quarterback attempted. The estimated additional sack effect was small and its interval crossed zero. The point and net-yardage estimates also allow effects in either direction. Throw distance comes from target air yards, while completion gains include the run after the catch. The NFL publishes air yards separately from passing yards. [NFL Next Gen Stats passing measures](https://nextgenstats.nfl.com/stats/passing)

## Giving that passer a stronger arm

Three separate leagues supplied eight club-seasons, 122 eligible weekly matchups and 11,712 full games. Each starter replayed the same matchup with the 20th- and 80th-percentile opening starter arm grades from his own league. Each arm grade was crossed with both tendencies and both lines. [Paired arm-strength results](results/how-arm-strength-changes-the-deep-ball.json)

| Extra completions traveling 20+ air yards per 100 dropbacks with the stronger arm | Short preference | Deep preference | Additional arm effect with deep preference |
|---|---:|---:|---:|
| Starting line | +0.14 | +0.37 | +0.23 [0.12, 0.34] |
| Two reserves promoted | +0.14 | +0.30 | +0.16 [0.07, 0.25] |

## Replaying the study

Both experiments used the opening-week highest- and lowest-graded starting quarterbacks on quick-game and spread clubs in each league. Each league advanced normally for 18 weeks. A weekly comparison required a healthy lower-graded reserve at both guard and tackle. The reserve moved ahead of the second healthy starter using the normal depth-chart operation. The weekly coaching plans used each resulting lineup. Opponent, schedule, quarterback patience, risk tolerance and teammates came from the same weekly state. Each alternative started from the same kickoff seeds. The unmodified league supplied the next week's rosters.

The original three leagues supplied 11 club-seasons, 152 eligible weekly matchups and 9,728 full games. Each fixture's effects received equal weight within its club-season, then each club-season received equal weight. The intervals resample whole club-seasons 2,500 times and describe these selected clubs. Intersecting schedules and the small league count limit generalization. The statistics count the named starting passer's recorded plays and the whole team's score.

Build `weekly.swift` against the release-configured, test-enabled PersonnelCore module. Call the executable with `SEED REPETITIONS OUTPUT.json`, adding `arm` for the eight-way comparison. Use 16 draws for seeds 599321, 724331 and 947111. Use 12 draws for 382715, 772813 and 992147. To recalculate the summaries, run `summarize.py OUTPUT.json WEEKLY_FILES...` or `arm_effects.py OUTPUT.json WEEKLY_FILES...` against the corresponding three JSON files in `results`.
