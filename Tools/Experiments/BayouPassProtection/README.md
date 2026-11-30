# Why did Leandro Bishop take 101 sacks?

Bayou Port allowed 103 sacks on 443 pass attempts in 2028. Bishop took 101 on 435 attempts. This replay uses the exact healthy rosters, coach plans and game seeds for the 17 opponents from career seed 51832. The natural game reproduces each score, play count and individual offensive box. The original export also matched every player's full game line before the experimental changes.

| One change in Bayou's weekly plan or roster | Original season, Bishop attempts / sacks | Seven further draws per opponent, Bishop sack rate |
| --- | --- | --- |
| Actual team and quarterback | 435 / 101 | 16.13% |
| Earlier outlet decision | 518 / 66 | 10.70% |
| Patience set to 0.80 | 455 / 97 | 15.10% |
| Keep extra protection on 80% of eligible calls | 448 / 104 | 16.34% |
| Quick-game offense | 545 / 97 | 12.67% |
| Add eight technique points to each healthy starting lineman, capped at 99 | 449 / 106 | 15.82% |

Sack rate uses attempts plus sacks. Each row uses the same 17 opponents and eight starting game seeds per opponent. Calls, scores, injuries and later draws within a game can diverge after the first different outcome. Across the seven additional draws, moving Bishop to the earlier outlet produced the biggest reduction. Extra blocking help alone produced little change in this offense. Bayou already used a max-protection scheme and Bishop’s recorded patience was 0.877. This is one club and quarterback. The experiment does not establish a league-wide remedy or a rule for every patient passer. [Original league and NFL comparison](https://github.com/MPags02/sunday-personnel/blob/17d090b885d0dc34cf61d4645226e31ceee6038d/docs/playtests/individual-season-reviews-defensive-roles-and-contested-jobs.json) · [Full matched results](../../../docs/playtests/bayou-103-sacks-and-quarterback-decisions.json)

From this directory, run the experiment with the supplied fictional rosters.

```sh
swift run -c release BayouPassProtection fixtures.ndjson 8
```
