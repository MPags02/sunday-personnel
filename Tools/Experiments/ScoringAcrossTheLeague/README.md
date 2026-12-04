# Where regular-season scoring falls short

Twenty-four new leagues on the public game at `d520db8` averaged 19.49 points per club per game. The four completed NFL seasons from 2022 through 2025 averaged 21.77 to 23.01. In the game, 51 of 768 club seasons finished below 200 points. The lowest NFL club total across those four seasons was 236. [Full results](league-and-drive-results.json) · [NFL team totals and sources](nfl-regular-seasons.json)

| Per club per game | Public starting game | Six personnel changes | 2024 NFL |
| --- | ---: | ---: | ---: |
| Points | 19.49 | 19.37 | 22.91 |
| Passing TD | 1.28 | 1.27 | 1.49 |
| Rushing TD | 0.72 | 0.71 | 0.94 |
| Made field goals | 1.67 | 1.66 | 1.72 |
| Punts | 4.81 | 4.84 | 3.74 |
| Sacks taken | 2.33 | 2.32 | 2.42 |
| Rush attempts | 26.90 | 26.90 | 27.00 |

The strongest discrepancy is the frequency of touchdowns and punts. The public game's passing and rushing touchdown deficits together account for about 2.54 points of the 3.42-point gap before tries. In 408 featured games, 4,210 possessions ended in punts and 1,540 in offensive touchdowns. Among 2,330 possessions that ran at least one play from the opponent's 20 or closer, 1,270 finished with an offensive touchdown. The possession counts cover both sides of the job holder’s games. The team totals cover every club and every game.

Each source plays 24 identical starting jobs without intervention. The first seed is 812471, the interval is 157, and the interview cycles from first through third. Team statistics follow the club credited with the play, including players who change teams. The drive observer closes a possession at a score, kick, lost turnover, failed fourth down, side change, halftime, or the start of overtime. The red-zone sample requires a snap from inside the 20 or exactly on it. A long scoring play can finish a possession before it qualifies. A punt that is muffed still ends the kicking offense’s drive.

Compile `main.swift` separately against a testing-enabled PersonnelCore from `d520db8` and `0c9d070`. Use the resulting executables as shown below. The table uses the ordinary opening-day roster generation, 272 final scores per league, and 17 games per selected club.

```text
public-scoring.exe 24 812471 public.json
personnel-changes-scoring.exe 24 812471 personnel-changes.json
python nfl.py nfl-regular-seasons.json
python compare.py public.json personnel-changes.json nfl-regular-seasons.json league-and-drive-results.json
```

## Current engine comparison

The current observer keeps the original opening-career procedure and the original 24 seeds. A second cohort starts at 912471 and uses the same interval of 157 and the same cycling of jobs. League scores count all clubs from the final schedule. Drive and down counts come from both offenses in the 17 featured games of each league.

Opening offense quartiles rank each simulated league's clubs using their own staff grades for the 11 listed starters before Week 1. A club stays in its opening quartile for the full season. The featured offense rows count early-down yards, gains of at least 20, opening field position, and third- and fourth-down attempts and conversions. The new red-zone measure counts a drive only after an offensive scrimmage snap at the opponent's 20 or closer. The older position-based count is retained for the historical comparison and can include a kick or penalty.

Build the observer against the testing-enabled core. Use an absolute scratch path outside the checkout.

```sh
study=Tools/Experiments/ScoringAcrossTheLeague
scratch=/absolute/path/to/scoring-study-scratch
swift build -c release --target PersonnelCore --scratch-path "$scratch" --jobs 2 -Xswiftc -enable-testing
bin=$(swift build -c release --scratch-path "$scratch" --show-bin-path)
swiftc -O -I "$bin/Modules" "$study/main.swift" \
    "$bin"/PersonnelCore.build/*.swift.o -o "$scratch/scoring-across-the-league"
export SWIFT_DETERMINISTIC_HASHING=1
"$scratch/scoring-across-the-league" 24 812471 "$scratch/matched.json"
"$scratch/scoring-across-the-league" 24 912471 "$scratch/held-out.json"
python3 "$study/current.py" ENGINE_REVISION OBSERVER_REVISION \
    "$scratch/matched.json" "$scratch/held-out.json" "$scratch/current.json"
```
