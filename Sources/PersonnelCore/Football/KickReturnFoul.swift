import Foundation

/// An accepted foul on a kick return. The spots use the receiving team's goal line.
public struct KickReturnFoul: Codable, Equatable {
    public enum Kind: String, Codable {
        case holding, blockInBack, faceMask, unnecessaryRoughness

        var receivingTeamFouled: Bool { self == .holding || self == .blockInBack }

        var call: String {
            switch self {
            case .holding: return "Holding"
            case .blockInBack: return "Illegal block in the back"
            case .faceMask: return "Face mask"
            case .unnecessaryRoughness: return "Unnecessary roughness"
            }
        }
    }

    public let kind: Kind
    public let offenderID, foulSpot, enforcedSpot: Int

    init(kind: Kind, offenderID: Int, foulSpot: Int, returnEnd: Int) {
        self.kind = kind
        self.offenderID = offenderID
        self.foulSpot = foulSpot
        if kind.receivingTeamFouled {
            let base = min(foulSpot, returnEnd)
            enforcedSpot = max(1, base - min(10, base / 2))
        } else {
            enforcedSpot = returnEnd + min(15, (100 - returnEnd) / 2)
        }
    }

    func creditedYards(from start: Int, yards: Int) -> Int {
        kind.receivingTeamFouled ? min(yards, foulSpot - start) : yards
    }

    static func onReturn(from start: Int, yards: Int, blocker: Athlete?, pursuer: Athlete,
                         tackler: Athlete?, seed: UInt64) -> Self? {
        guard yards >= 3 else { return nil }
        var draw = RandomSource(seed: seed ^ 0x47daf6b18b53e92c)
        let end = start + yards
        let call = draw.unit()
        if let blocker, end >= 3 {
            let cover = 0.45 * pursuer.skills.speed + 0.35 * pursuer.skills.technique + 0.20 * pursuer.skills.power
            let block = 0.30 * blocker.skills.speed + 0.50 * blocker.skills.technique + 0.20 * blocker.skills.power
            // A blocker who has lost leverage is more likely to grab or push from behind.
            let blockingFoul = min(0.11, max(0.014, 0.049 + (cover - block) * 0.002))
            if call < blockingFoul {
                let kind: Kind = draw.unit() < 0.78 ? .holding : .blockInBack
                let mark = max(1, start + Int(Double(yards) * (0.20 + draw.unit() * 0.38)))
                return Self(kind: kind, offenderID: blocker.id, foulSpot: mark, returnEnd: end)
            }
        }
        if let tackler, end < 100, call >= 0.97 {
            let unsafeTackle = min(0.030, max(0.007, 0.019 + (65 - tackler.skills.technique) * 0.0004))
            if call > 1 - unsafeTackle {
                let kind: Kind = draw.unit() < 0.55 ? .faceMask : .unnecessaryRoughness
                return Self(kind: kind, offenderID: tackler.id, foulSpot: end, returnEnd: end)
            }
        }
        return nil
    }

    static func onFreeKickReturn(from start: Int, yards: Int, returning: [Athlete],
                                 coverage: [Athlete], seed: UInt64) -> Self? {
        // The deep pair fields the kick. Use a matched setup-lane block against a member of the cover unit.
        var alignment = RandomSource(seed: seed ^ 0xefd6253109b4787c)
        let lane = alignment.integer(2...10)
        let pursuer = coverage[lane]
        let tackler = start + yards < 100 ? pursuer : nil
        return onReturn(from: start, yards: yards, blocker: returning[lane], pursuer: pursuer,
                        tackler: tackler, seed: seed)
    }
}
