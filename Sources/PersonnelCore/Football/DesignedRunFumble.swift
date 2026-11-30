import Foundation

/// A runner can lose an established carry at contact or while handling the ball.
/// This in-field recovery is down at the yard line of the fumble.
enum DesignedRunFumble {
    static func resolve(_ play: PlayEvent, carrier: Athlete, group: Formation, chance: Double, seed: UInt64) -> ContactFumble? {
        guard (1..<100).contains(play.spot + play.yards), play.readOption?.slid != true,
              play.runRead?.openStop?.forcedOut != true else { return nil }
        let first = play.firstRunContact
        let finisher = play.tackle?.playerID ?? play.runRead?.openStop?.defenderID ?? first.flatMap { $0.escaped ? nil : $0.defenderID }
        let defender = group.defense.first { $0.id == finisher }
        // 2021–23 ordinary designed carries: 224 fumbles / 34,949 for RB,
        // 50 / 2,443 for QB. The underlying exchange has already been completed.
        let keeper = carrier.id == group.passer.id
        let baseline = keeper ? 0.0205 : 0.0064
        let handling = baseline * (keeper ? 0.27 : 0.045) * max(0.55, 1 + (75 - carrier.skills.hands) * 0.025)
        let strip = defender.map { player in
            baseline * (keeper ? 0.95 : 1.20) * min(1.65, max(0.55, 1 + (player.skills.technique - carrier.skills.hands) * 0.014))
        } ?? 0
        guard chance < handling + strip else { return nil }
        let forcer = chance < handling ? nil : defender
        var draw = RandomSource(seed: seed ^ 0xd75a39c04f5e18b2)
        let spot = Double(play.yards)
        let left = group.tackle.id == group.offense[2].id
        let side = left ? -1.0 : 1.0
        let width: Double
        switch play.runRead?.fitTrack {
        case .cutback: width = -1.9 * side
        case .outside: width = 4.5 * side
        case .inside: width = 1.1 * side
        case nil:
            if play.sneak != nil { width = 0.65 * side }
            else if play.readOption?.kept == true || play.runRead?.openStop != nil { width = 6.0 * side }
            else { width = (play.shortYardage?.track == .outside ? 4.4 : 1.7) * side }
        }
        let looseWidth = width + (draw.unit() - 0.5) * 4.8
        var visited = Set<Int>()
        var winner = carrier.id, lost = false, best = Double.infinity
        func reach(_ player: Athlete, x: Double, y: Double, reaction: Double, onDefense: Bool) {
            guard visited.insert(player.id).inserted else { return }
            let speed = max(2.6, 4.1 + (player.skills.speed - 65) * 0.044)
            let movement = max(0, hypot(x - looseWidth, y - spot) - 0.8) / speed
            let response = max(0.06, reaction + (75 - player.skills.awareness) * 0.005 + draw.unit() * 0.52)
            let secure = max(0.03, 0.14 + (70 - player.skills.hands) * 0.003)
            let arrival = movement + response + secure
            if arrival < best { best = arrival; winner = player.id; lost = onDefense }
        }
        // Both participants can fall on their own side of the contact.
        reach(carrier, x: width, y: spot, reaction: 0.30 + draw.unit() * 0.75, onDefense: false)
        if let defender {
            reach(defender, x: width + side * 0.35, y: spot + 0.45, reaction: 0.36 + draw.unit() * 0.82, onDefense: true)
        }
        if let assist = group.defense.first(where: { $0.id == play.tackle?.assistID }) {
            reach(assist, x: width - side * 0.70, y: spot + 0.60, reaction: 0.34, onDefense: true)
        }
        let lead = play.sneak?.guardID ?? play.shortYardage?.blockerID ?? play.firstRunContact?.block?.blockerID
        if let blocker = group.offense.first(where: { $0.id == lead }) {
            reach(blocker, x: width - side, y: min(spot, 3.8), reaction: 0.28, onDefense: false)
        }
        for slot in 2...6 {
            let x = Double(slot - 4) * 1.95
            let y = min(spot, max(0.2, 3.6 - abs(width - x) * 0.65))
            reach(group.offense[slot], x: x, y: max(-1.4, y), reaction: 0.30, onDefense: false)
        }
        if keeper {
            reach(group.back, x: side * 2.6, y: -1.4, reaction: 0.24, onDefense: false)
        } else {
            reach(group.passer, x: -side, y: -3.5, reaction: 0.28, onDefense: false)
        }
        for slot in 7..<group.offense.count {
            let receiver = group.offense[slot]
            let sign = slot == 7 || slot == 9 ? -1.0 : 1.0
            let x = sign * (receiver.position == .te ? 4.8 : 9.8)
            reach(receiver, x: x, y: min(spot, 1.0 + max(0, spot) * 0.65), reaction: 0.28, onDefense: false)
        }
        for (slot, x) in [4.6, 1.5, -1.5, -4.6].enumerated() {
            reach(group.defense[slot], x: x, y: min(2.5, max(-1.0, spot + 0.9)), reaction: 0.20, onDefense: true)
        }
        for (index, x) in [2.9, -2.9, 6.0, -9.0, 9.0, -4.0, 4.0].enumerated() {
            let front = index < 3 ? 4.0 : index < 5 ? 6.0 : 9.0
            let y = max(front - 1.5, min(spot + 1.7, front + max(0, spot - front) * 0.78))
            reach(group.defense[index + 4], x: x, y: y, reaction: 0.18, onDefense: true)
        }
        return ContactFumble(carrierID: carrier.id, forcedBy: forcer?.id, recoveredBy: winner, lost: lost)
    }
}
