# A rookie, a veteran and a deadline trade

The Windows protocol replays start a fresh Piedmont Copperwings career using seed 83751. In the 2027 draft select the first available linebacker, Elijah Daniels, then sign the rest of the class and finish camp. Daniels starts LB4 behind 32-year-old Kenneth Morgan. Two GM decisions promote either Daniels or Morgan to LB1 at the start of each subsequent season the GM still holds that job. The staff selects the scheme and substitutions. Each career plays through 2029 and reopens the three completed annual reviews. `summarize.py` records all six actual skill movements, the defensive and special-teams work, the role and the observation the GM can see.

For a separate matched comparison, the GM trades Kareem Quinn for Jeremiah Lawson in Week 9 of that same 2027 opening. Lawson had 567 defensive snaps and 33 on special teams in Silver Basin. He plays 74 more on special teams after moving to the bottom of Piedmont's linebacker depth chart. The two careers duplicate the same Week 22 save, release or retain Lawson, advance one game week and reopen retention. Piedmont's football season was already over. The released engine changed his technique by 0.660 and awareness by 1.016 between these actions. It also changed the private assessor from Xavier Carter to Roman Owusu. The original player inputs, recorded jobs, teachers and health were identical. [Reproduction and acceptance criteria](https://github.com/MPags02/sunday-personnel/issues/130)

Football context matters for a transferred player. Roquan Smith described learning Baltimore's concepts during his midseason move from Chicago and using his first full offseason to learn the terminology. That is a reason to preserve both prior work and time with the new staff. It does not supply a numerical training coefficient. [Baltimore Ravens' interview with Smith and his coordinator](https://www.baltimoreravens.com/news/mike-macdonald-says-roquan-smith-wear-green-dot-minicamp-day-2)

The saved private skill values in this experiment explain the model. Its in-game scouting and coaching screens continue to use their ordinary evidence rules. [Existing potential design discussion](https://github.com/MPags02/sunday-personnel/issues/118)

The corrected Windows package reopened both Lawson outcomes with 86.030846 technique and 82.956916 awareness. His other four ratings also matched. Carter filed the same observation on the roster and on the free-agent card. His report correctly lists zero defensive jobs for Piedmont and eight instructional weeks with the other club. All 2,026 individuals and the retirement directory matched across the post-season administrative change. Comparing the retained career against the earlier engine changed 19 players' skills. Every one of those 19 had real teaching stints with multiple teams that year. The older High Desert scenario still gave equal outcomes and season records for all 1,756 people after releasing Hassan Mason, and Theo Owusu still learned more technique on 317 pass sets than on 31. [Full comparison and changed-player teaching clubs](two-employer-review.json)

| Completed season | Daniels' defensive snaps, rookie / veteran at LB1 | Daniels' technique next spring | Daniels' awareness next spring |
| --- | ---: | ---: | ---: |
| 2027 | 855 / 52 | 93.69 / 91.39 | 61.77 / 59.33 |
| 2028 | 668 / 383 | 97.83 / 94.66 | 65.30 / 61.90 |
| 2029 | 941 / 417 | 99.00 / 95.69 | 68.97 / 64.66 |

Daniels began at 90 technique and 59 awareness. After the first two seasons with the rookie ranked first, Xavier Carter's actual player history said his coverage technique improved. In year three it identified play recognition. Morgan began the period with 93.97 speed and 71.53 awareness. He ended it at 86.98 and 81.11 when ranked behind Daniels. The rookie's promotion still left the veteran 965, 1,085 and 1,083 defensive snaps. In year one Morgan was healthy for 16 weeks on this path and 11 on the path that kept him first. Rank, actual playing time and availability are separate inputs. The numbers compare two complete, related careers and are not independent estimates for every rookie. [Six season files and twelve spring player observations](recorded-springs.json)

```text
python cohort.py ENGINE NEW_PARENT_DIRECTORY prepare
python cohort.py ENGINE SAME_PARENT_DIRECTORY rookie
python cohort.py ENGINE SAME_PARENT_DIRECTORY veteran
python cohort.py ENGINE SAME_PARENT_DIRECTORY reopen-rookie
python cohort.py ENGINE SAME_PARENT_DIRECTORY reopen-veteran
python summarize.py SAME_PARENT_DIRECTORY recorded-springs.json
python transfer.py ENGINE SAME_PARENT_DIRECTORY/opening/GAME.career NEW_TRADE_DIRECTORY
python transfer.py CANDIDATE_ENGINE NEW_TRADE_DIRECTORY/deadline/GAME.career NEW_COMPARISON --case NEW_TRADE_DIRECTORY/deadline/case.json
python verify.py NEW_TRADE_DIRECTORY NEW_COMPARISON NEW_TRADE_DIRECTORY/deadline/GAME.career two-employer-review.json
```
