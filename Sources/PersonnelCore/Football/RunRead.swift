import Foundation

/// The same runner/linebacker matchup is used to chart college film and resolve pro carries.
struct LinebackerRunFit {
    static let readPerPoint = 0.025, depthPerRead = 0.45, strideYards = 3.6
    static func contactSensitivity(zone: Bool) -> Double { zone ? 0.0015 : 0.0035 }

    let readAdvantage, powerAdvantage: Double
    private let escapePowerAdvantage: Double

    init(runnerAwareness: Double, runnerPower: Double, defender: Skills) {
        self.init(runnerAwareness: runnerAwareness, runnerPower: runnerPower,
                  escapePower: runnerPower, defender: defender)
    }

    init(handoffRunner runner: Athlete, defender: Skills) {
        let power = runner.skills.power
        // A 70-power back keeps the same escape chance. Halve the runner's
        // departure from that chance at the same tackler, lane and fatigue.
        let escapePower = runner.position == .rb ? (power + 70) / 2 : power
        self.init(runnerAwareness: runner.skills.awareness, runnerPower: power,
                  escapePower: escapePower, defender: defender)
    }

    private init(runnerAwareness: Double, runnerPower: Double, escapePower: Double, defender: Skills) {
        let tacklePower = (defender.power + defender.technique) / 2
        readAdvantage = min(0.8, max(-0.8, (runnerAwareness - defender.awareness) * Self.readPerPoint))
        powerAdvantage = runnerPower - tacklePower
        escapePowerAdvantage = escapePower - tacklePower
    }

    func contactDepth(space: Double, stride: Double, timingGain: Double, neutralCarry: Double = 1.8) -> Double {
        0.80 + space * 2.25 + stride * Self.strideYards + readAdvantage * Self.depthPerRead + timingGain - neutralCarry
    }

    /// A glancing wrap can start before a square tackle and take several more
    /// strides to finish. Both distances refer to the same block and approach.
    func carryThroughContact(space: Double, stride: Double, angle: Double, tired: Double) -> (neutral: Double, gained: Double) {
        let momentum = (stride - 0.5) * 0.65 + (space - 0.5) * 0.55
        let travel = 1.8 + (angle - 0.5) * 4.6 + momentum
        return (max(0, travel), max(0, travel + powerAdvantage * 0.024 - tired))
    }

    /// How far a pro back carries the tackler once he is met (#380). Most tackles finish him within a yard or two;
    /// a few let him drive the pile for several more. Same mean travel as the glancing wrap, but the distance is its own
    /// draw rather than a split of a fixed gain between the contact and the finish.
    func carryAfterContact(space: Double, stride: Double, angle: Double, tired: Double) -> Double {
        let momentum = (stride - 0.5) * 0.65 + (space - 0.5) * 0.55
        let typical = max(0.3, 1.8 + momentum)
        return max(0, typical * -log(max(1e-6, 1 - angle)) + powerAdvantage * 0.024 - tired)
    }

    func escapeChance(space: Double, zone: Bool, tired: Double) -> Double {
        chance(0.144 + space * 0.108 + escapePowerAdvantage * Self.contactSensitivity(zone: zone) - tired * 0.06)
    }
}

/// The blocking a back sees on his first read and the choice he makes at the mesh.
public struct RunRead: Codable, Equatable {
    public enum Lane: Int, Codable, CaseIterable {
        case penetration, developing, open

        public var label: String {
            switch self {
            case .penetration: return "Early penetration"
            case .developing: return "Block developing"
            case .open: return "Crease open"
            }
        }

        func pressRate(zone: Bool, patience: Double, awareness: Double) -> Double {
            let recognition = max(0, min(0.26, (awareness - 35) * 0.004))
            return chance(0.15 + patience * 0.65 + (zone ? 0.10 : -0.06)
                          + (self == .developing ? recognition : -recognition))
        }

        // Ordinary gains already include an average back's first read on this block.
        func timingYards(pressed: Bool, zone: Bool) -> Double {
            let swing: Double
            switch self {
            case .penetration: swing = -0.9
            case .developing: swing = 1.55
            case .open: swing = -1.25
            }
            let neutral = pressRate(zone: zone, patience: 0.5, awareness: 65)
            return ((pressed ? 1 : 0) - neutral) * swing
        }
    }
    public let lane: Lane
    public let pressed: Bool
    public struct Contact: Codable, Equatable {
        public let defenderID: Int
        public let escaped: Bool
        /// Official yards from the line at first contact, when the spot was charted.
        public internal(set) var yardsFromLine: Int?
        /// Available only when the front defender actually wins his assigned block.
        struct Block: Codable, Equatable {
            let blockerID, exchangeTenths, contactTenths: Int
            let beatenAtExchange: Bool
        }
        var block: Block?
    }
    public internal(set) var firstContact: Contact?
    /// A receiver delayed an outside corner who had a path to this runner.
    struct ReceiverBlock: Codable, Equatable {
        let receiverID, cornerID: Int
    }
    var receiverBlock: ReceiverBlock?
    var shedReceiverBlock: ReceiverBlock?
    var fitTrack: RunFitArrival.Track?
    public internal(set) var climbingBlock: ClimbingRunBlock?
    var backsideBlock: BacksideRunBlock?
    var openStop: OpenRunStop?
    public var decision: String {
        let action = pressed ? "Pressed the block" : "Got downhill immediately"
        if firstContact?.block?.beatenAtExchange == true { return action + " · Front across at handoff" }
        return action + (fitTrack.map { " · \($0.rawValue)" } ?? "")
    }

    init(space: Double, zone: Bool, back: Athlete, draw: Double) {
        if space < 0.20 { lane = .penetration }
        else if space < (zone ? 0.72 : 0.55) { lane = .developing }
        else { lane = .open }
        pressed = draw < lane.pressRate(zone: zone, patience: back.style.patience, awareness: back.skills.awareness)
    }

    func timingYards(zone: Bool) -> Double { lane.timingYards(pressed: pressed, zone: zone) }
}

extension PlayEvent {
    var carriedTackleAcrossGoal: Bool {
        let wrap = runRead?.firstContact ?? receiverMotion?.firstContact
        return wrap?.yardsFromLine != nil && wrap?.escaped == false
            && kind == .run && scoringTeam == offenseID && points >= 6 && contactFumble == nil
    }
}
