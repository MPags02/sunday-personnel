# When the quarterback can leave a clean pocket

From 2023–25, 1,713 of 41,846 dropbacks with no charted pressure ended in an official scramble. Those runs gained 12,876 yards, 709 first downs and 72 touchdowns. Under charted pressure there were 1,313 scrambles on 17,789 dropbacks. In 111 of 117 passer-seasons with at least 200 charted dropbacks, the same quarterback scrambled from both situations. Both man and zone coverage produced unpressured runs in all three years. The sample excludes penalties, kneels, spikes and conversion tries. The 2022 file marks all 857 eligible scrambles and all 1,286 sacks as unknown for pressure, so its dropbacks remain separate. The providers’ pressure definitions are independent of the game’s timing model. The two unusual sacks under a false pressure flag in 2023–24 retain their original classification. [Counts by year, coverage and down](pressure-and-coverage.json)

Participation data for 2023–25 are courtesy of **FTN Data via nflverse**. The earlier participation file is **NFL Next Gen Stats via nflverse**. These files are distributed under CC BY-SA 4.0. The published analysis uses aggregate counts. [Dataset, attribution and license](https://nflreadr.nflverse.com/reference/load_participation.html) · [NFL Next Gen Stats on how pressure develops over a dropback](https://www.nfl.com/news/next-gen-stats-introduction-to-pressure-probability)

Two simulator seasons on public `3771efd` produced 40,230 actual passing plays across 544 games. The quarterbacks scrambled on 1,481 of 10,500 pressured dropbacks and on zero of 29,730 clean ones. To inspect feasible decisions, the replay removed screens, last-chance calls, open first or second reads, unresolved second reads and available underneath outlets. This left 941 legal plays where the first and second windows were covered, and the back either stayed to protect or had a named defender closing the outlet. On 713 there was at least 0.4 seconds between the passer’s action and the first modeled threat. An extra 0.25 and 0.6 seconds left 802 and 609 cases respectively. Those are timing margins, with no guarantee of a runnable lane. [Two calendar controls](covered-before-pressure.json)

The original quarterbacks completed 296 of these 941 plays and threw 45 interceptions. A blanket rule converting the entire group to runs would erase their throws, including viable tight-window passes, and would conflate defender position with coverage assignment. A subsequent trial needs an actual path out of the pocket and a check on the linebacker or safety who can close it. The decision to give oneself up after the line of scrimmage is covered in its own study. [Open-lane issue](https://github.com/MPags02/sunday-personnel/issues/136) · [Scramble finishes](https://github.com/MPags02/sunday-personnel/issues/135)

```text
python clean.py NFL_PBP_CSV_GZ_FOLDER NFL_PARTICIPATION_PARQUET_FOLDER pressure-and-coverage.json
```

Compile `covered.swift` against testable PersonnelCore symbols at `3771efd`. Run the executable with an output filename. It replays both full calendars and records the staff’s called routes, actual named defenders, outlet status and pressure timing on each legal snap.

## Where the defender was when the quarterback started running

The NFL’s 2022 Weeks 1–9 tracking captured the tagged run and the quarterback’s first crossing of the line of scrimmage on 415 penalty-free official scrambles. At the tagged run the passer was a median 5.56 yards behind the line. The nearest defender was under two yards away on 86 plays and at least four yards away on 132. At the line, the split was 116 and 139. A different defender became closest on 225 of 415 runs. The sample includes 199 plays going left and 216 going right. [NFL tracking data](https://www.kaggle.com/competitions/nfl-big-data-bowl-2024/data) · [Frame counts and named witnesses](tracked-line-crossings.json)

In Buffalo’s opener, Gregory Rousseau was 5.34 yards from Matthew Stafford at the tagged run and 2.16 away when Stafford crossed on a two-yard scramble with 39 seconds left in the half. On Josh Allen’s eight-yard scramble at 10:34 in the third, Bobby Wagner’s separation grew from 1.26 to 4.00 yards. Nick Scott eventually pushed Allen out. The tracking clips omit the snap on all 415 scrambles, and the 2022 participation file omits the pressure flag. These distances support testing a changing lane and closing defender. Earlier pass pressure remains unknown in this sample. [Named plays and frames](tracked-line-crossings.json)

```text
python crossing.py NFL_2022_TRACKING_PARQUET_FOLDER play_by_play_2022.csv.gz tracked-line-crossings.json
```
