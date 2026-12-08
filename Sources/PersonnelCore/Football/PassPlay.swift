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

public enum BackReadAlignment: String, Codable {
    case backfield = "Backfield"
    case slot = "Slot"

    var verticalFrequency: Double { self == .backfield ? 0.30 : 0.85 }
}

public enum BreakupContact: String, Codable {
    case ball = "At the ball"
    case receiver = "At the catch point"
    case line = "At the line"
}

enum MissedThrowBreakup: String, Codable {
    case trackedMarker = "Marker tracked the throw"
    case supportingSafety = "Safety closed on the throw"
}

public enum CatchLeverage: String, Codable {
    case trailing = "defender trailing"
    case alongside = "defender alongside"
    case inFront = "defender in front"
}

public enum RushLane: String, Codable {
    case edge = "Edge"
    case interior = "Interior"
}

public enum PressureResponse: String, Codable {
    case quickRelease = "Quicker throw with an outlet"
    case protectInside = "Help inside"
    case protectEdge = "Help on the edge"

    var insideHelpBias: Double {
        switch self {
        case .protectInside: return 18
        case .protectEdge: return -18
        case .quickRelease: return 0
        }
    }
}

extension Formation {
    func protectionResponse(to pressures: [PlayEvent], scheme: Attack) -> PressureResponse {
        guard personnel.emptyBackfield != true, scheme == .protected || scheme == .spread else {
            return .quickRelease
        }
        let interior = interiorMatchup(overCenter: false).rusher
        var losses = [Int: Int]()
        for play in pressures {
            guard let pass = play.pass, let rusher = play.rusherID,
                  pass.blitz?.arrivedFirst != true, play.pickupOpponentID != rusher else { continue }
            let release = play.passerID == passer.id ? Passing.releaseTime(passer, window: pass.routeTime) : pass.routeTime
            if pass.pressureTime <= release || pass.sackTiming == .beforeFirstRelease {
                losses[rusher, default: 0] += 1
            }
        }
        if losses[interior.id, default: 0] >= 2 && back.position == .rb && back.id != target.id { return .protectInside }
        if losses[edge.id, default: 0] >= 2 { return .protectEdge }
        return .quickRelease
    }
}

/// What a passer did after he recognized the first rusher. Older tape did not chart it.
public enum PressureAction: String, Codable {
    /// Got rid of the ball to his outlet or away.
    case discard
    /// Was wrapped up while setting his feet to get rid of it.
    case caughtDiscarding
}

public struct RushAssignment: Codable, Equatable {
    public let blockerID, rusherID: Int
}

public struct ProtectionPickup: Codable, Equatable {
    public let playerID: Int
    public let madeContact, boughtRelease: Bool
    // Expected contact from an average helper facing this rush, measured in hundredths.
    let expectedContact: Int
    var opponentID: Int?
    var lane: RushLane?

    static func contactChance(advantage: Double) -> Double { chance(0.76 + advantage * 0.009) }
}

public struct OutletCoverage: Codable, Equatable {
    public let defenderID: Int
    public let open: Bool
    let expectedOpenHundredths: Int
}

public struct SecondRead: Codable, Equatable {
    public let receiverID, defenderID: Int
    public let deep: Bool
    public let readyTime: Double
    /// Nil when the rush interrupted the progression before the QB could see this window.
    public let open: Bool?
    let expectedOpenHundredths: Int
    public fileprivate(set) var targeted = false
    public var verticalPattern: VerticalPattern?
}

struct SecondRoute {
    let receiver, defender: Athlete
    let deep: Bool
}

public struct PassEvidence: Codable, Equatable {
    public let lookedDeep: Bool
    public let target: PassTarget?
    public let routeTime: Double
    public let pressureTime: Double
    public let actionTime: Double
    /// The QB stops reading at the threat. On a sack the action clock records the first contact; on a discard
    /// after he recognized the rusher, the release.
    var decisionTime: Double {
        result == .sacked || result == .scrambled || pressureAction != nil ? min(pressureTime, actionTime) : actionTime
    }
    public let separated: Bool
    public let pressured: Bool
    public let result: PassResult
    public let yards: Int
    /// Distance from scrimmage to the intended target, before any run after the catch.
    public var targetAirYards: Int?
    /// Earlier tape capped the measured depth at the goal line.
    public var chartedEndZoneDepth: Bool?
    /// A designed first read for the back. Older tape does not record his alignment.
    public var backReadAlignment: BackReadAlignment?
    public var firstVerticalPattern: VerticalPattern?
    public var firstBreakAtMarker: Int?
    public var screen: ScreenKind?
    /// The first read converted to a sight adjustment against a free rusher (#28). Older tape does not record it.
    public var hotAnswer: Bool?
    public var screenBlock: ScreenBlock?
    /// A front defender retraced the released lineman and made the first stop. Older tape lacks it.
    public var screenRecovery: ScreenRecovery?
    public var catchPursuit: CatchPursuit?
    /// The assigned marker's position when the receiver secured the ball. Earlier tape did not chart it.
    public var catchLeverage: CatchLeverage?
    public var sackFinish: SackFinish?
    /// Yards behind the line where the sacked passer was stopped, after his movement in the pocket. Older tape did not chart it.
    public var sackDepth: Double?
    public var releasedUnderPressure: Bool?
    public var pressureAction: PressureAction?
    public var scrambleLane: RushLane?
    public var scrambleTacklerID: Int?
    /// The high safety reaching the scrambling quarterback, apart from who finished the run. Older tape did not chart it.
    public var scrambleArrival: ScrambleArrival?
    /// Earlier gamebooks did not chart a scramble slide.
    public var scrambleSlide: Bool?
    /// The QB completed his progression and chose an open lane before the rush arrived.
    public var cleanPocketRunDepth: Double?
    public var ranFromCleanPocket: Bool { cleanPocketRunDepth != nil }
    public var catchable: Bool?
    public var drop: Bool?
    public var matchupNote: String?
    public var pickup: ProtectionPickup?
    /// Lane to arrive first, even if the ball was out before either rush.
    public var rushLane: RushLane?
    public var sackTiming: SackTiming?
    /// The first rusher within reach of the passer, engaged or free. Older tape did not chart it.
    public var proximity: ProximityPressure?
    /// A scramble leaves the pocket once the first rusher is free; otherwise the play ends when the ball
    /// leaves, the passer is first hit or he takes off.
    var chartEnd: Double { result == .scrambled && pressured ? pressureTime : actionTime }
    /// Pressure as the charts count it: a rusher within reach before the play's end. Older tape counts
    /// the first rusher to come free.
    /// Pressure as the charts count it (#446, PFF-style): a rusher who came free and forced the sack, the scramble,
    /// the throwaway or a throw under pressure. Tape filed between #242 and #446 counts the first rusher within
    /// reach; older tape the first rusher to come free.
    public var chartedPressure: Bool { forcedPressure ?? proximity.map { $0.time <= chartEnd } ?? pressured }
    public var chartedPressureTime: Double { forcedPressure != nil ? pressureTime : proximity?.time ?? pressureTime }
    public var chartedRushLane: RushLane? { forcedPressure != nil ? rushLane : proximity?.lane ?? rushLane }
    /// A free rusher forced the passer's hand (#446). Nil on tape filed before #446.
    public var forcedPressure: Bool?
    public var otherRush: RushAssignment?
    /// The end and tackle on the charted side exchanged lanes after the snap (#310).
    public var stunt: StuntChart?
    /// The tackle and edge on the other side of the formation. Older film charted one edge duel only.
    public var farEdge: RushAssignment?
    /// The far edge threatened before the near edge.
    public var farEdgeLed: Bool?
    /// The edge duel that did not arrive first among the two edges.
    public var oppositeEdge: RushAssignment?
    /// The other defensive tackle against the opposite guard (#430). Older tape did not chart it.
    public var secondInterior: RushAssignment?
    /// The second defensive tackle threatened before the first.
    public var secondInteriorLed: Bool?
    /// The interior duel that trailed, when both were charted.
    public var oppositeInterior: RushAssignment?
    var interiorSupport: InteriorSupportContact?
    public var additionalPressures: [RushPressure]?
    public var blitz: BlitzChart?
    public var secondRead: SecondRead?
    public var deepSafetyID: Int?
    public var outletCoverage: OutletCoverage?
    public var bracket: BracketAssignment?
    /// A charted defender within reach of the intended receiver as the ball arrives.
    public var catchPointDefenderID: Int?
    public var interceptionAttemptID: Int?
    /// Where the intended receiver was when his marker secured the ball. Earlier tape did not chart it.
    public var interceptionStart: InterceptionStart?
    public var breakupByID: Int?
    public var breakupContact: BreakupContact?
    /// A defender reached a missed throw after the regular catch-point and free-zone decisions.
    var missedThrowBreakup: MissedThrowBreakup?
    /// A rusher got a hand on the ball in the throwing lane. Earlier tape did not chart it.
    public var lineDeflection: LineDeflection?
    /// Yards beyond the line where an interception was secured: at the tip for a ball batted at the line,
    /// otherwise at the intended target.
    public var interceptionDepth: Int? { lineDeflection.map { Int($0.spot.rounded()) } ?? targetAirYards }
    /// Yards the receiver came back for an underthrown deep ball. Earlier tape did not chart it.
    public var cameBackYards: Int?
    var expectedFirstReadHundredths: Int?

    var targetOpen: Bool? {
        guard let target else { return nil }
        if target == .outlet { return outletCoverage?.open }
        if let secondRead, secondRead.targeted { return secondRead.open }
        return separated
    }

    public var observation: String {
        if ranFromCleanPocket == true {
            return separated ? "The first read was open, but the quarterback saw more room running."
                : "The routes stayed covered. The quarterback found a lane before the rush arrived."
        }
        if let read = secondRead {
            if read.open == nil { return "The rush interrupted the move to the second receiver." }
            if read.targeted { return read.open == true ? "The quarterback found space on his second read." : "The quarterback challenged coverage on his second read." }
            if target == .outlet { return "The quarterback went through two routes and checked down." }
            if pressured { return "Pressure reached the quarterback after he turned to his second read." }
            return "Both routes were covered and the quarterback discarded the ball."
        }
        if releasedUnderPressure == true { return "The quarterback got the pass off as the rush arrived." }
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
    var rotatingID: Int?
    static func grade(_ defender: Skills, in shell: Coverage) -> Double {
        let feet = shell == .press ? 0.38 : 0.23
        return defender.technique * 0.42 + defender.speed * feet + defender.awareness * (0.58 - feet)
    }

    func grade(_ defender: Athlete, in shell: Coverage) -> Double {
        let travel = rotatingID == defender.id ? max(2, 9 - (defender.skills.awareness - 65) * 0.10) : 0
        return Self.grade(defender.skills, in: shell) - travel
    }

    func outletRead(receiver: Athlete, shell: Coverage, learning: Double, seed: UInt64) -> (chart: OutletCoverage, lead: Double) {
        let route = receiver.skills.speed * 0.30 + receiver.skills.technique * 0.45 + receiver.skills.awareness * 0.25
        let neutral = chance(0.72 + (route - 70) * 0.013)
        let separation = chance(0.72 + (route - grade(outlet, in: shell) + learning) * 0.013)
        var draw = RandomSource(seed: seed ^ 0xa7ad07e180548b9f)
        let lead = separation - draw.unit()
        return (OutletCoverage(defenderID: outlet.id, open: lead > 0,
                               expectedOpenHundredths: Int((neutral * 100).rounded())), lead)
    }
}

public struct PassMatchup {
    /// Yards from the line back to the offense's own goal line. A matchup left at the default
    /// 100 yards to go has no field position.
    var ownGoal: Int? { yardsToGoal < 100 ? 100 - yardsToGoal : nil }

    public var quarterback, receiver, outlet: Athlete
    public var protection, rush, coverage: Double
    public var attack: Attack
    public var shell: Coverage
    public var yardsToGoal: Int
    public var holdsOutlet: Bool?
    public var cornerAggression = 0.5
    public var edgeWidth = 0.5
    public var verticalReadAdjustment = 0.0
    var backReadAlignment: BackReadAlignment?
    public var safetyInRunSupport = false
    var secondRoute: SecondRoute?
    var screen: ScreenPass?
    var runLookLineman: OffensivePassFoul.ReleasingLineman?
    var interiorRush: (protection: Double, rush: Double)?
    /// The other tackle's duel with the other edge, resolved on its own clock.
    var farEdge: ProtectionDuel?
    /// The opposite guard against the other defensive tackle (#430).
    var secondInterior: ProtectionDuel?
    /// The free interior lineman helping the opposite guard.
    var secondLineSupport: InteriorLineSupport?
    /// How likely this play's protection call breaks down (#430).
    var protectionCallMiss: Double?
    var lineSupport: InteriorLineSupport?
    /// The free guard sliding out to the near tackle when the help goes that way.
    var edgeSupport: InteriorLineSupport?
    var frontHelpLane: RushLane = .edge
    var interiorShade: Bool?
    var rushPersonnel: (edge: Athlete, inside: Athlete)?
    /// The front rushers and their blockers, for a pass batted in the throwing lane. Nil in older fixtures.
    var throwingLane: ThrowingLaneFront?
    var scrambleSupport: (edge: Athlete, middle: Athlete)?
    var scrambleSide: ScrambleCoverageSide?
    var scrambleSituation: ScrambleSituation?
    var highSafeties: [Athlete] = []
    var blitz: Blitz?
    /// Whether a fifth defender rushes. Nil keeps the older pairing, where only Pressure man sent one.
    var fiveRushers: Bool?
    var duties: CoverageDuties?
    var routeSupport: RouteSupportAssignments?
    /// Free underneath defenders who can help finish a held reception. Nil in older fixtures.
    var catchHelp: ReceptionHelpAssignments?
    /// Defenders who can run down a receiver who beat every pursuit angle. Nil in older fixtures.
    var openFieldChase: OpenFieldChase?
    var bracket: ReceiverBracket?
    var finalPassingChance = false
    var verticalCall: VerticalPlayCall?
    var conversionDistance: Int?
    /// The defense's read of how likely a pass is on this down and distance (PassExpectation). Nil plays as average.
    var passExpectation: Double?
    /// Yards to the line to gain when the defense read the down. Nil in older fixtures.
    var sticksDistance: Int?
    var primaryAlignment, secondAlignment, outletAlignment: ReceiverAlignment?
    var coverageLearning = 0.0
    /// How far the stadium's air moves a thrown ball, relative to the league's usual (#438).
    var throwScatter = 1.0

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
    static func ordinaryRouteSeparation(_ receiver: Skills, deep: Bool, attachedTightEnd: Bool = false) -> Double {
        let speedWeight = deep ? 0.009 : 0.003
        let ordinary = 0.65 + (receiver.technique - 70) * 0.009 + (receiver.speed - 65) * speedWeight
        guard attachedTightEnd else { return ordinary }

        // An attached tight end starts in traffic. Retain the established window at the
        // 75-skill starter and limit how much extra separation high grades buy off that release.
        let starterAdvantage = (receiver.technique - 75) * 0.009 + (receiver.speed - 75) * speedWeight
        return ordinary - max(0, starterAdvantage) * 0.5
    }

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

    /// At the top of his drop the quarterback looks at the safety over a deep route. When that safety's own
    /// alignment and drop will put him within reach of the catch, an aware passer sees the window close;
    /// a disguised shell hides it more often (#394). His own draw, so other reads keep their luck.
    static func safetyClosesDeepRead(_ support: RouteSupport?, alignment: ReceiverAlignment?, matchup: PassMatchup,
                                     depth: Int, release: Double, look: Double, seed: UInt64) -> Bool {
        guard let support else { return false }
        let flight = min(2.6, 0.30 + Double(depth) / 26)
        let room = FieldCatchPoint.deepSupport(support, alignment: alignment, shell: matchup.shell, release: release,
                                               seed: seed, goal: matchup.yardsToGoal)
            .distanceAtArrival(width: 0, depth: Double(depth), flight: flight)
        guard room < FieldCatchPoint.contestReach else { return false }
        let qb = matchup.quarterback
        return look < chance(0.50 + (qb.skills.awareness - 65) * 0.012 - (matchup.shell == .disguise ? 0.09 : 0))
    }

    static func routeWindow(_ receiver: Athlete, deep: Bool, timing: Double) -> Double {
        (deep ? 2.52 : 1.37) + timing * 0.72 + (deep ? -0.14 : 0.12) * (receiver.style.vertical - 0.5)
            - (receiver.skills.technique - 65) * 0.006
    }

    /// An underneath route has to reach its break before the ball can leave. The passer can let it go
    /// before the turn by as much as his and the receiver's timing allow, as on a route to the marker.
    static func underneathBreak(receiver: Athlete, quarterback qb: Athlete, depth: Int, seed: UInt64) -> Double {
        var call = RandomSource(seed: seed ^ 0x3e1f5a7c92d40b61)
        let stride = 5.8 + (receiver.skills.speed - 65) * 0.027
        let turn = 0.61 + call.unit() * 0.38 - (receiver.skills.technique - 65) * 0.004
        let ready = turn + Double(max(0, depth)) / max(4, stride)
        let flight = 0.36 + Double(max(0, depth)) * 0.036
        let anticipation = min(0.88, max(0.08, 0.50 + (qb.skills.awareness - 70) * 0.009
            + (receiver.skills.technique - 70) * 0.005))
        return ready - flight * anticipation
    }

    /// How well the coverage hides what it is playing on the passer's first read: the awareness of the defender
    /// holding that route, deep or short. Older fixtures without duties keep the old anchor.
    static func disguise(_ matchup: PassMatchup, deep: Bool) -> Double {
        (deep ? matchup.duties?.deep : matchup.duties?.short).map(disguise(of:)) ?? 65
    }

    /// How strongly a broken protection call ties the blocks together (#430, Michael's decision for option A). On a
    /// play whose call breaks down, every pass-protection block runs on the play's one protection draw, so the line
    /// fails together; otherwise each duel keeps its own draw. The chance is this strength times the call's miss
    /// chance, capped at one.
    static let protectionShare = 1.6

    /// The opening league's average starting center and passer awareness, (center + passer) / 2, over 65: 73.93 - 65,
    /// measured on opening leagues for seeds 320001-320004 and 320101-320104 with the talent tiers of #251 (#448).
    static let openingReadingEdge = 8.93
    /// The same average over 65 in the league `protectionShare` was chosen in, before #251 thinned the talent tiers:
    /// 76.02 - 65, on the same seeds. The average opening reader keeps the miss he had there (#448).
    static let calibratedReadingEdge = 11.02

    /// How likely the protection call breaks down against this look: the center's and passer's awareness against a
    /// twist, a disguised shell and a blitz. An even look starts from 0.35 for readers at the pivot; each part of a
    /// harder look adds to it, and every awareness point the pair averages above the pivot takes 1.2 points off. The
    /// pivot follows the league (#448): the average opening reader misses an even look about 0.22 of the time, as he
    /// did in the league `protectionShare` was chosen in, wherever the league's awareness now sits.
    static func protectionCallMiss(center: Athlete, quarterback: Athlete, stunt: Bool, disguise: Bool, blitz: Bool) -> Double {
        let pivot = 65 + openingReadingEdge - calibratedReadingEdge
        let reading = ((center.skills.awareness + quarterback.skills.awareness) / 2 - pivot) * 0.012
        return chance(0.35 + (stunt ? 0.15 : 0) + (disguise ? 0.10 : 0) + (blitz ? 0.10 : 0) - reading)
    }

    /// The time a passer takes to see his receiver is open and let the ball go. He reads the coverage, so a
    /// coverage that disguises as well as he reads takes it back (#320). Without a known coverage, the old anchor.
    static func releaseTime(_ qb: Athlete, window: Double, disguise: Double = 65) -> Double {
        window + releaseMotion(qb, disguise: disguise)
    }

    /// From a ready read to the ball leaving his hand. A quarterback who reads the coverage quickly throws sooner
    /// after the window, never before it.
    static func releaseMotion(_ qb: Athlete, disguise: Double = 65) -> Double {
        max(0, 0.19 - (qb.skills.awareness - disguise) * 0.004)
    }

    /// A passer who recognizes pressure reacts as he does in the pocket (0.15 s), then throws.
    static func delivery(_ qb: Athlete) -> Double { 0.15 + releaseMotion(qb) }

    /// A defender's disguise on a read: his awareness less the opening league's edge, so the average opening read
    /// plays as it did against the old anchor.
    static func disguise(of defender: Athlete) -> Double { defender.skills.awareness - openingCoverDisguiseEdge }

    /// Separation lost per unit of the defense's lean toward the pass, and rush time saved (seconds).
    static let passDownCoverage = 0.80
    static let passDownRush = 0.30

    static func rushArrival(protection: Double, rush: Double, draw: Double) -> Double {
        // Even a clean win has a path to the pocket. Technique changes how long contact lasts.
        let approach = 1.39 - (rush - 65) * 0.004
        return approach + rushEngagement(protection: protection, rush: rush, draw: draw)
    }

    /// How strongly the gap between blocker and rusher stretches or shortens the block. NFL charting puts an
    /// elite tackle's pressure rate allowed at about half a median starter's, and an elite rusher's pressure rate
    /// at nearly twice a median starter's. At 0.013 a 17-point gap moved the block only about 20%, and an
    /// All-Pro tackle was worth no wins over a 75-rated one (#321).
    static let duelSensitivity = 0.039

    static func rushEngagement(protection: Double, rush: Double, draw: Double) -> Double {
        3.52 * draw * exp((protection - rush) * duelSensitivity)
    }

    /// A rusher who threatens the throw still needs this long to touch the passer.
    static func lastStep(lane: RushLane, unblocked: Bool = false, quarterback qb: Athlete) -> Double {
        let path = unblocked ? 0.12 : lane == .interior ? 0.20 : 0.33
        return path + max(-0.06, min(0.10, (qb.skills.speed - 65) * 0.003))
    }

    /// The opening league's average starting defender's ball skill over the old placement anchor of 67: 74.95 - 67,
    /// measured on main's opening leagues for seeds 320001-320004 and 320101-320104. Counting a passer's accuracy
    /// against a defender less this edge makes the average opening matchup throw as it did against the anchor (#320).
    static let openingCoverBallSkillEdge = 7.95
    /// The opening league's average starting defender's awareness over the old read anchor of 65: 74.54 - 65.
    static let openingCoverDisguiseEdge = 9.54

    /// The opening league's average starting defender's hit over the drop anchor of 65: 74.39 - 65, measured on
    /// main's opening leagues for seeds 320001-320004 and 320101-320104, so the average contested catch in an
    /// opening league is dropped as it was against the anchor (#320).
    static let openingContestHitEdge = 9.39

    /// How hard a defender arriving at the catch hits the receiver, weighted as he makes a tackle.
    static func contestHit(_ defender: Athlete) -> Double {
        defender.skills.technique * 0.50 + defender.skills.awareness * 0.25 + defender.skills.power * 0.25
    }

    /// How well a covering defender plays the thrown ball, weighted as he contests a ball at the catch point.
    static func ballSkill(_ defender: Athlete) -> Double { defender.skills.technique * 0.73 + defender.skills.awareness * 0.27 }

    /// The throw's placement. Accuracy counts against the ball skills of the defender covering the target, so a league
    /// where passers and coverage are both better throws no more accurately. A throw nobody covers keeps the old anchor.
    static func placement(_ qb: Athlete, deep: Bool, outlet: Bool, airYards: Int? = nil, against cover: Athlete? = nil) -> Double {
        let accuracy = (qb.skills.technique - (cover.map { ballSkill($0) - openingCoverBallSkillEdge } ?? 67)) * 0.0035
        let arm = deep ? (qb.skills.power - 67) * 0.0035 : 0
        let midpoint = outlet ? 3.5 : (deep ? 22.5 : 6.5)
        let distance = airYards.map { (midpoint - Double($0)) * 0.006 } ?? 0
        return (outlet ? 0.842 : (deep ? 0.470 : 0.662)) + accuracy + arm + distance
    }

    private static func progression(_ matchup: PassMatchup, firstDeep: Bool, threeStep: Bool, firstRelease: Double,
                                    pressure: Double, planned: VerticalLandmark?, depthDraw: Double, look: Double,
                                    seed: UInt64) -> (read: SecondRead, release: Double, lead: Double)? {
        guard let route = matchup.secondRoute, pressure > firstRelease else { return nil }
        let qb = matchup.quarterback
        let deep = route.deep && matchup.yardsToGoal >= 12
        var draw = RandomSource(seed: seed ^ 0x9a828ab221bd6c1f)
        // He knows the called route and the time it usually takes, before learning whether it wins.
        let longWait = deep && !firstDeep ? 0.55 : 0
        // Whether he moves on, and how fast he resets, depends on how well the first read's defender hid it.
        let firstDisguise = disguise(matchup, deep: firstDeep)
        let patience = chance(0.24 + qb.style.patience * 0.64 + (qb.skills.awareness - firstDisguise) * 0.005
                              - longWait * 0.26 - (qb.style.risk - 0.5) * 0.24)
        guard draw.unit() < patience else { return nil }
        let reset = firstRelease + max(0.15, 0.42 - (qb.skills.awareness - firstDisguise) * 0.006)
        var ordinary = routeWindow(route.receiver, deep: deep, timing: draw.unit())
        // After a three-step drop, an underneath second route is timed to it too.
        if threeStep && !deep { ordinary = ThrowGeometry.threeStepWindow(ordinary, quarterback: qb) }
        let routeDepth = planned?.depth ?? ReceivingPlay.targetDepth(qb: qb, deep: deep, backRelease: false, draw: depthDraw)
        let targetDepth = ReceivingPlay.inboundsTarget(routeDepth, goal: matchup.yardsToGoal, seed: seed)
        if !deep && planned == nil {
            ordinary = max(ordinary, underneathBreak(receiver: route.receiver, quarterback: qb, depth: targetDepth, seed: seed ^ 0x51))
        }
        let window = (planned?.window ?? ordinary) + 0.14
        let ready = max(reset, window)
        let release = max(reset, releaseTime(qb, window: window, disguise: disguise(of: route.defender)))
        let routeSkills = route.receiver.skills, cover = route.defender.skills
        let speedWeight = deep ? 0.011 : 0.004
        let neutral = 0.59 + (routeSkills.technique - 70) * 0.013 + (routeSkills.speed - 70) * speedWeight
            - (deep && matchup.shell == .quarters ? 0.12 : 0) - max(0, Double(20 - matchup.yardsToGoal) / 20) * 0.21
        let separation = chance(neutral + (70 - cover.technique) * 0.013 + (70 - cover.speed) * speedWeight
                                + matchup.coverageLearning * 0.009 - Self.passDownCoverage * PassExpectation.coverageLean(matchup.passExpectation, distance: matchup.sticksDistance))
        let lead = pressure >= ready ? separation - draw.unit() : 0
        let helperInLane = matchup.bracket?.inThrowingLane(for: route.receiver, airYards: targetDepth,
                                                           readTime: ready, seed: seed) == true
        let bracketed = matchup.bracket?.receiver.id == route.receiver.id
        let support = firstDeep ? matchup.routeSupport?.secondAfterDeep : matchup.routeSupport?.secondAfterShort
        let safetyOver = deep && !bracketed && lead > 0 && safetyClosesDeepRead(support, alignment: matchup.secondAlignment,
            matchup: matchup, depth: targetDepth, release: release, look: look, seed: seed)
        let open = pressure >= ready ? lead > 0 && !helperInLane && !safetyOver : nil
        return (SecondRead(receiverID: route.receiver.id, defenderID: route.defender.id, deep: deep,
                           readyTime: ready, open: open, expectedOpenHundredths: Int((chance(neutral) * 100).rounded())), release, lead)
    }

    /// Quick game throws underneath off a three-step drop. Shots, screens and routes to the marker take the full drop.
    static func threeStepDrop(_ matchup: PassMatchup, deep: Bool, toMarker: Bool) -> Bool {
        matchup.attack == .quick && !deep && matchup.screen == nil && !toMarker
    }

    /// Each opportunity reserves its draws up front so paired matchups face the same luck.
    public static func resolve(_ matchup: PassMatchup, seed: UInt64) -> PassEvidence {
        resolve(matchup, seed: seed, onTackle: { _ in })
    }

    static func resolve(_ matchup: PassMatchup, seed: UInt64, onContact: (PassContactFacts) -> Void = { _ in },
                        onOffensiveFoul: (OffensivePassFoul) -> Void = { _ in },
                        onTackle: (TackleCredit) -> Void) -> PassEvidence {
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
        let deepShare = downfieldShare(qb, attack: matchup.attack, adjustment: matchup.verticalReadAdjustment)
        let ordinaryDeep = matchup.screen == nil && matchup.yardsToGoal >= 12 && preference < deepShare * (matchup.backReadAlignment?.verticalFrequency ?? 1)
        let call = matchup.verticalCall
        let hot = HotAnswer.converts(matchup, seed: seed)
        let deep = !hot && (ordinaryDeep || call?.offersPrimaryShot(matchup, seed: seed) == true)
        let primary = deep ? call?.landmark(for: receiver, at: call?.primary, goal: matchup.yardsToGoal, seed: seed) : nil
        let secondary = matchup.secondRoute.flatMap { second in
            second.deep ? call?.landmark(for: second.receiver, at: call?.secondary, goal: matchup.yardsToGoal,
                                         seed: seed ^ 0xc5723ba4853f6e24) : nil
        }
        let congestion = max(0, Double(20 - matchup.yardsToGoal) / 20)
        let receiverVertical = receiver.style.vertical - 0.5
        let assigned = deep ? matchup.duties?.deep : matchup.duties?.short
        let cornerGamble = (assigned?.style.risk ?? matchup.cornerAggression) - 0.5
        let cover: Double
        if deep, let duties = matchup.duties { cover = duties.grade(duties.deep, in: matchup.shell) - matchup.coverageLearning }
        else if hot, let duties = matchup.duties { cover = HotAnswer.cover(duties, shell: matchup.shell) - matchup.coverageLearning }
        else { cover = matchup.coverage }
        let marker = !deep && !hot ? matchup.conversionDistance.flatMap { distance in
            ReceivingPlay.breakAtMarker(receiver: receiver, distance: distance, goal: matchup.yardsToGoal,
                                        attack: matchup.attack, seed: seed)
        } : nil
        let threeStep = hot || threeStepDrop(matchup, deep: deep, toMarker: marker != nil)
        let screenDepth = matchup.screen?.kind.targetDepth(draw: gain)
        let backRead = matchup.backReadAlignment == .backfield && !deep
        // A quick-game first read off a three-step drop is a hitch, slant or quick out, timed to the drop.
        let quickRoute = threeStep && !hot && !backRead && primary == nil && marker == nil
        let firstDepth = hot ? HotAnswer.depth(draw: gain) : primary?.depth ?? marker?.depth
            ?? (quickRoute ? ReceivingPlay.quickRouteDepth(draw: gain)
                : ReceivingPlay.targetDepth(qb: qb, deep: deep, backRelease: backRead, draw: gain))
        let targetDepth = ReceivingPlay.inboundsTarget(firstDepth, goal: matchup.yardsToGoal, seed: seed)
        let routeTiming: Double
        if let screen = matchup.screen, let screenDepth {
            routeTiming = screen.kind.window(receiver: receiver, depth: screenDepth, timing: timingDraw)
        } else if hot {
            routeTiming = HotAnswer.window(receiver: receiver, timing: timingDraw)
        } else {
            let ordinary = routeWindow(receiver, deep: deep, timing: timingDraw)
            if let marker {
                // A timing throw can leave while the receiver is still heading into his break.
                let flight = 0.36 + Double(marker.depth) * 0.036
                let anticipation = min(0.88, max(0.08, 0.50 + (qb.skills.awareness - 70) * 0.009
                    + (receiver.skills.technique - 70) * 0.005))
                routeTiming = max(ordinary, marker.ready - flight * anticipation)
            } else if let primary { routeTiming = primary.window }
            else {
                let timed = threeStep ? ThrowGeometry.threeStepWindow(ordinary, quarterback: qb) : ordinary
                // An underneath route still has to reach its break, so a deeper one leaves later.
                routeTiming = deep || backRead ? timed
                    : max(timed, underneathBreak(receiver: receiver, quarterback: qb, depth: targetDepth, seed: seed))
            }
        }
        let attachedTightEnd = receiver.position == .te && matchup.primaryAlignment == .attached
            && matchup.screen == nil && !hot
        let neutralSeparation = ordinaryRouteSeparation(receiver.skills, deep: deep, attachedTightEnd: attachedTightEnd)
            + (deep && matchup.shell == .quarters ? -0.17 : 0) - congestion * 0.21
            + receiverVertical * (deep ? 0.16 : -0.11)
        let baseSeparation = neutralSeparation + (70 - cover) * 0.009
            + cornerGamble * (deep ? (matchup.shell == .quarters ? 0.06 : 0.23) : -0.18)
        let safetyStep = deep && matchup.safetyInRunSupport ? 0.14 : 0.0
        // Defenders who need not honor the run sit on the routes; on run downs they step up and leave room behind.
        let passDown = matchup.screen == nil ? Self.passDownCoverage * PassExpectation.coverageLean(matchup.passExpectation, distance: matchup.sticksDistance) : 0
        let separation = chance(baseSeparation + safetyStep + (hot ? HotAnswer.laneBonus(matchup.duties) : 0) - passDown)
        let bracketClosedFirst = matchup.screen == nil && matchup.bracket?.inThrowingLane(for: receiver,
            airYards: targetDepth, readTime: routeTiming, seed: seed) == true
        var eyes = RandomSource(seed: seed ^ 0x4e1f6a2d9b7c3085)
        let firstLook = eyes.unit(), secondLook = eyes.unit()
        let safetyClosedFirst = deep && !hot && matchup.screen == nil && matchup.bracket?.receiver.id != receiver.id
            && separationDraw < separation
            && safetyClosesDeepRead(matchup.routeSupport?.deep, alignment: matchup.primaryAlignment, matchup: matchup,
                                    depth: targetDepth, release: releaseTime(qb, window: routeTiming), look: firstLook, seed: seed)
        let open = separationDraw < separation && !bracketClosedFirst && !safetyClosedFirst
        // Against pressure man the quarterback knows the coverage at the snap. A vertical route that has beaten his
        // man is thrown on the win, leading the receiver, instead of when he reaches the landmark (#312).
        let window = open && deep && !hot ? ManCoverageShot.window(routeTiming, matchup: matchup, depth: targetDepth, seed: seed) : routeTiming
        let firstRelease = releaseTime(qb, window: window, disguise: disguise(matchup, deep: deep))
        let blitz = matchup.fiveRushers ?? (matchup.shell == .press)
        var pickup = RandomSource(seed: seed ^ 0xb4c90ea74d2f1361)
        let picksUpBlitz = matchup.blitz?.helperPicksUp == true
        let helpsInside = !picksUpBlitz && matchup.frontHelpLane == .interior && matchup.interiorRush != nil
        let frontOpponent = helpsInside ? (matchup.interiorRush?.rush ?? matchup.rush) : matchup.rush
        let opponentRush = matchup.blitz.flatMap { $0.helperPicksUp ? $0.rush : nil } ?? frontOpponent
        let matchupEdge = matchup.outlet.passProtectionHelp - opponentRush - (blitz ? 4 : 0)
        let contacted = maxProtect && pickup.unit() < ProtectionPickup.contactChance(advantage: matchupEdge)
        let helpTime = contacted ? min(0.95, max(0.12, 0.56 + matchupEdge * 0.013)) : 0
        /// A helper who chipped his rusher releases into the flat once the chip is done (#246). A held-in back who
        /// never touched anyone stays in, so a max-protection call keeps no outlet until then.
        func outletAvailable(at time: Double) -> Bool { !maxProtect || (contacted && time >= 1.35 + helpTime) }
        // Rushers who need not play the run on the way to the passer get there sooner.
        let overload = (blitz && matchup.blitz == nil ? 0.33 : 0) + Self.passDownRush * PassExpectation.lean(matchup.passExpectation)
        let edgeTime = rushArrival(protection: matchup.protection, rush: matchup.rush, draw: protectionDraw)
            - overload - (matchup.edgeWidth - 0.5) * 0.40
        var edge = edgeTime
        var inside = Double.infinity
        var lineContact: InteriorSupportContact?
        if let lane = matchup.interiorRush {
            var leverage = RandomSource(seed: seed ^ 0x812405a45b17892b)
            let insideTime = rushArrival(protection: lane.protection, rush: lane.rush, draw: protectionDraw) - overload
            var path = leverage.unit()
            if let insideShade = matchup.interiorShade, leverage.unit() < 0.58 {
                // A defender lined up in a gap has a shorter path if he attacks it after the snap.
                path = insideShade ? 0.62 + path * 0.38 : path * 0.62
            }
            let clocks = RushClocks(edge: edgeTime, inside: insideTime, leverage: path)
            edge = clocks.edge
            inside = clocks.inside
            if let help = matchup.lineSupport {
                let duration = rushEngagement(protection: lane.protection, rush: lane.rush, draw: protectionDraw)
                if let contact = help.engage(duration: duration, seed: seed) {
                    lineContact = contact.fact
                    inside += contact.delay
                }
            }
        }
        if let help = matchup.edgeSupport, lineContact == nil {
            let duration = rushEngagement(protection: matchup.protection, rush: matchup.rush, draw: protectionDraw)
            if let contact = help.engage(duration: duration, seed: seed ^ 0x8f1bbcdcbb67ae85) {
                lineContact = contact.fact
                edge += contact.delay
            }
        }
        let depth = ThrowGeometry.pocket(airYards: 0, alignment: .slot, releaseTime: firstRelease, seed: seed,
                                         ownGoal: matchup.ownGoal, threeStep: threeStep).depthBehindLine
        // A rusher whose trip from the line sets his clock beat his blocker cleanly and is still running when he
        // threatens the passer. One who sheds a block later starts his last steps from the block's pace.
        var edgeRan = false, insideRan = false
        if let front = matchup.rushPersonnel {
            // A clean win against the blocker still leaves the trip from the line to the QB.
            let width = 3.65 + 3.25 * matchup.edgeWidth
            let edgeRun = RushApproach.firstApproach(width: width, depth: depth, rusher: front.edge, seed: seed)
            edgeRan = edgeRun >= edge
            edge = max(edge, edgeRun)
            let shade = matchup.interiorShade == true ? 1.75 : 1.1
            let insideRun = RushApproach.firstApproach(width: shade, depth: depth, rusher: front.inside, seed: seed ^ 0x92e3)
            insideRan = insideRun >= inside
            inside = max(inside, insideRun)
        }
        // The other tackle and edge have their own contest and their own trip to the pocket.
        // Only the pocket's depth and an overload call are common to both sides.
        // The far tackle never has the back's help, so a far edge whose trip sets his clock is still running.
        var farRan = false
        var shareRoll = RandomSource(seed: seed ^ 0x510e527fade682d1)
        let sharedPlay = shareRoll.unit() < min(1, protectionShare * (matchup.protectionCallMiss ?? 0))
        let far: Double = matchup.farEdge.map { duel in
            var farDraw = RandomSource(seed: seed ^ 0x2f0e20ed9c41b7a3)
            let width = duel.rusher.style.vertical
            let own = farDraw.unit()
            let clock = rushArrival(protection: duel.protection, rush: duel.rush, draw: sharedPlay ? protectionDraw : own)
                - overload - (width - 0.5) * 0.40
            // His side splits the short and long paths with the defensive tackle beside him, as the near side
            // does in RushClocks. That tackle's own rush is not charted yet, so only the edge's share is applied.
            let path = max(0, (farDraw.unit() - 0.62) * 3.5)
            let run = RushApproach.firstApproach(width: 3.65 + 3.25 * width, depth: depth, rusher: duel.rusher, seed: seed ^ 0x6c1f20ed)
            farRan = run >= clock + path
            return max(clock + path, run)
        } ?? .infinity
        // The other defensive tackle has his own contest with the opposite guard and his own trip to the pocket
        // (#430). He splits the short and long paths with the far edge beside him, on the far side's leverage draw.
        var secondRan = false
        var secondInside: Double = matchup.secondInterior.map { duel in
            var leverage = RandomSource(seed: seed ^ 0x2f0e20ed9c41b7a3)
            _ = leverage.unit()
            let side = leverage.unit()
            var duelDraw = RandomSource(seed: seed ^ 0x7d3c2b1a9e8f6051)
            let own = duelDraw.unit()
            let clock = rushArrival(protection: duel.protection, rush: duel.rush, draw: sharedPlay ? protectionDraw : own) - overload
            let path = max(0, (0.62 - side) * 3.5)
            let run = RushApproach.firstApproach(width: 1.1, depth: depth, rusher: duel.rusher, seed: seed ^ 0x4b9e)
            secondRan = run >= clock + path
            return max(clock + path, run)
        } ?? .infinity
        if let help = matchup.secondLineSupport, lineContact == nil, let duel = matchup.secondInterior, secondInside.isFinite {
            var duelDraw = RandomSource(seed: seed ^ 0x7d3c2b1a9e8f6051)
            let own = duelDraw.unit()
            let duration = rushEngagement(protection: duel.protection, rush: duel.rush, draw: sharedPlay ? protectionDraw : own)
            if let contact = help.engage(duration: duration, seed: seed ^ 0x3c6ef372fe94f82b) {
                lineContact = contact.fact
                secondInside += contact.delay
            }
        }
        var rushDraw = RandomSource(seed: seed ^ 0x59ba041f7623c8d1)
        let third = matchup.blitz.map { blitz in
            let travel = RushApproach.firstApproach(width: blitz.alignment.width, depth: depth, rusher: blitz.rusher,
                                                    seed: seed ^ 0x3fbd2a71, alignmentDepth: blitz.alignment.depth)
            let clock = blitz.arrival(draw: rushDraw.unit())
            // A designed free rusher's short delay comes on top of his path; otherwise the later of the two decides.
            return blitz.overload && blitz.blocker == nil ? travel + clock : max(travel, clock)
        } ?? .infinity
        let protectedInside = inside + (helpsInside ? helpTime : 0)
        let protectedEdge = edge + (picksUpBlitz || helpsInside ? 0 : helpTime)
        let extra = third + (picksUpBlitz ? helpTime : 0)
        let farLeads = far < protectedEdge
        let leadingEdge = min(protectedEdge, far)
        let edgeRusher = farLeads ? matchup.farEdge?.rusher : matchup.rushPersonnel?.edge
        let secondLeads = secondInside < protectedInside
        let leadingInside = min(protectedInside, secondInside)
        let insideRusher = secondLeads ? matchup.secondInterior?.rusher : matchup.rushPersonnel?.inside
        let extraFirst = extra < min(leadingInside, leadingEdge)
        let interiorFirst = extraFirst ? matchup.blitz?.lane == .interior : leadingInside < leadingEdge
        let pressure = max(0.65, min(leadingInside, leadingEdge, extra))
        // An escape outside runs away from the inside rush, toward the far edge when he is charted.
        let outsideEscape = matchup.farEdge == nil ? protectedEdge : far
        var escapeMatchup = matchup
        if let farDuel = matchup.farEdge, interiorFirst || farLeads { escapeMatchup.edgeWidth = farDuel.rusher.style.vertical }
        // Charts only: who first came within reach of the passer, engaged or free. Before the first rusher
        // comes free the passer has not reacted to anyone, so his drift does not depend on what he saw.
        let proximity = matchup.rushPersonnel.map { front -> RushProximity in
            var push = RandomSource(seed: seed ^ 0x5be0cd19137e2179)
            let passer = PocketMovement(setDepth: depth, release: firstRelease, pressure: pressure, interiorFirst: interiorFirst,
                                        sawPressure: false, quarterback: qb, seed: seed)
            func lane(_ lane: RushLane, _ rusher: Athlete, width: Double, protection: Double, rush: Double,
                      free: Double, order: Int) -> RushProximity.Lane {
                let pace = RushProximity.pace(protection: protection, rush: rush, draw: push.unit())
                let drive = RushProximity.BlockDrive(lane: lane, width: width, setDepth: depth, rusher: rusher, pace: pace)
                let pushed = drive?.pressureTime(before: free, passer: passer)
                return .init(lane: lane, rusherID: rusher.id, free: free, near: min(max(0.65, free), pushed ?? .infinity),
                             order: order, pace: pace, drive: drive)
            }
            var lanes = [lane(.edge, front.edge, width: 3.65 + 3.25 * matchup.edgeWidth, protection: matchup.protection,
                              rush: matchup.rush, free: protectedEdge, order: 0)]
            if let inside = matchup.interiorRush {
                lanes.append(lane(.interior, front.inside, width: matchup.interiorShade == true ? 1.75 : 1.1,
                                  protection: inside.protection, rush: inside.rush, free: protectedInside, order: 1))
            }
            if let blitz = matchup.blitz {
                lanes.append(.init(lane: blitz.lane, rusherID: blitz.rusher.id, free: extra, near: max(0.65, extra), order: 2))
            }
            if let duel = matchup.secondInterior {
                lanes.append(lane(.interior, duel.rusher, width: 1.1, protection: duel.protection, rush: duel.rush,
                                  free: secondInside, order: 4))
            }
            if let farDuel = matchup.farEdge {
                lanes.append(lane(.edge, farDuel.rusher, width: 3.65 + 3.25 * farDuel.rusher.style.vertical,
                                  protection: farDuel.protection, rush: farDuel.rush, free: far, order: 3))
            }
            return RushProximity(lanes: lanes)
        }
        let next = open || matchup.screen != nil ? nil : progression(matchup, firstDeep: deep, threeStep: threeStep, firstRelease: firstRelease,
            pressure: pressure, planned: secondary, depthDraw: gain, look: secondLook, seed: seed)
        let plannedRelease = next?.release ?? firstRelease
        var secondTarget: SecondRoute?
        let pressured = pressure <= plannedRelease
        var actionTime = plannedRelease
        var target: PassTarget? = deep ? .downfield : .underneath
        var outletChart: OutletCoverage?
        var targetAirYards: Int?
        var cameBackYards: Int?
        var scrambleLane: RushLane?
        var scrambleTackler: Int?
        var scrambleArrival: ScrambleArrival?
        var slid = false
        var cleanPocketRunDepth: Double?
        var pressureAction: PressureAction?
        var arrival: FieldCatchPoint.Arrival?
        var catchDefender: Athlete? { arrival?.defender }
        /// His speed toward the passer as he threatens from 2.5 yards: still running from a clean trip, or starting
        /// from the pace of the block he just shed. A chip slows a clean winner to the block's pace too.
        func entrySpeed(_ rusher: Athlete, clock: Double) -> Double {
            let running = RushApproach.speed(after: max(0, clock - 0.14), rusher)
            guard let front = matchup.rushPersonnel else { return running }
            let shed = proximity?.pace(rusher.id) ?? RushProximity.pushPace
            if let blitz = matchup.blitz, blitz.rusher.id == rusher.id {
                return blitz.blocker == nil ? running : shed
            }
            if rusher.id == front.edge.id { return edgeRan && protectedEdge == edge ? running : shed }
            if rusher.id == matchup.farEdge?.rusher.id { return farRan ? running : shed }
            if rusher.id == matchup.secondInterior?.rusher.id { return secondRan ? running : shed }
            return insideRan && protectedInside == inside ? running : shed
        }
        /// From his threat 2.5 yards off a passer who stands still, at his own speed and acceleration.
        func travelToQB(_ rusher: Athlete?, lane: RushLane, clock: Double, unblocked: Bool = false) -> Double {
            guard let rusher else { return lastStep(lane: lane, unblocked: unblocked, quarterback: qb) }
            return RushApproach.time(toCover: 2.5, from: entrySpeed(rusher, clock: clock), rusher)
        }

        /// Each rusher's last step from his threat to the passer, and when it reaches him.
        func pocketRushes(_ pocket: PocketMovement?) -> [(SackFinish.Approach, Double, Double)]? {
            guard let front = matchup.rushPersonnel else { return nil }
            func approach(_ rusher: Athlete, _ lane: RushLane, _ threat: Double, free: Bool = false) -> (SackFinish.Approach, Double, Double) {
                let start = max(0.65, threat), entry = entrySpeed(rusher, clock: threat)
                let step = RushApproach.time(toCover: 2.5, from: entry, rusher)
                // He threatened the set point, so the passer's movement since changes his last step.
                guard let pocket else { return (.init(player: rusher, contact: start + step), step, entry) }
                let contact = pocket.contact(lane: lane, threat: start) { RushApproach.covered($0, from: entry, rusher) }
                return (.init(player: rusher, contact: contact), contact - start, entry)
            }
            var rushes = [approach(front.edge, .edge, protectedEdge)]
            if let farDuel = matchup.farEdge { rushes.append(approach(farDuel.rusher, .edge, far)) }
            if let duel = matchup.secondInterior { rushes.append(approach(duel.rusher, .interior, secondInside)) }
            if matchup.interiorRush != nil { rushes.append(approach(front.inside, .interior, protectedInside)) }
            if let blitz = matchup.blitz { rushes.append(approach(blitz.rusher, blitz.lane, extra, free: blitz.blocker == nil)) }
            return rushes
        }

        func outcome(_ result: PassResult, _ yards: Int, pocket: PocketMovement? = nil, chase: EscapePursuit? = nil) -> PassEvidence {
            var finish: SackFinish?
            if let chase {
                // Only the rusher who ran him down reaches him before he is stopped.
                finish = SackFinish.resolve(quarterback: qb, rushers: [.init(player: chase.pursuer, contact: chase.contact)], seed: seed)
                let rush = PocketRush(rusher: chase.pursuer, lastStep: chase.contact - chase.freeAt, contact: chase.contact)
                onContact(PassContactFacts(rushes: [rush], sackSetDepth: depth))
            } else if result == .sacked, let rushes = pocketRushes(pocket) {
                finish = SackFinish.resolve(quarterback: qb, rushers: rushes.map(\.0), seed: seed)
                onContact(PassContactFacts(rushes: rushes.map { rush in
                    let block = proximity?.lanes.first { $0.rusherID == rush.0.player.id }
                    return PocketRush(rusher: rush.0.player, lastStep: rush.1, contact: rush.0.contact, entry: rush.2, block: block)
                }, sackSetDepth: pocket?.setDepth ?? depth, sackPocket: pocket))
            }
            let contact = finish?.firstContact ?? actionTime
            let sackDepth = chase.map { $0.spot(secured: finish?.securedAt ?? $0.contact) }
                ?? pocket?.depth(contact: contact, secured: finish?.securedAt ?? contact)
            var play = PassEvidence(lookedDeep: deep, target: target, routeTime: window, pressureTime: pressure,
                         actionTime: contact, separated: open, pressured: pressured, result: result,
                         yards: sackDepth.map { SackFinish.yards(depth: $0, field: 100 - matchup.yardsToGoal) } ?? yards)
            play.pressureAction = pressureAction
            if let lineContact, lineContact.arrival <= play.decisionTime { play.interiorSupport = lineContact }
            play.screen = matchup.screen?.kind
            if hot { play.hotAnswer = true }
            play.firstVerticalPattern = primary?.pattern
            play.firstBreakAtMarker = marker?.depth
            play.targetAirYards = targetAirYards
            play.cameBackYards = cameBackYards
            if let air = targetAirYards, air >= matchup.yardsToGoal { play.chartedEndZoneDepth = true }
            play.catchPointDefenderID = catchDefender?.id
            play.scrambleLane = scrambleLane
            play.scrambleTacklerID = scrambleTackler
            play.scrambleArrival = scrambleArrival
            if slid { play.scrambleSlide = true }
            play.cleanPocketRunDepth = cleanPocketRunDepth
            play.backReadAlignment = matchup.backReadAlignment
            if pressured && target != nil && actionTime > pressure { play.releasedUnderPressure = true }
            if result == .sacked {
                play.sackTiming = pressure <= firstRelease ? .beforeFirstRelease : .extendedPlay
                play.sackFinish = finish
                play.sackDepth = sackDepth
            }
            if matchup.interiorRush != nil { play.rushLane = interiorFirst ? .interior : .edge }
            if let farDuel = matchup.farEdge {
                play.farEdge = RushAssignment(blockerID: farDuel.blocker.id, rusherID: farDuel.rusher.id)
                play.farEdgeLed = farLeads
            }
            if let duel = matchup.secondInterior {
                play.secondInterior = RushAssignment(blockerID: duel.blocker.id, rusherID: duel.rusher.id)
                play.secondInteriorLed = secondLeads
            }
            if let call = matchup.blitz {
                play.blitz = BlitzChart(rusherID: call.rusher.id, blockerID: call.blocker?.id, lane: call.lane,
                                        rotationID: call.replacement, helperPicksUp: call.helperPicksUp, arrivedFirst: extraFirst)
                if call.overload { play.blitz?.overload = true }
            }
            if let proximity, let first = proximity.first {
                // Who was first within reach stays on the film; it no longer decides the charted pressure (#446).
                play.proximity = ProximityPressure(time: first.near, lane: first.lane, rusherID: first.rusherID)
            }
            if matchup.rushPersonnel != nil {
                // A free rusher forced the passer's hand: the sack, the scramble, the throwaway or a throw under pressure.
                play.forcedPressure = pressured && (result == .sacked || result == .scrambled || result == .thrownAway
                    || play.releasedUnderPressure == true || play.pressureAction != nil)
                let freeFirst = extraFirst ? matchup.blitz?.rusher : (interiorFirst ? insideRusher : edgeRusher)
                if play.forcedPressure == true {
                    // Every other rusher who came free before the play's end also pressured him.
                    play.additionalPressures = matchup.additionalPressures(
                        first: freeFirst?.id, edge: protectedEdge, inside: matchup.interiorRush == nil ? .infinity : protectedInside,
                        extra: extra, far: far, second: secondInside, until: play.chartEnd, sackFinish: finish)
                }
            }
            if deep && assigned?.position == .s { play.deepSafetyID = assigned?.id }
            play.secondRead = next?.read
            play.secondRead?.targeted = secondTarget != nil
            play.secondRead?.verticalPattern = secondary?.pattern
            play.outletCoverage = outletChart
            play.bracket = matchup.bracket.map { BracketAssignment(receiverID: $0.receiver.id, safetyID: $0.safety.id) }
            if assigned != nil {
                play.expectedFirstReadHundredths = window <= play.decisionTime ? Int((chance(neutralSeparation + safetyStep) * 100).rounded()) : 0
            }
            if maxProtect {
                let neutral = ProtectionPickup.contactChance(advantage: 70 - opponentRush - (blitz ? 4 : 0))
                play.pickup = ProtectionPickup(playerID: matchup.outlet.id, madeContact: contacted,
                                               boughtRelease: contacted && !pressured && max(0.65, min(inside, edge, third)) <= plannedRelease,
                                               expectedContact: Int((neutral * 100).rounded()),
                                               lane: picksUpBlitz ? matchup.blitz?.lane : matchup.frontHelpLane)
            }
            let defender: String
            switch assigned?.position {
            case .s: defender = "safety"
            case .lb: defender = "linebacker"
            default: defender = "corner"
            }
            if hot && target == .underneath && secondTarget == nil {
                play.matchupNote = open ? "The quarterback and his first read saw the free rusher and converted to a hot throw."
                    : "The first read broke off his route against the free rusher, but the \(defender) closed the hot window."
            } else if deep && matchup.safetyInRunSupport && open && separationDraw >= chance(baseSeparation) {
                play.matchupNote = "The first downfield read opened behind the safety who stepped toward the run."
            } else if cornerGamble > 0.27 && deep && open && matchup.shell != .quarters {
                play.matchupNote = "The \(defender) drove on the early break and lost leverage on the vertical route."
            } else if cornerGamble > 0.27 && !deep && !open {
                play.matchupNote = "The \(defender) drove downhill and closed the early window."
            } else if result == .scrambled && pressured && !interiorFirst && escapeMatchup.edgeWidth > 0.72 {
                play.matchupNote = "The wide rush left an escape lane inside."
            }
            return play
        }

        func finishScramble(_ path: QuarterbackEscape, from firstRusher: Athlete? = nil) -> PassEvidence {
            target = nil
            scrambleLane = path.lane
            let support = path.lane == .edge ? matchup.scrambleSupport?.edge : matchup.scrambleSupport?.middle
            let high = matchup.highSafeties.first {
                $0.id != matchup.duties?.short.id && $0.id != matchup.duties?.outlet.id && $0.id != matchup.blitz?.rusher.id
            }
            let goalPursuit = GoalLineScramblePursuit(matchup: matchup, lane: path.lane, qbDepth: cleanPocketRunDepth ?? depth,
                                                       firstRead: assigned, firstDeep: deep, cover: support, safety: high, seed: seed)
            var met: Int?
            let run = path.gain(qb: qb, cover: support, safety: high, shell: matchup.shell, distanceToGoal: matchup.yardsToGoal,
                                situation: matchup.scrambleSituation, goalPursuit: goalPursuit, seed: seed,
                                onCover: { met = $0 },
                                onSafetyArrival: { yards, underneath in
                                    scrambleArrival = high.map { ScrambleArrival(safetyID: $0.id, yards: yards, underneathYards: underneath) }
                                },
                                onFirstTackle: { onTackle(TackleCredit(playerID: $0)) })
            scrambleTackler = run.tackler
            slid = run.slid
            // Where the run left the pocket and the underneath defender. Only a fumble on this run uses it.
            let rushers = [matchup.rushPersonnel?.edge, matchup.interiorRush == nil ? nil : matchup.rushPersonnel?.inside,
                           matchup.blitz?.rusher, matchup.farEdge?.rusher, matchup.secondInterior?.rusher].compactMap { $0 }
            onContact(PassContactFacts(scramble: ScrambleRun(takeoffDepth: cleanPocketRunDepth ?? depth, lane: path.lane,
                cover: support, coverMet: met, rushers: rushers, pressuredBy: firstRusher)))
            return outcome(.scrambled, run.yards)
        }

        /// The rusher of the lane he escapes through comes free once that block breaks and chases him to the line.
        func escapeChase(_ path: QuarterbackEscape) -> EscapePursuit? {
            guard let front = matchup.rushPersonnel else { return nil }
            var lane: [(Athlete, Double)] = []
            if path.lane == .edge { lane.append((matchup.farEdge?.rusher ?? front.edge, outsideEscape)) }
            else if matchup.interiorRush != nil { lane.append((insideRusher ?? front.inside, leadingInside)) }
            if let blitz = matchup.blitz, blitz.lane == path.lane { lane.append((blitz.rusher, extra)) }
            guard let free = lane.min(by: { $0.1 == $1.1 ? $0.0.id < $1.0.id : $0.1 < $1.1 }), free.1.isFinite else { return nil }
            let pocket = PocketMovement(setDepth: depth, release: firstRelease, pressure: pressure, interiorFirst: interiorFirst,
                                        sawPressure: true, quarterback: qb, seed: seed)
            let start = pressure + path.crossing
            return EscapePursuit.chase(lane: path.lane, quarterback: qb, start: start, depth: pocket.depth(at: start),
                                       pursuer: free.0, freeAt: max(0.65, free.1))
        }

        if !pressured, !open, next?.read.open == false, let duties = matchup.duties {
            let outlet = !outletAvailable(at: plannedRelease) ? nil : duties.outletRead(receiver: matchup.outlet, shell: matchup.shell,
                                                            learning: matchup.coverageLearning, seed: seed).chart
            if outlet?.open != true, let exit = QuarterbackEscape.afterCoveredReads(
                escapeMatchup, ready: plannedRelease, depth: depth, edge: leadingEdge, inside: leadingInside,
                extra: extra, interiorFirst: interiorFirst, outside: outsideEscape, edgeRusher: edgeRusher, seed: seed
            ) {
                actionTime = exit.decision
                cleanPocketRunDepth = exit.depth
                return finishScramble(exit.path)
            }
        } else if !pressured, open, !deep, matchup.screen == nil, targetDepth <= 4,
                  let exit = QuarterbackEscape.afterCoveredReads(
                    escapeMatchup, ready: firstRelease, depth: depth, edge: leadingEdge, inside: leadingInside,
                    extra: extra, interiorFirst: interiorFirst, outside: outsideEscape, edgeRusher: edgeRusher, seed: seed,
                    openThrow: targetDepth
                  ) {
            // His short first read is open, but the lane in front of him gains clearly more than that throw.
            actionTime = exit.decision
            cleanPocketRunDepth = exit.depth
            return finishScramble(exit.path)
        } else if !pressured, !open, next == nil, matchup.screen == nil, let duties = matchup.duties {
            // He never moved off a covered first read. Unless the outlet is open, he can take a
            // lane that is there while the protection holds instead of forcing the throw.
            let outlet = !outletAvailable(at: firstRelease) ? nil : duties.outletRead(receiver: matchup.outlet, shell: matchup.shell,
                                                            learning: matchup.coverageLearning, seed: seed).chart
            if outlet?.open != true, let exit = QuarterbackEscape.afterCoveredReads(
                escapeMatchup, ready: firstRelease, depth: depth, edge: leadingEdge, inside: leadingInside,
                extra: extra, interiorFirst: interiorFirst, outside: outsideEscape, edgeRusher: edgeRusher, seed: seed,
                impatient: true
            ) {
                actionTime = exit.decision
                cleanPocketRunDepth = exit.depth
                return finishScramble(exit.path)
            }
        }

        // Pressure begins when a defender threatens the throw; reaching the QB takes another step.
        let freePath = extraFirst && matchup.blitz?.blocker == nil
        // The leading edge is the far one when he got home first (#20).
        let leadRusher = extraFirst ? matchup.blitz?.rusher : (interiorFirst ? insideRusher : edgeRusher)
        let closingTime = travelToQB(leadRusher, lane: interiorFirst ? .interior : .edge,
                                     clock: extraFirst ? extra : (interiorFirst ? leadingInside : leadingEdge), unblocked: freePath)
        // A throw to the open read he chose, first or second, is already on its way if it beats contact.
        let chosenRelease = open ? firstRelease : (next?.read.open == true ? next?.release : nil)
        let inMotion = chosenRelease.map { $0 <= pressure + closingTime } ?? false
        if pressured && !inMotion {
            actionTime = pressure
            let recognition = chance(0.56 + (qb.skills.awareness - 65) * 0.0065
                + (pressure - 2.2) * 0.07 - (qb.style.patience - 0.5) * 0.20 - (matchup.shell == .disguise ? 0.09 : 0))
            let sawPressure = pressureRead < recognition
            let firstRusher = extraFirst ? matchup.blitz?.rusher :
                (interiorFirst ? insideRusher : edgeRusher)
            let path = QuarterbackEscape(interiorFirst: interiorFirst, edge: outsideEscape, inside: leadingInside,
                extra: extra, pressure: pressure, matchup: escapeMatchup, firstRusher: firstRusher)
            var movement = RandomSource(seed: seed ^ 0x88a3e615f9d04b27)
            let tuck = chance(0.14 + (qb.skills.speed - 65) * 0.006 + (outletAvailable(at: pressure) ? 0 : 0.14)
                + (deep ? 0.08 : 0) + (qb.style.patience - 0.5) * 0.12)
            let runsOnSight = path.isOpen && matchup.screen == nil && movement.unit() < tuck
            if sawPressure && !runsOnSight {
                // Getting rid of the ball takes a moment to react and the throwing motion. He sets his feet to throw,
                // and a rusher who has him wrapped up before the ball leaves sacks him.
                let release = pressure + delivery(qb)
                let planted = PocketMovement(setDepth: depth, release: firstRelease, pressure: pressure, interiorFirst: interiorFirst,
                                             sawPressure: false, quarterback: qb, seed: seed)
                if let rushes = pocketRushes(planted),
                   let caught = SackFinish.resolve(quarterback: qb, rushers: rushes.map(\.0), seed: seed), caught.securedAt <= release {
                    target = nil
                    actionTime = caught.firstContact
                    pressureAction = .caughtDiscarding
                    return outcome(.sacked, 0, pocket: planted)
                }
                actionTime = release
                pressureAction = .discard
                let hasOutlet = outletAvailable(at: pressure)
                if hasOutlet && matchup.screen == nil && pressure >= 1.35 {
                    target = .outlet
                } else {
                    // The hurried throw leaves from the passer's actual depth before any escape.
                    if let firstRusher, matchup.screen == nil {
                        if let flag = OffensivePassFoul.rushedDiscard(qb: qb, rusher: firstRusher,
                                                                      depth: planted.depth(at: actionTime),
                                                                      hasOutlet: hasOutlet, seed: seed) {
                            onOffensiveFoul(flag)
                        }
                    }
                    target = nil
                    return outcome(.thrownAway, 0)
                }
            } else if path.clearsRush(qb: qb, sawPressure: sawPressure, draw: escape) {
                actionTime = pressure + path.crossing
                if let chase = escapeChase(path) {
                    target = nil
                    actionTime = chase.contact
                    return outcome(.sacked, 0, chase: chase)
                }
                return finishScramble(path, from: firstRusher)
            } else if !(sawPressure && runsOnSight) && force < qb.style.coveredThrowWillingness * 0.45 && pressure >= (next?.read.readyTime ?? window) {
                if let read = next?.read {
                    secondTarget = matchup.secondRoute
                    target = read.deep ? .downfield : .underneath
                }
            } else {
                target = nil
                actionTime = pressure + closingTime
                let pocket = PocketMovement(setDepth: depth, release: firstRelease, pressure: pressure, interiorFirst: interiorFirst,
                                            sawPressure: sawPressure, quarterback: qb, seed: seed)
                return outcome(.sacked, 0, pocket: pocket)
            }
        } else if let read = next?.read {
            if read.open == true || force < qb.style.coveredThrowWillingness {
                secondTarget = matchup.secondRoute
                target = read.deep ? .downfield : .underneath
            } else if outletAvailable(at: plannedRelease) {
                target = .outlet
            } else {
                target = nil
                return outcome(.thrownAway, 0)
            }
        } else if !pressured && !open && matchup.screen == nil && outletAvailable(at: plannedRelease) {
            // He stayed on a covered first read. An aware, patient passer finds an open outlet
            // instead of forcing it; a gambler keeps trusting the first read.
            let outletOpen = matchup.duties?.outletRead(receiver: matchup.outlet, shell: matchup.shell,
                                                       learning: matchup.coverageLearning, seed: seed).chart.open == true
            var look = RandomSource(seed: seed ^ 0x5be31f0ac96d2e47)
            let findsOutlet = outletOpen && look.unit() < chance(0.50 + (qb.skills.awareness - 70) * 0.012
                + (qb.style.patience - 0.5) * 0.30 - (qb.style.risk - 0.5) * 0.40)
            if findsOutlet || (deep && force > qb.style.coveredThrowWillingness) { target = .outlet }
        }

        let outlet = target == .outlet
        let longThrow = target == .downfield
        let backRelease = matchup.backReadAlignment == .backfield && !outlet && !longThrow && secondTarget == nil
        let routeYards: Int
        if let screenDepth { routeYards = screenDepth }
        else if outlet { routeYards = ReceivingPlay.outletDepth(receiver: matchup.outlet, release: actionTime, draw: gain) }
        else if let called = secondTarget == nil ? primary : secondary { routeYards = called.depth }
        else if secondTarget == nil, let marker { routeYards = marker.depth }
        else if secondTarget == nil, hot, !outlet, !longThrow { routeYards = HotAnswer.depth(draw: gain) }
        else if secondTarget == nil, quickRoute, !outlet, !longThrow { routeYards = ReceivingPlay.quickRouteDepth(draw: gain) }
        else { routeYards = ReceivingPlay.targetDepth(qb: qb, deep: longThrow, backRelease: backRelease, draw: gain) }
        var air = ReceivingPlay.inboundsTarget(routeYards, goal: matchup.yardsToGoal, seed: seed)
        if outlet, let bracket = matchup.bracket, !matchup.finalPassingChance,
           bracket.inThrowingLane(for: matchup.outlet, airYards: air, readTime: actionTime, seed: seed),
           bracket.quarterbackSeesOutletTrap(qb, release: actionTime, pressured: pressured, seed: seed) {
            // He can sail the pass beyond the eligible outlet and keep the next down.
            target = nil
            var discard = outcome(.thrownAway, 0)
            discard.bracket?.declinedOutlet = true
            return discard
        }
        targetAirYards = air
        let catcher = outlet ? matchup.outlet : (secondTarget?.receiver ?? receiver)
        let routeAlignment = outlet ? matchup.outletAlignment : (secondTarget == nil ? matchup.primaryAlignment : matchup.secondAlignment)
        let flexedBack = catcher.id == matchup.receiver.id && matchup.backReadAlignment == .slot
        let split: ReceiverAlignment = flexedBack ? .slot : (routeAlignment ?? (catcher.position == .wr ? .outside : .attached))
        func catchPoint(_ depth: Int) -> (geometry: ThrowGeometry, travel: Double) {
            let point = ThrowGeometry.pocket(airYards: depth, alignment: split, releaseTime: actionTime, seed: seed,
                                             ownGoal: matchup.ownGoal, threeStep: threeStep)
            return (point, point.length / max(17, 24.3 + (qb.skills.power - 65) * 0.035))
        }
        var (geometry, travel) = catchPoint(air)
        let roles = matchup.routeSupport
        let routeHelp = secondTarget != nil ? (deep ? roles?.secondAfterDeep : roles?.secondAfterShort) : (longThrow ? roles?.deep : roles?.short)
        let targetBracket = matchup.bracket.flatMap { $0.receiver.id == catcher.id ? $0 : nil }
        let support = targetBracket.map { RouteSupport(defender: $0.safety, acrossField: false) } ?? (outlet ? nil : routeHelp)
        let outletRead = outlet ? matchup.duties?.outletRead(receiver: catcher, shell: matchup.shell, learning: matchup.coverageLearning, seed: seed) : nil
        let lead = outletRead?.lead ?? (secondTarget == nil ? separation - separationDraw : next?.lead ?? 0)
        let targetMarker = outlet ? matchup.duties?.outlet : (secondTarget?.defender ?? assigned)
        if (!outlet || targetBracket != nil) && matchup.screen == nil, let defender = targetMarker {
            arrival = FieldCatchPoint.arrival(receiver: catcher, defender: defender, support: support,
                shell: matchup.shell, alignment: routeAlignment, air: air, goal: matchup.yardsToGoal, vertical: longThrow,
                lead: lead, releaseTime: actionTime, travel: travel, seed: seed, bracket: targetBracket)
        }
        if air > 0, let flag = matchup.runLookLineman?.downfield(at: actionTime) {
            onOffensiveFoul(flag)
        } else if let targetMarker, !outlet, matchup.screen == nil, air > 1 {
            let contest = FieldCatchPoint.markerLeverage(receiver: catcher, defender: targetMarker, shell: matchup.shell,
                                                        air: air, vertical: longThrow, lead: lead, seed: seed)
            let closeAtBall = arrival?.defender.id == targetMarker.id ? arrival?.distance : nil
            let room = min(contest.initial, closeAtBall ?? .infinity)
            if let flag = OffensivePassFoul.pushOff(receiver: catcher, marker: targetMarker,
                                                     distanceAtBreak: room, air: air, seed: seed) {
                onOffensiveFoul(flag)
            }
        }
        var catchWindow = secondTarget == nil ? open : (next?.read.open == true)
        var windowEffect = outlet ? 0 : (catchWindow ? 0.14 : -0.21)
        if let chart = outletRead?.chart {
            let helperInLane = matchup.bracket?.inThrowingLane(for: catcher, airYards: air, readTime: actionTime, seed: seed) == true
            catchWindow = chart.open && !helperInLane
            outletChart = OutletCoverage(defenderID: chart.defenderID, open: catchWindow,
                                         expectedOpenHundredths: chart.expectedOpenHundredths)
            windowEffect = catchWindow ? 0.035 : -0.14
        }
        let canAdjustToUnderthrow = catchWindow && longThrow && air >= 20 && air < matchup.yardsToGoal
            && targetBracket == nil && matchup.screen == nil && [.wr, .te].contains(catcher.position)
        // Help that arrives after release can play the short ball, but cannot change where it was thrown.
        let placementDefender = canAdjustToUnderthrow ? targetMarker : catchDefender ?? targetMarker
        let base = placement(qb, deep: longThrow, outlet: outlet || matchup.screen != nil, airYards: air,
                             against: matchup.screen == nil ? placementDefender : nil)
        let penalty = (pressured ? 0.14 : 0) + congestion * 0.09
        let placementFactor = geometry.placementFactor(technique: qb.skills.technique, elements: matchup.throwScatter)
        let completion = chance((base + windowEffect - penalty) * placementFactor)
        let uncontestedDropRate = max(0.008, 0.046 - (catcher.skills.hands - 65) * 0.0022)
        func markerPick(_ defender: Athlete) -> InterceptionStart {
            InterceptionStart.chart(receiver: catcher, marker: defender, shell: matchup.shell, air: air, vertical: longThrow,
                lead: lead, placement: ball / completion, pattern: (secondTarget == nil ? primary : secondary)?.pattern,
                breaksAtMarker: secondTarget == nil && marker != nil, seed: seed)
        }
        var adjustedToShortThrow = false
        func supportAtThrow(side: Double) -> ReceptionPursuer? {
            guard let support else { return nil }
            if targetBracket == nil && (longThrow || air >= 20) {
                // Use the same drop and break that positioned this safety for the catch contest.
                return FieldCatchPoint.deepSupport(support, alignment: routeAlignment, shell: matchup.shell,
                    release: actionTime, seed: seed, goal: matchup.yardsToGoal).atReceiver(width: geometry.lateralDistance, sign: side)
            }
            return ReceptionHelpAssignments.safetyLandmark(support, catchWidth: geometry.lateralDistance, sign: side,
                alignment: routeAlignment, shell: matchup.shell, release: actionTime, seed: seed, yardsToGoal: matchup.yardsToGoal)
        }
        /// The pass defenders as they stood at the throw: the free underneath zones, the supporting safety and the
        /// free deep safeties, with the side of the field the ball went to. Only a loose ball uses it.
        func coverageAtThrow() -> (sign: Double, pursuers: [ReceptionPursuer]) {
            let sign = matchup.catchHelp?.sign(of: catcher, seed: seed) ?? 1
            var pursuers = matchup.catchHelp?.pursuers ?? []
            if let safety = supportAtThrow(side: sign) { pursuers.append(safety) }
            pursuers += matchup.openFieldChase?.landmarks(shell: matchup.shell, release: actionTime, seed: seed,
                                                          yardsToGoal: matchup.yardsToGoal).map(\.pursuer) ?? []
            return (sign, pursuers)
        }
        /// With no free pursuer left to end a run that stopped short of the goal, the credit goes to whichever other
        /// defender gets to the stop spot first from where the play left him: the coverage players still on the field
        /// and the rushers, who turn from the pocket at the throw. Only if none is left does the beaten defender, who
        /// recovered to run the receiver down, get it.
        func lastResortTackler(excluded: Set<Int>, beaten: Int, firstContact: Int, yardsAfterCatch: Int) -> Int {
            let coverage = coverageAtThrow()
            let pocket = -max(0, geometry.depthBehindLine - 1)
            let rushers = [matchup.rushPersonnel?.edge, matchup.interiorRush == nil ? nil : matchup.rushPersonnel?.inside,
                           matchup.blitz?.rusher, matchup.farEdge?.rusher].compactMap { $0 }
                .map { ReceptionPursuer(defender: $0, width: 0, depth: pocket) }
            var seen = excluded
            let candidates = (coverage.pursuers + rushers).filter { seen.insert($0.defender.id).inserted }
            let end = Double(air + yardsAfterCatch), width = geometry.lateralDistance * coverage.sign
            let atFinish = travel + OpenFieldChase.runTime(receiver: catcher, firstContact: firstContact, yardsAfterCatch: yardsAfterCatch)
            return candidates.min {
                $0.distanceAtArrival(width: width, depth: end, flight: atFinish) < $1.distanceAtArrival(width: width, depth: end, flight: atFinish)
            }?.defender.id ?? beaten
        }
        /// Where an interceptor's teammates were when he secured the ball, for a fumble on his return.
        func interceptedAt() {
            let coverage = coverageAtThrow()
            onContact(PassContactFacts(interception: CatchRun(catchPoint: FieldPoint(depth: Double(air), width: geometry.lateralDistance * coverage.sign),
                flight: travel, afterCatch: 0, yardsAfterCatch: 0, pursuers: coverage.pursuers, pocketDepth: geometry.depthBehindLine)))
        }
        if matchup.screen == nil, let front = matchup.throwingLane,
           let touch = ThrowingLane.deflection(front: front, edgeArrival: protectedEdge,
               insideArrival: matchup.interiorRush == nil ? nil : protectedInside, quarterback: qb, geometry: geometry,
               catchSign: front.sign(of: catcher, seed: seed), flight: travel, release: actionTime, seed: seed) {
            // The ball never reaches the receiver or his marker.
            arrival = nil
            let secured = ThrowingLane.secure(touch, underneath: matchup.duties?.outlet, flight: travel, seed: seed)
            var batted = outcome(secured == nil ? .incomplete : .intercepted, 0)
            batted.catchable = false
            batted.lineDeflection = LineDeflection(batterID: touch.rush.rusher.id, lane: touch.rush.lane,
                                                   spot: touch.spot, width: touch.width, catcherID: secured?.id)
            if secured == nil {
                batted.breakupByID = touch.rush.rusher.id
                batted.breakupContact = .line
            } else {
                let coverage = coverageAtThrow()
                onContact(PassContactFacts(interception: CatchRun(catchPoint: FieldPoint(depth: touch.spot, width: touch.width),
                    flight: 0.15, afterCatch: 0, yardsAfterCatch: 0, pursuers: coverage.pursuers, pocketDepth: geometry.depthBehindLine)))
            }
            return batted
        }
        if ball >= completion {
            let interception = chance(0.04 + (catchWindow || (outlet && matchup.duties == nil) ? 0 : 0.065) + (pressured ? 0.04 : 0)
                + (longThrow ? 0.025 : 0))
            if let arrival, arrival.defender.id == targetMarker?.id {
                // The throw is off the receiver's line. Only the defender who reached him
                // can make this play. The harder errors to field can still be knocked away.
                let ordinaryHold = 0.66
                let opportunity = min(1, interception / ordinaryHold)
                if turnover < opportunity {
                    let grip = (arrival.defender.skills.hands - 75) * 0.006
                    let reach = (0.6 - arrival.distance) * 0.09
                    let secure = min(0.94, max(0.28, ordinaryHold + grip + reach))
                    let caught = turnover < opportunity * secure
                    var play = outcome(caught ? .intercepted : .incomplete, 0)
                    play.catchable = false
                    play.interceptionAttemptID = arrival.defender.id
                    if caught {
                        play.interceptionStart = markerPick(arrival.defender)
                        interceptedAt()
                    }
                    if !caught {
                        play.breakupByID = arrival.defender.id
                        play.breakupContact = .ball
                    }
                    return play
                }
            }
            let choseInterception = turnover < interception
            var misplacedPick: InterceptionStart?
            if choseInterception, catchDefender == nil || catchDefender?.id == targetMarker?.id,
               let targetMarker { misplacedPick = markerPick(targetMarker) }
            // A short throw can go straight to its target's marker only if he saw it coming.
            let blindShortMarker = catchDefender == nil && air < FieldCatchPoint.markerChartDepth
                && matchup.screen == nil && misplacedPick?.drove == false
            var miss = outcome(choseInterception && !blindShortMarker ? .intercepted : .incomplete, 0)
            miss.catchable = false
            if miss.result == .intercepted {
                miss.interceptionStart = misplacedPick
                interceptedAt()
            }
            // Only a reachable, otherwise catchable throw can become a breakup. A tight
            // window can also force a miss without the defender contacting ball or receiver.
            let openWindow = chance((base + (outlet ? 0.035 : 0.14) - penalty) * placementFactor)
            if miss.result == .incomplete && !catchWindow && ball < openWindow && catchDraw >= uncontestedDropRate,
               let defender = catchDefender ?? (outlet ? matchup.duties?.outlet : (secondTarget?.defender ?? assigned)) {
                var contest = RandomSource(seed: seed ^ 0x991c4d158fba20e7)
                let reach = chance(0.62 + (defender.skills.technique - catcher.skills.technique) * 0.008
                                   + (defender.skills.awareness - 65) * 0.003)
                if contest.unit() < reach {
                    miss.breakupByID = defender.id
                    miss.breakupContact = contest.unit() < chance(0.58 + (defender.skills.hands - 65) * 0.006) ? .ball : .receiver
                } else if let arrival,
                          FieldCatchPoint.recoversToBall(arrival, receiver: catcher, placement: ball / openWindow, seed: seed) {
                    // The ball was inside an open receiver's catch window. Credit the marker
                    // only when he tracked the ball and physically reached it first.
                    miss.breakupByID = arrival.defender.id
                    miss.breakupContact = .ball
                }
            }
            // An open receiver on a deep route can come back for a ball thrown short of him in the field.
            guard miss.result == .incomplete, miss.breakupByID == nil, canAdjustToUnderthrow,
                  let marker = targetMarker,
                  let reach = FieldCatchPoint.adjustToShortThrow(geometry: geometry, flight: travel, quarterback: qb,
                      receiver: catcher, marker: arrival, miss: (ball - completion) / (1 - completion), elements: matchup.throwScatter, seed: seed)
            else {
                // All catch and interception decisions have already been made.
                guard miss.result == .incomplete, miss.breakupByID == nil else { return miss }
                let scatter = ball >= openWindow ? (ball - openWindow) / (1 - openWindow) : nil
                if let error = scatter {
                    if let arrival, FieldCatchPoint.recoversOffTargetThrow(arrival, receiver: catcher, geometry: geometry,
                                                                          quarterback: qb, miss: error, elements: matchup.throwScatter, seed: seed) {
                        miss.breakupByID = arrival.defender.id
                        miss.breakupContact = .ball
                    } else if matchup.screen == nil, let help = matchup.catchHelp, !help.pursuers.isEmpty {
                        let spot = FieldCatchPoint.offTargetBall(geometry: geometry, quarterback: qb, miss: error, elements: matchup.throwScatter, seed: seed)
                        if let defender = help.defenderAtOffTargetBall(receiver: catcher, geometry: geometry, flight: travel,
                                                                      miss: spot, yardsToGoal: matchup.yardsToGoal, seed: seed) {
                            miss.breakupByID = defender
                            miss.breakupContact = .ball
                            // The ball came down away from the receiver, so the free defender who reached it is the
                            // defender at the ball, not the marker still with the receiver.
                            miss.catchPointDefenderID = defender
                        }
                    }
                }
                // Below the catch-chart cutoff the assigned marker still has a position at arrival.
                // Credit a touch only if he followed the ball and can reach it before the receiver.
                if miss.breakupByID == nil, !outlet, matchup.screen == nil, targetBracket == nil, let targetMarker {
                    let marker = FieldCatchPoint.marker(receiver: catcher, defender: targetMarker, shell: matchup.shell,
                        air: air, vertical: longThrow, lead: lead, seed: seed).arrival
                    let touched: Bool
                    if let error = scatter {
                        touched = FieldCatchPoint.recoversOffTargetThrow(marker, receiver: catcher, geometry: geometry,
                            quarterback: qb, miss: error, elements: matchup.throwScatter, seed: seed)
                    } else {
                        touched = FieldCatchPoint.recoversToBall(marker, receiver: catcher, placement: ball / openWindow, seed: seed)
                    }
                    if touched {
                        miss.breakupByID = marker.defender.id
                        miss.breakupContact = .ball
                        miss.catchPointDefenderID = marker.defender.id
                        miss.missedThrowBreakup = .trackedMarker
                    }
                }
                // An unbracketed supporting safety can drive from his own landmark. He is not
                // one of the free underneath zones, so check him only after their existing credit.
                if miss.breakupByID == nil, let error = scatter, !outlet, matchup.screen == nil, targetBracket == nil,
                   let help = matchup.catchHelp, let safety = supportAtThrow(side: help.sign(of: catcher, seed: seed)),
                   !help.pursuers.contains(where: { $0.defender.id == safety.defender.id }) {
                    let spot = FieldCatchPoint.offTargetBall(geometry: geometry, quarterback: qb, miss: error,
                                                           elements: matchup.throwScatter, seed: seed)
                    let supportOnly = ReceptionHelpAssignments(pursuers: [safety], leftReceivers: help.leftReceivers,
                                                               backID: help.backID)
                    if let defender = supportOnly.defenderAtOffTargetBall(receiver: catcher, geometry: geometry, flight: travel,
                        miss: spot, yardsToGoal: matchup.yardsToGoal, seed: seed) {
                        miss.breakupByID = defender
                        miss.breakupContact = .ball
                        miss.catchPointDefenderID = defender
                        miss.missedThrowBreakup = .supportingSafety
                    }
                }
                return miss
            }
            air -= reach.short
            targetAirYards = air
            // He caught it at the shorter spot, so the run after the catch and any help start there.
            (geometry, travel) = catchPoint(air)
            cameBackYards = reach.short
            arrival = reach.atBall
            if reach.touched {
                // The defender at the catch point, his marker or the safety who reached it, was watching the same
                // ball and gets a hand on it first.
                var defended = outcome(.incomplete, 0)
                defended.catchable = false
                defended.breakupByID = reach.atBall?.defender.id ?? marker.id
                defended.breakupContact = .ball
                return defended
            }
            adjustedToShortThrow = true
        }
        // An open receiver catches or drops it on his own. In a tight window the defender arriving with the ball
        // contests the catch, so the receiver's hands count against that defender's hit (#320).
        let contested = !catchWindow && !outlet
        let handsAnchor = (contested ? catchDefender ?? targetMarker : nil).map { contestHit($0) - openingContestHitEdge } ?? 65
        let dropRate = max(0.008, 0.046 - (catcher.skills.hands - handsAnchor) * 0.0022 + (contested ? 0.025 : 0))
        if catchDraw < dropRate {
            var incomplete = outcome(.incomplete, 0)
            incomplete.catchable = true
            // When a charted defender's contest dislodges a catch the receiver otherwise makes,
            // file the existing incompletion as a breakup instead of a drop.
            if contested, catchDraw >= uncontestedDropRate, let catchDefender {
                incomplete.breakupByID = catchDefender.id
                incomplete.breakupContact = .receiver
            } else {
                incomplete.drop = true
            }
            return incomplete
        }
        if !adjustedToShortThrow, catchWindow, let arrival, arrival.defender.id == targetMarker?.id,
           FieldCatchPoint.recoversToBall(arrival, receiver: catcher, placement: ball / completion, seed: seed) {
            var defended = outcome(.incomplete, 0)
            defended.catchable = false
            defended.breakupByID = arrival.defender.id
            defended.breakupContact = .ball
            return defended
        }
        // On a ball the receiver came back for, the defender who reached it has already had his chance at it.
        if !adjustedToShortThrow, let arrival, arrival.defender.id == support?.defender.id,
           let result = FieldCatchPoint.challenge(arrival, receiver: catcher, quarterback: qb, placement: ball / completion, seed: seed) {
            var defended = outcome(result, 0)
            defended.catchable = false
            if result == .incomplete {
                defended.breakupByID = arrival.defender.id
                defended.breakupContact = .ball
            }
            return defended
        }
        if !adjustedToShortThrow, !outlet, matchup.screen == nil, (1...10).contains(matchup.yardsToGoal),
           air >= matchup.yardsToGoal, let marker = targetMarker {
            // Open the extra short-window contest only after the normal interception and drop decisions.
            let endZoneArrival = arrival ?? FieldCatchPoint.arrival(receiver: catcher, defender: marker, support: support,
                shell: matchup.shell, alignment: routeAlignment, air: air, goal: matchup.yardsToGoal, vertical: longThrow,
                lead: lead, releaseTime: actionTime, travel: travel, seed: seed, bracket: targetBracket,
                includeShortEndZoneMarker: true)
            if let endZoneArrival, endZoneArrival.defender.id == marker.id, endZoneArrival.position.forward > 0.30,
               FieldCatchPoint.challenge(endZoneArrival, receiver: catcher, quarterback: qb,
                                         placement: ball / completion, seed: seed) != nil {
                arrival = endZoneArrival
                var defended = outcome(.incomplete, 0)
                defended.catchable = false
                defended.breakupByID = endZoneArrival.defender.id
                defended.breakupContact = .ball
                return defended
            }
        }
        let block = matchup.screen?.block(receiver: catcher, seed: seed)
        let afterCatch: Int
        var catchPursuit: CatchPursuit?
        var catchLeverage: CatchLeverage?
        var screenRecovery: ScreenRecovery?
        var missedGap: Int?
        // The credited stop came from a defender who was not there in time (#435). He cannot have pushed the receiver out.
        var stopUnreached = false
        if air >= matchup.yardsToGoal {
            afterCatch = 0
        } else if let screen = matchup.screen, let block {
            let gain = screen.runAfterCatch(receiver: catcher, air: air, sealed: block.sealed, seed: seed)
            let recovery = screen.recovery(after: gain, receiver: catcher, sealed: block.sealed, geometry: geometry,
                                           release: actionTime, flight: travel, seed: seed)
            afterCatch = recovery?.yards ?? gain.yards
            if let recovery {
                screenRecovery = recovery.chart
                onTackle(TackleCredit(playerID: recovery.chart.rusherID))
            } else if let tackler = gain.tackler {
                // The defender who met the receiver holds him at the spot. Help never moves it.
                let primary = tackler == screen.pursuit.id ? screen.pursuit : screen.force
                let assist = tackler == primary.id && air + gain.yards < matchup.yardsToGoal ? screen.helper(primary: primary,
                    receiver: catcher, yardsAfterCatch: gain.yards, sealed: block.sealed, geometry: geometry, release: actionTime,
                    flight: travel, shell: matchup.shell, underneath: matchup.catchHelp?.pursuers ?? [], seed: seed,
                    yardsToGoal: matchup.yardsToGoal) : nil
                onTackle(TackleCredit(playerID: tackler, assistID: assist?.id, shared: assist?.shared))
            } else if let beaten = gain.beaten {
                // Follow the next defender to the end of the run. A score leaves nobody to finish it.
                let stop = air + gain.yards < matchup.yardsToGoal ? screen.tackler(after: gain, receiver: catcher, air: air,
                    release: actionTime, flight: travel, shell: matchup.shell, seed: seed, yardsToGoal: matchup.yardsToGoal) : nil
                let finisher = air + gain.yards < matchup.yardsToGoal ? stop.map(\.defender.id)
                    ?? lastResortTackler(excluded: [beaten.id, screen.force.id, screen.pursuit.id], beaten: beaten.id,
                                         firstContact: gain.firstContact, yardsAfterCatch: gain.yards) : nil
                stopUnreached = finisher != nil && stop?.reached != true
                if let finisher { onTackle(TackleCredit(playerID: finisher)) }
                catchPursuit = CatchPursuit(beatenDefenderID: beaten.id, supportTacklerID: finisher)
                missedGap = gain.yards - gain.firstContact
            }
        } else if (backRelease || outlet), let marker = targetMarker, let duties = matchup.duties {
            // The nearest other underneath assignment has the first pursuit angle to the flat.
            let defender = targetBracket == nil ? marker : (catchDefender ?? marker)
            let help = defender.id == marker.id ? [duties.short, duties.outlet, duties.deep].first { $0.id != marker.id } : marker
            let gain = ReceivingPlay.flatGain(receiver: catcher, defender: defender, help: help, air: air, room: matchup.yardsToGoal - air,
                open: catchWindow, shell: matchup.shell, rotating: duties.rotatingID == defender.id, seed: seed)
            afterCatch = gain.yards
            if let tackler = gain.tackler {
                // Only the defender who met the receiver can be holding him. Help never moves the spot.
                let held = tackler == defender.id && gain.pursuit == nil
                let assist = held ? matchup.catchHelp?.helper(receiver: catcher, primary: defender, geometry: geometry,
                    flight: travel, yardsAfterCatch: gain.yards,
                    safety: nil, alignment: routeAlignment, shell: matchup.shell, release: actionTime, seed: seed,
                    yardsToGoal: matchup.yardsToGoal) : nil
                onTackle(TackleCredit(playerID: tackler, assistID: assist?.id, shared: assist?.shared))
            } else if let beaten = gain.pursuit?.beatenDefenderID, let gap = gain.missedGap, air + gain.yards < matchup.yardsToGoal {
                // He beat the first defender and the next underneath angle. Someone still has to run him down.
                let excluded = Set([beaten, defender.id, help?.id].compactMap { $0 })
                let stop = matchup.openFieldChase?.tackler(receiver: catcher, excluded: excluded,
                    geometry: geometry, flight: travel, firstContact: gain.yards - gap, yardsAfterCatch: gain.yards,
                    shell: matchup.shell, release: actionTime, seed: seed, yardsToGoal: matchup.yardsToGoal)
                let finisher = stop?.defender.id
                    ?? lastResortTackler(excluded: excluded, beaten: beaten, firstContact: gain.yards - gap, yardsAfterCatch: gain.yards)
                stopUnreached = stop?.reached != true
                onTackle(TackleCredit(playerID: finisher))
            }
            catchPursuit = gain.pursuit
            missedGap = gain.missedGap
        } else if !outlet, !backRelease, air > 0, let assignedDefender = targetMarker {
            let firstTackler = catchDefender ?? assignedDefender
            let safety = support?.defender.id == firstTackler.id ? nil : support
            var runMarker = arrival.flatMap { $0.defender.id == assignedDefender.id ? $0 : nil }
            if arrival == nil, longThrow, air >= 30, catchWindow, !adjustedToShortThrow {
                // A marker outside the contest can still pursue from where the route left him.
                runMarker = FieldCatchPoint.marker(receiver: catcher, defender: assignedDefender, shell: matchup.shell,
                                                  air: air, vertical: longThrow, lead: lead, seed: seed).arrival
            }
            let approach = runMarker.map { markerAtCatch in
                RouteCatchRun.Contact(receiver: catcher, marker: markerAtCatch, placement: ball / completion,
                    vertical: longThrow, pattern: (secondTarget == nil ? primary : secondary)?.pattern,
                    breaksAtMarker: secondTarget == nil && marker != nil, air: air, lead: lead)
            }
            let rally = matchup.catchHelp.flatMap { help in
                RouteCatchRun.rally(receiver: catcher, pursuers: help.pursuers, excluded: [firstTackler.id, assignedDefender.id],
                                    width: geometry.lateralDistance * help.sign(of: catcher, seed: seed), air: air, flight: travel)
            }
            // The supporting safety runs from his own spot, the same one that contests the catch and helps after it.
            let side = matchup.catchHelp?.sign(of: catcher, seed: seed) ?? 1
            let deepThrow = longThrow || air >= 20
            let safetyChase = targetBracket == nil ? safety.map {
                ReceptionHelpAssignments.supportPursuer($0, geometry: geometry, sign: side, alignment: routeAlignment, shell: matchup.shell,
                    release: actionTime, seed: seed, yardsToGoal: matchup.yardsToGoal, deep: deepThrow, flight: travel)
            } : nil
            let supportMeets = safetyChase.flatMap {
                RouteCatchRun.supportMeeting(receiver: catcher, safety: $0, width: geometry.lateralDistance * side, air: air, flight: travel)
            }
            let run = RouteCatchRun.resolve(receiver: catcher, defender: firstTackler, support: safety, air: air,
                                            vertical: longThrow, open: catchWindow && catchDefender == nil,
                                            releaseLead: lead, yardsToGoal: matchup.yardsToGoal, shell: matchup.shell, approach: approach,
                                            rally: rally, supportMeets: supportMeets, seed: seed)
            let metFirst = run.rallied ?? firstTackler
            // When someone else met him first, his marker chases from where the catch left him.
            let firstArrival = arrival?.defender.id == firstTackler.id ? arrival
                : FieldCatchPoint.marker(receiver: catcher, defender: firstTackler, shell: matchup.shell, air: air,
                                         vertical: longThrow, lead: lead, seed: seed).arrival
            let markerPosition = firstArrival?.position
            let chasingMarker = metFirst.id == firstTackler.id ? nil : markerPosition.map {
                ReceptionPursuer(defender: firstTackler, width: geometry.lateralDistance * side + $0.lateral * side,
                                 depth: Double(air) + $0.forward, depthSpeed: approach?.upfieldPace ?? 0, since: travel)
            }
            if let tackler = run.tackler {
                // The high safety is placed for an unbracketed route: at his landmark on an intermediate
                // one, and where the catch point left him on a deep one.
                let held = tackler == metFirst.id && run.pursuit == nil
                // The hold follows how he was met: by his marker from where the catch left him, or by the
                // defender who got there first, at the speed and angle of that defender's own run.
                let heldContact = metFirst.id == firstTackler.id
                    ? (approach ?? firstArrival.map {
                        RouteCatchRun.Contact(receiver: catcher, marker: $0, placement: ball / completion, vertical: longThrow,
                                              pattern: (secondTarget == nil ? primary : secondary)?.pattern,
                                              breaksAtMarker: secondTarget == nil && marker != nil, air: air, lead: lead)
                    })?.held(by: firstTackler)
                    : run.met
                let landmark = targetBracket == nil ? safety : nil
                let assist = held ? matchup.catchHelp?.helper(receiver: catcher, primary: metFirst, geometry: geometry,
                    flight: travel, yardsAfterCatch: run.yards,
                    safety: landmark, alignment: routeAlignment, shell: matchup.shell, release: actionTime, seed: seed,
                    yardsToGoal: matchup.yardsToGoal, deep: deepThrow, catchPace: approach?.upfieldPace,
                    marker: chasingMarker, contact: heldContact) : nil
                onTackle(TackleCredit(playerID: tackler, assistID: assist?.id, shared: assist?.shared))
            } else if let beaten = run.pursuit?.beatenDefenderID, let gap = run.missedGap, air + run.yards < matchup.yardsToGoal {
                // He beat both pursuit angles. Someone still has to run him down.
                let excluded = Set([beaten, firstTackler.id, metFirst.id, safety?.defender.id].compactMap { $0 })
                let stop = matchup.openFieldChase?.tackler(receiver: catcher, excluded: excluded,
                    geometry: geometry, flight: travel, firstContact: run.yards - gap, yardsAfterCatch: run.yards,
                    shell: matchup.shell, release: actionTime, seed: seed, yardsToGoal: matchup.yardsToGoal)
                let finisher = stop?.defender.id
                    ?? lastResortTackler(excluded: excluded, beaten: beaten, firstContact: run.yards - gap, yardsAfterCatch: run.yards)
                stopUnreached = stop?.reached != true
                onTackle(TackleCredit(playerID: finisher))
            }
            catchLeverage = approach?.leverage
            afterCatch = run.yards
            catchPursuit = run.pursuit
            missedGap = run.missedGap
        } else {
            afterCatch = ReceivingPlay.afterCatch(speed: catcher.skills.speed, pursuit: targetMarker?.skills.speed ?? cover,
                                                 open: catchWindow, nearLine: backRelease || outlet, seed: seed)
        }
        if air + afterCatch < matchup.yardsToGoal {
            // Where the play put the players when the receiver was met. Only a fumble on this catch uses it.
            let (sign, pursuers) = coverageAtThrow()
            var run = CatchRun(catchPoint: FieldPoint(depth: Double(air), width: geometry.lateralDistance * sign), flight: travel,
                afterCatch: OpenFieldChase.runTime(receiver: catcher, firstContact: afterCatch - (missedGap ?? 0), yardsAfterCatch: afterCatch),
                yardsAfterCatch: afterCatch, pursuers: pursuers, marker: arrival.map { ($0.defender, $0.distance) },
                pocketDepth: geometry.depthBehindLine)
            run.stopUnreached = stopUnreached
            onContact(PassContactFacts(missedTackleGap: missedGap, catchRun: run))
        }
        var reception = outcome(.caught, min(air + afterCatch, matchup.yardsToGoal))
        reception.screenBlock = block
        reception.screenRecovery = screenRecovery
        reception.catchPursuit = catchPursuit
        reception.catchLeverage = catchLeverage
        reception.catchable = true
        return reception
    }
}
