import Foundation

public enum PlayKind: String, Codable {
    case run, completion, incompletion, interception, sack, scramble, fumble, kneel
    case kickoff, punt, fieldGoal, missedKick, offensivePenalty, defensivePenalty
}

public struct PuntFairCatch: Codable, Equatable {
    public let receiverID, gunnerID: Int
}

public struct PlayEvent: Codable, Equatable, Identifiable {
    public var id: Int
    public var quarter, seconds, offenseID, down, toGo, spot: Int
    public var kind: PlayKind
    public var yards: Int
    public var contactFumble: ContactFumble?
    public var spike: Bool?
    /// A live holding call the defense declined to keep the outcome of fourth down.
    public var declinedHoldingOn: Int?
    public var offensiveHolding: OffensiveHolding?
    /// A live defensive foul and whether the offense took it (#338). Older plays have none.
    public var defensiveFoul: DefensiveFoul?
    /// A personal foul at or after the end of a live play, marked off from where it ended (#338). Older plays have none.
    public var personalFoul: PersonalFoul?
    /// A foul before the snap and the player charged with it (#339). Older plays have none.
    public var preSnapFoul: PreSnapFoul?
    public var passerID, carrierID, targetID, defenderID: Int?
    public var firstReadID, blockerID, rusherID: Int?
    public var coverID: Int?
    public var runSupportID: Int?
    public var injuredID, recoveryWeeks: Int?
    public var returnerID, returnYards: Int?
    var interceptionRun: InterceptionRun?
    public var puntStopID: Int?
    public var tackle: TackleCredit?
    public var ranOutOfBounds: Bool?
    var completionBoundary: CompletionBoundary?
    public var puntFairCatch: PuntFairCatch?
    public var puntChart: PuntChart?
    /// A punt the return unit got a hand on (#336). Older plays have none.
    public var puntBlock: PuntBlock?
    public var onside: OnsideKick?
    public var safetyKick: SafetyKick?
    public var kickoffPlacement: KickoffPlacement?
    public var kickReturnFoul: KickReturnFoul?
    public var kickSnapFoul: KickSnapFoul?
    public var attack: Attack?
    public var coverage: Coverage?
    var personnel: ScrimmagePersonnel?
    public var extraBlocker: Bool?
    public var pressureResponse: PressureResponse?
    public var offensiveUnit: [Int] = []
    public var quarterbackChange: QuarterbackChange?
    public var defensiveUnit: [Int] = []
    public var pass: PassEvidence?
    public var offensivePassFoul: OffensivePassFoul?
    public var extraPointKickerID: Int?
    public var extraPointPersonnel: ExtraPointPersonnel?
    public var scrimmageTry: ScrimmageTry?
    public var tryCall: TryCall?
    public var tryBlockerID: Int?
    /// A defender's hand on a field goal and what became of the loose ball. Older plays have none.
    public var fieldGoalBlock: FieldGoalBlock?
    public var defensiveTryReturn: DefensiveTryReturn?
    public var runRead: RunRead?
    /// The quarterback's check from a called pass to a run behind two tight ends (#31). Absent from older gamebooks.
    public var runCheck: RunCheck?
    var handoffConcept: HandoffConcept?
    public var readOption: ReadOption?
    public var receiverMotion: ReceiverMotion?
    public var shortYardage: ShortYardageFront?
    public var sneak: QuarterbackSneak?
    public var chartedHandoff: Bool?
    /// The box assignments on a designed handoff. Older plays, sneaks, keeps, sweeps and short-yardage fronts have none.
    public var runBlocks: [RunBlock]?
    /// Defenders the handoff's blocking rules leave alone on purpose. Older plays have none.
    public var runUnblocked: [Int]?
    public var scoringSeconds: Int?
    public var points = 0
    public var scoringTeam: Int?
    public var firstDown = false
    public var timeoutTeam: Int?
    public var timeoutClock: Int?
    public var receivingTimeoutAt: Int?
    public var twoMinuteWarningClock: Int?
    public var detail = ""

    var puntFieldPosition: (receivingSpot: Int, netYards: Int)? {
        guard kind == .punt else { return nil }
        if let block = puntBlock {
            // After a score the kicking team's own goal line is where the return team's possession ended.
            let receiving = block.receivingStart ?? 100
            return (receiving, 100 - spot - receiving)
        }
        if let muff = puntChart?.muff {
            let spotAfter = muff.looseSpot == 0 && !muff.lost ? 20 : muff.looseSpot + muff.advance
            return (spotAfter, 100 - spot - spotAfter)
        }
        let landing = 100 - spot - yards
        let creditedFinish = landing <= 0 ? 20 : landing + (returnYards ?? 0)
        return (kickReturnFoul?.enforcedSpot ?? creditedFinish, 100 - spot - creditedFinish)
    }
}

public struct FilmCounts: Codable, Equatable {
    public var firstReads = 0, wonWindow = 0, catchableTargets = 0, drops = 0
    public var deepLooks = 0, deepAttempts = 0, pressuredDropbacks = 0
    public var passBlocks = 0, pressuresAllowed = 0
    public var coverageReads, openWindowsAllowed, timesTargeted, catchesAllowed, rushOpportunities: Int?

    /// A charted first read can stay closed without recording an open-window event.
    var firstReadWindowSummary: String? {
        guard let reads = coverageReads, reads > 0 else { return nil }
        let openings = openWindowsAllowed ?? 0
        if reads == 1 { return "1 charted first read · " + (openings > 0 ? "receiver got open" : "window stayed closed") }
        return "\(openings)/\(reads) first-read windows allowed"
    }
    public var blockingReference, rushingReference: PressureReference?
    public var rushPressureSample: RushPressureSample?
    public var assignments: ProAssignments?
    public var receivingAlignment: ReceivingAlignmentTotals?
    public var receivingDepth: ReceivingDepth?
    public var outletTargets: ReceiverOutletSample?
    public var sackProtection: SackProtection?
    public var quarterbackReads: QuarterbackReadSample?
    func expectedOpenWindows(legacyRate: Double) -> Double {
        let sample = assignments?.coverageReference
        let older = max(0, (coverageReads ?? 0) - (sample?.reads ?? 0))
        return (sample?.expected ?? 0) + Double(older) * legacyRate
    }
    mutating func merge(_ other: FilmCounts) {
        if let sample = other.quarterbackReads {
            if quarterbackReads == nil { quarterbackReads = sample } else { quarterbackReads?.add(sample) }
        }
        if let sample = other.sackProtection {
            if sackProtection == nil { sackProtection = sample } else { sackProtection?.add(sample) }
        }
        if let sample = other.receivingAlignment {
            if receivingAlignment == nil { receivingAlignment = sample } else { receivingAlignment?.add(sample) }
        }
        if let sample = other.receivingDepth {
            if receivingDepth == nil { receivingDepth = sample } else { receivingDepth?.add(sample) }
        }
        if let sample = other.outletTargets {
            if outletTargets == nil { outletTargets = sample } else { outletTargets?.add(sample) }
        }
        firstReads += other.firstReads; wonWindow += other.wonWindow
        catchableTargets += other.catchableTargets; drops += other.drops
        deepLooks += other.deepLooks; deepAttempts += other.deepAttempts; pressuredDropbacks += other.pressuredDropbacks
        passBlocks += other.passBlocks; pressuresAllowed += other.pressuresAllowed
        if let reads = other.coverageReads {
            coverageReads = (coverageReads ?? 0) + reads
            openWindowsAllowed = (openWindowsAllowed ?? 0) + (other.openWindowsAllowed ?? 0)
            timesTargeted = (timesTargeted ?? 0) + (other.timesTargeted ?? 0)
            catchesAllowed = (catchesAllowed ?? 0) + (other.catchesAllowed ?? 0)
        }
        if let rushes = other.rushOpportunities { rushOpportunities = (rushOpportunities ?? 0) + rushes }
        if let sample = other.blockingReference { blockingReference = sample.combined(with: blockingReference) }
        if let sample = other.rushingReference { rushingReference = sample.combined(with: rushingReference) }
        if let incoming = other.rushPressureSample {
            var sample = rushPressureSample ?? RushPressureSample()
            sample.add(incoming)
            rushPressureSample = sample
        }
        if let work = other.assignments {
            if assignments == nil { assignments = work } else { assignments?.add(work) }
        }
    }
}

/// League pressure rates on comparable calls. Only charted work enters the reference.
public struct PressureReference: Codable, Equatable {
    public private(set) var sets = 0, pressures = 0
    private var expectedHundredths = 0
    /// The same expectation in thousandths (#592), so the three-step rates keep their tenths. Optional: a record
    /// saved before #592 has only hundredths and reads them as before.
    private var expectedThousandths: Int?

    // Per 100 assignments. Within each route depth: a four-man rush, a five-man rush, then both with an edge chip.
    // Rates are the league's first charted pressures on the same calls (a free rusher who forced the passer's
    // hand, #446), measured on the current engine across twelve league calendars (#292). An underneath first
    // read off a quick game's three-step drop leaves sooner, so it has its own underneath rates.
    private static let edgeRates = [9, 6, 5, 5, 16, 12, 10, 9]
    private static let interiorRates = [6, 7, 6, 7, 11, 14, 10, 12]
    // The three-step rates are per 1,000 assignments (#592): rounded to whole points per 100 they ran about 14% low.
    private static let edgeThreeStepRates = [34, 20, 13, 17]
    private static let interiorThreeStepRates = [22, 18, 21, 23]
    private static let historicalRates = [10, 18, 5, 11, 41, 49, 28, 41]

    // When the back helps inside, the edge gets a solo rush on the same dropback.
    private static let edgeWithInsideHelp = [6, 5, 12, 7]
    private static let interiorWithInsideHelp = [4, 7, 8, 12]
    // Off a three-step drop, pooled over four- and five-man rushes: too few five-man sets to measure apart.
    private static let edgeWithInsideHelpThreeStep = [19, 17]
    private static let interiorWithInsideHelpThreeStep = [19, 17]

    // A rusher no one blocked: interior then edge, each underneath then deep; off a three-step drop,
    // interior then edge underneath. Measured first pressures.
    private static let unblockedRates = [27, 65, 15, 48]
    private static let unblockedThreeStepRates = [151, 62]

    /// `manPressure` means a fifth rusher came. Before #66 every five-man rush was a Pressure man call.
    /// `threeStep` is an underneath first read off a quick game's three-step drop (#256).
    init(deep: Bool, helped: Bool, manPressure: Bool, pressured: Bool, lane: RushLane? = nil, helpLane: RushLane = .edge,
         unblocked: Bool = false, threeStep: Bool = false) {
        let index = (deep ? 4 : 0) + (helped ? 2 : 0) + (manPressure ? 1 : 0)
        let quick = threeStep && !deep, call = (helped ? 2 : 0) + (manPressure ? 1 : 0)
        let thousandths: Int
        switch lane {
        case let lane? where unblocked && quick:
            thousandths = Self.unblockedThreeStepRates[lane == .edge ? 1 : 0]
        case .edge where quick && helped && helpLane == .interior:
            thousandths = Self.edgeWithInsideHelpThreeStep[manPressure ? 1 : 0]
        case .interior where quick && helped && helpLane == .interior:
            thousandths = Self.interiorWithInsideHelpThreeStep[manPressure ? 1 : 0]
        case .edge where quick && !unblocked: thousandths = Self.edgeThreeStepRates[call]
        case .interior where quick && !unblocked: thousandths = Self.interiorThreeStepRates[call]
        case let lane? where unblocked:
            thousandths = 10 * Self.unblockedRates[(lane == .edge ? 2 : 0) + (deep ? 1 : 0)]
        case .edge where helped && helpLane == .interior:
            thousandths = 10 * Self.edgeWithInsideHelp[(deep ? 2 : 0) + (manPressure ? 1 : 0)]
        case .interior where helped && helpLane == .interior:
            thousandths = 10 * Self.interiorWithInsideHelp[(deep ? 2 : 0) + (manPressure ? 1 : 0)]
        case .edge: thousandths = 10 * Self.edgeRates[index]
        case .interior: thousandths = 10 * Self.interiorRates[index]
        case nil: thousandths = 10 * Self.historicalRates[index]
        }
        expectedThousandths = thousandths
        expectedHundredths = (thousandths + 5) / 10
        sets = 1
        pressures = pressured ? 1 : 0
    }
    func combined(with other: Self?) -> Self {
        guard let other else { return self }
        var sum = self
        sum.sets += other.sets
        sum.pressures += other.pressures
        sum.expectedHundredths += other.expectedHundredths
        sum.expectedThousandths = thousandths + other.thousandths
        return sum
    }
    /// Thousandths whether or not the record was saved before #592.
    private var thousandths: Int { expectedThousandths ?? 10 * expectedHundredths }
    public var expected: Double { Double(thousandths) / 1000 }

    /// The play's first read went underneath off a quick game's three-step drop: no deep look, screen or marker route.
    static func threeStep(_ event: PlayEvent, _ pass: PassEvidence) -> Bool {
        event.attack == .quick && !pass.lookedDeep && pass.screen == nil && pass.firstBreakAtMarker == nil
            && pass.fullDrop != true
    }
    func benchmark(total: Int) -> String {
        let value = String(format: "%.1f expected", expected)
        return total == sets ? value : "\(value) on \(sets) comparable snaps"
    }
    public var summary: String {
        let benchmark = String(format: "%.1f", expected)
        return "\(pressures) pressures on \(sets) comparable snaps · \(benchmark) expected on comparable calls."
    }
}

extension Optional where Wrapped == PressureReference {
    /// Older snaps retain their original benchmark when a season straddles an update.
    func expectedPressures(total: Int, legacyRate: Double) -> Double {
        let older = max(0, total - (self?.sets ?? 0))
        return (self?.expected ?? 0) + Double(older) * legacyRate
    }
}

public struct PickupWork: Codable, Equatable {
    public var sets = 0, contacts = 0, releases = 0
    var expectedHundredths = 0

    mutating func add(_ other: Self) {
        sets += other.sets
        contacts += other.contacts
        releases += other.releases
        expectedHundredths += other.expectedHundredths
    }

    public var summary: String {
        "\(contacts) successful \(contacts == 1 ? "chip" : "chips") on \(sets) \(sets == 1 ? "pickup" : "pickups"). Bought time for the intended read on \(releases)."
    }

    var contactsAboveExpected: Double { Double(contacts) - Double(expectedHundredths) / 100 }
}

public struct CheckdownWork: Codable, Equatable {
    public var targets = 0, openings = 0, catches = 0, picks = 0
    var expectedOpenHundredths = 0
    var windowsDeniedAboveExpected: Double { Double(expectedOpenHundredths) / 100 - Double(openings) }

    mutating func add(_ other: Self) {
        targets += other.targets
        openings += other.openings
        catches += other.catches
        picks += other.picks
        expectedOpenHundredths += other.expectedOpenHundredths
    }

    public var summary: String {
        "Checkdown coverage · \(catches) \(catches == 1 ? "catch" : "catches") on \(targets) \(targets == 1 ? "throw" : "throws"), \(picks) \(picks == 1 ? "interception" : "interceptions"). Stayed with the outlet on \(targets - openings)."
    }
}

public struct SecondRouteWork: Codable, Equatable {
    public var reads = 0, openings = 0, targets = 0, catches = 0
    var expectedOpenHundredths = 0
    var windowsDeniedAboveExpected: Double { Double(expectedOpenHundredths) / 100 - Double(openings) }

    mutating func add(_ other: Self) {
        reads += other.reads
        openings += other.openings
        targets += other.targets
        catches += other.catches
        expectedOpenHundredths += other.expectedOpenHundredths
    }

    private var catchResult: String { targets > 0 ? "\(catches)/\(targets) caught" : "no targets" }
    public var receiving: String {
        reads > 0 ? "Second read · open on \(openings)/\(reads) · \(catchResult)" : "No second-read routes charted"
    }
    public var defending: String {
        reads > 0 ? "Second-read coverage · closed \(reads - openings)/\(reads) · \(catchResult)" : "No second-read coverage charted"
    }
}

public struct PocketTimingSample: Codable, Equatable {
    public var reads = 0, cleanWindows = 0, interrupted = 0

    mutating func add(_ other: Self) {
        reads += other.reads
        cleanWindows += other.cleanWindows
        interrupted += other.interrupted
    }

    public var summary: String { "\(reads) second reads · \(cleanWindows) open in a clean pocket · \(interrupted) cut short" }
}

public struct ProgressionWork: Codable, Equatable {
    public var decisions = 0, secondThrows = 0, pressures = 0
    public var timing: PocketTimingSample?
    mutating func add(_ other: Self) {
        decisions += other.decisions
        secondThrows += other.secondThrows
        pressures += other.pressures
        if let sample = other.timing {
            if timing == nil { timing = sample } else { timing?.add(sample) }
        }
    }
    public var summary: String { "\(decisions) progressions · \(secondThrows) second-read throws · \(pressures) late pressures" }
}

public struct CoverageReference: Codable, Equatable {
    public var reads = 0
    var expectedHundredths = 0
    public var expected: Double { Double(expectedHundredths) / 100 }
}

/// The helper's result against the rusher assigned to this particular blocker.
public struct ChipContact: Codable, Equatable {
    public private(set) var made = 0, missed = 0
    mutating func record(_ contact: Bool) {
        if contact { made += 1 } else { missed += 1 }
    }
    mutating func add(_ other: Self) { made += other.made; missed += other.missed }
}

/// Counts assignments that survived enforcement. A defensive snap against a run
/// establishes exposure to the play without awarding a tackle or a gap win.
public struct ProAssignments: Codable, Equatable {
    public var carries = 0, blocks = 0, runsFaced = 0, wideZone = 0
    public var soloSets = 0, aidedSets = 0, manReads = 0, zoneReads = 0
    public var chipContact: ChipContact?
    var lineHelpGiven, lineHelpReceived: Int?
    public var pickups: PickupWork?
    public var checkdowns: CheckdownWork?
    public var secondRoutes, secondCoverage: SecondRouteWork?
    public var progressions: ProgressionWork?
    public var coverageReference: CoverageReference?
    var manWindows, zoneWindows: CoverageWindowSample?

    mutating func add(_ other: Self) {
        carries += other.carries; blocks += other.blocks; runsFaced += other.runsFaced; wideZone += other.wideZone
        soloSets += other.soloSets; aidedSets += other.aidedSets; manReads += other.manReads; zoneReads += other.zoneReads
        if let chip = other.chipContact { chipContact = chipContact ?? ChipContact(); chipContact?.add(chip) }
        if let count = other.lineHelpGiven { lineHelpGiven = (lineHelpGiven ?? 0) + count }
        if let count = other.lineHelpReceived { lineHelpReceived = (lineHelpReceived ?? 0) + count }
        if let chart = other.pickups { pickups = pickups ?? PickupWork(); pickups?.add(chart) }
        if let chart = other.checkdowns { checkdowns = checkdowns ?? CheckdownWork(); checkdowns?.add(chart) }
        if let work = other.secondRoutes { secondRoutes = secondRoutes ?? SecondRouteWork(); secondRoutes?.add(work) }
        if let work = other.secondCoverage { secondCoverage = secondCoverage ?? SecondRouteWork(); secondCoverage?.add(work) }
        if let work = other.progressions { progressions = progressions ?? ProgressionWork(); progressions?.add(work) }
        if let work = other.manWindows { manWindows = manWindows ?? CoverageWindowSample(); manWindows?.add(work) }
        if let work = other.zoneWindows { zoneWindows = zoneWindows ?? CoverageWindowSample(); zoneWindows?.add(work) }
        if let sample = other.coverageReference {
            var pooled = coverageReference ?? CoverageReference()
            pooled.reads += sample.reads
            pooled.expectedHundredths += sample.expectedHundredths
            coverageReference = pooled
        }
    }

    var passSetHelp: String? {
        let total = soloSets + aidedSets
        guard total > 0 else { return nil }
        let made = chipContact?.made ?? 0, missed = chipContact?.missed ?? 0
        let unknown = max(0, aidedSets - made - missed)
        if made + missed == 0 && unknown > 0 {
            return "\(soloSets)/\(total) sets with no chip assigned · contact uncharted"
        }
        let withoutContact = soloSets + missed
        let known = withoutContact + made
        var report = "\(withoutContact)/\(known) charted pass sets without chip contact"
        if missed > 0 { report += " · \(missed) missed \(missed == 1 ? "chip" : "chips")" }
        if unknown > 0 { report += " · \(unknown) other \(unknown == 1 ? "chip" : "chips") uncharted" }
        return report
    }

    public var summary: [String] { summary(includingCarries: true) }

    /// The wide-zone total may also include carries or defensive exposure on a two-way player.
    var movementBlockingSample: String? {
        guard blocks > 0 else { return nil }
        if carries == 0, runsFaced == 0, wideZone <= blocks { return runSummary(includingCarries: false) }
        return "\(blocks) run-blocking snaps"
    }

    private func runSummary(includingCarries: Bool) -> String? {
        var runs: [String] = []
        if includingCarries && carries > 0 { runs.append("\(carries) designed carries") }
        if blocks > 0 { runs.append("\(blocks) run-blocking snaps") }
        if runsFaced > 0 { runs.append("on defense for \(runsFaced) designed runs") }
        return runs.isEmpty ? nil : runs.joined(separator: ", ") + " (\(wideZone) wide zone)"
    }

    func summary(includingCarries: Bool) -> [String] {
        var notes: [String] = []
        if let runs = runSummary(includingCarries: includingCarries) { notes.append(runs) }
        if let passSetHelp { notes.append(passSetHelp) }
        if let secondRoutes { notes.append(secondRoutes.receiving) }
        if let secondCoverage { notes.append(secondCoverage.defending) }
        if let progressions { notes.append(progressions.summary) }
        if lineHelpGiven != nil || lineHelpReceived != nil {
            var contacts = [String]()
            if let lineHelpReceived { contacts.append("\(lineHelpReceived) received") }
            if let lineHelpGiven { contacts.append("\(lineHelpGiven) given") }
            notes.append("Interior line assists · " + contacts.joined(separator: " · "))
        }
        if let pickups { notes.append(pickups.summary) }
        if let checkdowns { notes.append(checkdowns.summary) }
        if let sample = coverageReference {
            let expected = String(format: "%.1f", sample.expected)
            notes.append("\(expected) open windows expected against an average defender on \(sample.reads) comparable first \(sample.reads == 1 ? "read" : "reads").")
        }
        if manReads + zoneReads > 0 { notes.append("First-read assignments · \(manReads) man · \(zoneReads) zone") }
        return notes
    }
}

public struct PuntingLine: Codable, Equatable {
    public var punts = 0, yards = 0, net = 0, insideTwenty = 0, expectedNet = 0
    public var placement: PuntPlacementLine?
    /// Punts the return unit got a hand on (#336). Older boxes omit it.
    public var blocked: Int?
    mutating func add(_ other: Self) {
        punts += other.punts
        if let incoming = other.blocked { blocked = (blocked ?? 0) + incoming }
        yards += other.yards
        net += other.net
        insideTwenty += other.insideTwenty
        expectedNet += other.expectedNet
        if let incoming = other.placement {
            var counts = placement ?? PuntPlacementLine()
            counts.add(incoming)
            placement = counts
        }
    }
    public var summary: String {
        let average = Double(net) / Double(max(1, punts))
        return "\(punts) punts · \(String(format: "%.1f", average)) net avg · \(insideTwenty) inside the 20"
    }
}

public struct PlayerLine: Codable, Equatable {
    public var snaps = 0
    /// Installed regular-season schemes observed on this player's scrimmage snaps.
    var schemeSnaps: [String: Int]?
    /// Dropbacks played in one of the five offensive-line slots. Older boxes omit this count.
    public var linePassSnaps: Int?
    public var attempts = 0, completions = 0, passYards = 0, interceptions = 0, sacksTaken = 0, passTD = 0
    /// Yards lost on sacks taken. Older boxes did not file it.
    public var sackLoss: SackLoss?
    public var spikes: Int?
    public var rushes = 0, rushYards = 0, rushTD = 0
    public var rushUsage: RushUsage?
    public var targets = 0, catches = 0, receivingYards = 0, receivingTD = 0
    var partialCatchability: CatchabilitySample?
    /// Older game books store this count as a whole number. Both normalized save formats decode it as Double.
    public var defensiveSacks: Double = 0
    public var takeaways = 0, pressures = 0
    public var passBreakups, interceptionsMade: Int?
    public var coverageCharted: Bool?
    public var runContacts: RunContactLine?
    var interiorRunWork: InteriorRunWork?
    public var recordedTackles: TackleLine?
    public var lossTackles: LossTackles?
    public var kickScoring: KickScoringLine?
    var campFieldGoals: CampFieldGoals?
    public var defensiveTryReturns: Int?
    public var kickBlocks: KickBlockLine?
    public var returnBreakdown: ReturnBreakdown?
    public var fieldGoals = 0, fieldGoalAttempts = 0
    public var film: FilmCounts?
    public var returns: Int?
    public var returnYards: Int?
    public var returnTD: Int?
    public var specialSnaps: Int?
    public var onsideRecoveries: Int?
    public var puntStops: Int?
    public var puntMuffs: PuntMuffLine?
    /// Fumbles charted from recorded contact. Older boxes omit them.
    public var contactFumbles: ContactFumbleLine?
    public var puntsDowned: Int?
    public var punting: PuntingLine?
    func positionSnaps(at position: Position) -> Int {
        if position == .k || position == .p { return specialSnaps ?? snaps }
        return max(0, snaps - (specialSnaps ?? 0))
    }
    public init() {}
}

public struct GameRecord: Codable, Equatable {
    public let homeID, awayID: Int
    public var playedFixture: PlayedFixture?
    public var chartsPassBreakups: Bool?
    public var chartsSackProtection: Bool?
    public var chartsLinePassSnaps: Bool?
    public var chartsMultiplePressures: Bool?
    public var homePoints = 0, awayPoints = 0
    public var events: [PlayEvent] = []
    public var players: [Int: PlayerLine] = [:]
    public var final = false

    private mutating func chart(_ id: Int, _ record: (inout ProAssignments) -> Void) {
        var film = players[id]?.film ?? FilmCounts()
        var work = film.assignments ?? ProAssignments()
        record(&work)
        film.assignments = work
        players[id, default: PlayerLine()].film = film
    }

    private mutating func recordRush(blocker: Int?, rusher: Int?, lane: RushLane?, deep: Bool, threeStep: Bool = false,
                                     helped: Bool?, helpLane: RushLane = .edge, pickup: ProtectionPickup? = nil, coverage: Coverage?, extraRusher: Bool, pressured: Bool, additional: Bool = false, sackAllowed: Bool?) {
        let reference: PressureReference?
        if let helped, let coverage {
            reference = PressureReference(deep: deep, helped: helped, manPressure: extraRusher,
                                          pressured: pressured, lane: lane, helpLane: helpLane, unblocked: blocker == nil,
                                          threeStep: threeStep)
        } else { reference = nil }
        if let blocker {
            if let helped {
                let assigned = pickup?.opponentID.map { $0 == rusher } ?? ((lane ?? .edge) == helpLane)
                chart(blocker) { work in
                    if helped && assigned {
                        work.aidedSets += 1
                        if let pickup, pickup.opponentID != nil {
                            work.chipContact = work.chipContact ?? ChipContact()
                            work.chipContact?.record(pickup.madeContact)
                        }
                    } else { work.soloSets += 1 }
                }
            }
            var counts = players[blocker]?.film ?? FilmCounts()
            counts.passBlocks += 1
            if let sackAllowed {
                var sample = counts.sackProtection ?? SackProtection()
                sample.record(sack: sackAllowed)
                counts.sackProtection = sample
            }
            if let reference { counts.blockingReference = reference.combined(with: counts.blockingReference) }
            if chartsMultiplePressures == true {
                var sample = counts.rushPressureSample ?? RushPressureSample()
                sample.record(rushing: false, additional: additional)
                counts.rushPressureSample = sample
            }
            if pressured || additional { counts.pressuresAllowed += 1 }
            players[blocker, default: PlayerLine()].film = counts
        }
        if let rusher {
            var counts = players[rusher]?.film ?? FilmCounts()
            counts.rushOpportunities = (counts.rushOpportunities ?? 0) + 1
            if let reference { counts.rushingReference = reference.combined(with: counts.rushingReference) }
            if chartsMultiplePressures == true {
                var sample = counts.rushPressureSample ?? RushPressureSample()
                sample.record(rushing: true, additional: additional)
                counts.rushPressureSample = sample
            }
            players[rusher, default: PlayerLine()].film = counts
            if pressured || additional { players[rusher, default: PlayerLine()].pressures += 1 }
        }
    }

    mutating func append(_ event: PlayEvent) {
        events.append(event)
        if event.personnel != nil {
            for id in event.defensiveUnit where players[id]?.lossTackles == nil {
                players[id, default: PlayerLine()].lossTackles = LossTackles()
            }
        }
        if let id = event.tacklerForLoss {
            var losses = players[id]?.lossTackles ?? LossTackles()
            switch event.kind {
            case .sack: losses.sacks += 1
            case .completion: losses.catches += 1
            default: losses.rushes += 1
            }
            players[id, default: PlayerLine()].lossTackles = losses
        }
        if let tackle = event.tackle, event.tackleEligible {
            if let assist = tackle.assistID {
                // Equal partners each assist, on a sack or on a run or reception. A smaller contribution
                // leaves the first defender with the primary tackle and the second with the assist.
                let equal = event.pass?.sackFinish?.sharedID == assist || tackle.equal
                let first: PlayerLine.TackleRole = equal ? .assist : .primaryWithHelp
                players[tackle.playerID, default: PlayerLine()].recordTackle(first)
                players[assist, default: PlayerLine()].recordTackle(.assist)
            } else {
                let role: PlayerLine.TackleRole = event.kind != .punt ? .solo
                    : (event.puntStopID == nil ? .longerPuntCoverage : .puntCoverage)
                players[tackle.playerID, default: PlayerLine()].recordTackle(role)
            }
        }
        homePoints += event.points(for: homeID)
        awayPoints += event.points(for: awayID)
        if chartsLinePassSnaps == true, event.spike != true, event.pass != nil, event.offensiveUnit.count == 11 {
            switch event.kind {
            case .completion, .incompletion, .interception, .sack, .scramble:
                for id in event.offensiveUnit[2..<7] {
                    let prior = players[id]?.linePassSnaps ?? 0
                    players[id, default: PlayerLine()].linePassSnaps = prior + 1
                }
            default: break
            }
        }
        for id in event.offensiveUnit + event.defensiveUnit {
            players[id, default: PlayerLine()].snaps += 1
            if [.kickoff,.punt,.fieldGoal,.missedKick].contains(event.kind) {
                let prior = players[id]?.specialSnaps ?? 0
                players[id, default: PlayerLine()].specialSnaps = prior + 1
            }
        }
        if chartsPassBreakups == true, event.pass != nil || event.runRead != nil || event.readOption != nil
            || event.sneak != nil || event.receiverMotion?.handoff == true {
            for id in event.defensiveUnit where players[id]?.coverageCharted == nil {
                players[id, default: PlayerLine()].coverageCharted = true
            }
        }
        if let block = event.runRead?.backsideBlock, event.kind == .run || event.kind == .fumble {
            var sample = players[block.tackleID]?.interiorRunWork ?? InteriorRunWork()
            if block.approach == .shoot { sample.shot += 1 } else { sample.square += 1 }
            players[block.tackleID, default: PlayerLine()].interiorRunWork = sample
        }
        if let contact = event.firstRunContact, event.kind == .run || event.kind == .fumble {
            var work = players[contact.defenderID]?.runContacts ?? RunContactLine()
            work.contacts += 1
            if event.firstRunTacklerID != nil { work.stops += 1 }
            players[contact.defenderID, default: PlayerLine()].runContacts = work
        }
        if let unit = event.scrimmageTry {
            for id in unit.offense + unit.defense { players[id, default: PlayerLine()].snaps += 1 }
        }
        if let block = event.fieldGoalBlock {
            var blocking = players[block.blockerID]?.kickBlocks ?? KickBlockLine()
            blocking.blocks += 1
            players[block.blockerID, default: PlayerLine()].kickBlocks = blocking
            if let recoverer = block.recovererID, block.recoveringClubID != event.offenseID {
                var recovery = players[recoverer]?.kickBlocks ?? KickBlockLine()
                recovery.recoveries += 1
                recovery.returnYards += block.returnYards
                if block.touchdown { recovery.touchdowns += 1 }
                players[recoverer, default: PlayerLine()].kickBlocks = recovery
            }
        }
        if let block = event.puntBlock {
            var blocking = players[block.blockerID]?.kickBlocks ?? KickBlockLine()
            blocking.blocks += 1
            blocking.punts = (blocking.punts ?? 0) + 1
            players[block.blockerID, default: PlayerLine()].kickBlocks = blocking
            if let recoverer = block.recovererID, block.recoveringClubID != event.offenseID {
                var recovery = players[recoverer]?.kickBlocks ?? KickBlockLine()
                recovery.recoveries += 1
                recovery.returnYards += block.returnYards
                if block.touchdown { recovery.touchdowns += 1 }
                players[recoverer, default: PlayerLine()].kickBlocks = recovery
            }
        }
        if let id = event.defensiveTryReturn?.returnerID {
            let count = players[id]?.defensiveTryReturns ?? 0
            players[id, default: PlayerLine()].defensiveTryReturns = count + 1
        }
        if let id = event.extraPointKickerID {
            if let unit = event.extraPointPersonnel {
                for participant in unit.kicking + unit.rushing {
                    players[participant, default: PlayerLine()].snaps += 1
                    let prior = players[participant]?.specialSnaps ?? 0
                    players[participant, default: PlayerLine()].specialSnaps = prior + 1
                }
            }
            var kicks = players[id]?.kickScoring ?? KickScoringLine()
            kicks.extraPointAttempts += 1
            if event.points == 7 { kicks.extraPoints += 1 }
            players[id, default: PlayerLine()].kickScoring = kicks
        }
        if let gunner = event.puntChart?.bounce?.downedBy, event.kind == .punt {
            players[gunner, default: PlayerLine()].puntsDowned = (players[gunner]?.puntsDowned ?? 0) + 1
        }
        if let gunner = event.puntStopID {
            players[gunner, default: PlayerLine()].puntStops = (players[gunner]?.puntStops ?? 0) + 1
        }
        if let id = event.onside?.recovererID {
            players[id, default: PlayerLine()].onsideRecoveries = (players[id]?.onsideRecoveries ?? 0) + 1
        }
        // A touchdown on a play with a loose ball belongs to whoever recovered it.
        if let fumble = event.contactFumble { record(fumble, scored: event.points >= 6) }
        if let muff = event.puntChart?.muff, let id = event.returnerID {
            var handling = players[id]?.puntMuffs ?? PuntMuffLine()
            handling.fumbles += 1
            if muff.lost { handling.lost += 1 }
            players[id, default: PlayerLine()].puntMuffs = handling
            if let recoverer = muff.recovererID {
                var recovery = players[recoverer]?.puntMuffs ?? PuntMuffLine()
                if muff.lost {
                    recovery.opponentRecoveries += 1
                    if event.points >= 6 { recovery.recoveryTD += 1 }
                } else { recovery.ownRecoveries += 1 }
                players[recoverer, default: PlayerLine()].puntMuffs = recovery
            }
        }
        if let returner = event.returnerID {
            var line = players[returner] ?? PlayerLine()
            var split = line.returnBreakdown ?? ReturnBreakdown()
            // A touchdown after the returner lost the ball belongs to whoever recovered it.
            let scores = event.points >= 6 && event.puntChart?.muff?.lost != true && event.contactFumble == nil
            let result = ReturnLine(attempts: 1, yards: event.returnYards ?? 0, touchdowns: scores ? 1 : 0)
            switch event.kind {
            case .kickoff: split.kickoffs.add(result)
            case .punt: split.punts.add(result)
            case .interception: split.interceptions.add(result)
            default: break
            }
            line.returnBreakdown = split
            line.returns = (line.returns ?? 0) + 1
            line.returnYards = (line.returnYards ?? 0) + (event.returnYards ?? 0)
            if scores { line.returnTD = (line.returnTD ?? 0) + 1 }
            players[returner] = line
        }
        if let attack = event.attack, event.kind == .run || event.kind == .fumble,
           event.pass == nil, let runner = event.carrierID, event.offensiveUnit.count == 11 {
            let wideZone = event.receiverMotion?.handoff != true && (event.handoffConcept.map {
                $0 == .wideZone && event.readOption?.kept != true
            } ?? (attack == .zone && event.sneak == nil))
            let zone = wideZone ? 1 : 0
            chart(runner) { $0.carries += 1; $0.wideZone += zone }
            // Both tackles, both guards and the center occupy slots 2...6 in Formation.
            for id in event.offensiveUnit[2...6] { chart(id) { $0.blocks += 1; $0.wideZone += zone } }
            if let motion = event.receiverMotion, motion.handoff, motion.sealed != nil,
               let blocker = motion.blockerID, event.offensiveUnit[7...10].contains(blocker) {
                chart(blocker) { $0.blocks += 1 }
            }
            for id in event.defensiveUnit { chart(id) { $0.runsFaced += 1; $0.wideZone += zone } }
        }
        if let pass = event.pass {
            if let id = pass.breakupByID, event.kind == .incompletion {
                players[id, default: PlayerLine()].passBreakups = (players[id]?.passBreakups ?? 0) + 1
            }
            // A rusher who tipped the ball to a teammate defended the pass too.
            if let tip = pass.lineDeflection, event.kind == .interception, tip.batterID != event.defenderID {
                players[tip.batterID, default: PlayerLine()].passBreakups = (players[tip.batterID]?.passBreakups ?? 0) + 1
            }
            if let read = pass.secondRead {
                if let qb = event.passerID {
                    chart(qb) { work in
                        let timing = PocketTimingSample(reads: 1, cleanWindows: read.open == true && !pass.chartedPressure ? 1 : 0,
                                                      interrupted: read.open == nil ? 1 : 0)
                        let snap = ProgressionWork(decisions: 1, secondThrows: read.targeted ? 1 : 0,
                                                   pressures: pass.chartedPressure ? 1 : 0, timing: timing)
                        var total = work.progressions ?? ProgressionWork()
                        total.add(snap)
                        work.progressions = total
                    }
                }
                if let open = read.open {
                    let snap = SecondRouteWork(reads: 1, openings: open ? 1 : 0, targets: read.targeted ? 1 : 0,
                                               catches: read.targeted && event.kind == .completion ? 1 : 0,
                                               expectedOpenHundredths: read.expectedOpenHundredths)
                    chart(read.receiverID) { work in
                        var total = work.secondRoutes ?? SecondRouteWork()
                        total.add(snap)
                        work.secondRoutes = total
                    }
                    chart(read.defenderID) { work in
                        var total = work.secondCoverage ?? SecondRouteWork()
                        total.add(snap)
                        work.secondCoverage = total
                    }
                }
            }
            if let outlet = pass.outletCoverage {
                chart(outlet.defenderID) { assignments in
                    var work = assignments.checkdowns ?? CheckdownWork()
                    work.targets += 1
                    work.openings += outlet.open ? 1 : 0
                    work.catches += event.kind == .completion ? 1 : 0
                    work.picks += event.kind == .interception ? 1 : 0
                    work.expectedOpenHundredths += outlet.expectedOpenHundredths
                    assignments.checkdowns = work
                }
            }
            if let assist = pass.interiorSupport {
                chart(assist.helperID) { $0.lineHelpGiven = ($0.lineHelpGiven ?? 0) + 1 }
                chart(assist.blockerID) { $0.lineHelpReceived = ($0.lineHelpReceived ?? 0) + 1 }
            }
            if let pickup = pass.pickup {
                chart(pickup.playerID) { assignment in
                    var work = assignment.pickups ?? PickupWork()
                    work.sets += 1
                    work.contacts += pickup.madeContact ? 1 : 0
                    work.releases += pickup.boughtRelease ? 1 : 0
                    work.expectedHundredths += pickup.expectedContact
                    assignment.pickups = work
                }
            }
            let responsibility = event.sackResponsibility
            let freeRush = pass.blitz?.arrivedFirst == true && pass.blitz?.blockerID == nil
            let charted = chartsSackProtection == true && responsibility != .uncharted && (responsibility != .unassigned || freeRush)
            let frontHelp = pass.blitz?.helperPicksUp == true ? false : event.extraBlocker
            let helpLane = pass.pickup?.lane ?? .edge
            let additional = Set(event.additionalPressureParticipants.map(\.rusherID))
            // The charts credit the first rusher within reach, who need not be the first to come free.
            let first = event.chartedPressureRusherID
            func pressured(_ rusher: Int?) -> Bool { rusher != nil && rusher == first }
            // The far tackle never has the back's help. Older film charted no far duel.
            let farRusher = pass.farEdge?.rusherID, secondRusher = pass.secondInterior?.rusherID
            // The second defensive tackle's guard never has the back's help either (#430).
            func help(for rusher: Int?) -> Bool? {
                rusher != nil && (rusher == farRusher || rusher == secondRusher) ? frontHelp.map { _ in false } : frontHelp
            }
            let threeStep = PressureReference.threeStep(event, pass)
            recordRush(blocker: event.blockerID, rusher: event.rusherID, lane: pass.rushLane,
                       deep: pass.lookedDeep, threeStep: threeStep, helped: pass.blitz?.arrivedFirst == true ? false : help(for: event.rusherID),
                       helpLane: helpLane, pickup: pass.pickup, coverage: event.coverage, extraRusher: pass.blitz != nil, pressured: pressured(event.rusherID),
                       additional: event.rusherID.map(additional.contains) ?? false,
                       sackAllowed: charted ? event.sackAllowedBy != nil : nil)
            if let other = pass.otherRush, let first = pass.rushLane {
                recordRush(blocker: other.blockerID, rusher: other.rusherID, lane: first == .interior ? .edge : .interior,
                           deep: pass.lookedDeep, threeStep: threeStep, helped: help(for: other.rusherID), helpLane: helpLane, pickup: pass.pickup, coverage: event.coverage, extraRusher: pass.blitz != nil, pressured: pressured(other.rusherID),
                           additional: additional.contains(other.rusherID), sackAllowed: charted ? false : nil)
            }
            if let trailing = pass.oppositeInterior {
                recordRush(blocker: trailing.blockerID, rusher: trailing.rusherID, lane: .interior, deep: pass.lookedDeep,
                           threeStep: threeStep, helped: help(for: trailing.rusherID), helpLane: helpLane, pickup: pass.pickup, coverage: event.coverage,
                           extraRusher: pass.blitz != nil, pressured: pressured(trailing.rusherID), additional: additional.contains(trailing.rusherID), sackAllowed: charted ? false : nil)
            }
            if let trailing = pass.oppositeEdge {
                recordRush(blocker: trailing.blockerID, rusher: trailing.rusherID, lane: .edge, deep: pass.lookedDeep,
                           threeStep: threeStep, helped: help(for: trailing.rusherID), helpLane: helpLane, pickup: pass.pickup, coverage: event.coverage,
                           extraRusher: pass.blitz != nil, pressured: pressured(trailing.rusherID), additional: additional.contains(trailing.rusherID), sackAllowed: charted ? false : nil)
            }
            if let blitz = pass.blitz {
                if let placed = blitz.displaced {
                    recordRush(blocker: placed.blockerID, rusher: placed.rusherID, lane: blitz.lane, deep: pass.lookedDeep,
                               threeStep: threeStep, helped: help(for: placed.rusherID), helpLane: helpLane, pickup: pass.pickup, coverage: event.coverage, extraRusher: pass.blitz != nil, pressured: pressured(placed.rusherID),
                               additional: additional.contains(placed.rusherID), sackAllowed: charted ? false : nil)
                } else {
                    recordRush(blocker: blitz.blockerID, rusher: blitz.rusherID, lane: blitz.lane, deep: pass.lookedDeep,
                               threeStep: threeStep, helped: false, coverage: event.coverage, extraRusher: pass.blitz != nil, pressured: pressured(blitz.rusherID),
                               additional: additional.contains(blitz.rusherID), sackAllowed: charted ? false : nil)
                }
            }
            if let id = event.firstReadID {
                var counts = players[id]?.film ?? FilmCounts()
                counts.firstReads += 1
                if pass.separated && pass.routeTime <= pass.decisionTime { counts.wonWindow += 1 }
                players[id, default: PlayerLine()].film = counts
            }
            if let id = event.passerID {
                var counts = players[id]?.film ?? FilmCounts()
                var reads = counts.quarterbackReads ?? QuarterbackReadSample()
                reads.record(pass, kind: event.kind)
                counts.quarterbackReads = reads
                if pass.lookedDeep { counts.deepLooks += 1 }
                if pass.target == .downfield { counts.deepAttempts += 1 }
                if pass.chartedPressure { counts.pressuredDropbacks += 1 }
                players[id, default: PlayerLine()].film = counts
            }
            if let id = event.targetID {
                var counts = players[id]?.film ?? FilmCounts()
                if let target = pass.target, [.completion, .incompletion, .interception].contains(event.kind) {
                    var sample = counts.outletTargets ?? ReceiverOutletSample()
                    sample.chartedTargets += 1
                    if target == .outlet {
                        sample.outlets += 1
                        if event.kind == .completion { sample.catches += 1 }
                    }
                    counts.outletTargets = sample
                }
                if let air = pass.targetAirYards, [.completion, .incompletion, .interception].contains(event.kind) {
                    var sample = counts.receivingDepth ?? ReceivingDepth()
                    sample.record(airYards: air, caught: event.kind == .completion)
                    counts.receivingDepth = sample
                }
                if pass.catchable == true { counts.catchableTargets += 1 }
                if pass.drop == true { counts.drops += 1 }
                players[id, default: PlayerLine()].film = counts
            }
            if let id = event.coverID {
                if let shell = event.coverage {
                    chart(id) { duties in
                        if shell == .press {
                            duties.manReads += 1
                            if let receiver = event.firstReadID {
                                duties.manWindows = duties.manWindows ?? CoverageWindowSample()
                                duties.manWindows?.record(pass, receiver: receiver)
                            }
                        } else {
                            duties.zoneReads += 1
                            if let receiver = event.firstReadID {
                                duties.zoneWindows = duties.zoneWindows ?? CoverageWindowSample()
                                duties.zoneWindows?.record(pass, receiver: receiver)
                            }
                        }
                        if let expected = pass.expectedFirstReadHundredths {
                            var sample = duties.coverageReference ?? CoverageReference()
                            sample.reads += 1
                            sample.expectedHundredths += expected
                            duties.coverageReference = sample
                        }
                    }
                }
                var counts = players[id]?.film ?? FilmCounts()
                counts.coverageReads = (counts.coverageReads ?? 0) + 1
                if pass.separated && pass.routeTime <= pass.decisionTime { counts.openWindowsAllowed = (counts.openWindowsAllowed ?? 0) + 1 }
                if event.targetID != nil && event.targetID == event.firstReadID {
                    counts.timesTargeted = (counts.timesTargeted ?? 0) + 1
                    if event.kind == .completion { counts.catchesAllowed = (counts.catchesAllowed ?? 0) + 1 }
                }
                players[id, default: PlayerLine()].film = counts
            }
        }
        if let qb = event.passerID {
            switch event.kind {
            case .completion, .incompletion, .interception:
                players[qb, default: PlayerLine()].attempts += 1
                if event.spike == true { players[qb, default: PlayerLine()].spikes = (players[qb]?.spikes ?? 0) + 1 }
                if event.kind == .completion {
                    players[qb, default: PlayerLine()].completions += 1
                    players[qb, default: PlayerLine()].passYards += event.yards
                    if event.points >= 6 && event.contactFumble == nil { players[qb, default: PlayerLine()].passTD += 1 }
                }
                if event.kind == .interception { players[qb, default: PlayerLine()].interceptions += 1 }
            case .sack:
                players[qb, default: PlayerLine()].sacksTaken += 1
                var loss = players[qb]?.sackLoss ?? SackLoss()
                loss.add(SackLoss(count: 1, yards: max(0, -event.yards)))
                players[qb, default: PlayerLine()].sackLoss = loss
            default: break
            }
        }
        if let target = event.targetID {
            players[target, default: PlayerLine()].targets += 1
            if let alignment = TargetAlignment(event, target: target) {
                var film = players[target]?.film ?? FilmCounts()
                if film.receivingAlignment == nil { film.receivingAlignment = ReceivingAlignmentTotals() }
                film.receivingAlignment?.record(alignment, caught: event.kind == .completion, yards: event.yards)
                players[target, default: PlayerLine()].film = film
            }
            if event.kind == .completion {
                players[target, default: PlayerLine()].catches += 1
                players[target, default: PlayerLine()].receivingYards += event.yards
                if event.points >= 6 && event.contactFumble == nil { players[target, default: PlayerLine()].receivingTD += 1 }
            }
        }
        if let carrier = event.carrierID {
            if let type = event.rushingType {
                if players[carrier]?.rushUsage == nil { players[carrier, default: PlayerLine()].rushUsage = RushUsage() }
                players[carrier]?.rushUsage?.recordCarry(type, play: event)
            }
            if let option = event.readOption, event.kind == .run || event.kind == .fumble {
                if players[option.quarterbackID]?.rushUsage == nil { players[option.quarterbackID, default: PlayerLine()].rushUsage = RushUsage() }
                players[option.quarterbackID]?.rushUsage?.recordDecision(option)
            }
            switch event.kind {
            case .run, .scramble, .fumble, .kneel:
                players[carrier, default: PlayerLine()].rushes += 1
                players[carrier, default: PlayerLine()].rushYards += event.yards
                if event.points >= 6 && event.scoringTeam == event.offenseID && event.contactFumble == nil {
                    players[carrier, default: PlayerLine()].rushTD += 1
                }
            case .fieldGoal, .missedKick:
                players[carrier, default: PlayerLine()].fieldGoalAttempts += 1
                if event.fieldGoalBlock != nil {
                    var kicks = players[carrier]?.kickScoring ?? KickScoringLine()
                    kicks.blockedFieldGoals = (kicks.blockedFieldGoals ?? 0) + 1
                    players[carrier, default: PlayerLine()].kickScoring = kicks
                }
                if event.kind == .fieldGoal {
                    players[carrier, default: PlayerLine()].fieldGoals += 1
                    var kicks = players[carrier]?.kickScoring ?? KickScoringLine()
                    kicks.chartedFieldGoals += 1
                    kicks.longestFieldGoal = max(kicks.longestFieldGoal ?? 0, 117 - event.spot)
                    players[carrier, default: PlayerLine()].kickScoring = kicks
                }
            case .punt:
                guard let position = event.puntFieldPosition else { break }
                var punts = players[carrier]?.punting ?? PuntingLine()
                punts.punts += 1
                if event.puntBlock != nil { punts.blocked = (punts.blocked ?? 0) + 1 }
                punts.yards += event.yards
                punts.net += position.netYards
                punts.expectedNet += min(38, max(0, 100 - event.spot - 10))
                if position.receivingSpot < 20 { punts.insideTwenty += 1 }
                if let placement = event.puntChart?.placement {
                    var counts = punts.placement ?? PuntPlacementLine()
                    counts.charted += 1
                    if placement.outOfBounds { counts.outOfBounds += 1 }
                    punts.placement = counts
                }
                players[carrier, default: PlayerLine()].punting = punts
            default: break
            }
        }
        if let defender = event.defenderID {
            if event.kind == .interception { players[defender, default: PlayerLine()].interceptionsMade = (players[defender]?.interceptionsMade ?? 0) + 1 }
            if event.kind == .sack {
                if let partner = event.pass?.sackFinish?.sharedID, partner != defender {
                    players[defender, default: PlayerLine()].defensiveSacks += 0.5
                    players[partner, default: PlayerLine()].defensiveSacks += 0.5
                } else { players[defender, default: PlayerLine()].defensiveSacks += 1 }
            }
            if [.interception,.fumble].contains(event.kind) { players[defender, default: PlayerLine()].takeaways += 1 }
        }
    }
}
