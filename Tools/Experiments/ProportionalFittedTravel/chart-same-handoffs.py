from pathlib import Path
import sys


def replace(source, anchor, replacement, occurrences=1):
    if source.count(anchor) != occurrences:
        raise ValueError(f"Expected {occurrences} observation points at {anchor}")
    return source.replace(anchor, replacement)


def method_body(source, name, next_name):
    return source[source.index(name):source.index(next_name)].rstrip()


root, observer, candidate = map(Path, sys.argv[1:])
source = root / "Football/RunRead.swift"
signature = "    func carryAfterContact(space: Double, stride: Double, angle: Double, tired: Double) -> Double {"
next_method = "    func escapeChance"
old = method_body(source.read_text(), signature, next_method)
new = method_body(candidate.read_text(), signature, next_method)
updated = new.replace(signature, signature.replace("tired: Double)", "tired: Double, useTrialTravel: Bool)"))
old_return = next(line.strip() for line in old.splitlines() if "return max(0," in line)
updated = replace(updated, "        let travel =", f"        if !useTrialTravel {{ {old_return} }}\n        let travel =")
source.write_text(replace(source.read_text(), old, updated))

game = root / "Football/FootballGame.swift"
plain_call = "                resolveRun(group, safetyDown: safetyDown, frontBlock: &frontRunBlock, event: &event)"
both_calls = """                if FixedWrapAudit.enabled && shortFront == nil && group.back.position == .rb && (11...89).contains(spot) {
                    var alternate = self
                    var replay = event
                    var alternateBlock = frontRunBlock
                    let snapSpot = spot
                    alternate.resolveRun(group, safetyDown: safetyDown, frontBlock: &alternateBlock,
                                         event: &replay, useTrialTravel: true)
                    resolveRun(group, safetyDown: safetyDown, frontBlock: &frontRunBlock, event: &event)
                    if event.carrierID == group.back.id, event.handoffConcept != nil, event.runRead != nil {
                        precondition(replay.carrierID == event.carrierID && replay.handoffConcept == event.handoffConcept)
                        FixedWrapAudit.record(control: event, trial: replay, spot: snapSpot, power: group.back.skills.power,
                                              sameRandomState: alternate.random.state == random.state)
                    }
                } else {
                    resolveRun(group, safetyDown: safetyDown, frontBlock: &frontRunBlock, event: &event)
                }"""
game_code = replace(game.read_text(), plain_call, both_calls)
game_code = replace(
    game_code, "                                     event: inout PlayEvent) {",
    "                                     event: inout PlayEvent, useTrialTravel: Bool = false) {",
)
call = "fit.carryAfterContact(space: space, stride: stride, angle: angle, tired: tired)"
game.write_text(replace(game_code, call, call[:-1] + ", useTrialTravel: useTrialTravel)", occurrences=2))

career = root / "League/Career.swift"
finish = "            var game = match.finish()"
career.write_text(replace(
    career.read_text(), finish,
    "            FixedWrapAudit.enabled = week <= 18 && (FixedWrapAudit.age == 1 || FixedWrapAudit.age == 6)\n"
    + finish + "\n            FixedWrapAudit.enabled = false",
))

command = observer.read_text()
start = "    for season in 1...6 {"
command = replace(command, start, start + "\n        FixedWrapAudit.begin(age: season)")
emit = "        print(String(decoding: try encoder.encode(record), as: UTF8.self))"
observer.write_text(replace(command, emit, emit + "\n        try FixedWrapAudit.emit(seed: seed, encoder: encoder)"))
