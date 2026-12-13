import Foundation

public struct FranchiseTagQuote {
    public let price, roomAfter: Int
    public static let extensionDeadline = "Replace with an extension before opening free agency."

    public var budget: String {
        roomAfter < 0 ? "\(contractDollars(-roomAfter)) short" : "\(contractDollars(roomAfter)) signing room left"
    }

    public var terms: String { "1 year · \(contractDollars(price)) guaranteed" }
}

public struct RetentionReview {
    public let players: [Athlete]
    public let tagStatus: String

    public var deadline: String {
        switch players.count {
        case 0: return "No expiring contracts remain."
        case 1: return "1 unsigned player will enter free agency."
        default: return "\(players.count) unsigned players will enter free agency."
        }
    }
}

public enum CampError: String, LocalizedError {
    case roster = "Set a 53-player active roster before opening week. Camp staff can fill vacancies and recommend cuts."
    case cap = "Reduce salary commitments before opening week."
    case protected = "The protected players leave too little room for a legal roster. Remove a protection or free cap space."
    public var errorDescription: String? { rawValue }
}

public struct RetiredPlayer: Identifiable, Equatable, Codable {
    public let athlete: Athlete
    public let clubID, year: Int
    public var id: Int { athlete.id }
}

public extension Career {
    mutating func openRetention() throws {
        if market?.phase == .review {
            fileCompetitiveRosters()
            // Close the outgoing league year, including any corresponding moves from the final awards.
            while market?.reserves?.waivers.isEmpty == false { settleWaivers() }
        }
        if market?.phase == .review { updateComparables() }
        guard var m = market, m.phase == .review, seasonEnded else { throw DealError.wrongPhase }
        fileExhibitionWorkBeforeRetention()
        prepareSeasonInstruction()
        m.closeCapYear(year, clubs: clubs)
        m.phase = .retention
        m.unsignedSpringMarket = nil
        m.releasedFreeAgents = nil
        m.newsYear = year + 1
        m.developmentalPayEarned = nil
        m.activePayroll = nil
        m.newsWeek = 0
        campGamesPlayed = 0
        preseasonStatistics = [:]
        campProtected = nil
        m.round = 0
        m.tagged = []
        // Price the new tenders while last spring's tag marks still identify the tender contracts
        // and before this league year's salaries are paid.
        m.frozenTagPrices = m.closeTagSalaryYear(year, clubs: clubs)
        m.advanceBonusYear()
        m.taggedPlayers = [:]
        m.tagReplaced = nil
        m.rights = [:]
        m.offers = []
        m.counters = nil
        m.renewedDuringRetention = nil
        m.lastSeason = statistics
        let attendance = m.trainingThisSeason
        let practiceFiles = attendance?.completePracticeFiles(for: year) ?? [:]
        m.lastTrainingSeason = attendance
        if let attendance {
            var files = unsignedSeasons ?? UnsignedSeasonArchive()
            files.file(attendance)
            unsignedSeasons = files
        }
        m.trainingThisSeason = nil
        m.news = []
        let practicePlayers = Set((m.reserves?.practice ?? [:]).values.flatMap { $0.map(\.id) })
        let seasonPlans = clubs.map(\.plan)
        let teachers = clubs.map { staffMember(.development, club: $0.id) }
        let lastReleases = m.releasingClubsForUnsignedPlayers(in: year, clubs: clubs)
        let hasTeamLines = teamStatistics != nil
        var archive = historyArchive.active ?? [:]
        var medical = medicalArchive.live
        let checkup = "Spring \(year + 1) · before retention"
        // Older careers have a permanent identity even when the original seed was not saved.
        let leagueSeed = developmentSeed ?? id.uuidString.utf8.reduce(UInt64(0)) { ($0 &* 31) &+ UInt64($1) }
        developmentSeed = leagueSeed
        let seasonSeed = leagueSeed ^ (UInt64(year) &* 0x9e3779b97f4a7c15)
        func individualReview(_ player: Int) -> RandomSource {
            RandomSource(seed: seasonSeed ^ (UInt64(player) &* 9_775_873))
        }
        func fileReview(_ review: DevelopmentReview?, for player: Athlete, at club: Int, line: PlayerLine) {
            if let last = archive[player.id]?.indices.last, archive[player.id]?[last].year == year {
                archive[player.id]?[last].development = review
            } else {
                archive[player.id, default: []].append(PlayerSeason(year: year, club: club, line: line, name: player.name,
                                                                    position: player.position, development: review))
            }
        }
        var retainedDepth: [[Int]] = []
        if let lists = m.reserves {
            if let user = userClub {
                let known = (lists.injured[user] ?? []).filter { lists.depthBeforeInjury?[$0.id] != nil }
                for position in Set(known.map(\.position)) {
                    retainedDepth.append(clubs[user].depthIncludingReserves(at: position, reserves: lists).map(\.id))
                }
            }
            for id in clubs.indices {
                clubs[id].players.append(contentsOf: lists.injured[id] ?? [])
                clubs[id].players.append(contentsOf: lists.practice[id] ?? [])
            }
            m.reserves = ReserveLists()
        }
        // The season's development checkpoints were a preview: the year is computed from where the season started.
        let seasonGains = inSeasonGains
        for id in clubs.indices { Self.restoreSeasonStartSkills(&clubs[id].players, gains: seasonGains) }
        Self.restoreSeasonStartSkills(&m.freeAgents, gains: seasonGains)
        inSeasonGains = nil
        developmentUpdate = nil
        reviewOffices()
        if let finish = history.last {
            // First-year and older careers predate the opening-day owner outlook. Use the
            // league's saved random state without changing any football or roster decisions.
            var firstReview = random
            for row in finish.standings {
                let adjustment = offices[row.id].nextTargetAdjustment ?? firstReview.integer(-1...2)
                offices[row.id].lastWins = row.wins
                offices[row.id].targetWins = max(5, min(13, row.wins + adjustment))
            }
        }
        // Ceilings are stored before anyone develops, so older saves keep the ceiling they were shown.
        let ceilingSeed = leagueSeed
        for id in clubs.indices {
            Self.fillCeilings(&clubs[id].players, leagueSeed: ceilingSeed)
            Self.lowerCeilings(&clubs[id].players, injuries: medical ?? [:], season: year, leagueSeed: ceilingSeed)
        }
        Self.fillCeilings(&m.freeAgents, leagueSeed: ceilingSeed)
        Self.lowerCeilings(&m.freeAgents, injuries: medical ?? [:], season: year, leagueSeed: ceilingSeed)
        let mentors = clubs.map { mentoring(on: $0) }
        var pendingCamp: [Int: CampWork] = [:]
        // A player who left after the season still spent it with his teaching club's veterans.
        let rostersBeforeReview = clubs
        func departedMentor(_ player: Athlete, club: Int) -> (name: String, boost: Double)? {
            guard rostersBeforeReview.indices.contains(club) else { return nil }
            var room = rostersBeforeReview[club]
            room.players.append(player)
            return mentoring(on: room)[player.id].map { (name: "\($0.mentor.name) (\($0.mentor.position.rawValue), \($0.mentor.age))", boost: $0.boost) }
        }
        for id in clubs.indices {
            let charges = m.dead[id] ?? []
            m.dead[id] = Array(charges.dropFirst())
            var survivors: [Athlete] = []
            for var p in clubs[id].players {
                let recovering = p.weeksOut > 0
                p.age += 1
                InjuryRecord.recover(&p, weeks: MedicalCalendar.toRetention, date: checkup, reports: &medical)
                let line = statistics[p.id] ?? PlayerLine()
                let away = TrainingAttendance.shareAway(attendance, player: p, line: line, signed: true)
                var preparation = individualReview(p.id)
                if preparation.unit() < DevelopmentWork.retirementChance(p, shareAway: away, fieldSnaps: line.positionSnaps(at: p.position),
                                                                         standing: overallRead(of: p, by: nil)) {
                    // A retiring player gives up his unpaid salary, guaranteed or not. Only signing bonus the club
                    // already paid is left to charge, and it all comes due on this year's cap (#567).
                    m.accelerateBonus(for: p.id, from: id)
                    var deal = m.contracts[p.id]
                    deal?.payYear()
                    m.chargeRetirement(deal, agreed: m.extensions[p.id], club: id)
                    m.contracts[p.id] = nil
                    m.extensions[p.id] = nil
                    if retirees == nil { retirees = [] }
                    retirees?.append(RetiredPlayer(athlete: p, clubID: id, year: year))
                    continue
                }
                let clubLines = archive[p.id]?.last?.workByClub(in: year, hasTeamLines: hasTeamLines)
                let instruction = seasonInstruction?.instruction(for: p.id, at: p.position, clubLines: clubLines)
                let teachingClub = instruction?.reportingStaff(at: id).club ?? id
                let fieldPractice = SeasonFieldPractice(player: p.id, instruction: instruction, reportingClub: teachingClub, files: practiceFiles)
                let local = teamStatistics == nil ? line : teamStatistics?[teachingClub]?[p.id] ?? PlayerLine()
                let practice = practicePlayers.contains(p.id)
                let mentor = mentors[id][p.id].map { (name: "\($0.mentor.name) (\($0.mentor.position.rawValue), \($0.mentor.age))", boost: $0.boost) }
                let before = p.skills
                var full: DevelopmentReview?
                pendingCamp[p.id] = CampWork.deferring(&p, year: year + 1, random: &preparation) { player, override, aging, draws in
                    let review = DevelopmentWork.progress(&player, season: line, local: local, club: id, plan: seasonPlans[id],
                                                          coach: teachers[id], instruction: instruction, onPracticeSquad: practice, recovering: recovering,
                                                          shareAway: away, fieldPractice: fieldPractice, clubLines: clubLines, mentor: mentor,
                                                          preparationOverride: override, physicalAging: aging, random: &draws)
                    if override == nil { full = review }
                }
                var progress = full!
                progress.observeSeasonWork(from: before, to: p.skills, at: p.position)
                let review = away == 1 && local.snaps == 0 ? nil : progress
                fileReview(review, for: p, at: id, line: line)
                m.contracts[p.id]?.payYear()
                if m.contracts[p.id]?.years == 0 {
                    if let next = m.extensions.removeValue(forKey: p.id) { m.contracts[p.id] = next }
                    else { m.rights[p.id] = id }
                }
                survivors.append(p)
            }
            clubs[id].players = survivors
            for duty in ReturnDuty.allCases {
                if let player = clubs[id].returnerID(for: duty), !survivors.contains(where: { $0.id == player }) {
                    clubs[id].vacateReturns(player)
                }
            }
            if id == userClub, !retainedDepth.isEmpty {
                let retained = Set(survivors.map(\.id))
                for chart in retainedDepth {
                    for (rank, player) in chart.filter(retained.contains).enumerated() {
                        clubs[id].move(player, to: rank)
                    }
                }
            }
        }
        m.freeAgents = m.freeAgents.compactMap { original in
            var p = original
            p.age += 1
            let recovering = p.weeksOut > 0
            InjuryRecord.recover(&p, weeks: MedicalCalendar.toRetention, date: checkup, reports: &medical)
            let line = statistics[p.id] ?? PlayerLine()
            let away = TrainingAttendance.shareAway(attendance, player: p, line: line, signed: false)
            let season = archive[p.id]?.last
            let clubLines = season?.workByClub(in: year, hasTeamLines: hasTeamLines)
            let instruction = seasonInstruction?.instruction(for: p.id, at: p.position, clubLines: clubLines)
            let taughtAtDeparture = lastReleases[p.id].flatMap { releasedBy in
                instruction?.terms.contains(where: { $0.staff.club == releasedBy }) == true ? releasedBy : nil
            }
            let formerClub = taughtAtDeparture ?? season.flatMap { $0.year == year && clubs.indices.contains($0.club) ? $0.club : nil }
            let local = formerClub.flatMap { clubLines?[$0] } ?? (clubLines == nil ? line : PlayerLine())
            var preparation = individualReview(p.id)
            if seasonsWithoutASnap(p.id, playedThisSeason: line.snaps > 0, archive: archive) >= Self.seasonsUnsignedBeforeLeaving
                || preparation.unit() < DevelopmentWork.retirementChance(p, shareAway: away, fieldSnaps: line.positionSnaps(at: p.position),
                                                                         standing: overallRead(of: p, by: nil)) {
                // A player who never had a club record still leaves the league. His last club stays unrecorded.
                let last = archive[p.id]?.last(where: { clubs.indices.contains($0.club) })
                if retirees == nil { retirees = [] }
                retirees?.append(RetiredPlayer(athlete: p, clubID: last?.club ?? -1, year: year))
                return nil
            }
            let plan = formerClub.map { seasonPlans[$0] }, coach = formerClub.flatMap { teachers[$0] }
            let staff = instruction?.reportingStaff(at: formerClub ?? -1)
            let fieldPractice = SeasonFieldPractice(player: p.id, instruction: instruction, reportingClub: staff?.club ?? -1, files: practiceFiles)
            if let staff, staff.name != nil || staff.plan != nil {
                let before = p.skills, departed = departedMentor(original, club: staff.club)
                var full: DevelopmentReview?
                pendingCamp[p.id] = CampWork.deferring(&p, year: year + 1, random: &preparation) { player, override, aging, draws in
                    let review = DevelopmentWork.progress(&player, season: line, local: local, club: staff.club, plan: plan,
                                                          coach: coach, instruction: instruction, onPracticeSquad: false,
                                                          recovering: recovering, shareAway: away, fieldPractice: fieldPractice,
                                                          clubLines: clubLines, mentor: departed,
                                                          preparationOverride: override, physicalAging: aging, random: &draws)
                    if override == nil { full = review }
                }
                var review = full!
                review.observeSeasonWork(from: before, to: p.skills, at: p.position)
                fileReview(review, for: p, at: staff.club, line: line)
            } else {
                pendingCamp[p.id] = CampWork.deferring(&p, year: year + 1, random: &preparation) { player, override, aging, draws in
                    DevelopmentWork.train(&player, season: line, local: local, plan: plan, coach: coach, instruction: instruction,
                                          shareAway: away, recovering: recovering, fieldPractice: fieldPractice,
                                          clubLines: clubLines, preparationOverride: override, physicalAging: aging, random: &draws)
                }
            }
            return p
        }
        historyArchive.active = archive
        campWork = pendingCamp
        statistics = [:]
        seasonInstruction = nil
        medicalArchive.live = medical
        teamStatistics = [:]
        draft?.remainingVisits = 6
        market = m
        refreshFilmBaselines()
        decideRivalFifthYearOptions()
    }

    mutating func openFreeAgency() throws {
        guard var m = market, m.phase == .retention else { throw DealError.wrongPhase }
        for id in clubs.indices {
            // A rival takes its expiring players, and its one tag, in the order of its own scouting read.
            // The GM's club decides nothing in this loop, so its order stays as it was.
            let listed = m.expiringPlayers(on: clubs[id])
            let reads = Dictionary(uniqueKeysWithValues: listed.map { ($0.id, id == userClub ? $0.grade : staffGrade(of: $0, for: id)) })
            let expiring = listed.sorted { reads[$0.id]! == reads[$1.id]! ? $0.id < $1.id : reads[$0.id]! > reads[$1.id]! }
            for p in expiring {
                let value = evaluation(of: p, for: id, extensionMarket: m)
                let room = signingRoom(m, club: clubs[id], signing: p.position)
                var retained = false
                // How willing the player is to stay sets how often talks get going (#272). One draw either way.
                if id != userClub && value.expectedRole > 0.54 && random.unit() < rivalRetentionChance(for: p, club: id, market: m) {
                    let years = p.age >= 30 ? 2 : 3
                    let salary = max(750, value.estimate * random.integer(97...112) / 100)
                    let funding = (0..<years).map { signingRoom(m, club: clubs[id], signing: p.position, offset: $0) }
                    // If the term fits, price every season before opening talks. The agent can still counter with a shorter contract.
                    let available = funding.min() ?? 0
                    let annual = available >= 750 ? min(salary, available) : salary
                    let opening = try Deal(annual: annual, years: years, guaranteed: annual * years / 2, shape: .even)
                    let personal = agentEvaluation(of: p, for: id, extensionMarket: m)
                    let threshold = Evaluation.exclusiveReservation(for: p, club: clubs[id], value: personal)
                    let terms: Deal?
                    if Evaluation.appeal(of: opening, to: p, club: clubs[id], value: personal) >= threshold {
                        terms = opening
                    } else {
                        terms = Evaluation.counter(to: opening, player: p, club: clubs[id], value: personal, target: threshold, cap: m.adjustedCap(for: id))?.terms
                    }
                    if let terms, let funded = Evaluation.fundedRetentionTerms(terms, player: p, club: clubs[id],
                        value: personal, target: threshold, maximumAnnual: salary * 110 / 100,
                        room: (0..<terms.years).map { signingRoom(m, club: clubs[id], signing: p.position, offset: $0) }) {
                        m.contracts[p.id] = funded
                        m.appendNews("\(clubs[id].name) retained \(p.name) · \(funded.marketSummary).", clubs: [id], players: [p.id],
                                     headline: m.contractHeadline(for: funded))
                        retained = true
                    }
                }
                if !retained && id != userClub && reads[p.id]! >= 86 && !m.tagged.contains(id) {
                    let tag = m.tagPrice(p, clubs: clubs)
                    let urgency = Double(max(0, min(5, offices[id].targetWins - 6))) * 0.03
                    let limit = Int(Double(value.estimate) * (1 + 0.15 * value.expectedRole + urgency))
                    if tag <= room && tag <= limit && value.expectedRole >= 0.6 {
                        if let ordinary = agreedYearBeforeTag(for: p, club: id, value: value, tag: tag, market: m) {
                            m.contracts[p.id] = ordinary
                            m.appendNews("\(clubs[id].name) retained \(p.name) · \(ordinary.marketSummary).", clubs: [id], players: [p.id],
                                         headline: m.contractHeadline(for: ordinary))
                        } else {
                            m.contracts[p.id] = try Deal(annual: tag, years: 1, guaranteed: tag, shape: .even)
                            m.tagged.insert(id)
                            if m.taggedPlayers == nil { m.taggedPlayers = [:] }
                            m.taggedPlayers?[id] = p.id
                            let pay = String(format: "$%.2fM", Double(tag) / 1_000)
                            m.appendNews("\(clubs[id].name) used its franchise tag on \(p.name) for \(pay) fully guaranteed.", clubs: [id], players: [p.id])
                        }
                        retained = true
                    } else if tag > limit && value.expectedRole >= 0.6 {
                        let pay = String(format: "$%.2fM", Double(tag) / 1_000)
                        m.appendNews("\(clubs[id].name) let \(p.name) test free agency. The \(pay) franchise tag exceeded its valuation for the role.", clubs: [id], players: [p.id])
                    }
                }
                if !retained {
                    clubs[id].players.removeAll { $0.id == p.id }
                    clubs[id].vacateReturns(p.id)
                    m.contracts[p.id] = nil
                    m.noteCompensatoryDeparture(p.id, from: id, leagueYear: year + 1)
                    m.freeAgents.append(p)
                }
            }
        }
        m.rights = [:]
        m.round = 1
        m.phase = .freeAgency
        market = m
        draft?.remainingVisits = 6
        runSellerDesk()
        runOffseasonTradeDesk(window: 1)
    }

    /// A free agent who has gone this many regular seasons without a snap leaves the league (#301). Unsigned players
    /// otherwise piled up in the pool year after year.
    internal static let seasonsUnsignedBeforeLeaving = 2

    /// Completed regular seasons since this player last took a snap, or since he entered the league. A player from the
    /// opening pool with no record counts from the career's first season.
    internal func seasonsWithoutASnap(_ player: Int, playedThisSeason: Bool, archive: [Int: [PlayerSeason]]?) -> Int {
        if playedThisSeason { return 0 }
        let lastPlayed = archive?[player]?.last(where: { $0.line.snaps > 0 })?.year
        let entered = draftArchive?[player]?.collegeClassYear
        let idleSince = lastPlayed ?? entered.map { $0 - 1 } ?? (history.first?.year ?? year) - 1
        return year - idleSince
    }

    /// The club can already fund the tender and wants this season. Give the player the same
    /// choice he has in an ordinary extension before committing its one franchise designation.
    private func agreedYearBeforeTag(for player: Athlete, club: Int, value: Valuation, tag: Int,
                                     market: LeagueMarket) -> Deal? {
        let annual = max(750, value.estimate)
        guard annual < tag, let offer = try? Deal(annual: annual, years: 1, guaranteed: annual, shape: .even) else { return nil }
        let personal = agentEvaluation(of: player, for: club, extensionMarket: market)
        let threshold = Evaluation.exclusiveReservation(for: player, club: clubs[club], value: personal)
        return Evaluation.appeal(of: offer, to: player, club: clubs[club], value: personal) >= threshold ? offer : nil
    }

    /// The GM explicitly requests this for their own club. Rivals use the same roster and cap checks.
    mutating func completeCampRoster(for id: Int) throws {
        var next = self
        if id == userClub && next.market?.phase == .camp && next.market?.offers.isEmpty == false { try next.resolveMarketRound() }
        if id != next.userClub, next.clubs.indices.contains(id) {
            var withInjuryMoves = next
            try withInjuryMoves.placeRivalCutdownInjuries(for: id)
            if withInjuryMoves.clubs[id].players.count != next.clubs[id].players.count {
                do {
                    try withInjuryMoves.applyCampCuts(for: id)
                    self = withInjuryMoves
                    return
                } catch CampError.cap {
                    // Keeping the injured contracts and funding their replacements can fail the cap check.
                }
            }
        }
        try next.applyCampCuts(for: id)
        self = next
    }

    private mutating func applyCampCuts(for id: Int) throws {
        guard var m = market, m.phase == .camp, clubs.indices.contains(id) else { throw DealError.wrongPhase }
        var club = clubs[id]
        let protected = id == userClub ? campProtected ?? [] : []
        let returns = Dictionary(uniqueKeysWithValues: club.players.map {
            ($0.id, campReturnMerit($0, for: club, ledger: m))
        })
        let reads = Dictionary(uniqueKeysWithValues: club.players.map { ($0.id, staffSkills(of: $0, for: id)) })
        let assessments = Dictionary(uniqueKeysWithValues: club.players.map { ($0.id, staffGrade(of: $0, for: id)) })
        var choices = try CampDepth(club: club, film: preseasonStatistics ?? [:], protected: protected, returnMerit: returns,
                                    reads: reads, assessments: assessments, pairsTightEnds: id != userClub,
                                    plansAhead: id != userClub)
        let kept = try choices.affordableRoster(for: club, ledger: m, protected: protected)
        var released = Set<Int>()
        let keepers = club.players.filter { kept.contains($0.id) }
        var sentHome = 0
        for position in Position.allCases {
            for p in choices.order[position] ?? [] where !kept.contains(p.id) {
                club.players.removeAll { $0.id == p.id }
                club.vacateReturns(p.id)
                released.insert(p.id)
                // A rival's camp-class rookie who was never close goes home without a waiver period.
                if id != userClub, CampClass.isMember(p.id), m.releaseCharges(for: p.id).reduce(0, +) == 0,
                   !campRookieNearlyMadeIt(p, kept: keepers, club: id) {
                    m.contracts[p.id] = nil
                    sentHome += 1
                } else {
                    m.recordRelease(p, from: club)
                }
            }
        }
        if sentHome > 0 {
            m.appendNews("\(club.name) released \(sentHome) undrafted \(sentHome == 1 ? "rookie" : "rookies") at the roster deadline.", clubs: [id])
        }
        let chart = Dictionary(grouping: club.players, by: \.position)
        var available = LeagueMarket.neutralListing(m.freeAgents)
        for position in Position.allCases {
            let missing = max(0, choices.slots[position, default: 0] - (chart[position]?.count ?? 0))
            for _ in 0..<missing {
                let remaining = 53 - club.players.count
                let room = m.capRoom(for: club) - (remaining - 1) * 750
                guard room >= 750 else { throw CampError.cap }
                // A rival fills depth without touching its cap reserve (#348); an empty starting job may use it.
                let starting = (chart[position]?.count ?? 0) < position.startingJobs(in: club.plan)
                let reserve = starting ? 0 : rivalCapCushion(for: club, signing: position, in: m)
                let limit = min(room, max(750, (room - reserve) / max(1, remaining) / 2))
                let signing = try campSigning(at: position, for: club, ledger: m, pool: available,
                                          excluding: released, budget: limit)
                let player: Athlete
                let terms: Deal
                if let signing {
                    player = available.remove(at: signing.index)
                    terms = signing.terms
                } else {
                    let freeID = emergencyID ?? 10_000_000
                    emergencyID = freeID + 1
                    let age = random.integer(22...27)
                    player = RosterFactory.athlete(id: freeID, position: position, age: age, level: Double(random.integer(39...53)), random: &random)
                    terms = try Deal(annual: 750, years: 1, guaranteed: 187, shape: .even)
                }
                m.contracts[player.id] = terms
                m.unsignedSpringMarket?.players.remove(player.id)
                m.releasedFreeAgents?.players[player.id] = nil
                club.players.append(player)
                m.appendNews("\(club.name) signed \(player.name) to the opening roster.", clubs: [club.id], players: [player.id])
            }
        }
        guard club.players.count == 53 else { throw CampError.roster }
        // Preserve user depth order for retained players. CPU teams set their own chart.
        if id != userClub {
            let decisions = setRivalOpeningDepth(&club, previousSeason: m.lastSeason)
            if openingDepthReports == nil { openingDepthReports = [:] }
            if !decisions.isEmpty || openingDepthReports?[id]?.first?.year != year + 1 { openingDepthReports?[id] = decisions }
        }
        clubs[id] = club
        m.freeAgents = available
        market = m
    }

    mutating func startNextSeason() throws {
        guard userClub != nil else { throw DealError.wrongPhase }
        var next = self
        try next.rollCalendar()
        self = next
    }

    internal mutating func rollCalendar() throws {
        guard market?.phase == .camp, let finish = history.last else { throw DealError.wrongPhase }
        let user = userClub
        // Pending camp offers settle after the fixtures, just as they do when the GM plays them individually.
        if let user, market?.offers.isEmpty != false && clubs[user].players.count != 53 { throw CampError.roster }
        try playRemainingExhibitions(for: user)
        if market?.offers.isEmpty == false { try resolveMarketRound() }
        if let user {
            guard clubs[user].players.count == 53 else { throw CampError.roster }
            guard let m = market, m.capRoom(for: clubs[user]) >= 0 else { throw CampError.cap }
        }
        // A career imported after retention can still reach its first option review before opening day.
        decideRivalFifthYearOptions()
        for id in clubs.indices where id != user { try completeCampRoster(for: id) }
        reportHoldoutsForOpener()
        closeCampClass()
        if let board = draft {
            var archive = draftArchive ?? [:]
            for var file in board.selected + board.board.filter({ $0.teamID == nil }) {
                file.collegeClassYear = board.year
                archive[file.id] = file
            }
            draftArchive = archive
        }
        if market?.reserves == nil { market?.reserves = ReserveLists() }
        market?.reserves?.openingPriority = draft?.order.filter { $0.round == 1 }.map(\.original)
        expireFifthYearOptions()
        year += 1
        week = 1
        calendarNotice = nil
        calendarEvents = nil
        schedule = CalendarMaker.regularSeason(year: year, finish: Self.divisionFinish(finish.standings))
        latestGame = nil
        draft = DraftOffice(year: year + 1, random: &random)
        assignCeilings()
        changeScoutingOffice(to: user, previous: nil)
        pickRights?.removeAll { $0.year <= year }
        let future = year + 3
        for r in 1...7 { for id in clubs.indices {
            pickRights?.append(PickRight(year: future, round: r, original: id, owner: id))
        } }
        for row in finish.standings {
            // The owner's outlook informs the following review. The published target
            // already guided this spring's job market, signings and draft.
            offices[row.id].nextTargetAdjustment = random.integer(-1...2)
        }
        market?.phase = .season
        market?.activePayroll = ActivePayroll()
        market?.activeDepartures = nil
        market?.recordedFromOpening = true
        campProtected = nil
        market?.newsYear = year
        market?.newsWeek = 1
        market?.offers = []
        market?.round = 0
        market?.offseasonDepartures = nil
        finishRivalQuarterbackCompetitions()
        fileRetiredPlayerHistories()
        market?.fileTransactions(before: year)
    }
}
