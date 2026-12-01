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

## The pocket before the quarterback commits

The NFL’s 2021 pass-rush tracking and PFF’s scouting file capture all eleven defenders on every frame from the snap to the tagged run on 382 official scrambles, covering 122 games. Twenty of the 408 eligible scrambles had no scouting rows and six more lacked a usable snap-to-run sequence. All defensive participants had a recorded hurry, hit and sack flag on the 382 matched plays. [Competition data](https://www.kaggle.com/competitions/nfl-big-data-bowl-2023/data) · [Matched counts and plays](tracks-before-the-run.json)

| Measured at the tagged run | No defender credited with pressure | Defender credited with pressure |
| --- | ---: | ---: |
| Scrambles | 183 | 199 |
| Median time since snap | 4.0 s | 4.3 s |
| Median depth behind line | 4.74 yd | 5.25 yd |
| Median nearest defender | 3.77 yd | 2.67 yd |
| Nearest defender under 2 yd | 13 | 59 |
| Nearest defender at least 4 yd away | 82 | 49 |
| All defenders at least 2.5 yd away on every post-snap frame through the run | 70 | 18 |

Josh Allen ran for eleven against Pittsburgh after 2.4 seconds, with Tyson Alualu 4.35 yards away. Dak Prescott gained one against Tampa Bay after six seconds, with Shaquil Barrett 1.04 yards away. For 129 of the 183 runs without credited pressure, the run tag came at least 3.5 seconds after the snap. PFF assigns pressure from the play. Distance on the tagged frame also depends on how the quarterback moved beforehand. [Named gamebook and tracking matches](tracks-before-the-run.json)

On the 183 unpressured runs, the median deepest drop was 8.06 yards and the median advance between each quarterback’s own deepest spot and the run tag was 3.44 yards. On 123 plays he had already climbed at least two yards, and the median advance in his final half-second before the tag was 1.71 yards. A pursuit defender targeting the old throwing spot can arrive after the passer has stepped forward. [Observed drop and movement](tracks-before-the-run.json)

In 110 of those 183 plays, at least one actual called route 0–20 yards downfield and within 30 yards of the QB had three yards of separation at the run tag and half a second earlier. In 41 there was also at least a two-yard-wide clearance from every defender to the straight segment from passer to that receiver, on both frames. In 32 the receiver had at least four yards of separation as well. Against Buffalo, Ben Roethlisberger ran for eight while Chase Claypool stayed at least 4.69 yards from a defender on those two frames. These are measurements during a real run. The receiver’s place in the progression, the quarterback’s gaze, his throwing motion and where a defender would have taken a thrown ball are unknown. A strict two-covered-read rule addresses only part of real scramble selection. [Named receiver, passer and distances](tracks-before-the-run.json)

The two simulator calendars had 941 clean, covered progressions with a held or covered outlet. On 539 the quarterback already took his normal action before 2.5 seconds, on 290 from 2.5 to under 3.5 seconds, and on 112 at or after 3.5. If he delayed a completed progression, 341 of those 941 would still precede the first modeled threat at four seconds. The pocket clocks alone cannot identify how many of those quarterbacks could have left safely. A trial should preserve real throws, measure when the passer gives up waiting and check whether his particular escape path stays clear. [Recorded decisions and pocket clocks](covered-before-pressure.json)

```text
python snap_to_run.py NFL_2021_TRACKING_BY_GAME_FOLDER play_by_play_2021.csv.gz roster_2021.csv tracks-before-the-run.json
```
