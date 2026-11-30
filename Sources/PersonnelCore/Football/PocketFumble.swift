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
    private static let flight: [(Double, Int)] = [
        (0, -21), (0.01, -11), (0.025, -10), (0.05, -7), (0.10, -5), (0.20, -2),
        (0.30, -1), (0.40, 0), (0.50, 0), (0.60, 0), (0.70, 1), (0.80, 3),
        (0.90, 5), (0.95, 7), (0.975, 10), (0.99, 12), (1, 19)
    ]

    private static func longitudinalTravel(_ draw: Double) -> Int {
        for i in 1..<flight.count where draw <= flight[i].0 {
            let (lower, low) = flight[i - 1], (upper, high) = flight[i]
            return Int((Double(low) + (draw - lower) / (upper - lower) * Double(high - low)).rounded())
        }
        return flight.last!.1
    }

    static func recover(_ play: PlayEvent, group: Formation, runner: Athlete, forcer: Athlete,
                        helper: Athlete?, playoff: Bool, draw: inout RandomSource) -> ContactFumble? {
        guard play.kind == .sack, let pass = play.pass else { return nil }
        let fumbleSpot = play.spot + play.yards
        let travel = longitudinalTravel(draw.unit())
        let recoverySpot = fumbleSpot + travel
        // This model describes downed recoveries between the goal lines.
        guard (1..<100).contains(recoverySpot) else { return nil }
        let forcedLeft = group.tackle.id == group.offense[2].id
        let stripWidth = (forcedLeft ? -1.0 : 1.0) * (pass.rushLane == .edge ? 1.8 : 0.65)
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
        for slot in 2...6 {
            let blocker = group.offense[slot]
            let width = Double(slot - 4) * 1.95
            let beaten = play.blockerID == blocker.id
            let set = min(6.2, abs(contact) * (abs(slot - 4) == 2 ? 0.78 : 0.50))
            reach(blocker, depth: -set, width: width, delay: beaten ? 0.32 : 0.12, defense: false)
        }
        // The defense aligns from right edge to left edge opposite the OL.
        for slot in 0..<4 {
            let rusher = group.defense[slot]
            let width = [4.8, 1.6, -1.6, -4.8][slot]
            let length = max(0, abs(contact) * (abs(width) > 3 ? 0.72 : 0.48))
            reach(rusher, depth: -length, width: width, delay: 0.16, defense: true)
        }
        if let pickup = pass.pickup, pickup.madeContact,
           let blocker = group.offense.first(where: { $0.id == pickup.playerID }) {
            reach(blocker, depth: contact + 1, width: stripWidth, delay: 0.25, defense: false)
        }
        if let blitz = pass.blitz, let defender = group.defense.first(where: { $0.id == blitz.rusherID }) {
            reach(defender, depth: contact + 2.4, width: stripWidth, delay: 0.21, defense: true)
        }

        let teammate = !lost && winner != runner.id
        let late = play.seconds <= 120 && FootballGame.hasTwoMinuteWarning(quarter: play.quarter, playoff: playoff)
        let recovery = Self(fumbleSpot: fumbleSpot, recoverySpot: recoverySpot,
                            recoveredByTeammate: teammate, restricted: play.down == 4 || late)
        return ContactFumble(carrierID: runner.id, forcedBy: forcer.id, recoveredBy: winner, lost: lost, pocket: recovery)
    }
}
