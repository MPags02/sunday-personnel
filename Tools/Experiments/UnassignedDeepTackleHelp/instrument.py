import pathlib
import sys

source = pathlib.Path(sys.argv[1])
text = source.read_text()
before = """            let metFirst = run.rallied ?? firstTackler
"""
after = before + """            if let tackler = run.tackler, tackler == metFirst.id, run.pursuit == nil, air >= 20 {
                let carriedRouteID = secondTarget == nil ? nil : assigned?.id
                DeepSafetyAudit.record(air: air, receiver: catcher, primary: metFirst, targetMarker: assignedDefender.id,
                    assignedSafety: support?.defender.id, otherBracket: matchup.bracket?.safety.id, carrying: carriedRouteID,
                    rotating: matchup.duties?.rotatingID, chase: matchup.openFieldChase, help: matchup.catchHelp,
                    singleHigh: matchup.safetyInRunSupport, geometry: geometry, flight: travel, gain: run.yards,
                    alignment: routeAlignment, shell: matchup.shell, release: actionTime, seed: seed, goal: matchup.yardsToGoal,
                    pace: approach?.upfieldPace)
            }
"""
if text.count(before) != 1:
    raise RuntimeError("Expected one route-catch wrap")
source.write_text(text.replace(before, after))

game = source.with_name("FootballGame.swift")
text = game.read_text()
before = """        var pass = Passing.resolve(matchup, seed: draw, onContact: { contactFacts = $0 }, onTackle: { credit in
            event.tackle = credit
        })
"""
after = "        DeepSafetyAudit.activeEvent = event.id\n" + before + "        DeepSafetyAudit.activeEvent = nil\n"
if text.count(before) != 1:
    raise RuntimeError("Expected one scheduled pass resolver")
game.write_text(text.replace(before, after))
