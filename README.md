# Sunday Personnel

A working title for a single-player American football front-office game for iPhone.

For help with a career, describe the week, screen and decision that led to the issue. Reports are public. [Game support](https://github.com/MPags02/sunday-personnel/issues) · [Privacy policy](docs/privacy.md)

Your scout loves a quarterback who keeps his eyes downfield. Your left tackle is a free agent, your best receiver wins underneath, and your coordinator wants to stretch the field. Is this your franchise quarterback? Two clubs can look at the same player and have good reasons to make different picks.

## Project status

**In development for iPhone.** Take a GM job, hire coaches, set your depth chart and follow a 32-club league through the championship. Study college prospects during the season, negotiate with free agents, trade players and picks, draft seven rounds, and bring the club into its next year. Careers save locally after each decision. The same seeded football engine supplies the broadcast, film and box score.

| Read | What it covers |
| --- | --- |
| [Game design](docs/game-design.md) | The GM's job, the league year, scouting, football behavior and roster economics. The [whole-game review](docs/game-design.md#11-where-the-playable-game-needs-more-work) identifies current gaps and a proposed build order. |
| [Contracts and player value](docs/player-market.md) | The offer screen, the franchise tag, how clubs decide what a player is worth, and why a player might take a short deal in the right situation. |
| [PGM3 research](docs/reference-notes.md) | What the reference game already does well, what individual players reported, and which ideas are ours. |
| [Development sequence](docs/development.md) | How to review the full design, then build it in pieces with a playable outcome and a check for each piece. |
| [Simulation playtests and fixes](docs/playtesting.md) | Open findings, candidate source, shipped changes and commands to check game, season and career statistics. |

## On Windows

Sign in to GitHub, open a successful **Play on Windows** run and download **SundayPersonnel-Windows-x64.zip** from its Artifacts section. The workflow tests that ZIP on a second Windows machine. [Windows playtest downloads](https://github.com/MPags02/sunday-personnel/actions/workflows/windows.yml)

The native x64 Windows playtest runs offline and uses the iPhone game's Swift simulation, fixed salary cap and career save format. Extract the Windows ZIP and open **SundayPersonnel.exe**. Pick a job, then choose **Office → Sim to offseason** to go directly to retention, free agency, the seven-round draft and camp. You can also play one week at a time. The desktop includes depth charts, scouting, coaches, free agency, incoming trade calls, reserve lists, game film and standings.

From **Film → Box score → QB progressions**, compare plays where your quarterback moved past a covered first read. Expand a snap to see the second receiver, whether he got open, and who applied pressure.

On Windows, **Standings → GM career** shows your appointments. Retiring there preserves your seasons, club reports and film in a read-only career archive.

Decisions save automatically. In **Careers**, select a save to resume. To move a GM between Windows and iPhone, choose **Export career** on Windows or tap the export icon beside the save on iPhone. The iPhone copy appears in **Files → On My iPhone → Sunday Personnel**, with a **Share career** action. Copy the resulting .career file to the other device, then choose **Careers → Import career**. Review the club and checkpoint before replacing a local copy. Each device advances its own copy until you transfer it again.

The Windows app opens in dark mode and remembers the choice in the top bar. On a prospect's report, **Role on our board** follows the club scheme by default. Choose a different job to evaluate a specialist. Sort the board by role grade or pin a player to your shortlist. If you draft him, his rookie file keeps the grade you used. Select **Compare…** on one prospect and choose a second to see both reports.

On a quarterback card, **Project in our offense** puts his scouted skills behind your healthy line with your receivers against division opponents. Compare him with QB1 or another prospect. The scouting file shows which skills still rely on broad estimates. A drafted quarterback keeps the club's original passing outlook on his career card.

On Windows, open a roster card and use the **Player profile** menu for **Development**, **Original scouting file** or **Career history**. On iPhone, the same reports open directly from the player card. The season review puts observed changes first, alongside the dated draft-night role and grade range when available. A quarterback’s club film shows how often the second route opened in a clean pocket or the rush cut the read short.

On a running back's card, study **Zone runner** or **Power runner** film. Compare how often each back pressed a developing block and how he reacted when the defense penetrated early. After a game, open a run's snap chart to see the blocking and the runner's decision.

After a game, open **Film → Box score → Extra blocker pickups** to see which backs and tight ends helped the tackle. A play names the helper and edge rusher and tells you when the chip bought time for the quarterback's intended read. The same player's season file and contract evaluation carry his protection work forward.

On the defensive side of the box score, **Deep safety assignments** shows which safety picked up a downfield route. **Checkdowns defended** follows the linebacker or safety responsible for the outlet. A defender’s contract report compares the windows he allowed with what an average defender could concede against those receivers on those calls.

Film lists show the outcome, target and players who affected the snap. **In coverage** names the defender responsible for the target. **Pressure**, **Breakup** and **Interception** name the players who earned those credits. Open a snap on iPhone or expand **Snap chart** on Windows for the quarterback’s decision time, protection and coverage call. **Passes defended** opens the club’s breakups and interceptions.

In free agency, use **Manage pending offers** to edit terms or move a player to first priority. A fallback offer at the same position withdraws if an earlier player signs with you. A submitted spring offer says so, with the number of other clubs bidding for the player this round. Resolving a round with your offers in it opens the results; **Last bidding round** in the office or free agency shows them again, with the winning terms and why players took their deals. In season and at camp an offer is answered as soon as you submit it.

Before placing a bid or offering an extension, check **Annual cap charges** on iPhone or **Review cap charges** on Windows. Each season shows the salary, spending room after the deal, and guarantee still owed if you cut the player afterward. The budget sets aside four years of salary for each owned draft pick.

To build on Windows 11 x64, install Swift 6.4.3 and the Visual Studio C++ build tools with a Windows SDK. Run **Windows\build.ps1** in PowerShell. The resulting ZIP includes the game and its runtime. **Windows\test-offseason.py** checks the packaged engine and save recovery. **Windows\test-desktop.ps1** plays a career through the actual Windows controls with an isolated save folder.

## On a Mac

For a compiled build, download the **SundayPersonnel-iPhone-Simulator** artifact from a successful **Check game** run. Extract the archive until you see **SundayPersonnel.app**. Open an iPhone in Xcode’s Simulator, then drag the app into the simulated phone. New careers use a fixed $255 million annual cap.

Clone the repository and open the project in Xcode 26.2 for the same toolchain as the automated build. Choose the SundayPersonnel scheme, an iPhone simulator and Run. The game's minimum deployment target is iOS 17. To install on your own iPhone, choose your developer team in Signing & Capabilities. Run the independent simulation and career tests with Swift Package Manager.

```sh
git clone https://github.com/MPags02/sunday-personnel.git
cd sunday-personnel
swift test -c release
open SundayPersonnel.xcodeproj
```
