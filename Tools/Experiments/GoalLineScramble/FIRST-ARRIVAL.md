# Comparing the first defender to arrive

In the frozen goal-line pursuit build, the underneath marker finishes first whenever he holds his matchup. On calendar 616121 Alonzo Hernández reached the end zone from the three even though high safety Emilio Sawyer had a path to meet him at the one. An alternative lets Sawyer take that chance before the underneath defender. The quarterback can give himself up, beat the safety or carry on to the original stop. In the trial, Sawyer tackled Hernández for one while Gregory Beasley still scored from the four when Abel Morris missed. [Named gamebooks](first-arrivers.txt)

On eleven calendars (2,992 games), 70 earlier opportunities came up on the candidate’s actual scramble calls. Forty-two became credited safety tackles, six voluntary slides and nine exits. The other thirteen kept their previous finish. Exactly 8,576 ineligible scrambles retained identical pass evidence when the same play was replayed without the extra safety opportunity. Twenty touchdowns became stops. [Frozen control](first-arrival-control.json) · [Earlier defender trial](first-arrival-trial.json)

Four more calendars gave a total of 4,080 complete games per version. The change reduced scores by pressured quarterbacks inside the five in both samples.

| All fifteen calendars | Frozen pursuit | Both defenders compete | NFL 2023–25, FTN | NFL 2021, PFF |
| --- | ---: | ---: | ---: | ---: |
| Pressure, opponent 1–5 | 83/134 | 66/134 | 14/22 | 4/7 |
| Pressure, opponent 6–10 | 36/166 | 29/166 | 9/41 | 1/11 |
| No pressure, opponent 1–5 | 27/38 | 26/39 | 29/55 | 4/6 |
| No pressure, opponent 6–10 | 17/44 | 18/45 | 27/72 | 3/9 |

These are rushing touchdowns per official scramble. The two NFL columns use different pressure providers, samples, and seasons. In 2021 all eleven defenders had a complete hit, hurry and sack grade from PFF. [Fresh control](first-arrival-untapped-control.json) · [Fresh trial](first-arrival-untapped-trial.json) · [2021 PFF counts](pff-goal-scrambles-2021.json)

Actual 2022 tracking can identify which defender came within 1.25 yards of the quarterback first between crossing scrimmage and the earlier of whistle or goal plane. At the opponent’s 17 or closer, nine safeties arrived strictly before every other defender by this measure. Six received an official solo tackle or assist and two runs scored. Tyrann Mathieu made the tackle on Marcus Mariota after nine from the fourteen. Tracy Walker stopped Carson Wentz after five from the seven. The tracked sample covers nine weeks, includes both pressured and clean runs, and establishes only the encounters in its available games. [Named approaches and official credits](arriving-safeties-2022.json) · [NFL tracking data and tackle files](https://www.kaggle.com/competitions/nfl-big-data-bowl-2024/data)

The earlier-arrival variant is held for further study. It improves one real gamebook sequence. Across fifteen calendars its pressured goal-line scores moved further below the available NFL cohorts. A useful follow-up is to distinguish a safety squared to tackle the quarterback from one who can close the distance but is still turning out of coverage. The existing frozen candidate, source 200ff91, is independently reproducible. [Frozen candidate](README.md)

## Reproduction

Compile race.swift with the testable PersonnelCore module from the frozen build and the alternative. The observer replays each original, already-chosen run and checks that QB decision time, pressure state, escape lane and eligibility agree. When the underneath defender holds, taking away the high pursuit reproduces the previous finish; the control confirms every original observation.

```text
race.exe report.json 616121 84217 72251 29426 46351 862 49581 35791 94132 8322 19842
race.exe independent.json 710521 881233 554951 633187
python arrival_tracking.py NFL_2022_TRACKING_PARQUET_FOLDER play_by_play_2022.csv.gz arriving-safeties-2022.json
python earlier-pressure-sample.py NFL_2021_SCOUTING_CSV_GZ play_by_play_2021.csv.gz pff-goal-scrambles-2021.json
```
