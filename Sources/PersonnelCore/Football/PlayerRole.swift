import Foundation

/// Two jobs at the same position can call for different skills. The scout supplies
/// the observed baseline and uncertainty; this projection never exposes a true overall.
public struct PlayerRole {
    public let name, assignment: String
    private let primary, supporting: KeyPath<Skills, Double>
    private let preference: KeyPath<Tendencies, Double>?
    private let direction: Double
    private let film: (strong: String, weak: String)
    let collegeBenchmark: Double

    private init(_ name: String, _ assignment: String, _ primary: KeyPath<Skills, Double>,
                 _ supporting: KeyPath<Skills, Double>, _ preference: KeyPath<Tendencies, Double>? = nil, _ direction: Double = 1,
                 collegeBenchmark: Double = 0.60, film: (String, String)) {
        self.name = name
        self.assignment = assignment
        self.primary = primary
        self.supporting = supporting
        self.preference = preference
        self.direction = direction
        self.film = film
        self.collegeBenchmark = collegeBenchmark
    }

    static let runFit = Self("Run-fit linebacker", "Read the cutback, fill the lane and finish first contact.", \.awareness, \.power,
                             film: ("Kept leverage on the cutback and stopped the back at contact.",
                                    "Reached the lane late and allowed yards after contact."))
    var chartsRunFits: Bool { name == Self.runFit.name }

    static let backfieldProtection = Self("Backfield protection", "Pick up the rusher before he reaches the quarterback.",
                                          \.awareness, \.technique, film: ("Got into the rusher's path.", "Missed the assigned rusher."))
    var chartsBackfieldProtection: Bool { name == Self.backfieldProtection.name }

    /// A workout can inform a solo set even though the college hand/recognition cues
    /// did not measure an athletic trait. Use neutral opponent alignment for a draft grade.
    func protectionWorkout(at position: Position) -> [(skill: PersonnelSkill, offset: Double, share: Double)] {
        guard name == "Pass protector" else { return [] }
        switch position {
        case .ot:
            let mirror = Skills.mirrorShare(width: 0.5, speedAdvantage: 0)
            return [(.speed, Skills.lineMovementOffset, mirror), (.power, 0, Skills.edgePhysicalShare - mirror)]
        case .og, .c: return [(.power, 0, Skills.interiorAnchorShare)]
        default: return []
        }
    }

    func execution(on player: Athlete) -> Double {
        if chartsBackfieldProtection { return player.passProtectionHelp }
        if chartsRunFits { return player.skills.awareness * 0.5 + (player.skills.power + player.skills.technique) * 0.25 }
        return player.skills[keyPath: primary] * 0.60 + player.skills[keyPath: supporting] * 0.40
    }

    func filmWeight(for skill: KeyPath<Skills, Double>) -> Double {
        // A contacted rusher tests recognition, technique and strength together.
        if chartsBackfieldProtection { return 0 }
        // First contact depends jointly on strength and technique. The chart can isolate the read.
        if chartsRunFits { return skill == \.awareness ? 1 : 0 }
        if skill == primary { return 1 }
        return skill == supporting ? 0.65 : 0
    }

    func filmFinding(observed: Double) -> String { observed >= 69 ? film.strong : film.weak }

    func tendencyFit(_ player: Athlete) -> Double {
        preference.map { (player.style[keyPath: $0] - 0.5) * 9 * direction } ?? 0
    }

    func contribution(of skill: PersonnelSkill) -> Double {
        if chartsBackfieldProtection {
            if skill == .awareness { return 0.36 }
            return skill == .power || skill == .technique ? 0.32 : 0
        }
        if chartsRunFits {
            if skill == .awareness { return 0.5 }
            return skill == .power || skill == .technique ? 0.25 : 0
        }
        if skill.key == primary { return 0.60 }
        return skill.key == supporting ? 0.40 : 0
    }

    func collegeSkills(_ player: Athlete) -> (Double, Double) {
        (player.skills[keyPath: primary], player.skills[keyPath: supporting])
    }

    /// The projection from one observer's read of each skill. Club decisions and GM screens use this form.
    public func estimate(_ player: Athlete, baseline: Int, read: Skills) -> Int {
        var seen = player
        seen.skills = read
        return estimate(seen, baseline: baseline)
    }

    /// The projection from the skills on this athlete. A college game and a scouted prospect file supply their own.
    public func estimate(_ player: Athlete, baseline: Int) -> Int {
        let skills = player.skills
        let execution = self.execution(on: player)
        let preferenceFit = tendencyFit(player)
        let fit = (execution - skills.grade(at: player.position)) * 0.70 + preferenceFit
        return max(25, min(99, baseline + Int(fit.rounded())))
    }

    public static func preferred(at position: Position, in plan: StaffPlan) -> Self {
        let primary: Bool
        switch position {
        case .qb,.wr: primary = [.spread,.protected].contains(plan.offense)
        case .te: primary = plan.baseProtectionShare >= 0.45
        case .rb: primary = plan.offense == .zone
        case .ot,.og,.c: primary = plan.offense != .zone
        case .edge,.dt: primary = (plan.blitzRate ?? 0.25) >= 0.30
        case .lb where plan.baseNickelRate < 0.50: return runFit
        case .cb,.s,.lb: primary = plan.defense == .press
        case .k: primary = plan.aggression >= 0.5
        case .p: primary = plan.directionalPunts != true
        }
        return options(at: position)[primary ? 0 : 1]
    }

    public static func options(at position: Position) -> [Self] {
        switch position {
        case .qb:
            return [Self("Vertical passer", "Hold for the downfield break and drive the ball outside.", \.power, \.technique, \.vertical,
                         film: ("Drove the deep out from the far hash before the safety closed.",
                                "The ball hung on the deep out and gave the safety time to recover.")),
                    Self("Timing passer", "Identify the rush and deliver to the first open window.", \.awareness, \.technique, \.vertical, -1,
                         film: ("Released the ball before the receiver turned against pressure.",
                                "Saw the underneath break late enough for the defender to drive on it."))]
        case .wr:
            return [Self("Field stretcher", "Win the release and threaten the safety with speed.", \.speed, \.technique,
                         film: ("Stacked the corner after the release and forced help downfield.",
                                "The corner stayed on his outside shoulder through the vertical break.")),
                    Self("Possession receiver", "Read leverage and finish catches underneath.", \.hands, \.awareness,
                         film: ("Settled between defenders and held the ball through contact.",
                                "Drifted back into coverage while his quarterback looked underneath."))]
        case .te:
            return [Self("In-line blocker", "Chip the edge and help hold the pocket.", \.power, \.technique,
                         film: ("The chip knocked the edge rusher off his line and gave the tackle time to set.",
                                "The rusher slipped his outside hand before the tackle could set.")),
                    Self("Receiving tight end", "Separate from linebackers and give the QB an outlet.", \.hands, \.speed,
                         film: ("Separated across the formation and presented an outlet against pressure.",
                                "The linebacker stayed in phase and crowded the short catch."))]
        case .rb:
            return [Self("Zone runner", "Press the edge, read pursuit and wait for the cutback.", \.awareness, \.speed, \.patience,
                         film: ("Pressed the front side until pursuit opened the cutback.",
                                "Committed outside before the cutback developed.")),
                    Self("Power runner", "Hit the first crease and sustain contact behind the guards.", \.power, \.technique, \.patience, -1,
                         film: ("Stayed square behind the puller and carried the first tackler forward.",
                                "Lost momentum at first contact in a narrow crease.")), .backfieldProtection]
        case .ot,.og,.c:
            let passSet = position == .ot ? "Protect the corner against the edge rush." : "Hold the inside of the pocket against pressure."
            return [Self("Pass protector", passSet, \.technique, \.awareness,
                         film: ("Passed off the twist and met the second rusher with a balanced base.",
                                "Followed the first rusher too far and left the twist free inside.")),
                    Self("Movement blocker", "Reach the defender and seal a running lane before pursuit arrives.", \.speed, \.power,
                         film: ("Reached the defender's play-side shoulder before the back arrived.",
                                "Arrived behind the reach block and allowed penetration into the lane."))]
        case .edge,.dt:
            return [Self("Pass rusher", "Win a one-on-one and shorten the quarterback's clock.", \.technique, \.speed,
                         film: ("Beat the blocker with his hands before help could arrive.",
                                "The blocker absorbed the initial move and steered him past the pocket.")),
                    Self("Run defender", "Hold the gap and keep the linebackers clean.", \.power, \.awareness,
                         film: ("Held the point of attack and forced the runner back toward pursuit.",
                                "Chased the first step and gave the runner a crease behind him."))]
        case .lb,.s,.cb:
            let coverage = [Self("Man coverage", "Match the release and stay with an isolated receiver.", \.speed, \.technique,
                         film: ("Stayed on the receiver's hip through the break without safety help.",
                                "Lost the receiver at the break in isolated coverage.")),
                    Self("Zone coverage", "Read the quarterback and pass routes between defenders.", \.awareness, \.technique,
                         film: ("Passed off the shallow route and closed the window behind it.",
                                "Followed the shallow route and left space behind him."))]
            return position == .lb ? coverage + [runFit] : coverage
        case .k:
            return [Self("Long-range kicker", "Reach the uprights from distance.", \.power, \.technique, collegeBenchmark: 0.68,
                         film: ("Had distance to spare on long attempts without sacrificing his trajectory.",
                                "Drove long attempts low to reach the posts.")),
                    Self("Placement kicker", "Repeat the short and intermediate kick reliably.", \.technique, \.awareness, collegeBenchmark: 0.86,
                         film: ("Repeated his approach from both hashes on intermediate attempts.",
                                "His plant foot drifted when the angle changed between hashes."))]
        case .p:
            return [Self("Distance punter", "Flip field position when the club is pinned deep.", \.power, \.technique,
                         film: ("Carried the ball beyond midfield with time for coverage to arrive.",
                                "Shortened his follow-through on backed-up punts and gave up distance.")),
                    Self("Directional punter", "Place the ball near a sideline to contain the return.", \.technique, \.awareness,
                         film: ("Dropped the ball near the boundary and took away the returner's inside lane.",
                                "His sideline attempt drifted inside and left room for a return."))]
        }
    }
}
