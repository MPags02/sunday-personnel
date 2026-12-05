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
                if longThrow, air >= 20, catchWindow, arrival == nil, !adjustedToShortThrow {
                    let located = FieldCatchPoint.marker(receiver: catcher, defender: assignedDefender, shell: matchup.shell,
                        air: air, vertical: longThrow, lead: lead, seed: seed).arrival
                    let contact = RouteCatchRun.Contact(receiver: catcher, marker: located, placement: ball / completion,
                        vertical: longThrow, pattern: (secondTarget == nil ? primary : secondary)?.pattern,
                        breaksAtMarker: secondTarget == nil && marker != nil, air: air, lead: lead)
                    let alternative = RouteCatchRun.resolve(receiver: catcher, defender: assignedDefender, support: safety,
                        air: air, vertical: longThrow, open: true, releaseLead: lead, yardsToGoal: matchup.yardsToGoal,
                        shell: matchup.shell, approach: contact, rally: rally, seed: seed)
                    let sign = matchup.catchHelp?.sign(of: catcher, seed: seed) ?? 1
                    let supportOnField = spot?.atReceiver(width: geometry.lateralDistance, sign: sign)
                    let chasers = matchup.openFieldChase
                    let candidates = (chasers?.landmarks(shell: matchup.shell, release: actionTime,
                        seed: seed, yardsToGoal: matchup.yardsToGoal).map(\\.pursuer) ?? []) + (chasers?.underneath ?? [])
                    let other = candidates.filter { $0.defender.id != assignedDefender.id && $0.defender.id != safety?.defender.id }
                    DeepYardsAfterCatchReplay.compareContact(original: run, withMarker: alternative, receiver: catcher,
                        marker: located, contact: contact, air: air, goal: matchup.yardsToGoal, geometry: geometry,
                        flight: travel, sign: sign, safety: supportOnField, others: other)
                }
            }
""")

def insert_before(path, anchor, observer):
    text = path.read_text()
    if text.count(anchor) != 1:
        raise ValueError(f"{path}: expected one observation point")
    path.write_text(text.replace(anchor, observer + anchor))

insert_before(career, "            var game = match.finish()\n",
              "            if week <= 18 { DeepYardsAfterCatchReplay.beginScheduledGame() }\n")

game = engine / "Football" / "FootballGame.swift"
insert_before(game, "        var pass = Passing.resolve(matchup, seed: draw, onContact: { contactFacts = $0 }, onTackle: { credit in\n",
              "        DeepYardsAfterCatchReplay.beginPass(event.id)\n")
insert_before(game, "        let firstDuel = pass.rushLane == .interior ? inside : outside\n",
              "        DeepYardsAfterCatchReplay.endPass()\n")
