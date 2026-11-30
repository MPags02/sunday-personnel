import Foundation

/// Both tackles set against the ends. An end who loses his initial shoulder must
/// shed the tackle and turn back into the pocket before he can affect a throw.
struct EdgePassFront {
    let near, far: ProtectionDuel

    struct Result {
        let first, other: ProtectionDuel
        let arrival, otherArrival, withoutChip: Double
    }

    func resolve(nearTime: Double, pathDelay: Double, pocketDepth: Double, learning: Double,
                 shared: Double, chip: Double, seed: UInt64) -> Result {
        var draw = RandomSource(seed: seed ^ 0x80fc91ba4827bdc3)
        let nearHasHands = draw.unit() < 0.5
        let widthDifference = min(4, -log(max(0.005, 1 - draw.unit())))
        let lostHands = -log(max(0.001, 1 - draw.unit())) * 0.7
        let nearWidth = 3.65 + 3.25 * near.rusher.style.vertical
        let farWidth = 3.65 + 3.25 * far.rusher.style.vertical + widthDifference
        let farTravel = RushApproach.firstApproach(width: farWidth, depth: pocketDepth,
                                                  rusher: far.rusher, seed: seed ^ 0x614a01af)
        let farSet = Passing.rushArrival(protection: far.protection - learning, rush: far.rush, draw: shared)
            - (far.rusher.style.vertical - 0.5) * 0.40 + pathDelay
        var nearClock = nearTime + (nearHasHands ? 0 : lostHands)
        var farClock = max(farTravel, farSet) + (nearHasHands ? lostHands : 0)
        let counterNear = farClock < nearClock
        let following = counterNear ? near : far
        let width = counterNear ? nearWidth : farWidth
        var counter = RandomSource(seed: seed ^ 0x5b2af6c183742d0b)
        let turn = width + (counter.unit() - 0.5) * 0.45
        let closingSpeed = max(3.5, 4.4 + (following.rusher.skills.speed - 65) * 0.023)
        let turnAndClose = 0.5 + (hypot(turn, pocketDepth) - 1.5 + 0.4) / closingSpeed
        let reengage = (0.12 + 1.6 * sqrt(0.35 * shared + 0.65 * counter.unit()))
            * exp((following.protection - learning - following.rush) * 0.014)
        let direct = RushApproach.firstApproach(width: width, depth: pocketDepth,
                                                rusher: following.rusher, seed: counterNear ? seed : seed ^ 0x614a01af)
        let counterTime = max(direct, turnAndClose + reengage + pathDelay)
        if counterNear { nearClock = counterTime } else { farClock = counterTime }
        let unchipped = min(nearClock, farClock)
        // An end/back retained on the original side cannot chip both ends.
        nearClock += chip
        return nearClock <= farClock
            ? Result(first: near, other: far, arrival: nearClock, otherArrival: farClock, withoutChip: unchipped)
            : Result(first: far, other: near, arrival: farClock, otherArrival: nearClock, withoutChip: unchipped)
    }
}

extension Formation {
    func edgeFront(blitzer: Blitz?) -> EdgePassFront? {
        let nearLeft = tackle.id == offense[2].id
        let otherTackle = offense[nearLeft ? 6 : 2]
        // This protection fanned the tackle to the safety. It supplied no
        // tackle-on-end assignment on that side to grade.
        guard otherTackle.id != blitzer?.blocker?.id else { return nil }
        let other = defense[nearLeft ? 0 : 3]
        return EdgePassFront(near: edgeMatchup, far: edgeDuel(blocker: otherTackle, rusher: other))
    }
}
