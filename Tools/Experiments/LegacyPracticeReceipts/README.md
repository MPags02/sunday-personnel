# Practice contracts in older transaction books

The 2026 seed 4812 Channel Bay career signed K Julian Garza to its practice squad and released him during Week 1 before he practiced or played there. The active-only archive contains both completed, named transactions. The club's closing active list and training records contain no trace of that short contract. Gulf Landing played him for 93 snaps and Pacific Point also employed him.

Open the 2027 spring, look at Garza on Gulf Landing's roster and reopen the file. The previous Windows build showed Channel Bay a 74–82 assessment. The migration recovered his actual 77. Against all 32 observers the public membership API changed only Channel Bay, preserving Gulf Landing and Pacific Point. A second file produced from the original engine, seed and GM actions gave the same results.

Run from the repository with two integrated Windows engines. Supply either the historical spring file or the older engine that creates it. The Python observer uses ordinary game actions and makes copies before loading. The signed-practice release at 2b05d8f provides the pre-migration core. The public player-card application can be built at d520db8 before and after applying cfae261.

```text
python Tools/Experiments/LegacyPracticeReceipts/replay.py PREVIOUS_ENGINE CANDIDATE_ENGINE EMPTY_DIRECTORY --old-save SPRING.career
python Tools/Experiments/LegacyPracticeReceipts/replay.py PREVIOUS_ENGINE CANDIDATE_ENGINE EMPTY_DIRECTORY --older-engine ACTIVE_ONLY_ENGINE
```

The focused native test independently supplies misleading data at the same club, with the same player or in adjacent years. Only a signed or released practice contract carrying the correct athlete, club, competitive week and season counts. Game files without any such proof keep the scouting range.
