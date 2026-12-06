import pathlib
import sys

source = pathlib.Path(sys.argv[1])
text = source.read_text()
anchor = """                    marker: chasingMarker, contact: heldContact{bracket}) : nil
                onTackle(TackleCredit(playerID: tackler, assistID: assist?.id, shared: assist?.shared))
"""
anchors = [anchor.format(bracket=argument) for argument in ("", ", bracketPursuer: bracketPursuer")]
(before,) = [anchor for anchor in anchors if anchor in text]
additional = """                if held, air >= 20, run.yards > 0 {
                    let carriedRouteID = secondTarget == nil ? nil : assigned?.id
                    DeepSafetyAudit.record(air: air, receiver: catcher, primary: metFirst, targetMarker: assignedDefender.id,
                        assignedSafety: landmark?.defender.id, bracketSafety: matchup.bracket?.safety.id,
                        bracketOnTarget: targetBracket != nil, carrying: carriedRouteID, rotating: matchup.duties?.rotatingID,
                        chase: matchup.openFieldChase, help: matchup.catchHelp, singleHigh: matchup.safetyInRunSupport,
                        geometry: geometry, flight: travel, gain: run.yards, alignment: routeAlignment,
                        shell: matchup.shell, release: actionTime, seed: seed, goal: matchup.yardsToGoal,
                        pace: approach?.upfieldPace, contact: heldContact, assister: assist?.id)
                }
"""
assert text.count(before) == 1, "Expected the resolved route wrap and its tackle credit"
source.write_text(text.replace(before, before + additional))

game = source.with_name("FootballGame.swift")
text = game.read_text()
before = """        var pass = Passing.resolve(matchup, seed: draw, onContact: { contactFacts = $0 }, onTackle: { credit in
            event.tackle = credit
        })
"""
after = "        DeepSafetyAudit.activeEvent = event.id\n" + before + "        DeepSafetyAudit.activeEvent = nil\n"
assert text.count(before) == 1, "Expected one scheduled pass resolver"
game.write_text(text.replace(before, after))
