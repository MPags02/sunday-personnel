extension Career {
    mutating func reviewRivalVeteranExtensions() {
        guard week == 1, var ledger = market, ledger.phase == .season else { return }
        for club in clubs where club.id != userClub {
            let candidates = Position.allCases.flatMap { position in
                club.depth(at: position).prefix(position.startingJobs(in: club.plan))
            }.compactMap { player -> (player: Athlete, current: Deal, value: Valuation)? in
                guard let current = ledger.contracts[player.id], (1...2).contains(current.years),
                      ledger.extensions[player.id] == nil,
                      eligibleForRivalExtension(player, club: club.id, current: current, ledger: ledger) else {
                    return nil
                }
                let value = rivalExtensionValuation(of: player, for: club.id, ledger: ledger)
                guard value.expectedRole >= 0.65, value.estimate >= ledger.cap * 3 / 100 else { return nil }
                // With two years under contract, reopen talks only for a core player whose pay has fallen behind.
                if current.years == 2 && (value.expectedRole < 0.85 || current.originalAnnual * 5 > value.estimate * 4) {
                    return nil
                }
                return (player, current, value)
            }.sorted {
                if $0.value.estimate != $1.value.estimate { return $0.value.estimate > $1.value.estimate }
                if $0.current.years != $1.current.years { return $0.current.years < $1.current.years }
                return $0.player.id < $1.player.id
            }

            for (player, current, value) in candidates {
                guard let terms = rivalExtensionTerms(for: player, current: current, in: club, value: value, ledger: ledger) else {
                    continue
                }
                ledger.extensions[player.id] = terms
                tradeInbox?.removeAll { $0.wanted.players.contains(player.id) || $0.offered.players.contains(player.id) }
                ledger.appendNews("\(player.name) agreed to a \(terms.years)-year extension with \(club.name).",
                                  clubs: [club.id], players: [player.id], headline: ledger.contractHeadline(for: terms),
                                  figures: TransactionFigures(deal: terms))
            }
        }
        market = ledger
    }

    private func eligibleForRivalExtension(_ player: Athlete, club: Int, current: Deal, ledger: LeagueMarket) -> Bool {
        guard player.age + current.years <= 32, current.developmentalPay != .practice else { return false }
        if let signing = ledger.signings?[player.id], signing.club == club, signing.year >= year - 1, signing.terms == current {
            return false
        }
        // Drafted players must finish three seasons before renegotiating. Undrafted players must finish two.
        let prospect = prospectArchive.prospect(for: player.id)
        let classYear = prospect?.collegeClassYear ?? prospect?.selectionProjection?.year ?? current.fifthYearDraftClass
        guard let classYear else { return true }
        if prospect?.draftSlot != nil || current.fifthYearDraftClass != nil { return year >= classYear + 3 }
        return year >= classYear + 2
    }

    private func rivalExtensionTerms(for player: Athlete, current: Deal, in club: GameClub, value: Valuation,
                                     ledger: LeagueMarket) -> Deal? {
        let age = player.age + current.years
        let star = value.estimate >= ledger.cap / 20
        let longest: Int
        if star && age <= 27 && value.projectedGrade >= 90 { longest = 5 }
        else if star && age <= 30 { longest = 4 }
        else { longest = age <= 30 ? 3 : 2 }

        let budget = Int(Double(value.estimate) * (1 + 0.15 * value.expectedRole))
        // Every offer covers at least two years. Check that a legal offer is possible before preparing the agent's quote.
        var room = (0..<2).map { signingRoom(ledger, club: club, signing: player.position, offset: current.years + $0) }
        guard min(budget, room[0], room[1]) >= LeagueMarket.minimumSalary else { return nil }
        room += (2..<longest).map { signingRoom(ledger, club: club, signing: player.position, offset: current.years + $0) }

        let agent = agentEvaluation(of: player, for: club.id, extensionMarket: ledger)
        var atSigning = player
        atSigning.age = age
        var target = Double(agent.estimate) * 1.02
        if PlayerPreferences(atSigning).seeksEarlyMarket(age: age, value: agent) {
            // An agent who wants another shot at free agency compares the offer with a short market-rate deal.
            let proveIt = try! Deal(annual: agent.estimate, years: 1, guaranteed: agent.estimate, shape: .even)
            target = max(target, Evaluation.appeal(of: proveIt, to: atSigning, club: club, value: agent))
        }
        for length in stride(from: longest, through: 2, by: -1) {
            let limit = min(budget, room.prefix(length).min() ?? 0)
            if let terms = Evaluation.leastExpensiveTerms(upTo: limit, terms: { annual in
                try! Deal(annual: annual, years: length, guaranteed: annual * (length >= 4 ? 2 : 1), shape: .even)
            }, accepted: {
                Evaluation.appeal(of: $0, to: atSigning, club: club, value: agent) >= target
            }) {
                return terms
            }
        }
        return nil
    }
}
