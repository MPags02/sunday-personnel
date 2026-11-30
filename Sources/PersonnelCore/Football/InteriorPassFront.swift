import Foundation

/// Both tackles rush on the same protection. The third inside lineman has one pair of
/// shoulders: he can stay in his gap or assist one teammate against one named opponent.
struct InteriorPassFront {
    let near: ProtectionDuel
    let far: ProtectionDuel
    let helper: Athlete?
    let helpRusher: Int?
    let helpArrival: Double
    let nearWidth: Double
    let farWidth: Double

    struct Result {
        let first: ProtectionDuel
        let other: ProtectionDuel
        let arrival: Double
        let otherArrival: Double
        let withoutChip: Double
        let assist: InteriorLineAssist?
    }

    /// The ordinary edge and marked interior duels already share a pocket draw, so the
    /// other interior rush uses that same play condition with its own named assignment.
    func resolve(nearTime: Double, farTime: Double, chip: Double, seed: UInt64) -> Result {
        var nearClock = nearTime
        var farClock = farTime
        var assist: InteriorLineAssist?
        if let helper, let helpRusher {
            let target = helpRusher == near.rusher.id ? near : far
            let clock = helpRusher == near.rusher.id ? nearTime : farTime
            // A rusher who has already cleared the first block can pass the helper's shoulder.
            // The final approach to the passer should not count as engagement with either OL.
            let remaining = clock - helpArrival - 0.85
            if remaining > 0 {
                var hands = RandomSource(seed: seed ^ 0xbd9604f377d3f5b3)
                let blocker = helper.skills
                let handSpeed = blocker.technique * 0.45 + blocker.awareness * 0.30 + blocker.power * 0.25
                let resistance = target.rusher.skills.technique * 0.60 + target.rusher.skills.power * 0.40
                let faceReached = hands.unit() < chance(0.68 + (handSpeed - resistance) * 0.009)
                if faceReached {
                    let leverage = min(1.2, max(0.08, (0.26 + 0.68 * hands.unit()) * exp((handSpeed - resistance) * 0.012)))
                    let delay = min(leverage, remaining)
                    if target.rusher.id == near.rusher.id { nearClock += delay } else { farClock += delay }
                    assist = InteriorLineAssist(helperID: helper.id, primaryID: target.blocker.id, rusherID: target.rusher.id,
                                                arrival: helpArrival)
                }
            }
        }
        let unchipped = min(nearClock, farClock)
        // The back or end's scan picked a specific opponent before the rush began.
        nearClock += chip
        return nearClock <= farClock
            ? Result(first: near, other: far, arrival: nearClock, otherArrival: farClock, withoutChip: unchipped, assist: assist)
            : Result(first: far, other: near, arrival: farClock, otherArrival: nearClock, withoutChip: unchipped, assist: assist)
    }
}

struct InteriorLineAssist: Codable, Equatable {
    let helperID, primaryID, rusherID: Int
    let arrival: Double
}

extension Formation {
    func interiorFront(overCenter: Bool, blitzer: Blitz?, staffHelp: Bool, draw: inout RandomSource) -> InteriorPassFront {
        let left = tackle.id == offense[2].id
        let nearGuard = offense[left ? 3 : 5], farGuard = offense[left ? 5 : 3], center = offense[4]
        let nearRusher = defense[left ? 2 : 1], farRusher = defense[left ? 1 : 2]
        let farGuardTookBlitz = blitzer?.blocker?.id == farGuard.id
        let primary = overCenter && !farGuardTookBlitz ? center : nearGuard
        let farBlocker = farGuardTookBlitz ? center : farGuard
        let spare = primary.id == center.id ? nearGuard : center
        let helper = spare.id == farBlocker.id || blitzer?.blocker?.id == spare.id ? nil : spare
        func duel(_ blocker: Athlete, opponent: Athlete, neighbor: Athlete) -> ProtectionDuel {
            let rush = opponent.skills
            return ProtectionDuel(lane: .interior, blocker: blocker, rusher: opponent,
                                  protection: blocker.skills.interiorProtection(alongside: neighbor.skills),
                                  rush: rush.power * 0.48 + rush.technique * 0.42 + rush.speed * 0.10)
        }
        let near = duel(primary, opponent: nearRusher, neighbor: primary.id == center.id ? nearGuard : center)
        let far = duel(farBlocker, opponent: farRusher, neighbor: farBlocker.id == center.id ? farGuard : center)
        let nearWidth = overCenter ? 0.20 + 1.05 * draw.unit() : 1.10 + 1.85 * draw.unit()
        let farWidth = overCenter ? 1.35 + 1.65 * draw.unit() : 0.25 + 2.80 * draw.unit()
        let spareOffset = spare.id == center.id ? 0 : 1.52
        let nearGap = abs(nearWidth - spareOffset), farGap = farWidth + spareOffset
        // A defender lined up across the scanner can occupy him before either guard needs help.
        let recognition = (draw.unit() - 0.5) * max(3, (100 - spare.skills.awareness) * 0.45)
        let nearNeed = near.advantage - nearGap * 4 + (staffHelp ? 5 : 0) + recognition
        let farNeed = far.advantage - farGap * 4
        let toNear = nearNeed >= farNeed
        let selected = toNear ? near : far
        let gap = toNear ? nearGap : farGap, otherGap = toNear ? farGap : nearGap
        let ceiling = min(0.65, max(0.08, 0.10 + 0.16 * otherGap))
        let leaveGap = ceiling + (selected.advantage * 0.007) - max(0, gap - 1.5) * 0.10
                       - (blitzer == nil ? 0 : 0.12) + (staffHelp ? 0.07 : 0)
        let slide = helper != nil && draw.unit() < chance(leaveGap)
        let recognitionTime = max(0.14, 0.37 + (70 - spare.skills.awareness) * 0.005 + (draw.unit() - 0.5) * 0.28)
        let slideSpeed = max(1.5, 2.55 + (spare.skills.speed - 65) * 0.04)
        let step = max(0.10, gap - 0.65) / slideSpeed
        let contact = recognitionTime + step + 0.22 + draw.unit() * 0.26
        return InteriorPassFront(near: near, far: far, helper: helper, helpRusher: slide ? selected.rusher.id : nil,
                                 helpArrival: contact, nearWidth: nearWidth, farWidth: farWidth)
    }
}
