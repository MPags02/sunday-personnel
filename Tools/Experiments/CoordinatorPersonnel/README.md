# Coordinator personnel and installation trial

This experimental branch separates a coordinator's base five-DB preference from his teaching ability. An installed coach in an old save keeps the club's stored rate. An available coach without a stored preference receives one based on his identity and coverage family. Teaching changes the team's weekly progress while a new defense is being learned. A same-family hire keeps the progress already earned. The GM still chooses staff and depth.

At teaching 46, 70 and 93, a fresh 40% install takes 11, 9 and 8 team weeks respectively. These are design sensitivities around the game's previous nine-week install. Minnesota's coaches and players described learning responsibilities across units and checking understanding through camp. Their accounts establish a football reason to distinguish instruction from choosing personnel, and do not measure a universal installation timeline. [Minnesota Vikings](https://www.vikings.com/news/ed-donatell-harrison-smith-benefit-of-connectivity)

To compare normal careers, pass both packaged engines. Each club hires from its actual candidate list. Both engines replay the same pre-hire save, file all 17 regular-season games and reload the Staff screen. `--checkpoints` optionally accepts existing pre-hire careers in subdirectories `76121`, `76122` and `76214`.

```sh
python Tools/Experiments/CoordinatorPersonnel/careers.py public/PersonnelEngine.exe candidate/PersonnelEngine.exe > careers.json
```

For the teaching-only comparison, the Swift driver loads North Sound's ordinary seed 76122 pre-hire career, hires Damon Mercer, and varies his teaching while holding his defense, players, package choices, opponent and game seed fixed. Each skill arm uses the same 256 replay seeds for every scheduled fixture in Weeks 1–12; the team has a Week 8 bye. The output counts actual game results and receiver separation by club and week. Build from the repository root with the project's Swift toolchain.

```sh
swiftc -O -whole-module-optimization $(find Sources/PersonnelCore -name '*.swift') Tools/Experiments/CoordinatorPersonnel/main.swift -o coordinator-install
./coordinator-install path/to/76122 256 results.json
```

The [separate personnel-calendar driver](https://github.com/MPags02/sunday-personnel/tree/d1e735dfb9749101457455d3d0f313ac63cb4bb5/Tools/Experiments/DefensivePersonnel) measures all 32 defenses across eight calendars on a fixed opening roster. Use the same source and fixture seeds against each core. [Teaching and package comparison](https://github.com/MPags02/sunday-personnel/issues/74) · [Opponent personnel response](https://github.com/MPags02/sunday-personnel/issues/81)
