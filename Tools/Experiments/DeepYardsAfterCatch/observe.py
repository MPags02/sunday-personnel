from pathlib import Path
import sys

engine = Path(sys.argv[1]) / "Sources" / "PersonnelCore"
career = engine / "League" / "Career.swift"
pass_play = engine / "Football" / "PassPlay.swift"

def append_after(path, anchor, observer):
    text = path.read_text()
    if text.count(anchor) != 1:
        raise ValueError(f"{path}: expected one observation point")
    path.write_text(text.replace(anchor, anchor + observer))

append_after(
    career,
    "            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)\n",
    "            if week <= 18 { DeepYardsAfterCatchReplay.recordGame(game) }\n",
)

append_after(pass_play, "            let metFirst = run.rallied ?? firstTackler\n", """\
            if DeepYardsAfterCatchReplay.enabled, air >= 10 {
                let spot = targetBracket == nil ? safety.map { helper in
                    longThrow || air >= 20
                        ? FieldCatchPoint.deepSupport(helper, alignment: routeAlignment, shell: matchup.shell,
                            air: air, release: actionTime, travel: travel, seed: seed, goal: matchup.yardsToGoal)
                        : FieldCatchPoint.highSupport(helper, alignment: routeAlignment, shell: matchup.shell,
                            release: actionTime, seed: seed, goal: matchup.yardsToGoal)
                } : nil
                DeepYardsAfterCatchReplay.recordRun(run, air: air, toGoal: matchup.yardsToGoal, receiver: catcher,
                    first: metFirst, approach: approach, safety: spot, travel: travel, open: catchWindow && catchDefender == nil)
            }
""")
