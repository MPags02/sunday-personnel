"""Insert read-only observations into the two private audit copies of the engine."""
from pathlib import Path
import sys

football = Path(sys.argv[1])
def add(path, before, after):
    text = path.read_text()
    if text.count(before) != 1:
        raise ValueError(f"Expected one observer seam in {path.name}: {before}")
    path.write_text(text.replace(before, after))

resolve = """        var pass = Passing.resolve(matchup, seed: draw, onContact: { contactFacts = $0 }, onTackle: { credit in
            event.tackle = credit
        })
"""
add(football / "FootballGame.swift", resolve,
    "        ReceptionDepthAudit.activeEvent = event.id\n" + resolve + "        ReceptionDepthAudit.activeEvent = nil\n")

held = """        guard let held = Self.held(receiver: receiver, primary: primary, flight: flight, yardsAfterCatch: yardsAfterCatch,
                                   catchPace: catchPace, contact: contact, clean: clean, path: &path) else { return nil }
        return Self.earliest(of: candidates, primary: primary, held: held, width: width, depth: Double(geometry.airYards))
"""
observe = """        var alternatePath = path
        guard let held = Self.held(receiver: receiver, primary: primary, flight: flight, yardsAfterCatch: yardsAfterCatch,
                                   catchPace: catchPace, contact: contact, clean: clean, path: &path) else { return nil }
        let depth = Double(geometry.airYards)
        let winner = Self.earliest(of: candidates, primary: primary, held: held, width: width, depth: depth)
        if ReceptionDepthAudit.activeEvent != nil {
            let uncapped = clean ? Self.held(receiver: receiver, primary: primary, flight: flight,
                yardsAfterCatch: yardsAfterCatch, catchPace: catchPace, contact: contact, clean: false,
                path: &alternatePath) : nil
            let uncappedWinner = uncapped.flatMap { Self.earliest(of: candidates, primary: primary, held: $0, width: width, depth: depth)?.id }
            let landmark = safety.flatMap { support in candidates.last { $0.defender.id == support.defender.id } }
            let distance = landmark?.distanceAtArrival(width: width, depth: depth, flight: flight)
            let startGap = landmark.map { hypot($0.width - width, $0.depth - depth) }
            let contactGap = landmark?.distanceAtArrival(width: width, depth: depth + held.before, flight: held.atContact)
            ReceptionDepthAudit.record(HoldObservation(duration: held.drive.untilDown,
                uncappedDuration: uncapped?.drive.untilDown ?? held.drive.untilDown, square: contact?.square,
                pace: contact?.pace, safetyGap: distance, safetyStartGap: startGap, safetyContactGap: contactGap,
                usedDeepGeometry: deep, assist: winner?.id,
                assistWithoutCap: uncapped == nil ? winner?.id : uncappedWinner,
                supportingSafety: safety?.defender.id))
        }
        return winner
"""
add(football / "ReceptionHelp.swift", held, observe)
