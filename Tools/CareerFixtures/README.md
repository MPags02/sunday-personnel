# Career fixtures for the iPhone UI tests

Most UI tests start from a saved career at a known state instead of starting a new career from a seed and playing
forward. That makes them faster, and an engine change no longer reshapes the setup each test depends on.

The fixtures are in `UITests/Fixtures/`. Each `NAME.career.lzma` file holds the exact bytes the game writes for a
save, compressed with Foundation's LZMA. A test opens one by launching the app with

```swift
app.launchEnvironment["SUNDAY_CAREER_FIXTURE"] = fixture("week1-918")
```

The app decompresses the file and opens it through the same import a player uses (`CareerDisk.previewImport`,
`install`, `resume`). It replaces any copy an earlier test changed, so every test starts from the same state.
Players never set the variable.

| Fixture | State | Tests |
| --- | --- | --- |
| `week1-31` | Seed 31, first offer, week 1 | Running back study, late-round prospect search |
| `week1-650` | Seed 650, first offer, week 1 | Quarterback comparison at two text sizes |
| `week1-918` | Seed 918, offer with the most cap room, week 1 | Full-roster free agent offer |
| `week1-72431` | Seed 72431, first offer, week 1 with a game | Broadcast box score |
| `week1-111428` | Seed 111428, first offer, week 1 | Split return depth |
| `week2-918` | `week1-918` after week 1 | Waiver claim |
| `injury-26901` | Seed 26901, first week with a new starter injury | Weekly starter injury |
| `review-731` | Seed 731, season review after the playoffs | Retention after the season, league history |
| `retention-731` | `review-731` with retention open (first offer if the owner dismissed the GM) | Free agency bidding round |
| `draft-731` | `retention-731` with free agency open and bidding round 1 resolved | Draft pick, trade offer and filed role |
| `camp-731` | `draft-731` after a draft taking the top public-board prospect at each pick | Cutdown and opening day |
| `week1-918-first` | Seed 918, first offer, week 1 | Backup quarterback promotion, draft board scouting |
| `week2-918-first` | `week1-918-first` with QB2 promoted to QB1 and week 1 played | Week 1 game film and box score, lineman career and receiver file |

`testStartACareerAndHireFromTheJobBoard` still starts a new career from seed 918, so the real first appointment
stays covered. The offseason fixtures follow one career, so each test starts just before its step.

## Rebuilding

Rebuild the fixtures only on purpose, for example after a save-format change that old saves cannot load, or when a
test needs a new state. A normal engine change does not need new fixtures. Loading an older fixture is the same as a
player resuming an older save.

```sh
Tools/CareerFixtures/generate.sh              # every fixture
Tools/CareerFixtures/generate.sh week2-918    # one fixture
```

The script compiles `main.swift` with the game's sources and writes into `UITests/Fixtures/`. Each recipe repeats
what its test used to do by hand, so read `main.swift` before changing one. After rebuilding, run
`swift test --filter CareerFixtureTests`, which loads every fixture through the import path and checks the state each
test needs, and then the UI tests.

To add a fixture, add a recipe to `main.swift`, generate it, list it in `CareerFixtureTests` and in the table above,
and commit the new file.
