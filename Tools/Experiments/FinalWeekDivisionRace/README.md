# From the wild-card race to the box score

In seed 91327, the first job offer was Lake City. At 8–8 the Herons held the projected seventh seed on point differential over Port Union. Fox River beat Lake City 27–20 in Week 18. Port Union won the final wild card at 9–8 ahead of Fox River on the league's point-differential tiebreak. Lake City missed the playoffs at 8–9.

Port Union then lost 8–20 to second-seeded Atlantic Reach. The schedule displayed the result, but selecting it offered only two club reports. The same save held 15 team totals and 90 individual lines, including visiting quarterback Jackson Evans' 22 completions on 35 attempts for 239 yards. An eliminated GM could follow the race but had to look up each player separately to inspect that game. [Original issue](https://github.com/MPags02/sunday-personnel/issues/107)

The Windows study played six seasons into review and reloaded them. It checked each conference's wild-card pairings, the top seeds' byes, the divisional reseeding and home-field assignments, the conference champions and the league title matchup. It also followed the observable schedule actions into each available box, comparing all team totals and every listed player's name with both roster sides in the saved gamebook. The Apple schedule uses the same gamebook lookup. [NFL postseason format](https://media.nfl.com/football-information/2026/news/2026-nfl-schedule-announced) · [NFL reseeding and home field](https://static.clubs.nfl.com/image/upload/patriots/fvc6qgwyqlztq1muztpi.pdf#page=11)

Run a season into a new directory, using the released or candidate engine. The last argument is the zero-based job offer. The six cases used seed/offer pairs 31967/0, 38370/2, 40823/1, 45173/0, 51832/0 and 91327/0.

```text
python season.py PersonnelEngine.exe STUDY_DIRECTORY/career-91327-0 91327 0
python bracket.py STUDY_DIRECTORY
python box.py PersonnelEngine.exe STUDY_DIRECTORY
```

The box check can reopen those same untouched saves with both builds. It uses the archived team totals and both sets of game-day player lines. Only games with archived highlights offer film.

The release opened 14 of 78 playoff boxes. The candidate opened all 78, covering 1,181 team statistics and 6,891 player rows. An older actual season retained two featured boxes, and its eleven unrecorded games stayed score-only. Six upcoming wild-card games also stayed score-only. [Results by career and named Week 19 example](../../../docs/playtests/opposing-playoff-boxes-by-season.json)

## After the next camp

At opening day 2027 in the same Lake City save, the new schedule had no wild-card games yet. The 2026 history file could still open the championship, and the save still contained all twelve other playoff boxes. A dated playoff-results action now opens the recorded matchups for the selected season. A partial earlier archive shows its real number of recorded games. The Windows filter and Apple search both accept a club or round name. [Rollover issue](https://github.com/MPags02/sunday-personnel/issues/112) · [Original 2027 history menu and saved result](../../../docs/playtests/previous-postseason-after-opening-day.json)

```text
python nextcamp.py PersonnelEngine.exe REVIEW_2026.career
python pastyears.py PersonnelEngine.exe REVIEW_2026.career --advance
python pastyears.py PersonnelEngine.exe OLDER_PARTIAL_REVIEW.career
```

The two-season check advances through two drafts and camps and reopens the career on the following opening day. It checks the actual team names, points, stored team totals and game-day roster names against each dated row. Fixture 272 recurs each year. [Two-year and older partial results](../../../docs/playtests/dated-postseason-boxes-after-two-camps.json)
