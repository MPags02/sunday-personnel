# What Pacific bought at punter

Pacific Point’s veteran Marcel Austin earned $8.272M and produced 75 punts for 3,035 net yards in 2029. The same club could have employed an inexperienced replacement or waited to see which rival veterans became available. Those are different football decisions. [Issue and five independent salary cohorts](https://github.com/MPags02/sunday-personnel/issues/170)

| Replacement | Availability at the original decision | Austin’s net yards gained per punt in full games | Austin’s scoring-margin difference per game |
|---|---|---:|---:|
| Remy Shah, established veteran | Another team held his rights during retention. He was available at Week 1 on the replayed release. | +0.33 (+0.11 to +0.52) | +0.18 (−0.16 to +0.49) |
| Rory Hines, limited experience | Actual unsigned player during retention. Pacific’s estimated annual pay was $1.250M. | +2.02 (+1.72 to +2.33) | +0.71 (−0.06 to +1.49) |
| Laurence Allen, veteran | Another team held his rights during retention. He signed a $750k deal with Redwood. | +1.94 (+1.66 to +2.22) | +0.53 (−0.52 to +1.55) |

Each comparison substituted one healthy punter in his actual weekly teammates and coaches, with the same opponent and game seed. The baseline reproduced every event in all 17 official gamebooks before testing alternatives. Shah and Hines each had 816 pairs across 17 eligible matchups. Allen had 720 across 15; games where he was unavailable or on the opposing roster were excluded. Parentheses give 95% intervals from resampling weekly matchups. Scoring differences remain uncertain.

Separate one-play trials used each actual punt’s field position, period, clock, down, distance and score margin. Both sides started with three timeouts, their recorded pregame lineups, and the same random draw. Only pairs in which both staffs actually punted count below. For the 20 actual spots at the offense’s 45 or beyond, Austin gained 0.71 net yards per punt over Shah and 1.73 over Hines. He pinned the receiver inside the 20 on 4.88 and 12.97 percentage points more of those trials, respectively. On the 55 longer-field punts the net gains were 0.40 and 2.24. Austin has value on the field, especially over the inexperienced alternative. The simulation does not establish an exact salary for each extra yard.

## The price of the position

In four independent mature careers (seeds 84217, 41827, 67304, 33912), top-five punter annual salaries averaged $7.495M–$8.466M per league. Across those snapshots 59 punters with 30 or more punts were on ordinary contracts above the 2026 NFL's highest annual cap share. The five highest-paid NFL punters averaged $3.920M on the $301.2M cap, equivalent to $3.319M in this game. The corresponding kicker average was $5.538M on the game's cap. Contract annual values can differ from one season’s cap hit. [NFL cap history](https://operations.nfl.com/calendar-events/nfl-free-agency/nfl-salary-cap) · [Punter contracts](https://overthecap.com/position/punter) · [Kicker contracts](https://overthecap.com/position/kicker)

Historical exceptions matter. Oakland’s Shane Lechler signed for four years at $4M per year with $9M guaranteed, after leading the league in net punting. At 2009’s $128M cap that annual salary corresponds to $7.97M at the game's cap. The ordinary extension also let Oakland keep its designation available for Nnamdi Asomugha. [NFL transaction report](https://www.nfl.com/news/raiders-make-lechler-highest-paid-punter-with-16-million-deal-09000d5d80ecee0b) · [NFL historical cap](https://www.nfl.com/news/2023-nfl-free-agency-explainer-vital-information-on-franchise-tags-contract-term)

## Reproduce

The archive contains 17 complete synthetic pregame team plans, game seeds, actual gamebooks, and the actual players eligible for replacement each week. Game source was `79e854a7`. Compile the two Swift sources separately against a testable, source-matched PersonnelCore. The native driver used the Windows Swift static library. An optimized build is recommended for the repeated games.

```powershell
python -B -c "import lzma, pathlib; p=pathlib.Path('2029-pacific-weekly-gamebooks.json.xz'); pathlib.Path('gamebooks.json').write_bytes(lzma.decompress(p.read_bytes()))"
swiftc -O -I C:/testable/core full_games.swift C:/testable/core/PersonnelCore.lib -o full_games.exe
swiftc -O -I C:/testable/core same_punt_spots.swift C:/testable/core/PersonnelCore.lib -o same_punt_spots.exe
./full_games.exe gamebooks.json 48 full-game-results.json
./same_punt_spots.exe gamebooks.json 96 spot-results-replay.json
python -B season_pay.py path/to/season-end.career
```

The [full-game results](game-results.json), [paired spot results](spot-results.json) and [contract and participation observations for all five leagues](five-leagues.json) preserve the underlying counts. The fifth cohort is seed 88367 and covers every season from 2026 through 2037. Under this career’s original football code, Shah later signed with Blue Ridge for $3.152M. On the replayed game source he was still a free agent at Week 1. These are different legal outcomes from the same entering spring.
