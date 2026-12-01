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
