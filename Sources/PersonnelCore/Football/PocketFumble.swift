import Foundation

/// Positions use the original offense's field direction. Both clubs can dive on
/// the loose ball; the recovery spot is independent of the compulsory dead spot.
public struct PocketFumble: Codable, Equatable {
    public let fumbleSpot, recoverySpot, deadSpot: Int

    init(fumbleSpot: Int, recoverySpot: Int, recoveredByTeammate: Bool, restricted: Bool) {
        self.fumbleSpot = fumbleSpot
        self.recoverySpot = recoverySpot
        deadSpot = recoveredByTeammate && restricted ? min(fumbleSpot, recoverySpot) : recoverySpot
    }

    /// Signed distance between the sack and first in-field recovery, using the
    /// 454 matched 2021–23 NFL plays in Tools/compare_nfl_strip_sack_spots.py.
    private static let flight: [(through: Int, yards: Int)] = [
        (1, -21), (2, -18), (3, -15), (4, -14), (5, -12), (6, -11),
        (14, -10), (15, -9), (21, -8), (27, -7), (40, -6), (51, -5),
        (67, -4), (88, -3), (120, -2), (173, -1), (276, 0), (319, 1),
        (356, 2), (385, 3), (402, 4), (415, 5), (425, 6), (436, 7),
        (440, 8), (442, 9), (447, 10), (450, 12), (452, 14), (453, 16),
        (454, 19)
    ]

    private static func longitudinalTravel(_ draw: Double) -> Int {
        let sample = min(453, Int(draw * 454))
        return flight.first { sample < $0.through }!.yards
    }

    static func recover(_ play: PlayEvent, group: Formation, runner: Athlete, forcer: Athlete,
                        helper: Athlete?, playoff: Bool, draw: inout RandomSource) -> ContactFumble? {
        guard play.kind == .sack, let pass = play.pass else { return nil }
        let fumbleSpot = play.spot + play.yards
        let travel = longitudinalTravel(draw.unit())
        let recoverySpot = fumbleSpot + travel
        // This model describes downed recoveries between the goal lines.
        guard (1..<100).contains(recoverySpot) else { return nil }
        let frontSlot = group.defense.prefix(4).firstIndex { $0.id == forcer.id }
        let forcedLeft = frontSlot.map { $0 >= 2 } ?? (group.tackle.id == group.offense[2].id)
        let side = forcedLeft ? -1.0 : 1.0
        let stripWidth = side * (pass.rushLane == .edge ? 1.8 : 0.65)
        let freeDepth = Double(play.yards + travel)
        let freeWidth = stripWidth + (draw.unit() - 0.5) * (2.0 + 0.8 * Double(min(10, abs(travel))))
        var bestTime = Double.infinity
        var winner = runner.id, lost = false
        var evaluated = Set<Int>()

        func reach(_ player: Athlete, depth: Double, width: Double, delay: Double, defense: Bool) {
            guard evaluated.insert(player.id).inserted else { return }
            let speed = max(2.5, 4.0 + (player.skills.speed - 65) * 0.045)
            let reaction = max(0.04, delay + (75 - player.skills.awareness) * 0.006 + draw.unit() * 0.42)
            let time = reaction + max(0, hypot(freeDepth - depth, freeWidth - width) - 0.7) / speed
                + max(0.03, 0.15 + (70 - player.skills.hands) * 0.003)
            if time < bestTime {
                bestTime = time
                winner = player.id
                lost = defense
            }
        }

        // The passer and the first rusher must disentangle after the strip.
        let contact = Double(play.yards)
        reach(runner, depth: contact, width: stripWidth, delay: 0.32 + draw.unit() * 0.65, defense: false)
        reach(forcer, depth: contact, width: stripWidth, delay: 0.56 + draw.unit() * 0.65, defense: true)
        if let helper { reach(helper, depth: contact + 0.45, width: stripWidth, delay: 0.38, defense: true) }

        // A named late pressure has already reached the QB's side of the pocket.
        for pressure in pass.additionalPressures ?? [] {
            if let rusher = group.defense.first(where: { $0.id == pressure.rusherID }) {
                reach(rusher, depth: contact + 0.8, width: stripWidth, delay: 0.20, defense: true)
            }
        }
        // Pickups and blitzes are known assignments. Use them before assigning
        // generic starting points to the remaining players on each side.
        if let pickup = pass.pickup, pickup.madeContact,
           let blocker = group.offense.first(where: { $0.id == pickup.playerID }) {
            reach(blocker, depth: contact + 1, width: stripWidth, delay: 0.36, defense: false)
        }
        if let blitz = pass.blitz, let defender = group.defense.first(where: { $0.id == blitz.rusherID }) {
            reach(defender, depth: contact + 2.4, width: stripWidth, delay: 0.18, defense: true)
        }
        for slot in 2...6 {
            let blocker = group.offense[slot]
            let width = Double(slot - 4) * 1.95
            let beaten = play.blockerID == blocker.id
            let set = min(6.2, abs(contact) * (abs(slot - 4) == 2 ? 0.78 : 0.50))
            // Charge the turn to a lineman occupied by a named protection duel.
            // A free helper inside the pocket is already able to look back.
            let engaged = beaten || pass.otherRush?.blockerID == blocker.id || pass.blitz?.blockerID == blocker.id
            let turn = engaged ? max(0, min(0.50, (-set - freeDepth) * 0.12)) : 0
            reach(blocker, depth: -set, width: width, delay: (beaten ? 0.38 : 0.12) + turn, defense: false)
        }
        for slot in 0..<4 {
            let rusher = group.defense[slot]
            let width = [4.8, 1.6, -1.6, -4.8][slot]
            let edge = abs(width) > 3
            // Only a charted approach earns the inside track to the passer.
            // Another player's strip does not establish that this rusher got through as well.
            let approaching = pass.otherRush?.rusherID == rusher.id || play.rusherID == rusher.id
            let penetration = approaching ? (edge ? 0.83 : 0.61) : (edge ? 0.72 : 0.48)
            let widthAtContact = approaching ? width * (edge ? 0.73 : 0.87) : width
            reach(rusher, depth: -abs(contact) * penetration, width: widthAtContact, delay: 0.16, defense: true)
        }

        // The actual route and its assigned marker can still be close on an
        // early sack, a screen, or a fumble that travels past the line.
        let seconds = min(4.0, max(0.5, pass.actionTime))
        func route(_ receiverID: Int?, markerID: Int?, deep: Bool, screen: Bool) {
            guard let receiver = group.offense.first(where: { $0.id == receiverID }) else { return }
            let slot = group.offense.firstIndex { $0.id == receiver.id }!
            let wing = slot == 7 || slot == 9 ? -1.0 : 1.0
            let wide = receiver.position == .wr
            let inside = receiver.id == group.back.id && pass.backReadAlignment != .slot
            let width = inside ? side * 2.2 : wing * (wide ? 8.2 : 4.1)
            let depth = screen ? (inside ? -3.0 : -1.0) : (inside ? -3.4 : 0) + seconds * (deep ? 3.8 : 1.7)
            reach(receiver, depth: depth, width: width, delay: deep ? 0.65 : 0.32, defense: false)
            if let marker = group.defense.first(where: { $0.id == markerID }) {
                // The marker is on the upfield shoulder and can see the loose ball underneath.
                reach(marker, depth: depth + 1.4, width: width * 0.87, delay: 0.23, defense: true)
            }
        }
        route(play.firstReadID, markerID: play.coverID, deep: pass.lookedDeep, screen: pass.screen != nil)
        if let read = pass.secondRead {
            route(read.receiverID, markerID: read.defenderID, deep: read.deep, screen: false)
        }
        if let outlet = pass.outletCoverage {
            route(group.back.id, markerID: outlet.defenderID, deep: false, screen: false)
        }
        for slot in 4...5 {
            let linebacker = group.defense[slot]
            let width = (slot == 4 ? 1.0 : -1.0) * 3.6
            reach(linebacker, depth: 3.5 + min(2, seconds * 0.6), width: width, delay: 0.17, defense: true)
        }

        let teammate = !lost && winner != runner.id
        let late = play.seconds <= 120 && FootballGame.hasTwoMinuteWarning(quarter: play.quarter, playoff: playoff)
        let recovery = Self(fumbleSpot: fumbleSpot, recoverySpot: recoverySpot,
                            recoveredByTeammate: teammate, restricted: play.down == 4 || late)
        return ContactFumble(carrierID: runner.id, forcedBy: forcer.id, recoveredBy: winner, lost: lost, pocket: recovery)
    }
}
