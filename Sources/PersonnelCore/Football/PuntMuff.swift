import Foundation

public struct PuntMuff: Codable, Equatable {
    public enum Finish: String, Codable { case returner, teammate, coverage, sideline }
    public let firstTouch, looseSpot: Int
    public let fairSignal: Bool
    public let finish: Finish
    public let recovererID: Int?
    public let advance: Int
    public var lost: Bool { finish == .coverage }

    static func field(at touch: Int, receiver: Athlete, teammate: Athlete, gunner: Athlete,
                      space: Double, fairSignal: Bool, seed: UInt64) -> Self? {
        var draw = RandomSource(seed: seed ^ 0x473e6da190bc52f8)
        let risk = 0.037 - (receiver.skills.hands - 65) * 0.00068 - (receiver.skills.awareness - 65) * 0.00028 - space * 0.00029
        guard draw.unit() < max(0.006, min(0.10, risk)) else { return nil }
        // The ball reached the ground. A fair-catch signal no longer protects the loose ball.
        let loose = max(0, min(99, touch + draw.integer(-6...3)))
        let reaches = 0.35 + (gunner.skills.awareness - receiver.skills.awareness) * 0.0027
            + (gunner.skills.speed - teammate.skills.speed) * 0.0018 - space * 0.006
        let contest = draw.unit()
        if contest < min(0.62, max(0.14, reaches)) {
            return Self(firstTouch: touch, looseSpot: loose, fairSignal: fairSignal, finish: .coverage, recovererID: gunner.id, advance: 0)
        }
        if draw.unit() < 0.15 {
            return Self(firstTouch: touch, looseSpot: loose, fairSignal: fairSignal, finish: .sideline, recovererID: nil, advance: 0)
        }
        let selfRecovery = draw.unit() < min(0.94, max(0.58, 0.81 + (receiver.skills.awareness - teammate.skills.awareness) * 0.003))
        if !selfRecovery {
            return Self(firstTouch: touch, looseSpot: loose, fairSignal: fairSignal, finish: .teammate, recovererID: teammate.id, advance: 0)
        }
        let room = !fairSignal && loose > 0 && space > 0 && draw.unit() < 0.42
        let advance = room ? min(100 - loose, draw.integer(1...7)) : 0
        return Self(firstTouch: touch, looseSpot: loose, fairSignal: fairSignal, finish: .returner, recovererID: receiver.id, advance: advance)
    }
}

public struct PuntMuffLine: Codable, Equatable {
    public var fumbles = 0, lost = 0, ownRecoveries = 0, opponentRecoveries = 0, recoveryTD = 0
    mutating func add(_ other: Self) {
        fumbles += other.fumbles; lost += other.lost
        ownRecoveries += other.ownRecoveries; opponentRecoveries += other.opponentRecoveries
        recoveryTD += other.recoveryTD
    }
}
