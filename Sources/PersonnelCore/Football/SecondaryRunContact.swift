import Foundation

extension RunFitArrival {
    /// Compare a support defender and the ball at the same place before the box fitter's contact.
    func secondaryContact(in group: Formation, before fittedDepth: Double, shell: Coverage,
                          safetyDown: Bool, pressed: Bool, seed: UInt64) -> (player: Athlete, depth: Double)? {
        // The line battle owns initial penetration. This race starts beyond it.
        let start = 0.5
        guard fittedDepth > start else { return nil }
        var timing = RandomSource(seed: seed ^ 0xca1b735c4d5674c9)
        let runnerSpeed = max(3.8, 5.05 + (group.back.skills.speed - 67) * 0.049 + timing.unit() * 0.62)
        let timeAtLine = 1.98 + abs(trackWidth) * 0.055 + (pressed ? 0.19 : 0) + timing.unit() * 0.44
        let widening = track == .outside ? 0.045 : 0.019
        // The heavy formation has no third receiver stalk assignment on this run.
        let firstSlot = group.personnel.nickel && !group.personnel.twoTightEnds ? 6 : 7
        var winner: (player: Athlete, depth: Double, time: Double)?
        for slot in firstSlot...10 {
            if safetyDown && slot == 9 { continue }
            let support = RunSupportApproach(group: group, slot: slot, shell: shell,
                                            singleHigh: safetyDown, seed: seed)
            if support.player.id == defender.id { continue }
            var depth = start
            while depth < fittedDepth {
                if let winner, depth > winner.depth { break }
                let width = trackWidth * (1 + widening * depth)
                let runnerTime = timeAtLine + hypot(depth, width - trackWidth) / runnerSpeed
                let defenderTime = support.reach(width: width, depth: depth)
                if defenderTime + 0.05 <= runnerTime {
                    if let prior = winner, depth == prior.depth && defenderTime >= prior.time { break }
                    winner = (support.player, depth, defenderTime)
                    break
                }
                depth += 0.25
            }
        }
        return winner.map { ($0.player, $0.depth) }
    }
}

private struct RunSupportApproach {
    let player: Athlete
    let width, depth, readTime, downfieldSpeed, topSpeed, acceleration: Double

    init(group: Formation, slot: Int, shell: Coverage, singleHigh: Bool, seed: UInt64) {
        player = group.defense[slot]
        let skill = player.skills
        var read = RandomSource(seed: seed ^ UInt64(player.id) &* 0x7594abc465831373)
        let side = slot == 8 || slot == 10 ? 1.0 : -1.0
        let alignment: Double
        if slot >= 9 {
            width = side * (singleHigh ? read.unit() * 3 : 1.3 + read.unit() * 7.2)
            alignment = (shell == .quarters ? 7.8 : 9.2) + read.unit() * 6.4 + (singleHigh ? 1.6 : 0)
            readTime = 1.24 + read.unit() * 1.12 + (74 - skill.awareness) * 0.015 + (singleHigh ? 0.35 : 0)
            downfieldSpeed = (read.unit() - 0.42) * 2.7
            depth = alignment + downfieldSpeed * min(1.65, readTime)
        } else {
            width = side * (slot == 6 ? 4.6 + read.unit() * 4 : 7.4 + read.unit() * 7.2)
            alignment = (shell == .press ? 0.8 : 2.2) + read.unit() * 5.5
            let receiver = group.offense[slot == 6 ? 9 : slot == 7 ? 7 : 8].skills
            let block = receiver.power * 0.45 + receiver.technique * 0.55
            let shed = skill.power * 0.42 + skill.technique * 0.58
            let stalk = max(0.1, 1 + (block - shed) * 0.028 + read.unit() - 0.5)
            readTime = max(1.1, 1.15 + read.unit() * 0.60 + (73 - skill.awareness) * 0.011 + stalk)
            downfieldSpeed = (read.unit() - 0.35) * 2.2
            depth = alignment + downfieldSpeed * min(1.6, readTime)
        }
        topSpeed = max(4, 5.5 + (skill.speed - 68) * 0.053)
        acceleration = max(2.6, 4.2 + (skill.speed - 68) * 0.038)
    }

    /// Keep only the component of the defender's coverage movement toward this contact point.
    func reach(width targetWidth: Double, depth targetDepth: Double) -> Double {
        let centers = hypot(width - targetWidth, depth - targetDepth)
        let separation = max(0, centers - 0.65)
        let handsReady = readTime + 0.15
        guard separation > 0 else { return handsReady }
        let initial = downfieldSpeed * (targetDepth - depth) / centers
        let accelerating = (topSpeed - initial) / acceleration
        let toSpeed = (initial + topSpeed) * 0.5 * accelerating
        if separation < toSpeed {
            return handsReady + (sqrt(initial * initial + 2 * acceleration * separation) - initial) / acceleration
        }
        return handsReady + accelerating + (separation - toSpeed) / topSpeed
    }
}
