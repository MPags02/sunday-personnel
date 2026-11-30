import Foundation

/// Isolated replay settings. The reference arm runs the unchanged two-duel front.
enum EdgeFieldTrial {
    static var mode = "off"
    struct Clocks {
        let near, far: Double
    }

    static func pair(_ m: PassMatchup, original: Double, deep: Bool, seed: UInt64, shared: Double, shade: Double) -> Clocks {
        guard let other = m.oppositeTackle, mode != "off" else { return Clocks(near: original, far: .infinity) }
        var snap = RandomSource(seed: seed ^ 0x80fc91ba4827bdc3)
        let handPosition = snap.unit(), exitWidth = snap.unit(), reengagement = snap.unit()
        let widthDifference = min(4, -log(max(0.005, 1 - exitWidth)))
        let speed = max(3.5, 4.4 + (other.rusher.skills.speed - 65) * 0.023)
        let lateral = (hypot(4.8 + widthDifference, 4.5) - hypot(4.8, 4.5)) / speed
        let far = Passing.rushArrival(protection: other.protection, rush: other.rush, draw: shared)
             - (other.rusher.style.vertical - 0.5) * 0.40 + shade + lateral
        // As one edge gains outside hand position, the other tackle can carry his man
        // past the pocket. Both still have their own talent matchup and path to the QB.
        let engagement = -log(max(0.001, 1 - reengagement)) * 0.7
        let nearMove = original + (handPosition < 0.5 ? engagement : 0)
        let farMove = far + (handPosition >= 0.5 ? engagement : 0)
        let nearLeads = nearMove < farMove
        let followingRusher = nearLeads ? other.rusher : m.rushPersonnel?.edge
        guard let followingRusher else { return Clocks(near: nearMove, far: farMove) }
        let protection = nearLeads ? other.protection : m.protection
        let rush = nearLeads ? other.rush : m.rush
        let width = nearLeads ? widthDifference : 0
        var counter = RandomSource(seed: seed ^ 0x5b2af6c183742d0b)
        let turn = counter.unit(), handFight = counter.unit()
        // The tackle carries the initial outside move past the QB. The counter needs
        // time to shed the block, clear the outside shoulder and close to the pocket.
        let edgeWidth = 4.8 + width + 0.45 * (turn - 0.5)
        let depth = deep ? 6.8 : 5.3
        let path = hypot(edgeWidth, depth) - 1.5 + 0.4
        let closingSpeed = max(3.5, 4.4 + (followingRusher.skills.speed - 65) * 0.023)
        let approach = 0.5 + path / closingSpeed
        let duration = Double(mode) ?? 1.6
        let blockTime = (0.12 + duration * sqrt(0.35 * shared + 0.65 * handFight))
            * exp((protection - rush) * 0.014)
        let outside = shade + 1.39 - (rush - 65) * 0.004 - (followingRusher.style.vertical - 0.5) * 0.40
        let pursuit = max(approach + blockTime, outside + 0.001)
        return Clocks(near: nearLeads ? nearMove : pursuit, far: nearLeads ? pursuit : farMove)
    }
}
