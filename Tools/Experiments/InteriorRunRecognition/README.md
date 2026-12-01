# Columbia Narrows interior run reads

On e3d1bcd, seed 98242, a 15-win club had four realistic DT2 options. This observer follows each through the same schedule. It uses the actual headless Windows game protocol and private saves. The Swift observer separately changes one trait on a copy of the selected club for matched handoffs.

## Reproduce

1. From the repo run `python Tools/replay_interior_run_scouting.py PATH/PersonnelEngine.exe EMPTY_DIRECTORY`. Select a new output path. This plays the initial season and the four offseason and regular season alternatives, including filing the two college roles, offering contracts, moving the player on the depth chart and reopening the saved pro file. The original opening roster and opponent are in `draft-Ross/matchup.json`.
2. Build the release PersonnelCore library with testing enabled using `swift test -c release --filter RunFrontContactTests`. Compile this directory's `main.swift` against that library using `swiftc -O -I <module-directory> main.swift <PersonnelCore.lib> -o read.exe` on Windows. With the Swift runtime on PATH, run `read.exe EMPTY_DIRECTORY/draft-Ross/matchup.json 3027155 results.json 192 games.json`. The last two arguments are optional and enable full fixtures.
3. For the regular game film, open the resulting `regular-season.json` in each arm. Week 1, plays 75 and 134, show Ross against Amir Coleman. Week 3, play 92, shows Beau Morales beaten and Dallas Alvarez escaping at minus two. The “held” count in the fixed full-game observer describes a named wrap that held; the roster card separately applies the game's official stop rules.

Four independent saved seasons for players intentionally set to DT2 behind tagged incumbent Cody Torres produced the following regular-season totals. Career seeds and controlled matchup seeds serve different purposes.

| Choice | Defensive snaps | Sacks | Pressures | First-contact stops |
|---|---:|---:|---:|---:|
| Isaac Bradford, retained | 697 | 3 | 6 | 21/29 |
| Colby Salazar from Fox River | 891 | 5.5 | 19 | 34/43 |
| Jared Ross, drafted 28th | 875 | 8 | 25 | 35/43 |
| Sebastian Lewis, drafted 28th | 878 | 2 | 15 | 17/26 |

On the private 760×545 Windows desktop, both named college takeaways ended 135 pixels above the window bottom. Each was visible at the same time as Draft and Individual ratings. Their source evidence and professional film remain available separately.

In the fixed-draw release run, each skill comparison covers 4,096 independent seeds per concept, mesh and side. The file `release-fixed-draws.json` retains every sample denominator and both arms; “first” is first eligible front arrival in this isolated physical contest, before the full game's lane and carry resolution. Higher strength changed 17,730 of the 24,576 playside results. Raising only Ross's recognition 45→95 changed zero, including all 428 across-at-exchange decisions. The opposite side never changed. First-contact totals from the four independent careers cannot identify the effect of this individual skill.

[Reproduction and football source on issue 129](https://github.com/MPags02/sunday-personnel/issues/129)


The original complete-game control produced 173 versus 174 named first contacts in 192 games with Ross at recognition 45 and 95, respectively. Playing time and other game decisions can still respond to a changed overall grade. The issue concerns the isolated assigned handoff block. The JSON preserves all five arms, including the opening athlete's actual unmodified ratings.

**NFL tracking comparison.** The NFL provided the first nine weeks of 2022 tracking for its 2024 tackling competition. The optional `nfl_initial_travel.py` selects legal RB handoffs with a marked exchange and first contact. At the snap it requires a DT/NT opposite an interior blocker within 1.25 lateral yards and no more than two yards from the line. It selects the qualifying tackle closest laterally to the location of the back's eventual first contact, then measures the defender’s first 0.3 seconds of lateral displacement and distance to the runner at contact. It does not classify the defender's assignment, calls or intent, or infer a scout grade from his movement. The released tackling sample is selective.

On 1,579 plays where the back's first contact was 1.5–5 lateral yards from that tackle's alignment, 155 of 501 who initially moved toward it by over 0.1 yard finished within 1.5 yards of the back (30.9%). Of the 222 who initially moved away, 28 finished within that distance (12.6%). The other 856 stayed within 0.1 lateral yard on the early frame. The median early movement for those who moved away was 0.15–0.17 yards in the two distance bands. These observations support modeling the direction of the first step. They leave the assignment, cause and duration of an individual recovery open. Run `python nfl_initial_travel.py PARQUET_DIRECTORY` with DuckDB installed. [NFL description of the tracking](https://www.nfl.com/news/nfl-announces-finalists-for-sixth-annual-big-data-bowl)

At five frames after the snap, 407 tackles on the 1.5–5-yard tracks had stepped away by over 0.1 yard. Across the two bands the median was 0.24–0.25 yards and the 90th percentile was 0.47–0.48 yards. The simulation's original constant upper bound of 0.55 yards described a long first step. A replacement should let shorter steps recover sooner, even for defenders with the same recognition rating. Use `--frames 5` to reproduce the second measurement. The data include laterally occupied blockers and contain no label for a failed assignment.
