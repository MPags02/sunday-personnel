import Foundation

extension Career {
    func isFirstRookieContract(_ player: Athlete, market: LeagueMarket) -> Bool {
        guard market.contracts[player.id] == nil, market.signings?[player.id] == nil else { return false }
        let classYear: Int
        switch market.phase {
        case .camp:
            guard draft?.board.contains(where: { $0.id == player.id && $0.teamID == nil }) == true else { return false }
            classYear = year + 1
        case .season:
            guard let file = draftArchive?[player.id], file.collegeClassYear == year, file.teamID == nil else { return false }
            classYear = year
        default: return false
        }
        guard market.freeAgents.contains(where: { $0.id == player.id }) else { return false }
        // An old active release can predate its signing report. A practice agreement is a separate contract.
        let recorded = market.transactions(in: classYear) ?? []
        return !recorded.contains { move in
            (move.phase == .camp || move.phase == .season) && move.playerIDs?.contains(player.id) == true
                && (move.waiver != nil || move.summary.hasSuffix(" released \(player.name)."))
        }
    }

    func campRookieIDs(in market: LeagueMarket) -> Set<Int> {
        guard market.phase == .camp, let draft else { return [] }
        return Set(draft.board.filter { $0.teamID == nil && isFirstRookieContract($0.athlete, market: market) }.map(\.id))
    }

    public func initialRookieTerm(for player: Athlete, club: Int) -> Int? {
        guard let market, isFirstRookieContract(player, market: market) else { return nil }
        // Preserve a bid already on the books when an older career is opened.
        return market.offers.first { $0.clubID == club && $0.playerID == player.id }?.deal.years ?? RookieScale.undraftedYears
    }
    public var campRecruitingNotice: String? {
        guard market?.phase == .camp, let draft else { return nil }
        let next = max(completedPreseasonGames + 1, (draft.recruitedForExhibition ?? 0) + 1)
        return next <= MedicalCalendar.exhibitions ? "Rival clubs sign undrafted rookies before preseason game \(next)" : nil
    }

    /// A rookie with funded interest can hear the active roster decisions before he accepts a practice job.
    func fundedCampInterest() -> Set<Int> {
        guard let ledger = market, ledger.phase == .camp, let draft, let userClub else { return [] }
        let exhibition = completedPreseasonGames + 1
        guard exhibition <= MedicalCalendar.exhibitions, draft.recruitedForExhibition != exhibition else { return [] }
        let ids = campRookieIDs(in: ledger)
        let rookies = ledger.freeAgents.filter { ids.contains($0.id) }
        let searches = campRookieSearches(in: ledger, players: rookies, user: userClub, limit: 90, exhibition: exhibition)
        var interest: Set<Int> = []
        for search in searches {
            let opening = SigningOpening(club: clubs[search.club])
            let room = offerRoom(in: ledger, opening: opening, position: search.position, years: RookieScale.undraftedYears)
            for bid in search.candidates where bid.deal.fits(room: room) { interest.insert(bid.playerID) }
        }
        return interest
    }

    mutating func settleCampRecruitment(before exhibition: Int) throws {
        guard let office = draft, let market else { return }
        let pending = Set(market.offers.map(\.playerID))
        let rookieBid = !pending.isEmpty && !campRookieIDs(in: market).isDisjoint(with: pending)
        if office.recruitedForExhibition != exhibition || rookieBid {
            try resolveMarketRound(settlingWaivers: false, automaticCampRecruitment: true)
        }
        fillRivalCamps()
    }

    /// A camp contract buys a real place on the preseason roster. The regular cutdown still decides the 53.
    func campRookieSearches(in ledger: LeagueMarket, players: [Athlete], user: Int?, limit: Int,
                            exhibition: Int) -> [RivalMarketSearch] {
        guard !players.isEmpty else { return [] }
        let pool = Dictionary(grouping: players.filter { $0.weeksOut == 0 }, by: \.position)
        var searches: [RivalMarketSearch] = []
        for club in clubs where club.id != user && club.players.count < limit {
            let room = ledger.capRoom(for: club)
            guard room >= 750 else { continue }
            var rooms: [(position: Position, score: Double, offers: [MarketOffer])] = []
            for pos in Position.allCases {
                guard let rookies = pool[pos] else { continue }
                let depth = club.depth(at: pos).filter { $0.weeksOut == 0 }
                // The staff reads its own players and each rookie from the film and practice it has of them.
                let grades = depth.map { staffGrade(of: $0, for: club.id) }.sorted(by: >)
                let boundary = grades.count < pos.rosterSize ? 45 : grades[pos.rosterSize - 1]
                let crowded = max(0, grades.count - pos.rosterSize)
                let openings = max(0, pos.rosterSize - grades.count)
                var offers: [(score: Double, offer: MarketOffer)] = []
                for rookie in rookies {
                    let grade = staffGrade(of: rookie, for: club.id)
                    let margin = grade - boundary
                    // Even a full position can audition a genuine challenger. A fourth body for a one-player job needs a clear edge.
                    guard margin >= -6 + 5 * crowded else { continue }
                    let value = evaluation(of: rookie, for: club.id)
                    guard let deal = value.undraftedOffer else { continue }
                    let score = Double(min(30, margin) + min(3, openings) * 4) + 6 * value.expectedRole
                    offers.append((score, MarketOffer(playerID: rookie.id, clubID: club.id, deal: deal)))
                }
                offers.sort { $0.score == $1.score ? $0.offer.playerID < $1.offer.playerID : $0.score > $1.score }
                if let first = offers.first {
                    rooms.append((pos, first.score, offers.prefix(4).map(\.offer)))
                }
            }
            rooms.sort { $0.score == $1.score ? $0.position.rawValue < $1.position.rawValue : $0.score > $1.score }
            let invitations = min(limit - club.players.count, exhibition == 1 ? 2 : 1)
            for room in rooms.prefix(invitations) {
                searches.append(RivalMarketSearch(club: club.id, position: room.position, candidates: room.offers, openings: 1))
            }
        }
        return searches
    }
}
