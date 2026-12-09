import Foundation

enum ShortFieldPursuit {
    struct Finish {
        let yards: Double
        let stop: OpenRunStop
        let firstContact: RunRead.Contact
    }

    /// Coverage races the back on his assigned track after the line or an escaped wrap.
    static func resolve(in group: Formation, path: RunSupportTrack, after contact: Double, avoiding beaten: Int,
                        projected: Double, yardsToGoal: Int, shell: Coverage, safetyDown: Bool,
                        space: Double, zone: Bool, tired: Double, seed: UInt64) -> Finish? {
        let goal = Double(yardsToGoal)
        let end = min(goal, projected)
        let start = max(0.5, contact + 0.5)
        guard start < end else { return nil }

        let firstSlot = group.personnel.nickel && !group.personnel.twoTightEnds ? 6 : 7
        let supports = (firstSlot...10).compactMap { slot -> RunSupportApproach? in
            guard !(safetyDown && slot == 9), group.defense[slot].id != beaten else { return nil }
            return RunSupportApproach(group: group, slot: slot, shell: shell, singleHigh: safetyDown,
                                      seed: seed, goalLine: yardsToGoal)
        }
        let runner = group.back
        var past: Set<Int> = []
        var firstContact: RunRead.Contact?
        var mark = start
        while mark < end {
            let width = path.width(at: mark)
            let time = path.clock(at: mark)
            let first = supports.compactMap { support -> (player: Athlete, time: Double)? in
                guard !past.contains(support.player.id) else { return nil }
                let reach = support.reach(width: width, depth: mark)
                return reach <= time ? (support.player, reach) : nil
            }.min { ($0.time, $0.player.id) < ($1.time, $1.player.id) }
            if let first {
                let player = first.player
                var draw = RandomSource(seed: seed ^ UInt64(player.id) &* 0x24c3_f6a1_98c2_9219)
                let fit = LinebackerRunFit(runnerAwareness: runner.skills.awareness,
                                           runnerPower: runner.skills.power, defender: player.skills)
                let escaped = draw.unit() < fit.escapeChance(space: space, zone: zone, tired: tired)
                if firstContact == nil {
                    firstContact = RunRead.Contact(defenderID: player.id, escaped: escaped,
                                                   yardsFromLine: min(yardsToGoal - 1, Int(mark.rounded())))
                }
                if !escaped, let firstContact {
                    let carry = fit.carryThroughContact(space: space, stride: draw.unit(), angle: draw.unit(), tired: tired)
                    let finish = mark + carry.gained
                    guard finish < end else { return nil }
                    let spot = min(finish, Double(yardsToGoal - 1))
                    let stop = OpenRunStop(defenderID: player.id, forcedOut: false, redirectedBy: nil)
                    return Finish(yards: spot, stop: stop, firstContact: firstContact)
                }
                past.insert(player.id)
            }
            mark += 0.25
        }
        return nil
    }
}
