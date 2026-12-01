# Scoring across the full league

Does involving the second tight end on an outside run change scoring across the league? Each pair starts from the same seed and job, follows every club through 18 weeks, and matches all 272 games by fixture ID, week, home club and away club. The first 32 careers repeat the earlier club study. Another 48 use new seeds and rotate through all three job offers before observing a game.

| Regular-season measure | Previous engine | Proposed blocking assignment |
| --- | ---: | ---: |
| Games per engine | 21,760 | 21,760 |
| Points per team per game | 19.469 | 19.397 |
| Team shutouts | 894 | 861 |
| Team performances of 40+ points | 1,654 | 1,583 |
| Games decided by eight or fewer points, including ties | 9,905 | 9,917 |
| Ties | 262 | 262 |

The difference averaged −0.072 points per team game across 80 distinct league seeds. The approximate 95% interval across seeds was −0.147 to +0.003. Among the 48 fresh careers the difference was −0.051, with an interval of −0.156 to +0.054. These 80 seasons provide little evidence of a large effect from this individual assignment. Both engines scored less than the 2024 NFL average of 22.912 points across 544 team games. The broader scoring question warrants measuring how often possessions stall and how teams finish in scoring range. [League and individual-season results](league-scores.json) · [Official 2024 NFL standings and points for](https://www.nfl.com/standings/league/2024/REG)

Compile the same observer in `main.swift` separately against a testing-enabled baseline PersonnelCore at `cd42987` and the trial at `2c6e997`. Run each executable with the three job files in order and a raw output path. The extra 48 seeds are declared in the source. Then run the comparison.

```text
league-scores jobs-openings.json jobs-all-schemes.json MatchedHandoffs/ClubSeasons/jobs-holdout.json raw-scores.jsonl
python scores.py released.jsonl trial.jsonl league-scores.json
```
