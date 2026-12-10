import Foundation

public struct RookieOptionSeason: Codable, Equatable, Identifiable {
    public let year: Int
    public let snaps, clubPlays: Int?
    public let proBowl: Bool?
    public var id: Int { year }

    public var playingTime: String {
        guard let snaps, let clubPlays, clubPlays > 0 else { return "Playing time uncharted" }
        return "\(snaps)/\(clubPlays) snaps · \(100 * snaps / clubPlays)%"
    }

    func reaches(_ percent: Int) -> Bool {
        guard let snaps, let clubPlays, clubPlays > 0 else { return false }
        return 100 * snaps >= percent * clubPlays
    }
}

public enum FifthYearTier: String, Codable, CaseIterable {
    case basic = "Basic"
    case playingTime = "Playing time"
    case oneProBowl = "One Pro Bowl"
    case multipleProBowls = "Multiple Pro Bowls"

    init(seasons: [RookieOptionSeason]) {
        let proBowls = seasons.filter { $0.proBowl == true }.count
        if proBowls >= 2 { self = .multipleProBowls }
        else if proBowls == 1 { self = .oneProBowl }
        else if seasons.filter({ $0.reaches(75) }).count >= 2 { self = .playingTime }
        else if seasons.count == 3 && seasons.allSatisfy({ $0.reaches(50) }) { self = .playingTime }
        else if seasons.count == 3 && seasons.allSatisfy({ ($0.clubPlays ?? 0) > 0 }),
                100 * seasons.reduce(0, { $0 + ($1.snaps ?? 0) })
                    >= 75 * seasons.reduce(0, { $0 + ($1.clubPlays ?? 0) }) { self = .playingTime }
        else { self = .basic }
    }

    /// Fixed league prices in thousands, based on established market salaries at each position.
    /// The four columns use ranks 3–25, ranks 3–20, the top ten and the top five, respectively.
    func price(at position: Position) -> Int {
        let prices: (Int, Int, Int, Int)
        switch position {
        case .qb: prices = (36_700, 44_450, 57_600, 61_500)
        case .rb: prices = (7_700, 9_000, 14_350, 17_400)
        case .wr: prices = (25_150, 26_900, 30_900, 32_700)
        case .te: prices = (9_200, 10_950, 17_400, 20_550)
        case .ot: prices = (22_250, 24_600, 29_400, 31_450)
        case .og: prices = (16_750, 18_800, 23_900, 26_350)
        case .c: prices = (8_200, 9_950, 16_550, 20_000)
        case .edge: prices = (22_950, 26_350, 36_050, 40_600)
        case .dt: prices = (22_750, 25_650, 33_400, 37_150)
        case .lb: prices = (14_100, 16_050, 21_900, 24_850)
        case .cb: prices = (20_950, 22_450, 25_400, 26_700)
        case .s: prices = (16_200, 18_200, 23_650, 26_250)
        case .k: prices = (4_200, 5_000, 6_850, 7_600)
        case .p: prices = (2_600, 2_900, 3_400, 3_600)
        }
        switch self {
        case .basic: return prices.0
        case .playingTime: return prices.1
        case .oneProBowl: return prices.2
        case .multipleProBowls: return prices.3
        }
    }
}

public struct FifthYearOption: Identifiable, Equatable {
    public let id, draftSlot, optionYear: Int
    public let name: String
    public let position: Position
    public let tier: FifthYearTier
    public let seasons: [RookieOptionSeason]
    public let salary, fourthYearSalary, fourthYearAlreadyGuaranteed, roomAfter: Int
    public var canExercise: Bool { roomAfter >= 0 }
}

public struct FifthYearDecision: Codable, Equatable {
    public enum Outcome: String, Codable {
        case exercised = "Exercised", declined = "Declined", expired = "Expired"
    }
    public let club, draftSlot, optionYear, salary: Int
    public let position: Position
    public let tier: FifthYearTier
    public let outcome: Outcome
}

struct RookieOptionSnaps: Codable, Equatable {
    var snaps = 0
    var clubPlays = 0
}

private extension Position {
    var countsDefensiveOptionSnaps: Bool {
        switch self {
        case .edge, .dt, .lb, .cb, .s: return true
        default: return false
        }
    }
}

/// Historical evidence belongs to the saved season, even when later choices change today's cap room.
private final class FifthYearOptionHistory {
    private struct TeamUnit: Hashable {
        let club: Int
        let defense: Bool
    }

    private var teamSnaps: [Int: [TeamUnit: Int]] = [:]
    private var proBowlPlayers: [Int: Set<Int>?] = [:]

    func proBowl(for player: Int, year: Int, in career: Career) -> Bool? {
        if let saved = proBowlPlayers[year] { return saved?.contains(player) }
        let selected = career.honorRoll(year: year).map { Set($0.proBowl.map(\.player)) }
        // A missing season is also a completed lookup.
        proBowlPlayers.updateValue(selected, forKey: year)
        return selected?.contains(player)
    }

    func legacySnaps(for player: Int, year: Int, in career: Career) -> RookieOptionSnaps? {
        // A legacy single-club season can recover its team snaps from the eleven on-field players.
        // Leave missing and split legacy seasons uncharted.
        guard let row = career.filedSeasons(for: player)?.first(where: { $0.year == year }),
              row.splits == nil, row.club >= 0, let position = row.position else { return nil }
        if teamSnaps[year] == nil { teamSnaps[year] = seasonTotals(year, in: career) }
        let unit = TeamUnit(club: row.club, defense: position.countsDefensiveOptionSnaps)
        let total = teamSnaps[year]?[unit] ?? 0
        let played = row.line.positionSnaps(at: position)
        guard total >= 11, total % 11 == 0, played <= total / 11 else { return nil }
        return RookieOptionSnaps(snaps: played, clubPlays: total / 11)
    }

    private func seasonTotals(_ year: Int, in career: Career) -> [TeamUnit: Int] {
        var totals: [TeamUnit: Int] = [:]
        career.forEachPlayerHistory(in: year) { _, seasons in
            guard let row = seasons.first(where: { $0.year == year }), let position = row.position,
                  position != .p, position != .k else { return }
            let defense = position.countsDefensiveOptionSnaps
            if let splits = row.splits {
                for (club, line) in splits {
                    totals[TeamUnit(club: club, defense: defense), default: 0] += line.positionSnaps(at: position)
                }
            } else {
                totals[TeamUnit(club: row.club, defense: defense), default: 0] += row.line.positionSnaps(at: position)
            }
        }
        return totals
    }
}

extension Career {
    func rookieOptionPlayersToTrack() -> Set<Int> {
        guard let archive = draftArchive, let contracts = market?.contracts else { return [] }

        func qualifies(_ file: Prospect) -> Bool {
            guard let slot = file.draftSlot, (1...32).contains(slot),
                  let first = file.collegeClassYear ?? file.selectionProjection?.year else { return false }
            return (first...first + 2).contains(year) && contracts[file.id] != nil
        }

        if archive.count <= contracts.count {
            return Set(archive.values.lazy.filter(qualifies).map(\.id))
        }
        return Set(contracts.keys.lazy.compactMap { archive[$0] }.filter(qualifies).map(\.id))
    }

    mutating func recordRookieOptionSnaps(_ game: GameRecord, tracking: Set<Int>) {
        guard let first = rookieOptionTrackingYear, first <= year, !tracking.isEmpty else { return }
        let clubsInGame = [game.homeID, game.awayID]
        let rookies = clubsInGame.flatMap { club in
            (clubs[club].players + (market?.reserves?.injured[club] ?? []))
                .filter { tracking.contains($0.id) }.map { (club, $0) }
        }
        guard !rookies.isEmpty else { return }
        var offense: [Int: Int] = [:]
        var snaps: [Int: Int] = [:]
        let defensive = Set(rookies.filter { $0.1.position.countsDefensiveOptionSnaps }.map { $0.1.id })
        for snap in game.events where snap.offensiveUnit.count == 11 && snap.defensiveUnit.count == 11 {
            switch snap.kind {
            case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .kneel:
                offense[snap.offenseID, default: 0] += 1
                for id in snap.offensiveUnit where tracking.contains(id) && !defensive.contains(id) { snaps[id, default: 0] += 1 }
                for id in snap.defensiveUnit where defensive.contains(id) { snaps[id, default: 0] += 1 }
            default: break
            }
        }
        if rookieOptionSnaps == nil { rookieOptionSnaps = [:] }
        for (club, player) in rookies {
            let other = club == game.homeID ? game.awayID : game.homeID
            let possession = player.position.countsDefensiveOptionSnaps ? other : club
            rookieOptionSnaps?[player.id, default: [:]][year, default: RookieOptionSnaps()].snaps += snaps[player.id, default: 0]
            rookieOptionSnaps?[player.id, default: [:]][year, default: RookieOptionSnaps()].clubPlays += offense[possession, default: 0]
        }
    }

    private func fifthYearEligibility(for player: Int, ledger: LeagueMarket) -> (slot: Int, drafted: Int, contract: Deal)? {
        guard ledger.phase.preparesNextSeason, ledger.fifthYearDecisions?[player] == nil,
              let prospect = draftArchive?[player], let slot = prospect.draftSlot, (1...32).contains(slot),
              let drafted = prospect.collegeClassYear ?? prospect.selectionProjection?.year, drafted + 3 == personnelYear,
              let current = ledger.contracts[player], current.years == 1, current.developmentalPay == nil,
              ledger.extensions[player] == nil else { return nil }
        if let marked = current.fifthYearDraftClass {
            guard marked == drafted else { return nil }
        } else {
            // Older eligible contracts must still match the original slot and have no later signing.
            let original = RookieScale.previousAnnual(slot: slot)
            guard current.originalAnnual == original, current.current == original,
                  (ledger.signings?[player]?.year ?? drafted) <= drafted else { return nil }
        }
        return (slot, drafted, current)
    }

    private func fifthYearOption(for player: Athlete, club: GameClub, ledger: LeagueMarket,
                                 history: FifthYearOptionHistory = .init()) -> FifthYearOption? {
        guard let (slot, drafted, current) = fifthYearEligibility(for: player.id, ledger: ledger) else { return nil }
        let seasons = (drafted...drafted + 2).map { season in
            let sample = rookieOptionSnaps?[player.id]?[season] ?? history.legacySnaps(for: player.id, year: season, in: self)
            let honor = history.proBowl(for: player.id, year: season, in: self)
            return RookieOptionSeason(year: season, snaps: sample?.snaps, clubPlays: sample?.clubPlays, proBowl: honor)
        }
        let tier = FifthYearTier(seasons: seasons)
        let salary = tier.price(at: player.position)
        let room = signingRoom(ledger, club: club, signing: player.position, offset: 1) - salary
        return FifthYearOption(id: player.id, draftSlot: slot, optionYear: drafted + 4, name: player.name,
                               position: player.position, tier: tier, seasons: seasons, salary: salary,
                               fourthYearSalary: current.current, fourthYearAlreadyGuaranteed: current.guaranteed, roomAfter: room)
    }

    private func optionPlayers(for club: GameClub, ledger: LeagueMarket) -> [Athlete] {
        club.players + (ledger.reserves?.injured[club.id] ?? [])
    }

    private func fileFifthYearDecision(_ option: FifthYearOption, club: Int, outcome: FifthYearDecision.Outcome,
                                      ledger: inout LeagueMarket) {
        if ledger.fifthYearDecisions == nil { ledger.fifthYearDecisions = [:] }
        ledger.fifthYearDecisions?[option.id] = FifthYearDecision(club: club, draftSlot: option.draftSlot, optionYear: option.optionYear,
            salary: option.salary, position: option.position, tier: option.tier, outcome: outcome)
        if outcome == .exercised, var current = ledger.contracts[option.id] {
            current.fifthYearDraftClass = option.optionYear - 4
            current.salaries.append(option.salary)
            current.guaranteed = current.salaries.reduce(0, +)
            ledger.contracts[option.id] = current
            ledger.appendNews("\(clubs[club].name) exercised \(option.name)'s \(contractDollars(option.salary)) fifth-year option.",
                              clubs: [club], players: [option.id])
        } else if outcome == .declined {
            ledger.appendNews("\(clubs[club].name) declined \(option.name)'s fifth-year option.",
                              clubs: [club], players: [option.id])
        }
    }

    mutating func decideRivalFifthYearOptions() {
        guard var ledger = market, ledger.phase.preparesNextSeason,
              ledger.fifthYearRivalReviewYear != personnelYear else { return }
        ledger.fifthYearRivalReviewYear = personnelYear
        let history = FifthYearOptionHistory()
        for club in clubs where club.id != userClub {
            let candidates = optionPlayers(for: club, ledger: ledger).compactMap { player -> (Athlete, Double)? in
                guard let option = fifthYearOption(for: player, club: club, ledger: ledger, history: history) else { return nil }
                let value = evaluation(of: player, for: club.id, extensionMarket: ledger)
                // The salary estimate already prices the role. Use the same one-year control premium
                // as the franchise tag and keep the separate cost of guaranteeing the fourth year.
                guard value.expectedRole >= 0.60 else { return (player, -Double(option.salary)) }
                let projected = Double(value.estimate) * (1 + 0.15 * value.expectedRole)
                let extraRisk = Double(option.fourthYearSalary - option.fourthYearAlreadyGuaranteed) * 0.25
                return (player, projected - Double(option.salary) - extraRisk)
            }.sorted { $0.1 == $1.1 ? $0.0.id < $1.0.id : $0.1 > $1.1 }
            for (player, surplus) in candidates {
                guard let option = fifthYearOption(for: player, club: club, ledger: ledger, history: history) else { continue }
                fileFifthYearDecision(option, club: club.id, outcome: surplus >= 0 && option.canExercise ? .exercised : .declined, ledger: &ledger)
            }
        }
        market = ledger
    }

    mutating func expireFifthYearOptions() {
        guard var ledger = market else { return }
        let history = FifthYearOptionHistory()
        for club in clubs {
            for player in optionPlayers(for: club, ledger: ledger) {
                if let option = fifthYearOption(for: player, club: club, ledger: ledger, history: history) {
                    fileFifthYearDecision(option, club: club.id, outcome: .expired, ledger: &ledger)
                }
            }
        }
        if let files = draftArchive {
            rookieOptionSnaps = rookieOptionSnaps?.filter { player, _ in
                guard let file = files[player], let first = file.collegeClassYear ?? file.selectionProjection?.year
                else { return false }
                return first + 3 > personnelYear
            }
        }
        market = ledger
    }
}

public extension Career {
    var hasFifthYearOptions: Bool {
        guard let id = userClub, let ledger = market, ledger.phase.preparesNextSeason else { return false }
        return optionPlayers(for: clubs[id], ledger: ledger).contains {
            fifthYearEligibility(for: $0.id, ledger: ledger) != nil
        }
    }

    var fifthYearOptionCount: Int {
        guard let id = userClub, let ledger = market, ledger.phase.preparesNextSeason else { return 0 }
        return optionPlayers(for: clubs[id], ledger: ledger).reduce(into: 0) { count, player in
            if fifthYearEligibility(for: player.id, ledger: ledger) != nil { count += 1 }
        }
    }

    var fifthYearOptions: [FifthYearOption] {
        guard let id = userClub, let ledger = market else { return [] }
        let club = clubs[id]
        let history = FifthYearOptionHistory()
        return optionPlayers(for: club, ledger: ledger).compactMap { fifthYearOption(for: $0, club: club, ledger: ledger, history: history) }
            .sorted { $0.draftSlot < $1.draftSlot }
    }

    func fifthYearDecision(for player: Int) -> FifthYearDecision? {
        market?.fifthYearDecisions?[player]
    }

    mutating func decideFifthYearOption(for player: Int, exercise: Bool) throws {
        guard let id = userClub, var ledger = market,
              let athlete = optionPlayers(for: clubs[id], ledger: ledger).first(where: { $0.id == player }),
              let option = fifthYearOption(for: athlete, club: clubs[id], ledger: ledger)
        else { throw DealError.notEligible }
        guard !exercise || option.canExercise else { throw DealError.overCap }
        fileFifthYearDecision(option, club: id, outcome: exercise ? .exercised : .declined, ledger: &ledger)
        market = ledger
    }
}
