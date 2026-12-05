import Foundation

/// The returner got around the first gunner. The next coverage player with an angle tries to
/// finish the play; the punter can still force the runner to the boundary or make a last tackle.
/// Older gamebooks have no pursuit chart.
public struct PuntPursuit: Codable, Equatable {
    public let beatenGunnerID: Int
    /// Nil when the runner went out of bounds or scored.
    public let tacklerID: Int?
    /// The final tackler recovered from an earlier miss on this return.
    public internal(set) var recoveredToTackle: Bool?

    /// The other gunner can pursue a cutback. Wings, the snapper and the protection unit
    /// come through their own blocks at different angles after the punt has left the foot.
    static func nextCover(runner: Athlete, beaten: Athlete, coverage: [Athlete], returning: [Athlete],
                          space: Double, landingX: Double, firstGain: Int, outwardSlope: Double,
                          release: PuntRelease? = nil, seed: UInt64)
        -> (pursuer: Athlete, blocker: Athlete?, roomToSideline: Double, escapeWidth: Double, heading: Double) {
        var draw = RandomSource(seed: seed ^ 0xb21e843c9f605a77)
        let left = beaten.id == coverage[SpecialTeamsUnit.puntGunnerSlots.lowerBound].id
        let cut = draw.unit() * 30 - 6 + space * 0.20 + (runner.skills.speed - runner.skills.technique) * 0.06
        let lane = left ? -cut : cut
        // Each coverage slot has a release width and a player from the return unit in its path.
        let assignments: [(slot: Int, width: Double, delay: Double, block: Int)] = [
            (1, 0, 2, 9), (2, -23, 0, 1), (3, 23, 0, 2),
            (4, -12, 2, 3), (5, 12, 2, 4), (6, -6, 3, 5),
            (7, 8, 2, 6), (8, -8, 2, 7), (9, 4, 3, 8), (10, -2, 3, 10)
        ]
        var first = (pursuer: coverage[1], blocker: Optional(returning[9]))
        let otherGunner = release.map { $0.first.gunnerID == $0.left.gunnerID ? $0.right : $0.left }
        let trailingBy = release.map { abs($0.left.margin - $0.right.margin) } ?? 0
        var earliest = Double.infinity
        for assignment in assignments {
            let man = coverage[assignment.slot], assigned = returning[assignment.block]
            // A return player who doubled a gunner at the line is no longer in this lane.
            let block = release?.usedOutside(assigned.id) == true ? nil : assigned
            guard man.id != beaten.id else { continue }
            let angle = abs(assignment.width - lane) * 0.40
            let blockDelay = block.map { ($0.skills.technique - man.skills.technique) * 0.065
                + ($0.skills.power - man.skills.power) * 0.035 } ?? -3
            let initialGap = otherGunner?.gunnerID == man.id ? trailingBy : 0
            let close = (man.skills.speed - 65) * 0.10 + (man.skills.awareness - 65) * 0.07
            let arrival = assignment.delay + angle + blockDelay + initialGap - close + draw.unit() * 12
            if arrival < earliest { earliest = arrival; first = (man, block) }
        }
        // Travel toward the return lane from the actual catch point, including a cut back across the field.
        let halfWidth = 80.0 / 3.0
        let target = min(halfWidth, max(-halfWidth, lane))
        let heading = target < landingX ? -1.0 : 1.0
        let distanceToLane = abs(target - landingX)
        let lateralTravel = min(distanceToLane, Double(max(0, firstGain)) * outwardSlope)
        let escapePoint = landingX + heading * lateralTravel
        let roomToSideline = max(0, halfWidth - heading * escapePoint)
        return (first.pursuer, first.blocker, roomToSideline, escapePoint, heading)
    }

    /// Lateral yards per yard upfield. A runner who gets square can outrun the last man to the goal.
    static func yardsToBoundary(room: Double, outwardSlope: Double, distanceToGoal: Int) -> Int {
        guard outwardSlope > 0 else { return distanceToGoal }
        return min(distanceToGoal, max(1, Int((room / outwardSlope).rounded(.up))))
    }

    static func finish(runner: Athlete, gunner: Athlete, cover: Athlete, blocker: Athlete?, punter: Athlete,
                       firstGain: Int, roomToSideline: Double, outwardSlope: Double, goal: Int, space: Double,
                       seed: UInt64) -> (yards: Int, chart: Self, coverContact: Int, slope: Double) {
        var draw = RandomSource(seed: seed ^ 0x7c457bd091ef360a)
        var slope = outwardSlope
        var limit = firstGain + yardsToBoundary(room: roomToSideline, outwardSlope: slope, distanceToGoal: goal - firstGain)
        let pace = runner.skills.speed - cover.skills.speed
        let leverage = blocker.map { $0.skills.technique - (cover.skills.awareness * 0.55 + cover.skills.technique * 0.45) } ?? -16
        let crossing = firstGain + draw.integer(12...25) + Int((pace * 0.10 + leverage * 0.12 + space * 0.11).rounded())
        let contact = max(firstGain + 2, crossing)
        let outsideAtContact = roomToSideline - slope * Double(contact - firstGain)
        let roomToTurn = max(1.5, 3.0 + (65 - runner.skills.technique) * 0.035)
        var misses = [(player: gunner, yard: firstGain)]

        func width(at yard: Int) -> Double {
            outwardSlope * Double(min(yard, contact) - firstGain)
                + slope * Double(max(0, yard - contact))
        }
        func finish(at yard: Int, by tackler: Athlete?) -> (Int, Self, Int, Double) {
            var stop = yard
            var finisher = tackler
            var recovered = false
            let speed = RushApproach.topSpeed(runner)
            let balance = runner.skills.technique * 0.45 + runner.skills.power * 0.30 + runner.skills.speed * 0.25
            for (player, miss) in misses where miss + 1 < stop {
                let recovery = TackleRecovery(player, seed: seed, miss: 1)
                let tackle = player.skills.technique * 0.55 + player.skills.power * 0.25 + player.skills.awareness * 0.20
                // The original tackle was lost. From behind, the new wrap is harder to finish.
                guard recovery.wrap < min(0.90, max(0.20, 0.65 + (tackle - balance) * 0.006)) else { continue }
                for target in (miss + 1)..<stop {
                    let distance = hypot(Double(target - miss), width(at: target) - width(at: miss))
                    if recovery.delay + RushApproach.runTime(distance - LooseBall.reach, player) <= distance / speed {
                        stop = target
                        finisher = player
                        recovered = true
                        break
                    }
                }
            }
            return (stop, Self(beatenGunnerID: gunner.id, tacklerID: finisher?.id,
                               recoveredToTackle: recovered ? true : nil), contact, slope)
        }
        if contact < limit {
            let tackle = cover.skills.technique * 0.55 + cover.skills.power * 0.25 + cover.skills.awareness * 0.20
            let balance = runner.skills.technique * 0.45 + runner.skills.power * 0.30 + runner.skills.speed * 0.25
            let closes = 0.75 + (tackle - balance) * 0.006 - leverage * 0.004 - pace * 0.003
            if draw.unit() < min(0.95, max(0.25, closes)) {
                return finish(at: contact, by: cover)
            }
            misses.append((cover, contact))
            // After escaping the cover man, a returner with space can square his shoulders upfield.
            if outsideAtContact > roomToTurn {
                slope *= 0.4
                limit = contact + yardsToBoundary(room: outsideAtContact, outwardSlope: slope, distanceToGoal: goal - contact)
            }
        }
        // The punter has a head start from the kick but needs to take the right angle.
        let lastAngle = contact + max(1, draw.integer(8...23) + Int(((runner.skills.speed - punter.skills.speed) * 0.12).rounded()))
        if lastAngle < limit {
            let arrives = 0.28 + (punter.skills.awareness - runner.skills.technique) * 0.006
                + (punter.skills.speed - runner.skills.speed) * 0.003
            if draw.unit() < min(0.65, max(0.05, arrives)) {
                return finish(at: lastAngle, by: punter)
            }
            misses.append((punter, lastAngle))
            // With the last man beaten, a runner can take the remaining field if he can stay in bounds.
            if outsideAtContact - slope * Double(lastAngle - contact) > roomToTurn { limit = goal }
        }
        return finish(at: limit, by: nil)
    }
}
