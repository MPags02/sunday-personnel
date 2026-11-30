import Foundation

/// A defender has a landmark and velocity at release. He needs time to react,
/// change direction and accelerate toward the receiver.
struct ReceptionPursuer {
    let defender: Athlete
    let width, depth: Double
    var lateralSpeed = 0.0, depthSpeed = 0.0
    var fromHigh = false

    func atReceiver(width catchWidth: Double, sign: Double) -> Self {
        Self(defender: defender, width: (catchWidth + width) * sign, depth: depth,
             lateralSpeed: lateralSpeed * sign, depthSpeed: depthSpeed, fromHigh: fromHigh)
    }

    func distanceAtArrival(width targetWidth: Double, depth targetDepth: Double, flight: Double) -> Double {
        let across = targetWidth - width, ahead = targetDepth - depth
        let gap = hypot(across, ahead)
        let toward = (depthSpeed * ahead + lateralSpeed * across) / max(0.1, gap)
        let reaction = fromHigh ? max(0.14, 0.29 - (defender.skills.awareness - 68) * 0.004)
                                : max(0.13, 0.29 - (defender.skills.awareness - 65) * 0.004)
        let driving = max(0, flight - reaction)
        let acceleration = fromHigh ? 5.2 + (defender.skills.speed - 68) * 0.030 : 5.0 + (defender.skills.speed - 65) * 0.037
        let topSpeed = fromHigh ? 7.7 + (defender.skills.speed - 68) * 0.045 : 8.4 + (defender.skills.speed - 65) * 0.035
        let accelerating = min(driving, max(0, topSpeed - toward) / acceleration)
        let closed = toward * (flight - driving + accelerating) + 0.5 * acceleration * accelerating * accelerating
            + topSpeed * (driving - accelerating)
        return max(fromHigh ? 0.35 : 0.2, gap - closed)
    }
}
struct ReceptionPursuitAssignments {
    let pursuers: [ReceptionPursuer]
    let leftReceivers: Set<Int>
    let backID: Int

    /// The receiving run supplies the held defender and his unassisted spot. The
    /// runner decelerates through his grip on the way to that spot. Help must
    /// physically join while the receiver is still advancing and shorten the stop.
    func finish(receiver: Athlete, primary: Athlete, geometry: ThrowGeometry, flight: Double,
                soloYards: Int, safety: ReceptionPursuer? = nil, leftScreen: Bool? = nil, seed: UInt64) -> (yards: Int, helper: Int)? {
        guard soloYards > 0, safety != nil || !pursuers.isEmpty else { return nil }
        var path = RandomSource(seed: seed ^ 0x7b61d082c61b528f)
        let left = leftScreen ?? (receiver.id == backID ? path.unit() < 0.5 : leftReceivers.contains(receiver.id))
        let width = geometry.lateralDistance * (left ? -1 : 1)
        let stride = min(1, Double(soloYards) / 5)
        let speed = max(2.0, 3.1 + 2.2 * stride + (receiver.skills.speed - 68) * 0.028 + path.unit() - 0.5)
        let forwardSpeed = speed * (0.30 + 0.58 * stride + 0.24 * path.unit())
        let balance = (receiver.skills.power + receiver.skills.technique - primary.skills.power - primary.skills.technique) / 2
        let duration = max(0.35, min(2.15, 0.65 + 0.90 * path.unit() + balance * 0.009))
        let grip = HeldRunDrive.grip(runner: receiver, tackler: primary, tired: 0)
        let soloTravel = min(Double(soloYards), forwardSpeed * grip * duration / 2)
        guard let drive = HeldRunDrive(soloTravel: soloTravel, entrySpeed: forwardSpeed, runner: receiver, tackler: primary, tired: 0) else { return nil }
        let before = Double(soloYards) - soloTravel
        let atContact = flight + before / max(1.0, (forwardSpeed + 1.6) / 2)
        let depth = Double(geometry.airYards) + before
        var earliest: (helper: Int, travel: Double, time: Double)?
        let candidates = safety.map { pursuers + [$0] } ?? pursuers
        for pursuit in candidates where pursuit.defender.id != primary.id {
            guard pursuit.distanceAtArrival(width: width, depth: depth, flight: atContact) > 1.25 else { continue }
            let plant = max(0.08, 0.19 - (pursuit.defender.skills.technique - 65) * 0.002)
            var time = 0.1
            while time < drive.untilDown && time < (earliest?.time ?? .infinity) {
                let spot = depth + drive.traveled(at: time)
                if pursuit.distanceAtArrival(width: width, depth: spot, flight: atContact + time - plant) <= 1 {
                    let ahead = pursuit.depth - depth, across = abs(pursuit.width - width)
                    let leverage = min(1, max(0, (ahead + across) / max(1, hypot(ahead, across))))
                    if let travel = drive.stopped(at: time, by: pursuit.defender, leverage: leverage) {
                        earliest = (pursuit.defender.id, travel, time)
                    }
                    break
                }
                time += 0.05
            }
        }
        return earliest.map { (Int((before + $0.travel).rounded()), $0.helper) }
    }
}

extension Formation {
    func receptionPursuit(shell: Coverage, duties: CoverageDuties, second: SecondRoute,
                            rushing: Int?, bracket: ReceiverBracket?, seed: UInt64) -> ReceptionPursuitAssignments {

        var locations = RandomSource(seed: seed ^ 0x1949ffda59ca7267)
        var zones = [ReceptionPursuer]()
        for slot in 4...6 where shell != .press {
            let player = defense[slot]
            guard player.id != rushing, player.id != bracket?.safety.id, player.id != duties.rotatingID,
                  player.id != second.defender.id, player.id != duties.short.id,
                  player.id != duties.deep.id, player.id != duties.outlet.id else { continue }
            // The outside hook widens inside the numbers. The middle hook stays
            // between the hashes. He can rally to a thrown ball from that area.
            let inside = slot == 6 && !personnel.nickel
            let offset = inside ? (locations.unit() - 0.5) * 6.0 : (3.0 + locations.unit() * 5.0) * (slot == 4 ? -1 : 1)
            let depth = (inside ? 4.0 : 3.0) + locations.unit() * (shell == .quarters ? 4.5 : 3.5)
            zones.append(ReceptionPursuer(defender: player, width: offset, depth: depth))
        }
        return ReceptionPursuitAssignments(pursuers: zones, leftReceivers: [offense[7].id, offense[9].id], backID: back.id)
    }
}
