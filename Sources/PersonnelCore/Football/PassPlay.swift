import Foundation

extension Athlete {
    var passProtectionHelp: Double {
        let anchor = position == .rb ? 0.32 : 0.46
        return skills.power * anchor + skills.technique * 0.32 + skills.awareness * (0.68 - anchor)
    }
}

public enum PassResult: String, Codable {
    case caught, incomplete, intercepted, sacked, scrambled, thrownAway
}

public enum PassTarget: String, Codable {
    case underneath, downfield, outlet
}

public enum BreakupContact: String, Codable {
    case ball = "At the ball"
    case receiver = "At the catch point"
}

public enum RushLane: String, Codable {
    case edge = "Edge"
    case interior = "Interior"
}

public struct RushAssignment: Codable, Equatable {
    public let blockerID, rusherID: Int
}

public struct ProtectionPickup: Codable, Equatable {
    public let playerID: Int
    public let madeContact, boughtRelease: Bool
    // Expected contact from an average helper facing this rush, measured in hundredths.
    let expectedContact: Int
}

public struct OutletCoverage: Codable, Equatable {
    public let defenderID: Int
    public let open: Bool
    let expectedOpenHundredths: Int
}

public struct PassEvidence: Codable, Equatable {
    public let lookedDeep: Bool
    public let target: PassTarget?
    public let routeTime: Double
    public let pressureTime: Double
    public let actionTime: Double
    public let separated: Bool
    public let pressured: Bool
    public let result: PassResult
    public let yards: Int
    public var catchable: Bool?
    public var drop: Bool?
    public var matchupNote: String?
    public var pickup: ProtectionPickup?
    /// Lane to arrive first, even if the ball was out before either rush.
    public var rushLane: RushLane?
    public var otherRush: RushAssignment?
    public var deepSafetyID: Int?
    public var outletCoverage: OutletCoverage?
    public var breakupByID: Int?
    public var breakupContact: BreakupContact?
    var expectedFirstReadHundredths: Int?

    public var observation: String {
        if pressured {
            switch result {
            case .sacked: return lookedDeep ? "The rush got home while the quarterback waited on the deep route." : "The rush beat the release on the short concept."
            case .scrambled: return "The quarterback escaped the rush and ran."
            case .thrownAway: return "The quarterback recognized pressure and discarded the ball."
            default: return "Pressure forced the quarterback to throw early."
            }
        }
        if target == .outlet { return "Coverage held up downfield. The quarterback came back to the outlet." }
        if target == .downfield { return separated ? "Protection held and the receiver separated downfield." : "The quarterback challenged tight coverage downfield." }
        return separated ? "The receiver won early and gave the quarterback a clean window." : "The defender stayed attached through the short route."
    }
}

struct CoverageDuties {
    var short, deep, outlet: Athlete
    func grade(_ defender: Athlete, in shell: Coverage) -> Double {
        let feet = shell == .press ? 0.38 : 0.23
        return defender.skills.technique * 0.42 + defender.skills.speed * feet + defender.skills.awareness * (0.58 - feet)
    }

    func outletRead(receiver: Athlete, shell: Coverage, learning: Double, seed: UInt64) -> OutletCoverage {
        let route = receiver.skills.speed * 0.30 + receiver.skills.technique * 0.45 + receiver.skills.awareness * 0.25
        let neutral = chance(0.72 + (route - 70) * 0.013)
        let separation = chance(0.72 + (route - grade(outlet, in: shell) + learning) * 0.013)
        var draw = RandomSource(seed: seed ^ 0xa7ad07e180548b9f)
        return OutletCoverage(defenderID: outlet.id, open: draw.unit() < separation,
                              expectedOpenHundredths: Int((neutral * 100).rounded()))
    }
}

public struct PassMatchup {
    public var quarterback, receiver, outlet: Athlete
    public var protection, rush, coverage: Double
    public var attack: Attack
    public var shell: Coverage
    public var yardsToGoal: Int
    public var holdsOutlet: Bool?
    public var cornerAggression = 0.5
    public var edgeWidth = 0.5
    public var verticalReadAdjustment = 0.0
    public var safetyInRunSupport = false
    var interiorRush: (protection: Double, rush: Double)?
    var duties: CoverageDuties?
    var coverageLearning = 0.0

    public init(quarterback: Athlete, receiver: Athlete, outlet: Athlete, protection: Double,
                rush: Double, coverage: Double, attack: Attack, shell: Coverage, yardsToGoal: Int = 100, holdsOutlet: Bool? = nil) {
        self.quarterback = quarterback
        self.receiver = receiver
        self.outlet = outlet
        self.protection = protection
        self.rush = rush
        self.coverage = coverage
        self.attack = attack
        self.shell = shell
        self.yardsToGoal = yardsToGoal
        self.holdsOutlet = holdsOutlet
    }
}

struct RushClocks {
    let edge, inside: Double
    init(edge: Double, inside: Double, leverage: Double) {
        // One alignment gets the shorter path. A common pocket draw keeps both lanes on the same play.
        let lead = (leverage - 0.62) * 3.5
        self.edge = edge + max(0, lead)
        self.inside = inside + max(0, -lead)
    }
}

public enum Passing {
    static func downfieldShare(_ qb: Athlete, attack: Attack, adjustment: Double) -> Double {
        let bias: Double
        switch attack {
        case .quick: bias = -0.08
        case .spread: bias = 0.08
        case .protected: bias = 0.11
        case .zone: bias = -0.05
        }
        return chance(0.04 + qb.style.vertical * 0.40 + bias + adjustment)
    }

    static func routeWindow(_ receiver: Athlete, deep: Bool, timing: Double) -> Double {
        (deep ? 2.52 : 1.37) + timing * 0.72 + (deep ? -0.14 : 0.12) * (receiver.style.vertical - 0.5)
            - (receiver.skills.technique - 65) * 0.006
    }

    static func releaseTime(_ qb: Athlete, window: Double) -> Double {
        window + 0.19 - (qb.skills.awareness - 65) * 0.004
    }

    static func rushArrival(protection: Double, rush: Double, draw: Double) -> Double {
        1.43 + 3.52 * draw + (protection - rush) * 0.036
    }

    static func placement(_ qb: Athlete, deep: Bool, outlet: Bool) -> Double {
        let accuracy = (qb.skills.technique - 65) * 0.006
        let arm = deep ? (qb.skills.power - 65) * 0.006 : 0
        return (outlet ? 0.84 : (deep ? 0.43 : 0.64)) + accuracy + arm
    }

    /// Each opportunity reserves its draws up front so paired matchups face the same luck.
    public static func resolve(_ matchup: PassMatchup, seed: UInt64) -> PassEvidence {
        var random = RandomSource(seed: seed)
        let preference = random.unit()
        let protectionDraw = random.unit()
        let timingDraw = random.unit()
        let separationDraw = random.unit()
        let pressureRead = random.unit()
        let escape = random.unit()
        let force = random.unit()
        let ball = random.unit()
        let turnover = random.unit()
        let gain = random.unit()
        let catchDraw = random.unit()
        let qb = matchup.quarterback
        let receiver = matchup.receiver
        let maxProtect = matchup.holdsOutlet ?? (matchup.attack == .protected)
        let deep = matchup.yardsToGoal >= 12 && preference < downfieldShare(qb, attack: matchup.attack, adjustment: matchup.verticalReadAdjustment)
        let congestion = max(0, Double(20 - matchup.yardsToGoal) / 20)
        let receiverVertical = receiver.style.vertical - 0.5
        let assigned = deep ? matchup.duties?.deep : matchup.duties?.short
        let cornerGamble = (assigned?.style.risk ?? matchup.cornerAggression) - 0.5
        let cover: Double
        if deep, let duties = matchup.duties { cover = duties.grade(duties.deep, in: matchup.shell) - matchup.coverageLearning }
        else { cover = matchup.coverage }
        let window = routeWindow(receiver, deep: deep, timing: timingDraw)
        let plannedRelease = releaseTime(qb, window: window)
        let blitz = matchup.shell == .press
        var pickup = RandomSource(seed: seed ^ 0xb4c90ea74d2f1361)
        let matchupEdge = matchup.outlet.passProtectionHelp - matchup.rush - (blitz ? 4 : 0)
        let contacted = maxProtect && pickup.unit() < chance(0.76 + matchupEdge * 0.009)
        let helpTime = contacted ? min(0.95, max(0.12, 0.56 + matchupEdge * 0.013)) : 0
        let edgeTime = rushArrival(protection: matchup.protection, rush: matchup.rush, draw: protectionDraw)
            - (blitz ? 0.33 : 0) - (matchup.edgeWidth - 0.5) * 0.40
        var edge = edgeTime
        var inside = Double.infinity
        if let lane = matchup.interiorRush {
            var leverage = RandomSource(seed: seed ^ 0x812405a45b17892b)
            let insideTime = rushArrival(protection: lane.protection, rush: lane.rush, draw: protectionDraw) - (blitz ? 0.33 : 0)
            let clocks = RushClocks(edge: edgeTime, inside: insideTime, leverage: leverage.unit())
            edge = clocks.edge
            inside = clocks.inside
        }
        let interiorFirst = inside < edge + helpTime
        let pressure = max(0.65, min(inside, edge + helpTime))
        let neutralSeparation = 0.65 + (receiver.skills.technique - 70) * 0.009
            + (receiver.skills.speed - 65) * (deep ? 0.009 : 0.003)
            + (deep && matchup.shell == .quarters ? -0.17 : 0) - congestion * 0.21
            + receiverVertical * (deep ? 0.16 : -0.11)
        let baseSeparation = neutralSeparation + (70 - cover) * 0.009
            + cornerGamble * (deep ? (matchup.shell == .quarters ? 0.06 : 0.23) : -0.18)
        let safetyStep = deep && matchup.safetyInRunSupport ? 0.14 : 0.0
        let separation = chance(baseSeparation + safetyStep)
        let open = separationDraw < separation
        let pressured = pressure <= plannedRelease
        var actionTime = plannedRelease
        var target: PassTarget? = deep ? .downfield : .underneath
        var outletChart: OutletCoverage?
        func outcome(_ result: PassResult, _ yards: Int) -> PassEvidence {
            var play = PassEvidence(lookedDeep: deep, target: target, routeTime: window, pressureTime: pressure,
                         actionTime: actionTime, separated: open, pressured: pressured, result: result, yards: yards)
            if matchup.interiorRush != nil { play.rushLane = interiorFirst ? .interior : .edge }
            if deep && assigned?.position == .s { play.deepSafetyID = assigned?.id }
            play.outletCoverage = outletChart
            if assigned != nil {
                play.expectedFirstReadHundredths = window <= actionTime ? Int((chance(neutralSeparation + safetyStep) * 100).rounded()) : 0
            }
            if maxProtect {
                let neutral = chance(0.76 + (70 - matchup.rush - (blitz ? 4 : 0)) * 0.009)
                play.pickup = ProtectionPickup(playerID: matchup.outlet.id, madeContact: contacted,
                                               boughtRelease: contacted && !pressured && max(0.65, min(inside, edge)) <= plannedRelease,
                                               expectedContact: Int((neutral * 100).rounded()))
            }
            let defender: String
            switch assigned?.position {
            case .s: defender = "safety"
            case .lb: defender = "linebacker"
            default: defender = "corner"
            }
            if deep && matchup.safetyInRunSupport && open && separationDraw >= chance(baseSeparation) {
                play.matchupNote = "The first downfield read opened behind the safety who stepped toward the run."
            } else if cornerGamble > 0.27 && deep && open && matchup.shell != .quarters {
                play.matchupNote = "The \(defender) drove on the early break and lost leverage on the vertical route."
            } else if cornerGamble > 0.27 && !deep && !open {
                play.matchupNote = "The \(defender) drove downhill and closed the early window."
            } else if result == .scrambled && !interiorFirst && matchup.edgeWidth > 0.72 {
                play.matchupNote = "The wide rush left an escape lane inside."
            }
            return play
        }

        if pressured {
            actionTime = pressure
            let recognition = chance(0.56 + (qb.skills.awareness - 65) * 0.013
                - (qb.style.patience - 0.5) * 0.22 - (matchup.shell == .disguise ? 0.09 : 0))
            if pressureRead < recognition {
                if !maxProtect && pressure >= 1.35 {
                    target = .outlet
                } else {
                    target = nil
                    return outcome(.thrownAway, 0)
                }
            } else if escape < chance(0.12 + (qb.skills.speed - 60) * 0.012 + (interiorFirst ? 0 : matchup.edgeWidth - 0.5) * 0.22) {
                target = nil
                return outcome(.scrambled, 1 + Int(gain * 10))
            } else if force < qb.style.risk * 0.45 && pressure >= window {
                target = deep ? .downfield : .underneath
            } else {
                target = nil
                return outcome(.sacked, -3 - Int(gain * 7))
            }
        } else if deep && !open && !maxProtect && force > qb.style.risk {
            target = .outlet
        }

        let outlet = target == .outlet
        let longThrow = target == .downfield
        let catcher = outlet ? matchup.outlet : receiver
        var catchWindow = open
        var windowEffect = outlet ? 0 : (open ? 0.14 : -0.21)
        if outlet, let duties = matchup.duties {
            let chart = duties.outletRead(receiver: catcher, shell: matchup.shell, learning: matchup.coverageLearning, seed: seed)
            outletChart = chart
            catchWindow = chart.open
            windowEffect = catchWindow ? 0.035 : -0.14
        }
        let base = placement(qb, deep: longThrow, outlet: outlet)
        let penalty = (pressured ? 0.14 : 0) + congestion * 0.09
        let completion = chance(base + windowEffect - (pressured ? 0.14 : 0) - congestion * 0.09)
        if ball >= completion {
            let interception = chance(0.04 + (catchWindow || (outlet && matchup.duties == nil) ? 0 : 0.065) + (pressured ? 0.04 : 0)
                + (longThrow ? 0.025 : 0) + (qb.style.risk - 0.5) * 0.05)
            var miss = outcome(turnover < interception ? .intercepted : .incomplete, 0)
            miss.catchable = false
            // Only a reachable, otherwise catchable throw can become a breakup. A tight
            // window can also force a miss without the defender contacting ball or receiver.
            let openWindow = chance(base + (outlet ? 0.035 : 0.14) - penalty)
            let openDropRate = max(0.008, 0.046 - (catcher.skills.hands - 65) * 0.0022)
            if miss.result == .incomplete && !catchWindow && ball < openWindow && catchDraw >= openDropRate,
               let defender = outlet ? matchup.duties?.outlet : assigned {
                var contest = RandomSource(seed: seed ^ 0x991c4d158fba20e7)
                let reach = chance(0.62 + (defender.skills.technique - catcher.skills.technique) * 0.008
                                   + (defender.skills.awareness - 65) * 0.003)
                if contest.unit() < reach {
                    miss.breakupByID = defender.id
                    miss.breakupContact = contest.unit() < chance(0.58 + (defender.skills.hands - 65) * 0.006) ? .ball : .receiver
                }
            }
            return miss
        }
        let dropRate = max(0.008, 0.046 - (catcher.skills.hands - 65) * 0.0022 + (!open && !outlet ? 0.025 : 0))
        if catchDraw < dropRate {
            var dropped = outcome(.incomplete, 0)
            dropped.catchable = true
            dropped.drop = true
            return dropped
        }
        let burst = catchWindow && gain > 0.87 ? Int(max(0, catcher.skills.speed - 43) * 0.33) : 0
        let yards = (outlet ? Int(gain * 8) : (longThrow ? 13 + Int(gain * 20) : 2 + Int(gain * 12))) + burst
        var reception = outcome(.caught, min(yards, matchup.yardsToGoal))
        reception.catchable = true
        return reception
    }
}
