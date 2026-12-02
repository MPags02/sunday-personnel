import Foundation

/// A defender's spot and velocity when the ball is released. Width is measured across
/// the field from the ball and depth downfield from the line. He needs time to react,
/// turn and accelerate before he can close on a spot.
struct ReceptionPursuer {
    let defender: Athlete
    let width, depth: Double
    var lateralSpeed = 0.0, depthSpeed = 0.0
    var fromHigh = false

    /// Moves a landmark measured from the receiver's catch point onto the field.
    func atReceiver(width catchWidth: Double, sign: Double) -> Self {
        Self(defender: defender, width: (catchWidth + width) * sign, depth: depth,
             lateralSpeed: lateralSpeed * sign, depthSpeed: depthSpeed, fromHigh: fromHigh)
    }

    /// How far from the target spot he still is after running toward it for `flight` seconds.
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

/// Underneath defenders who are free to rally to a completed pass, and the receivers
/// who aligned on the offense's left.
struct ReceptionHelpAssignments {
    let pursuers: [ReceptionPursuer]
    let leftReceivers: Set<Int>
    let backID: Int

    /// The receiving run has already fixed the catch, the first tackler and the spot.
    /// The first tackler holds the receiver and drives with him to that same spot. A second
    /// defender is credited only if he can physically reach the receiver before he is down.
    /// The spot, the yards and the first tackler never change.
    func helper(receiver: Athlete, primary: Athlete, geometry: ThrowGeometry, flight: Double, yardsAfterCatch: Int,
                safety: RouteSupport?, alignment: ReceiverAlignment?, shell: Coverage, release: Double, seed: UInt64) -> Int? {
        guard yardsAfterCatch > 0 else { return nil }
        var path = RandomSource(seed: seed ^ 0x7b61d082c61b528f)
        let left = receiver.id == backID ? path.unit() < 0.5 : leftReceivers.contains(receiver.id)
        let sign = left ? -1.0 : 1.0
        let width = geometry.lateralDistance * sign
        var candidates = pursuers
        if let safety {
            candidates.append(FieldCatchPoint.highSupport(safety, alignment: alignment, shell: shell, release: release, seed: seed)
                .atReceiver(width: geometry.lateralDistance, sign: sign))
        }
        guard !candidates.isEmpty else { return nil }
        // The receiver's pace after the catch and how long he stays up once he is held.
        let stride = min(1, Double(yardsAfterCatch) / 5)
        let speed = max(2.0, 3.1 + 2.2 * stride + (receiver.skills.speed - 68) * 0.028 + path.unit() - 0.5)
        let forwardSpeed = speed * (0.30 + 0.58 * stride + 0.24 * path.unit())
        let balance = (receiver.skills.power + receiver.skills.technique - primary.skills.power - primary.skills.technique) / 2
        let duration = max(0.35, min(2.15, 0.65 + 0.90 * path.unit() + balance * 0.009))
        let grip = HeldRunDrive.grip(runner: receiver, tackler: primary, tired: 0)
        let soloTravel = min(Double(yardsAfterCatch), forwardSpeed * grip * duration / 2)
        guard let drive = HeldRunDrive(soloTravel: soloTravel, entrySpeed: forwardSpeed, runner: receiver,
                                       tackler: primary, tired: 0) else { return nil }
        let before = Double(yardsAfterCatch) - soloTravel
        let atContact = flight + before / max(1.0, (forwardSpeed + 1.6) / 2)
        let depth = Double(geometry.airYards) + before
        var earliest: (helper: Int, time: Double)?
        for pursuit in candidates where pursuit.defender.id != primary.id {
            // A defender already at the receiver when he was first held is part of an
            // equal two-man tackle, which this model does not decide.
            guard pursuit.distanceAtArrival(width: width, depth: depth, flight: atContact) > 1.25 else { continue }
            let plant = max(0.08, 0.19 - (pursuit.defender.skills.technique - 65) * 0.002)
            var time = 0.1
            while time < drive.untilDown && time < (earliest?.time ?? .infinity) {
                let spot = depth + drive.traveled(at: time)
                if pursuit.distanceAtArrival(width: width, depth: spot, flight: atContact + time - plant) <= 1 {
                    earliest = (pursuit.defender.id, time)
                    break
                }
                time += 0.05
            }
        }
        return earliest?.helper
    }
}

extension Formation {
    /// Underneath zone defenders without another assignment on this snap. Man coverage
    /// leaves none free. Each one sits in his area at release.
    func receptionHelp(shell: Coverage, duties: CoverageDuties, second: SecondRoute, rushing: Int?,
                       bracket: ReceiverBracket?, seed: UInt64) -> ReceptionHelpAssignments {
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
        return ReceptionHelpAssignments(pursuers: zones, leftReceivers: [offense[7].id, offense[9].id], backID: back.id)
    }
}
