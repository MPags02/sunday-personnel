private struct StartingCandidate {
    let player: Athlete
    let value: Valuation
    let offer: MarketOffer
}

extension Career {
    /// Compare two live jobs before committing a club's remaining spring payroll.
    func fundCompetingStarters(in plan: RivalMarketPlan, pool: [Int: Athlete], market: LeagueMarket) -> RivalMarketPlan {
        var revised = plan
        let indicesByClub = Dictionary(grouping: plan.searches.indices, by: { plan.searches[$0].club })
        for (id, searches) in indicesByClub where searches.count > 1 {
            let club = clubs[id]
            var targets: [Int: StartingCandidate] = [:]
            for index in searches {
                let search = plan.searches[index]
                let depth = club.depth(at: search.position) + (market.reserves?.injured[id] ?? []).filter { $0.position == search.position }
                let jobs = search.position.startingJobs(in: club.plan)
                let grades = depth.map { evaluation(of: $0, for: id).projectedGrade }.sorted(by: >)
                let incumbent = grades.count < jobs ? 58 : grades[jobs - 1]
                for bid in search.candidates.prefix(2) {
                    guard let player = pool[bid.playerID] else { continue }
                    let value = evaluation(of: player, for: id)
                    if value.expectedRole >= 0.6, value.projectedGrade >= incumbent + 5,
                       Evaluation.appeal(of: bid.deal, to: player, club: club, value: value) >= market.acceptanceTarget(for: value) {
                        targets[player.id] = StartingCandidate(player: player, value: value, offer: bid)
                    }
                }
            }
            let firstCalls = searches.compactMap { index in plan.searches[index].candidates.first.flatMap { targets[$0.playerID] } }
            for index in searches {
                let search = plan.searches[index]
                guard search.openings == 1 else { continue }
                let otherJobs = firstCalls.filter { $0.player.position != search.position }
                guard !otherJobs.isEmpty else { continue }
                var bids = search.candidates
                var changed = false, reconsiderSecond = false
                for i in bids.indices.prefix(2) {
                    guard let player = targets[bids[i].playerID],
                          let terms = guaranteedSeason(for: player, alongside: otherJobs, at: club, market: market) else { continue }
                    bids[i].deal = terms
                    bids[i].negotiationNote = "The club budgeted for another starter."
                    if let j = revised.inquiries[player.player.id]?.firstIndex(where: { $0.clubID == id }) {
                        revised.inquiries[player.player.id]?[j] = bids[i]
                    }
                    changed = true
                    if i == 1 { reconsiderSecond = true }
                }
                guard changed else { continue }
                if reconsiderSecond, let a = pool[bids[0].playerID], let b = targets[bids[1].playerID] {
                    let first = evaluation(of: a, for: id)
                    if b.value.expectedRole >= first.expectedRole, b.value.projectedGrade > first.projectedGrade,
                       bids[1].deal.tradeSurplus(annualValue: b.value.estimate, extension: nil) >
                        bids[0].deal.tradeSurplus(annualValue: first.estimate, extension: nil) {
                        bids.swapAt(0, 1)
                    }
                }
                revised.searches[index] = RivalMarketSearch(club: id, position: search.position, candidates: bids, openings: search.openings)
            }
        }
        return revised
    }

    private func guaranteedSeason(for target: StartingCandidate, alongside jobs: [StartingCandidate],
                                  at club: GameClub, market: LeagueMarket) -> Deal? {
        let original = target.offer.deal, player = target.player
        guard original.years == 1, market.contracts[player.id] == nil,
              let opening = try? signingOpening(in: market, club: club, for: player, releasing: nil),
              original.fits(room: offerRoom(in: market, opening: opening, position: player.position, years: 1)) else { return nil }
        func canAlsoSign(_ terms: Deal, _ other: StartingCandidate) -> Bool {
            var ledger = market, team = club
            ledger.contracts[player.id] = terms
            team.players.append(player)
            guard let next = try? signingOpening(in: ledger, club: team, for: other.player, releasing: nil) else { return false }
            let room = offerRoom(in: ledger, opening: next, position: other.player.position, years: other.offer.deal.years)
            return other.offer.deal.fits(room: room)
        }
        let competing = jobs.filter { !canAlsoSign(original, $0) }
        guard !competing.isEmpty else { return nil }
        let terms = Evaluation.leastExpensiveTerms(upTo: original.current, terms: { annual in
            try! Deal(annual: annual, years: 1, guaranteed: annual, shape: .even)
        }, accepted: {
            $0.guaranteed >= original.guaranteed &&
                Evaluation.appeal(of: $0, to: player, club: club, value: target.value) >= market.acceptanceTarget(for: target.value)
        })
        guard let terms, terms.current < original.current, competing.contains(where: { canAlsoSign(terms, $0) }) else { return nil }
        return terms
    }
}
