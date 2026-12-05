import Foundation

struct InteriorLineSupport {
    let primary: ProtectionDuel
    let helper, oppositeGuard, oppositeRusher: Athlete
    let primaryContact, helpArrival: Double

    /// The first block lasts for the same engagement interval used by this rush.
    /// A helper arriving after the defender has cleared that block cannot repair it.
    func engage(duration: Double, seed: UInt64) -> (fact: InteriorSupportContact, delay: Double)? {
        let cleared = primaryContact + duration
        // A lineman who arrives first can steady the opponent. A joint block
        // begins only when the assigned blocker and his teammate are both there.
        let jointContact = max(primaryContact, helpArrival)
        guard jointContact < cleared else { return nil }
        var hands = RandomSource(seed: seed ^ 0xbd9604f377d3f5b3)
        let player = helper.skills
        let handSpeed = player.technique * 0.45 + player.awareness * 0.30 + player.power * 0.25
        let resistance = primary.rusher.skills.technique * 0.60 + primary.rusher.skills.power * 0.40
        guard hands.unit() < chance(0.68 + (handSpeed - resistance) * 0.009) else { return nil }
        let control = (0.26 + 0.68 * hands.unit()) * exp((handSpeed - resistance) * 0.012)
        let delay = min(cleared - jointContact, min(1.2, max(0.08, control)))
        return (InteriorSupportContact(helperID: helper.id, blockerID: primary.blocker.id, rusherID: primary.rusher.id,
            oppositeGuardID: oppositeGuard.id, oppositeRusherID: oppositeRusher.id, arrival: jointContact), delay)
    }
}

/// An on-time assist on a charted matchup. Each primary pair keeps its own pass-block and rush opportunity.
struct InteriorSupportContact: Codable, Equatable {
    let helperID, blockerID, rusherID, oppositeGuardID, oppositeRusherID: Int
    let arrival: Double
}

extension Formation {
    func lineSupport(for primary: ProtectionDuel, blitz: Blitz?, staffInside: Bool,
                     draw: inout RandomSource) -> InteriorLineSupport? {
        let nearLeft = tackle.id == offense[2].id
        let nearGuard = offense[nearLeft ? 3 : 5], oppositeGuard = offense[nearLeft ? 5 : 3], center = offense[4]
        let oppositeRusher = defense[nearLeft ? 1 : 2]
        let overCenter = primary.blocker.id == center.id
        let spare = overCenter ? nearGuard : center
        // If the far guard has already taken the linebacker, the third inside
        // lineman is needed for the other tackle. A free gap blitzer also occupies the scan.
        guard blitz?.blocker?.id != oppositeGuard.id, blitz?.blocker?.id != spare.id else { return nil }
        if let blitz, blitz.blocker == nil, blitz.lane == .interior { return nil }

        let nearWidth = overCenter ? 0.20 + 1.05 * draw.unit() : 1.10 + 1.85 * draw.unit()
        let farWidth = overCenter ? 1.35 + 1.65 * draw.unit() : 0.25 + 2.80 * draw.unit()
        let spareWidth = overCenter ? 1.52 : 0.0
        let otherGap = farWidth + spareWidth, nearGap = abs(nearWidth - spareWidth)
        let farSteps = max(0, abs(1.52 - farWidth) - 0.55)
        let farSet = 0.26 + farSteps / max(1.6, 2.65 + (oppositeGuard.skills.speed - 65) * 0.035)
            + (70 - oppositeGuard.skills.awareness) * 0.002
        let split = 0.25 + otherGap / max(2.0, 4.3 + (oppositeRusher.skills.speed - 65) * 0.025)
            + (draw.unit() - 0.5) * 0.24
        guard farSet <= split else { return nil }
        // The spare lineman can stay square to the other gap or work toward
        // this opponent. The caller, the strength of the set and his distance matter.
        let scan = 0.31 + min(0.22, (otherGap - 1.0) * 0.10) - max(0, nearGap - 1.0) * 0.12
            + primary.advantage * 0.007 + (staffInside ? 0.09 : 0)
            - (blitz == nil ? 0 : 0.12)
        guard draw.unit() < chance(scan) else { return nil }
        let primaryWidth = overCenter ? 0.0 : 1.52
        let first = 0.25 + max(0, abs(nearWidth - primaryWidth) - 0.55) / 3.2 + draw.unit() * 0.18
        let recognition = max(0.14, 0.37 + (70 - spare.skills.awareness) * 0.005 + (draw.unit() - 0.5) * 0.28)
        let step = max(0.10, nearGap - 0.65) / max(1.5, 2.55 + (spare.skills.speed - 65) * 0.04)
        let arrive = recognition + step + 0.22 + draw.unit() * 0.26
        return InteriorLineSupport(primary: primary, helper: spare, oppositeGuard: oppositeGuard,
                                   oppositeRusher: oppositeRusher, primaryContact: first, helpArrival: arrive)
    }
    /// The spare may cross the formation while both interior assignments still have their own blocker.
    func farLineSupport(for far: ProtectionDuel, near: ProtectionDuel, blitz: Blitz?, staffInside: Bool,
                        draw: inout RandomSource) -> InteriorLineSupport? {
        let nearLeft = tackle.id == offense[2].id
        let nearGuard = offense[nearLeft ? 3 : 5], farGuard = offense[nearLeft ? 5 : 3], center = offense[4]
        let overCenter = near.blocker.id == center.id
        let spare = overCenter ? nearGuard : center
        guard far.blocker.id == farGuard.id, blitz?.blocker?.id != spare.id else { return nil }
        if let blitz, blitz.blocker == nil, blitz.lane == .interior { return nil }

        let farWidth = 1.75
        let nearWidth = overCenter ? 1.10 : 1.75
        let spareWidth = overCenter ? 1.52 : 0.0
        let nearGap = abs(nearWidth - spareWidth), farGap = farWidth + spareWidth
        let nearBlockWidth = overCenter ? 0.0 : 1.52
        let nearSteps = max(0, abs(nearBlockWidth - nearWidth) - 0.55)
        let nearSet = 0.26 + nearSteps / max(1.6, 2.65 + (near.blocker.skills.speed - 65) * 0.035)
            + (70 - near.blocker.skills.awareness) * 0.002
        let split = 0.25 + nearGap / max(2.0, 4.3 + (near.rusher.skills.speed - 65) * 0.025)
            + (draw.unit() - 0.5) * 0.24
        guard nearSet <= split else { return nil }
        let scan = 0.31 + min(0.22, (nearGap - 1.0) * 0.10) - max(0, farGap - 1.0) * 0.12
            + far.advantage * 0.007 + (staffInside ? 0.09 : 0) - (blitz == nil ? 0 : 0.12)
        guard draw.unit() < chance(scan) else { return nil }
        let contact = 0.25 + max(0, abs(farWidth - 1.52) - 0.55) / 3.2 + draw.unit() * 0.18
        let recognition = max(0.14, 0.37 + (70 - spare.skills.awareness) * 0.005 + (draw.unit() - 0.5) * 0.28)
        let step = max(0.10, farGap - 0.65) / max(1.5, 2.55 + (spare.skills.speed - 65) * 0.04)
        let arrival = recognition + step + 0.22 + draw.unit() * 0.26
        return InteriorLineSupport(primary: far, helper: spare, oppositeGuard: near.blocker,
                                   oppositeRusher: near.rusher, primaryContact: contact, helpArrival: arrival)
    }

    /// With the inside rusher over the center, the near guard is the free man. When the protection does not keep
    /// him inside (the staff's inside call, a back chipping the edge, a blitzer he must take or a free gap blitz),
    /// the help goes one way: he slides out to the near tackle. He meets the edge rusher at the tackle's set, on
    /// the same timing rules as the inside help, and only a block still holding when he arrives can be helped.
    func edgeSupport(for edge: ProtectionDuel, inside primary: ProtectionDuel, blitz: Blitz?, staffInside: Bool,
                     backOnEdge: Bool, draw: inout RandomSource) -> InteriorLineSupport? {
        let nearLeft = tackle.id == offense[2].id
        let nearGuard = offense[nearLeft ? 3 : 5], center = offense[4]
        guard primary.blocker.id == center.id, !staffInside, !backOnEdge else { return nil }
        guard blitz?.blocker?.id != nearGuard.id else { return nil }
        if let blitz, blitz.blocker == nil, blitz.lane == .interior { return nil }
        // Slots one guard-width apart: the guard at 1.52 yards from the ball, the tackle at twice that.
        let guardWidth = 1.52, tackleWidth = 2 * guardWidth
        let rusherWidth = 3.65 + 3.25 * edge.rusher.style.vertical
        let first = 0.25 + max(0, abs(rusherWidth - tackleWidth) - 0.55) / 3.2 + draw.unit() * 0.18
        let recognition = max(0.14, 0.37 + (70 - nearGuard.skills.awareness) * 0.005 + (draw.unit() - 0.5) * 0.28)
        let step = max(0.10, tackleWidth - guardWidth - 0.65) / max(1.5, 2.55 + (nearGuard.skills.speed - 65) * 0.04)
        let arrive = recognition + step + 0.22 + draw.unit() * 0.26
        return InteriorLineSupport(primary: edge, helper: nearGuard, oppositeGuard: center, oppositeRusher: primary.rusher,
                                   primaryContact: first, helpArrival: arrive)
    }
}
