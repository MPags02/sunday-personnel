# Working on Sunday Personnel with Claude

Sunday Personnel is a single-player football front-office game: a seeded Swift engine (`Sources/PersonnelCore`), a SwiftUI iPhone app (`App/`, `UITests/`) and a Windows WPF client (`Windows/`) that runs the same engine. Read `README.md` and `docs/game-design.md` first.

## Rules that always apply
- **Own roster exact, opponents read (Michael, #237).** A club judges every player on its own roster, newcomers included, by his true ratings for its decisions (depth, game-day units and packages, retention, its own pricing). Players on other clubs, free agents and prospects are judged by the observing club's read: `staffGrade`, `staffSkills(of:for:)`, `staffNewcomerRank`, `weakestStarterRead`, the college scouting read for prospects, or the public agent read when the observer is the player's agent. The GM's screens follow the same rule: his own players' true ratings show from the moment they join (#239), and so do his own just-departed free agents during that offseason's free agency. `p.grade` and true skills never reach the GM's screens for anyone else.
- **Never change the human GM's choices or terms.** The GM controls his depth chart, offers, picks and staff. Coaches control play calls.
- **Outside stats pages, play-by-play and box scores,** new UI shows the club's scouted overall beside a player's name. Trade values are the trade partner's opinion of both sides.
- **Saved careers must still load.** New saved fields are optional; missing old data stays unknown.
- **The random state is saved.** Never add a draw to a shared stream; use a separate seeded stream. Player ids feed seeds and tie-breaks, so never renumber players in a study.
- **Every play's statistics reconcile** across game, season and career totals (`BroadcastBoxScoreTests`, `GameRecord.through(_:)`). If what a play records changes, update `Tools/audit_simulation.py` and its Python tests in the same commit.
- **Don't tune league numbers toward NFL totals.** Fix the mechanism and report what the numbers become. Michael has made explicit exceptions (see Decisions).
- **Commits:** no Co-Authored-By lines. Don't write "Fixes #N" or "Closes #N" unless the issue should close on merge. No em dashes in any text you write, UI strings included.
- **Test before anything reaches main.** Main only moves through the release checks below.

## Checks
- Core suite: `swift test -c release --parallel` with `SUNDAY_LEGACY_SAVE` pointing at a read-only older save.
- Audit Python tests: `python3 -m unittest discover -s Tools -p 'test_audit_*.py'`.
- The Windows CI reconciles two engine seasons: `Tools/audit_simulation.py --engine <PersonnelEngine> --seed 64511 --seasons 2 --play-by-play`. The engine also builds on macOS for this check with the WinSDK file lease stubbed out.
- iPhone UI tests: `UITests/CareerFlowTests.swift`, which start from frozen career fixtures (`UITests/Fixtures`, `SUNDAY_CAREER_FIXTURE`).
- **Seeded careers shift with every engine change.** Choose test examples by the property they check, never by a seed-specific player, club or play. Widen a fixed game sample rather than loosening a check.
- **Check level:** for small, low-risk changes, do one before-and-after comparison on one seed set, plus a repeat of the baseline on a single seed (run with `SWIFT_DETERMINISTIC_HASHING=1`). Run the full study, with held-out seeds and sensitivity runs, when a change moves points per game by 0.5 or more, moves a key rate by more than 2 points, or changes the market as a whole.
- **Every loop, check GitHub CI** (Check game, Play on iPhone, Play on Windows). Local checks don't cover the Windows desktop playthrough.

## How the work runs
- The lead batches separately committed fixes into one release run and pushes to main only when every check passes. A fix that breaks the batch is ejected, fixed and moved to the next batch.
- Agents work in their own worktrees and branches, keep a STATUS.md, never push or edit issues, rebase before handover, and run the full core suite on the exact commit they hand over.
- File an issue for every bug or enhancement found. Ask Michael only for choices that would make clearly different games.

## Decisions (Michael)
- #197: an unsigned veteran's ask keeps falling through the season toward the minimum salary, and resets each spring.
- #100: draft-day pick trades are league-wide, at NFL-like volume leaning low, with few day-3 trades.
- #204: the franchise tag follows the NFL formula (the five-year top-5 cap-percentage average, or 120% of prior salary).
- #160: when a rival replaces a coordinator, it does a full evaluation of each candidate (roster fit, play caller, system, ability, price).
- #133: rival coordinator reviews are broader and follow NFL practice, with slightly less turnover. Some coordinators stay indefinitely; others move around.
- #95: corners and receivers, not safeties, compete for the two punt gunner jobs.
- #237: own roster exact, opponents read. A club judges its own players (newcomers included) by true ratings; other clubs' players, free agents and prospects by its read.
- #234: QB pay should line up more closely with NFL cap shares; flatten the elite QB curve with the damping other positions use.
- #239: true ratings show the instant a player joins the GM's club, and stay visible for his own departed free agents through that offseason's free agency.
- Stats: land within believable NFL bounds with season-to-season variety. Never clamp or prevent outlier games (a 7-touchdown game can happen); fix mechanisms, don't pin league averages.
- #211: a scrambling quarterback run down behind the line of scrimmage is a sack, credited to the pursuer.
- #118: each player has a hidden true ceiling (a hard cap; physical ceilings can drop after a major injury). Scouts show potential as a number range that can differ from it. Growth toward it depends on development staff, mentors and playing time, with no guaranteed floor. Mentoring willingness is a visible attribute that changes over time.
- #15: rookie vs veteran QB playing time is a question of overalls (day-2 rookies may start too high), not of camp rules.
