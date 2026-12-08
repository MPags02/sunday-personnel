import Foundation

/// How a camp holdout ended (#272).
enum HoldoutEnd: String, Codable, Equatable {
    case extended, reported
}

/// A starter who stayed away from camp because his pay fell far behind his play (#272).
struct CampHoldout: Codable, Equatable {
    let club: Int
    /// This season's salary when he held out, and what his agent says he is worth per year.
    let salary, ask: Int
    /// Preseason games he missed. #267's camp step can read this as missed preparation.
    var exhibitionsMissed: Int
    var ended: HoldoutEnd?
    /// What the league has fined him for the camp days and preseason games he missed (#563), in thousands.
    /// Holdouts saved before fines existed have none.
    var fines: Int?
}

/// The holdouts of one summer's camp. Older saves have none.
struct CampHoldouts: Codable, Equatable {
    /// The season the camp leads into.
    let year: Int
    var players: [Int: CampHoldout]
}

/// What the GM's screens show about a holdout.
public struct HoldoutStatus: Equatable {
    public let active: Bool
    public let text: String
}

extension CampHoldout {
    static let minimumGap = 8_000
    static let maximumPayShare = 0.5
    static let starterSnaps = 600
    /// Only a player whose Money priority is High or Very high holds out.
    static let minimumMoney = 0.55
    /// Most underpaid stars still report: a holdout costs fines and goodwill.
    static let resolve = 0.35

    /// The league's fine for each camp day missed (#563), as in the NFL's agreement: $50,000 a day, or $40,000
    /// for a player still in his first four seasons.
    static func dailyFine(seasons: Int) -> Int { seasons < 4 ? 40 : 50 }
    /// Camp days before each preseason game: two weeks of practice before the first, one week before the others.
    static func campDays(before exhibition: Int) -> Int { exhibition <= 1 ? 14 : 7 }
    /// The fine for the stretch of camp that ends with one missed preseason game. A veteran also forfeits one
    /// regular-season game check for the game itself.
    static func fine(salary: Int, seasons: Int, exhibition: Int) -> Int {
        dailyFine(seasons: seasons) * campDays(before: exhibition) + (seasons < 4 ? 0 : salary / 18)
    }
    /// How much each preseason game he sits out while his club leaves his holdout unanswered takes from his
    /// morale (#563). Three missed games move a content player to unhappy.
    static let grievancePerGame = 0.12

    /// The morale cost of a holdout the club has not answered. An extension clears it.
    var grievance: Double {
        ended == .extended ? 0 : -Self.grievancePerGame * Double(min(3, exhibitionsMissed))
    }

    /// How his morale beyond pay moves the chance he holds out (#417): from 0.4x when he is happy to 1.8x when not.
    static func moraleFactor(_ morale: PlayerMorale?) -> Double {
        min(1.8, max(0.4, 1 - 1.2 * (morale?.beyondPay ?? 0)))
    }
}

extension LeagueMarket {
    /// The player is holding out of camp right now.
    func isHoldingOut(_ player: Int) -> Bool {
        phase == .camp && holdouts?.players[player].map { $0.ended == nil } == true
    }
}

public extension Career {
    /// The player is holding out of this summer's camp.
    func isHoldingOut(_ player: Int) -> Bool {
        guard let m = market, m.isHoldingOut(player), let record = m.holdouts?.players[player] else { return false }
        return clubs.indices.contains(record.club) && clubs[record.club].players.contains { $0.id == player }
    }

    /// This summer's holdout, as the GM's screens show it. Nil when the player has not held out.
    func holdoutStatus(of player: Int) -> HoldoutStatus? {
        guard let m = market, let holdouts = m.holdouts, let record = holdouts.players[player],
              holdouts.year == (m.phase.preparesNextSeason ? year + 1 : year) else { return nil }
        let games = record.exhibitionsMissed
        let missed = games == 1 ? "1 preseason game" : "\(games) preseason games"
        let fined = (record.fines ?? 0) > 0 ? " · fined \(contractDollars(record.fines ?? 0))" : ""
        if isHoldingOut(player) {
            let ask = "Holding out of camp for a new contract · his agent wants about \(contractDollars(record.ask))/yr"
            guard games > 0 else {
                let daily = CampHoldout.dailyFine(seasons: priorSeasons(player).count)
                return HoldoutStatus(active: true, text: ask + " · fined \(contractDollars(daily)) for each camp day he misses, and his morale falls with each preseason game he sits out")
            }
            return HoldoutStatus(active: true, text: ask + " · missed " + missed + fined + " · his morale is falling")
        }
        let onClub = clubs.indices.contains(record.club) && clubs[record.club].players.contains { $0.id == player }
        let text: String?
        switch record.ended {
        case .extended?: text = "Ended his camp holdout with an extension" + (games > 0 ? " after missing " + missed : "")
        case .reported?: text = "Reported for the opener after a camp holdout · missed " + missed + fined
            + (games > 0 ? " · unhappy that it went unanswered" : "")
        case nil: text = onClub ? nil : "His camp holdout ended when he changed clubs"
        }
        return text.map { HoldoutStatus(active: false, text: $0) }
    }

    /// What an unanswered holdout takes from the player's morale with this club (#563). It builds with each
    /// preseason game he misses, and it lasts through that season and the re-signing period after it.
    internal func holdoutGrievance(of player: Int, club: Int) -> Double {
        guard let m = market, let holdouts = m.holdouts, let record = holdouts.players[player], record.club == club,
              holdouts.year == (m.phase == .camp ? year + 1 : year) else { return 0 }
        return record.grievance
    }

    /// The summer's holdouts that are still going, as (player, club).
    internal var activeHoldouts: [(player: Int, club: Int)] {
        guard let m = market, m.phase == .camp, let record = m.holdouts else { return [] }
        return record.players.keys.sorted().compactMap { id in
            isHoldingOut(id) ? (id, record.players[id]!.club) : nil
        }
    }

    /// When camp opens, a starter whose production far outruns his pay, with two or more seasons left on his deal,
    /// may hold out. How strongly he chases money decides it. The draw comes from a stream seeded by the league,
    /// the season and the player, never from a shared stream.
    internal mutating func openCampHoldouts() {
        guard var m = market, m.phase == .camp else { return }
        let season = year + 1
        var record = CampHoldouts(year: season, players: [:])
        let seasonSeed = leagueSeed ^ 0x3c6e_f372_fe94_f82b ^ (UInt64(season) &* 0x9e37_79b9_7f4a_7c15)
        for club in clubs {
            for p in club.players where ![.k, .p].contains(p.position) && p.weeksOut == 0 {
                guard let deal = m.contracts[p.id], deal.years >= 2, deal.developmentalPay == nil,
                      m.extensions[p.id] == nil, (m.lastSeason[p.id]?.snaps ?? 0) >= CampHoldout.starterSnaps else { continue }
                // His agent prices him from public film, the same read he takes into any negotiation.
                let value = agentEvaluation(of: p, for: club.id)
                let gap = value.estimate - deal.current
                guard value.expectedRole >= 0.8, gap >= CampHoldout.minimumGap,
                      Double(deal.current) <= CampHoldout.maximumPayShare * Double(value.estimate) else { continue }
                let money = PlayerPreferences(p).ambition
                guard money >= CampHoldout.minimumMoney else { continue }
                let urgency = min(1, Double(gap) / 15_000)
                // Pay is already the reason. A star who likes his role and his club's chances reports more often; one
                // who is losing or stuck behind a lesser player stays away more often (#417).
                let mood = CampHoldout.moraleFactor(value.situation?.morale)
                var draw = RandomSource(seed: seasonSeed ^ (UInt64(bitPattern: Int64(p.id)) &* 0xd6e8_feb8_6659_fd93))
                guard draw.unit() < CampHoldout.resolve * money * money * money * urgency * mood else { continue }
                record.players[p.id] = CampHoldout(club: club.id, salary: deal.current, ask: value.estimate, exhibitionsMissed: 0)
                m.appendNews("\(p.name) is holding out of \(club.name)'s camp for a new contract.",
                             clubs: [club.id], players: [p.id], headline: .holdout)
            }
        }
        m.holdouts = record.players.isEmpty ? nil : record
        market = m
    }

    /// A rival answers a holdout after the first preseason game with its own true read of its player: it extends him if
    /// it values him at his ask and can fund the deal, or it waits for him to report.
    internal mutating func answerRivalHoldouts() {
        for (player, club) in activeHoldouts where club != userClub {
            guard var m = market, let p = clubs[club].players.first(where: { $0.id == player }) else { continue }
            let own = evaluation(of: p, for: club, extensionMarket: m)
            let personal = agentEvaluation(of: p, for: club, extensionMarket: m)
            guard own.expectedRole >= 0.8, own.estimate >= personal.estimate * 95 / 100 else { continue }
            let threshold = Double(personal.estimate) * 1.02
            let years = p.age >= 30 ? 3 : 4
            let annual = max(750, personal.estimate / 50 * 50)
            guard let opening = try? Deal(annual: annual, years: years, guaranteed: annual * years / 2, shape: .even) else { continue }
            let terms = Evaluation.appeal(of: opening, to: p, club: clubs[club], value: personal) >= threshold ? opening
                : Evaluation.counter(to: opening, player: p, club: clubs[club], value: personal, target: threshold, cap: m.cap)?.terms
            guard let terms else { continue }
            // Price the room with his current deal torn up, as the new one replaces it.
            var ledger = m
            ledger.contracts[p.id] = nil
            let room = (0..<terms.years).map { signingRoom(ledger, club: clubs[club], signing: p.position, offset: $0) }
            guard let funded = Evaluation.fundedRetentionTerms(terms, player: p, club: clubs[club], value: personal, target: threshold,
                                                               maximumAnnual: own.estimate * 110 / 100, room: room) else { continue }
            m.contracts[p.id] = funded
            m.holdouts?.players[player]?.ended = .extended
            m.appendNews("\(p.name) ended his holdout with \(clubs[club].name) · \(funded.marketSummary).",
                         clubs: [club], players: [p.id], headline: .holdout)
            market = m
        }
    }

    /// Players still holding out report for the opener.
    internal mutating func reportHoldoutsForOpener() {
        for (player, club) in activeHoldouts {
            guard let p = clubs[club].players.first(where: { $0.id == player }) else { continue }
            market?.holdouts?.players[player]?.ended = .reported
            let fines = market?.holdouts?.players[player]?.fines ?? 0
            let cost = fines > 0 ? " after \(contractDollars(fines)) in fines" : ""
            market?.appendNews("\(p.name) ended his holdout and reported to \(clubs[club].name) for the opener\(cost).",
                               clubs: [club], players: [player], headline: .holdout)
        }
    }

    /// Camp teams leave holdouts out of the preseason game, and each one is charged with the missed game.
    internal mutating func chargeMissedExhibition() -> Set<Int> {
        let absent = activeHoldouts.map(\.player)
        let exhibition = completedPreseasonGames + 1
        for id in absent {
            guard let record = market?.holdouts?.players[id] else { continue }
            market?.holdouts?.players[id]?.exhibitionsMissed += 1
            // The fines are the player's to pay. They never touch the club's cap.
            let salary = market?.contracts[id]?.current ?? record.salary
            let fine = CampHoldout.fine(salary: salary, seasons: priorSeasons(id).count, exhibition: exhibition)
            market?.holdouts?.players[id]?.fines = (record.fines ?? 0) + fine
        }
        return Set(absent)
    }
}
