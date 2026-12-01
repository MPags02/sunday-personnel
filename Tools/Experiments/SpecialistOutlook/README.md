# What can a GM learn about a kicker or punter's next two seasons?

Eight independently generated careers on release `7fd4d137` finished the 2026–30 seasons. Each of the 32 teams played 17 regular-season games in every season, totaling 10,880 games. The GM scouted two specialists' individual skills, offered a veteran of the other position a real contract, selected a rookie and made the camp decision. The comparison includes every kicker and punter in the three subsequent draft classes with two complete seasons, including unselected prospects and players with no kicking work. The veteran sample starts on each player's first spring on the free-agent market at age 25 or older.

### Football evidence

The NFL's field-goal probability model takes the distance and conditions of individual attempts into account. A change in raw season accuracy can arise from changes in opportunity. Jake Elliott's official 50-plus record went from 7/8 in 2023 to 1/7 in 2024 and 4/8 in 2025. Tampa Bay's two 2023 camp competitors both reached 58 yards in practice and had only one field-goal attempt between them after their preseason opener. Green Bay's special-teams coordinator distinguished a punter's open-field distance, hang and placement near the end zone. The game measures leg strength and placement. A punt return and a short-field pin also depend on the other players and the line of scrimmage. [NFL field-goal model](https://www.nfl.com/news/next-gen-stats-new-advanced-metrics-you-need-to-know-for-the-2024-nfl-season) · [Elliott's official splits](https://www.nfl.com/players/jake-elliott/stats/career) · [Tampa Bay camp](https://www.buccaneers.com/news/fantasy-reality-mailbag-2023-training-camp) · [Green Bay punting](https://www.packers.com/news/packers-slocum-looking-for-consistent-punter-2403207)

### Rookie reports

The training leagues contributed 103 specialists across nine classes. For each skill, the observer measured the 20th percentile, median and 80th percentile of two-year changes in three groups defined by public board rank. It interpolated between the groups' median ranks of 164, 226 and 258. Each group had at least 25 players. The draft result, current hidden skill, future snaps and future team were unavailable to the forecast. The first three held-out leagues provided 117 players and the final two provided 70. In those five leagues 77 specialists were drafted and 110 went undrafted.

| Two-year change | Error assuming steady skill | Position-only median error | Public rank median error | Actual change inside rounded interval |
| --- | ---: | ---: | ---: | ---: |
| Leg strength | 1.60 | 1.33 | 0.95 | 65.8% |
| Placement | 3.42 | 2.66 | 1.86 | 69.5% |

Errors are mean absolute rating points. Both skills improved over both comparators in each of the five held-out leagues. The last column compares whole-point changes at the league level. The exact, unrounded intervals enclosed 44.4% of leg changes and 51.3% of placement changes. The app can further limit upward change using the upper rating limit of 99 and the GM's earned current range. A prospect can fall outside these typical bands. The owner sees the two skills only after a scout has earned a current grade. A workout can grade stamina, while the growth view correctly shows “No projection” for stamina. Unstudied skills keep their separate “Unscouted” state.

* **Henry Ellington, K.** Public rank 154, selected 165. Six long-range college attempts and a workout yielded 72–86 leg and 65–97 placement. His optional two-year bands were +2 to +3 and +2 to +9. His actual gains of +6.84 and +11.99 exceeded both. The original club's default camp release let Pacific Point sign him. He made 36/40 and 21/26 there in his first two years. Keeping him and using the actual depth chart to make him K1 yielded 37/41 as a rookie, including 7/8 at 50-plus. Keeping the original camp decision left Damian Durán at 24/27 for the old club, with another eight field goals attempted by reserve specialist Adrian Banks.
* **Rashad Hart, P.** Public rank 164, selected 165. A scout saw 33 distance punts and a workout. His current leg was 63–77 and placement 56–80. Gavin Rhodes, a different prospect in the same draft, had 71–85 leg and 46–68 placement over 51 punts and a workout. Hart stayed through cutdown, punted 87 times with 32 inside the 20 as a rookie, then 88 times with 34 inside. The logged first season had 9/12 pins on punts snapped in opponent territory and 23/75 from his own territory. His +3.72 leg and +12.11 placement both exceeded the typical +2 to +3 and +4 to +9.

### Veteran market

The eight markets supplied 399 unique first-appearance observations, including retirements and players with no recent attempts. At age 34–38, 24 of 25 surviving specialists in the first three holdouts lost leg strength and 13 retired. In the final two holdouts all 20 survivors lost leg strength and four retired. The candidate describes this as conditional on continuing to play. Earlier ages and sparse assignments did not support individual precision. For instance, assuming an age-band median for younger free agents with no previous kicks increased initial placement error from 1.00 to 1.25. Among active age-30–33 specialists with at least 20 field-goal attempts or 35 punts, it raised placement error from 1.03 to 1.14. The veteran card therefore gives a specific insufficient-evidence reading or the observed older-age tendency, with no individual numerical ceiling.

Ezra Emery, 27, entered with 35/41 field goals and a 54-yard long. He signed the GM's $1.20M bid and made 17/20 the next year, then had zero attempts the following season. His measured two-year changes were +0.93 leg and +0.95 placement. Punter Lincoln Hardy, 26, arrived with 89 punts, a 38.5 net and 20 pins. He accepted the GM's $1.20M offer at Cedar Falls, had no punts in the next two seasons and retired in 2029.

### Reproduce

Use a separate empty folder for each run. The scripts use the normal Windows engine protocol and the ordinary save format. The observer only reads objective attributes for outcome auditing, after the career has advanced. Run from this directory with Python and PowerShell.

```powershell
foreach ($pair in @('38701 K','38719 P','39137 K','48907 K','48941 P','49223 K','59353 P','59417 K')) {
    $seed,$position = $pair.Split(' ')
    python record.py $releasedEngine "$study/league-$seed" $seed $position --years 4
}
python compare.py $study "$study/initial-results.json" --rows "$study/initial-cohorts.json"
python rank_controls.py $study "$study/ranked-results.json"
python market_controls.py $study "$study/market-controls.json"
python weekly_kicks.py $releasedEngine "$study/league-48907/first-cutdown.career" "$study/ell-start" 3027241 --start
python weekly_kicks.py $releasedEngine "$study/league-48907/first-cutdown.career" "$study/ell-default" 3027241
python weekly_kicks.py $releasedEngine "$study/league-38719/first-cutdown.career" "$study/hart-default" 3027148
python verify_cards.py $releasedEngine $candidateEngine "$study/league-48907" "$study/verify-ell" 3027241
python verify_cards.py $releasedEngine $candidateEngine "$study/league-38719" "$study/verify-hart" 3027148
$careerID = (Get-ChildItem "$study/league-38719/career" -Filter '*.career').BaseName
.\private-card.ps1 -Executable $candidateDesktop -CareerFile "$study/league-38719/first-free-agency.career" -CareerID $careerID -Log "$study/private-card.log"
```

Each paired file check compared 272 prospects, reopened the new draft report after camp, and reopened an already-filed report from the released game. The 760×545 desktop check uses a separate named Windows desktop. The current grade and two supported outlooks fit without scrolling after opening Individual ratings and 2-year growth. The veteran outlook is in Development on Windows and in the existing offer's Scouting report disclosure on iPhone. Results include the exact prospective ranges, archived notes, cohort denominators, forecast errors and ordinary per-kick samples. [Pre-registered design](https://github.com/MPags02/sunday-personnel/issues/118#issuecomment-7303932393) · [First position-only trial](https://github.com/MPags02/sunday-personnel/commit/c439610845302033c0cf0d97b90075113342c915)
