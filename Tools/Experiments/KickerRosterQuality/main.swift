import Foundation

struct Aim: Encodable {
    let technique: Double
    let power: Double
    let short: Double
    let medium: Double
    let long: Double

    init(_ kicker: Athlete, observed: Skills? = nil) {
        var player = kicker
        if let observed { player.skills = observed }
        technique = player.skills.technique
        power = player.skills.power
        let forecast = Placekicking(player)
        short = forecast.accuracy(from: 35)
        medium = forecast.accuracy(from: 45)
        long = forecast.accuracy(from: 55)
    }
}

struct Candidate: Encodable {
    let id: Int
    let observed: Aim
    let actual: Aim
}

struct Room: Encodable {
    let club: Int
    let numberOfKickers: Int
    let healthyKickers: Int
    let starter: Int?
    let nominalStarter: Int?
    let actual: Aim?
    let observed: Aim?
    let capRoom: Int
    let starterSalary: Int?
    let starterReleaseCost: Int?
    let preseasonAttempts: Int?
    let openMarketCandidates: Int
    let bestMarketOption: Candidate?

    init(_ career: Career, club: GameClub) throws {
        self.club = club.id
        let depth = club.depth(at: .k)
        let healthy = depth.filter { $0.weeksOut == 0 }
        numberOfKickers = depth.count
        healthyKickers = healthy.count
        nominalStarter = depth.first?.id
        let kicker = healthy.first
        starter = kicker?.id
        actual = kicker.map { Aim($0) }
        observed = kicker.map { Aim($0, observed: career.staffSkills(of: $0, for: club.id)) }
        capRoom = career.market?.capRoom(for: club) ?? 0
        let contract = depth.first.flatMap { career.market?.contracts[$0.id] }
        starterSalary = contract?.current
        starterReleaseCost = contract?.releaseCharges.first
        preseasonAttempts = kicker.flatMap { career.preseasonStatistics?[$0.id]?.fieldGoalAttempts }

        let pool = career.market?.freeAgents.filter { $0.position == .k && $0.weeksOut == 0 } ?? []
        openMarketCandidates = pool.count
        // These are the staff's estimates of available kickers, independent of whether a bid would be funded.
        bestMarketOption = pool.map { player in
            Candidate(id: player.id, observed: Aim(player, observed: career.staffSkills(of: player, for: club.id)),
                      actual: Aim(player))
        }.max { first, second in
            let firstScore = first.observed.short + first.observed.medium + first.observed.long
            let secondScore = second.observed.short + second.observed.medium + second.observed.long
            return firstScore == secondScore ? first.id > second.id : firstScore < secondScore
        }
    }
}

struct Stage: Encodable {
    let phase: String
    let year: Int
    let week: Int
    let rooms: [Room]

    init(_ phase: String, _ career: Career) throws {
        self.phase = phase
        year = career.year
        week = career.week
        rooms = try career.clubs.filter { $0.id != career.userClub }.map { try Room(career, club: $0) }
        precondition(rooms.count == 31)
    }
}

struct Change: Encodable {
    let week: Int
    let club: Int
    let former: Int?
    let incoming: Int?
    let formerStillOnRoster: Bool
    let incomingAlreadyOnRoster: Bool
}

struct KickerRoomState {
    let active: Set<Int>
    let starter: Int?

    init(_ club: GameClub) {
        let kickers = club.depth(at: .k)
        active = Set(kickers.map(\.id))
        starter = kickers.first { $0.weeksOut == 0 }?.id
    }
}

struct KickTally: Encodable {
    var made = 0
    var attempted = 0
    var forecastMakes = 0.0

    mutating func record(made: Bool, accuracy: Double) {
        attempted += 1
        if made { self.made += 1 }
        forecastMakes += accuracy
    }
}

enum KickerAudit {
    static var games = 0
    static var sampledClub: Int?
    static var bands = [String: KickTally]()

    static func reset(user: Int) {
        games = 0
        sampledClub = user
        bands = [:]
    }

    static func record(_ game: GameRecord, home: GameClub, away: GameClub) {
        games += 1
        let roster = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        for snap in game.events where snap.offenseID != sampledClub && (snap.kind == .fieldGoal || snap.kind == .missedKick) {
            guard let kicker = snap.carrierID.flatMap({ roster[$0] }) else { continue }
            let distance = 117 - snap.spot
            let placement = kicker.position == .k ? (kicker.skills.technique < 65 ? "techniqueBelow65" : "technique65AndUp") : "emergency"
            let band: String
            switch distance {
            case ..<30: band = "under30"
            case 30..<40: band = "30to39"
            case 40..<50: band = "40to49"
            case 50..<60: band = "50to59"
            default: band = "60AndUp"
            }
            let accuracy = Placekicking(kicker).accuracy(from: distance)
            bands["\(band)/\(placement)", default: KickTally()].record(made: snap.kind == .fieldGoal, accuracy: accuracy)
        }
    }
}

struct StageSummary: Encodable {
    let phase: String
    let year, week, clubsWithStarter, weakStarters, noHealthyStarter: Int

    init(_ stage: Stage) {
        phase = stage.phase
        year = stage.year
        week = stage.week
        noHealthyStarter = stage.rooms.filter { $0.starter == nil }.count
        clubsWithStarter = stage.rooms.count - noHealthyStarter
        weakStarters = stage.rooms.filter { room in room.actual.map { $0.technique < 65 } ?? false }.count
    }
}

struct KickerSeasonLeaders: Encodable {
    let makes, attempts, overRecord: Int

    init(_ career: Career) {
        let players = career.statistics
        let leader = players.max { lhs, rhs in
            if lhs.value.fieldGoals != rhs.value.fieldGoals { return lhs.value.fieldGoals < rhs.value.fieldGoals }
            return lhs.key > rhs.key
        }
        makes = leader?.value.fieldGoals ?? 0
        attempts = leader?.value.fieldGoalAttempts ?? 0
        overRecord = players.values.filter { $0.fieldGoals > 44 }.count
    }
}

struct SeasonReport: Encodable {
    let seed: UInt64
    let season: Int
    let stages: [StageSummary]
    let inSeasonChanges: Int
    let kickerLeader: KickerSeasonLeaders
    let games: Int
    let fieldGoals: [String: KickTally]
}

let openingOnly = CommandLine.arguments.contains("--opening")
let arguments = CommandLine.arguments.dropFirst().filter { $0 != "--opening" }
guard !arguments.isEmpty else {
    fputs("Usage: kicker-roster-quality SEED...\n", stderr)
    exit(2)
}
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for value in arguments {
    guard let seed = UInt64(value) else { fatalError("Invalid league seed \(value)") }
    if openingOnly {
        try traceOpening(seed: seed)
        continue
    }
    var career = Career(seed: seed)
    let user = career.openings[0]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    for yearIndex in 1...3 {
        KickerAudit.reset(user: user)
        var stages = [try Stage("openingDay", career)]
        var changes = [Change]()
        var leaders: KickerSeasonLeaders?
        for _ in 1...22 {
            let week = career.week
            let before = career.clubs.map(KickerRoomState.init)
            try career.advanceWeek()
            if week == 18 { leaders = KickerSeasonLeaders(career) }
            guard week <= 18 else { continue }
            for club in career.clubs where club.id != user {
                let after = KickerRoomState(club)
                let start = before[club.id]
                guard start.starter != after.starter else { continue }
                changes.append(Change(week: week, club: club.id, former: start.starter, incoming: after.starter,
                    formerStillOnRoster: start.starter.map { after.active.contains($0) } ?? false,
                    incomingAlreadyOnRoster: after.starter.map { start.active.contains($0) } ?? false))
            }
            if [1, 5, 9, 13].contains(week) { stages.append(try Stage("afterMarketReview", career)) }
        }
        precondition(KickerAudit.games == 272)
        stages.append(try Stage("seasonClosed", career))
        if yearIndex < 3 {
            try career.openRetention()
            stages.append(try Stage("retention", career))
            try career.openFreeAgency()
            try career.resolveMarketRound()
            stages.append(try Stage("freeAgency", career))
            try career.beginDraft()
            while career.market?.phase == .draft {
                guard let next = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
                    ($0.publicRank ?? $0.id) < ($1.publicRank ?? $1.id)
                }) else { fatalError("No prospect available on the draft clock") }
                try career.chooseProspect(next.id)
            }
            stages.append(try Stage("campEntry", career))
            try career.finishPreseason()
            stages.append(try Stage("campAfterExhibitions", career))
            try career.completeCampRoster(for: user)
            try career.startNextSeason()
        }
        guard let leaders else { fatalError("The regular season never closed") }
        let output = SeasonReport(seed: seed, season: yearIndex, stages: stages.map(StageSummary.init),
                                  inSeasonChanges: changes.count, kickerLeader: leaders,
                                  games: KickerAudit.games, fieldGoals: KickerAudit.bands)
        print(String(decoding: try encoder.encode(output), as: UTF8.self))
    }
}

struct OpeningReview: Encodable {
    let club: Int
    let starter: Int
    let technique: Double
    let scoutedTechnique: Double
    let starterCapCharge: Int?
    let releaseCost: Int?
    let capRoom: Int
    let betterByStaffRead: [Int]
    let betterByActualSkill: [Int]
    let eligibleForRelease: Bool
    let kickerOnlyBids: [Int]
    let openMarketKickerBids: [Int]
    let fullSearchOtherBids: Int
    var signedKicker: Int? = nil
    var originalStarterStillActive = true
}

struct OpeningLeague: Encodable {
    let seed: UInt64
    let availableKickers: [Int]
    let reviews: [OpeningReview]
}

func likelihood(_ kicker: Athlete, read: Skills? = nil) -> Double {
    var player = kicker
    if let read { player.skills = read }
    let profile = Placekicking(player)
    return (profile.accuracy(from: 35) + profile.accuracy(from: 45) + profile.accuracy(from: 55)) / 3
}

func traceOpening(seed: UInt64) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    var career = Career(seed: seed)
    let user = career.openings[0]
    try career.acceptJob(user)
    guard let ledger = career.market else { fatalError("Missing opening market") }
    let listing = LeagueMarket.neutralListing(ledger.freeAgents)
    let kickers = listing.filter { $0.position == .k && $0.weeksOut == 0 }
    let available = Set(kickers.map(\.id))
    let full = try career.rivalReplacementSearches(in: ledger, priority: listing, user: user)
    let limited = try career.rivalReplacementSearches(in: ledger, priority: kickers, user: user)
    let allSearches = Dictionary(uniqueKeysWithValues: full.map { ($0.club, $0.candidates.map(\.playerID)) })
    let kickerSearches = Dictionary(uniqueKeysWithValues: limited.map { ($0.club, $0.candidates.map(\.playerID)) })
    var reviews: [OpeningReview] = []
    for club in career.clubs where club.id != user {
        guard let incumbent = club.depth(at: .k).first(where: { $0.weeksOut == 0 }),
              incumbent.skills.technique < 65 else { continue }
        let read = career.staffSkills(of: incumbent, for: club.id)
        let scouted = likelihood(incumbent, read: read)
        let actual = likelihood(incumbent)
        let staffUpgrades = kickers.filter { player in
            likelihood(player, read: career.staffSkills(of: player, for: club.id)) >= scouted + 0.04
        }.map(\.id)
        let trueUpgrades = kickers.filter { likelihood($0) >= actual + 0.04 }.map(\.id)
        let contract = ledger.contracts[incumbent.id]
        let plans = allSearches[club.id] ?? []
        reviews.append(OpeningReview(club: club.id, starter: incumbent.id, technique: incumbent.skills.technique,
            scoutedTechnique: read.technique, starterCapCharge: contract?.current, releaseCost: contract?.releaseCharges.first,
            capRoom: ledger.capRoom(for: club), betterByStaffRead: staffUpgrades, betterByActualSkill: trueUpgrades,
            eligibleForRelease: career.canReleaseReserve(incumbent, club: club, ledger: ledger),
            kickerOnlyBids: kickerSearches[club.id] ?? [], openMarketKickerBids: plans.filter { available.contains($0) },
            fullSearchOtherBids: plans.filter { !available.contains($0) }.count))
    }
    try career.advanceWeek()
    for index in reviews.indices {
        let original = reviews[index]
        let active = career.clubs[original.club].depth(at: .k)
        reviews[index].signedKicker = active.first { available.contains($0.id) }?.id
        reviews[index].originalStarterStillActive = active.contains { $0.id == original.starter }
    }
    let output = OpeningLeague(seed: seed, availableKickers: available.sorted(), reviews: reviews)
    print(String(decoding: try encoder.encode(output), as: UTF8.self))
}
