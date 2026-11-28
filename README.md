# Sunday Personnel

A working title for a single-player American football front-office game for iPhone.

Your scout loves a quarterback who keeps his eyes downfield. Your left tackle is a free agent, your best receiver wins underneath, and your coordinator wants to stretch the field. Is this your franchise quarterback? Two clubs can look at the same player and have good reasons to make different picks.

## Project status

**In development for iPhone.** Start a local career, consider three job offers, set your depth chart and follow a 32-club season through the championship. The same seeded football engine produces the play log and box score. The design documents describe the complete game, including features still in development.

| Read | What it covers |
| --- | --- |
| [Game design](docs/game-design.md) | The GM's job, the league year, scouting, football behavior, game day, roster economics, opponents, and the iPhone experience. Includes an example season and decisions for review. |
| [Contracts and player value](docs/player-market.md) | The offer screen, the franchise tag, how clubs decide what a player is worth, and why a player might take a short deal in the right situation. |
| [PGM3 research](docs/reference-notes.md) | What the reference game already does well, what individual players reported, and which ideas are ours. |
| [Development sequence](docs/development.md) | How to review the full design, then build it in pieces with a playable outcome and a check for each piece. |

## On a Mac

Clone the repository and open the project in Xcode 16 or later. Choose the SundayPersonnel scheme, an iPhone simulator running iOS 17 or later, and Run. To install on your own iPhone, choose your developer team in Signing & Capabilities. Run the independent simulation and career tests with Swift Package Manager.

```sh
git clone https://github.com/MPags02/sunday-personnel.git
cd sunday-personnel
swift test -c release
open SundayPersonnel.xcodeproj
```
