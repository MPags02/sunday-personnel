# The QB’s option after the receivers are covered

On ordinary pass calls, the quarterback can finish his first and second reads, look for the checkdown and then use an open running lane. The back can be covered or still helping the line. An open receiver keeps his opportunity. A faster QB can beat a tighter closing angle. A passer willing to challenge coverage can still throw into a small window. The coach calls the play, and the GM’s only lineup intervention here is the depth chart.

The QB can climb as long as his interior protection holds. His distance from the line, the width of the defensive end, the inside shade and the named rushers’ arrival times determine whether he has time to clear the lane. A short third down makes the run more attractive. On fourth down he must see enough space for the marker. He keeps throwing when a run would use the final clock. The tape records his starting depth, his decision time, any tackle or slide, and the actual rushing gain. The player’s scramble total includes his clean-pocket runs once. Older gamebooks retain the information they originally charted.

## Football evidence

In the 2021 NFL sample, 183 penalty-free scrambles had an official run tag, all eleven defenders present from the snap, and no defender credited by PFF with a hurry, hit or sack. The median tagged run came at 4.0 seconds and 4.74 yards behind the line, after a median 3.44-yard climb from each passer’s own deepest drop. On 70 of the 183 plays all defenders stayed at least 2.5 yards away on every post-snap frame through the run tag. The 2023–25 FTN sample separately had 1,713 official scrambles on 41,846 unpressured dropbacks, including 50 fourth-down runs that produced 44 first downs. Buffalo’s Sean McDermott described Allen’s decision to run as part of his passing progression. [Tracking methods and data](https://github.com/MPags02/sunday-personnel/blob/2fd3d36a79bee57fb3aabf5dba75082966d41cc8/Tools/Experiments/MobilePasserCareer/CLEAN-POCKET.md) · [Bills on the passing progression](https://www.buffalobills.com/news/why-josh-allen-is-already-in-rare-company-plus-4-observations-from-week-13-in-the)

## Measured outcomes

The released build produced zero clean runs on 44,184 clean dropbacks. In the same three calendars, the candidate produced 156 on 44,188 (0.35%). The quarterbacks gained 1,207 yards, converted 71 and scored 13 touchdowns. With the same personnel, cover assignments, play calls and random draws, the previous outcomes were 47 completions, 53 incompletions, 10 interceptions and 46 throwaways, yielding 20 offensive first downs and three offensive touchdowns. The candidate’s median decision was 3.72 seconds after the snap and 4.57 yards behind the line. Of 156 new runs, 99 began at or after 3.5 seconds. An earlier experiment that used the original passing spot and an earlier decision produced 83 such runs out of 196. [Candidate calendars](candidate-calendars.json) · [Release controls](released-calendars.json)

| Across 816 full games | Released | Candidate |
| --- | ---: | ---: |
| Points per game | 39.13 | 39.33 |
| Dropbacks | 59,550 | 59,427 |
| Pressures | 15,366 | 15,239 |
| Sacks and yards lost | 4,021 / 24,165 | 3,980 / 23,931 |
| Pressured QB scrambles | 2,301 | 2,315 |
| Designed QB keeps | 2,431 | 2,409 |
| Passing touchdowns | 2,006 | 2,013 |
| Interceptions | 1,309 | 1,305 |

The two versions produced 681 identical complete gamebooks. Across all 816 fixtures, 115,786 events were identical before either team faced a different play, including 54,563 dropbacks, 14,078 pressures and 3,705 sacks. Each of the other 135 games first diverged on a clean QB run with the same score history, personnel, down, distance, field position and random draw. Warren Sanders turned a former throwaway into a five-yard run on third-and-three. Other passers still completed tight-window throws. [First changed decision in each game](same-games.json)

On the actual fully covered calls, replacing only the QB’s speed with 60 or 90 produced 68 and 216 runs. Changing the willingness to challenge coverage to 0.1 or 0.9 produced 185 and 98. On the same calls, requiring a short fourth-down conversion produced 132 runs, while fourth-and-18 or a must-preserve-clock situation produced zero. Fourth-down comparisons use only field positions with at least 18 yards to goal. Eight further full calendars produced 310 clean scrambles in 2,176 games. Seven were real fourth-down runs and all seven reached the marker. Mario Burke gained six on fourth-and-five and Pedro Byrd gained 17 on fourth-and-two. [Independent calendars and named fourth downs](holdout-calendars.json)

The frequency remains substantially below the FTN 2023–25 sample (4.09% of their unpressured dropbacks). This change covers the subset with two actually charted covered reads and a held or covered outlet. In the separate 2021 tracking study, 41 of 183 unpressured runs had an actual called receiver with at least three yards of separation and a two-yard clear throwing corridor, both half a second before the tagged run and at the tag. There is no evidence of where the QB was looking or whether that pass would have been completed. Scramble fumbles remain part of the existing loose-ball work. [Tracked receiver positions and sample limits](https://github.com/MPags02/sunday-personnel/blob/54574faaf5736723d283fb098e95ee473b369c2a/Tools/Experiments/MobilePasserCareer/CLEAN-POCKET.md#the-pocket-before-the-quarterback-commits) · [Scramble fumble issue](https://github.com/MPags02/sunday-personnel/issues/34)

## Reopened Windows careers

Three GMs played two complete regular seasons each on both versions, giving 102 featured gamebooks per version. The candidate recorded 15 clean-pocket runs by the two teams in those games. Big Bend’s Eric Hart had two for eleven in 2026 and one for five the next year. Pocket passer Zachary Chang took none his first year and two for eleven the next. Edgar Powell had two for nine in 2027. He made only 138 attempts in 2026 after a Week 4 injury cost him the rest of that season. This is why the separately matched calls are used to measure the effect on sacks. [Season totals, medical exits and three film views](saved-careers.json)

After reopening Hart’s Week 2 game, the film, QB snap log and rushing log all showed a five-yard clean-pocket scramble and slide. Avery Carroll was covered by Nolan Bernard, Hart committed at 3.08 seconds, and the interior lane started 6.4 yards deep. A genuine earlier scramble reopened identically on all three screens. The previous Windows engine could also open Hart’s new gamebook and show the five-yard QB scramble and slide. [Reopened film rows](saved-careers.json)

## Reproduction

Compile `calendar.swift` and `paired.swift` separately with `-O` against the matching testable PersonnelCore module and library. Run each observer on the released game at `b489ba8` and the candidate. Whole-game totals include the downstream changes in score, field position, substitutions and play calls. The paired observer compares serialized gamebook events until the first changed play in each original game. The prefix ends when the quarterback’s decision changes, so later plays cannot contribute to its matched comparison.

```text
calendar.exe calendars.json 616121 84217 72251
paired.exe gamebooks.tsv 616121 84217 72251
python pairs.py baseline-gamebooks.tsv candidate-gamebooks.tsv matched.json
python saved.py PersonnelEngine.exe fresh-big-bend 72251 22 2201 2
python saved.py PersonnelEngine.exe fresh-cascade-ridge 29426 18 1803 2
python reopen.py PersonnelEngine.exe clean-run.checkpoint fresh-replay week-two.json --qb 2201
python reopen.py PersonnelEngine.exe clean-run.checkpoint fresh-followup second-run.json --qb 2201 --next
```

The save observer uses the normal Windows career commands, follows both teams’ actual gamebooks, and reopens the first qualifying play in the game film, QB snap log and rushing stat log. It checks the individual season ledger against observed runs for each player while he was employed by the human GM.
