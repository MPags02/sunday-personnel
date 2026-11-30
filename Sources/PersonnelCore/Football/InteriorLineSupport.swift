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

/// An on-time assist on a previously charted matchup. The other pair remains
/// responsible for its gap and does not receive another pass-block or rush opportunity.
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
}
