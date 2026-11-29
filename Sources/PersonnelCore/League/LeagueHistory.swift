import Foundation

public struct PlayerSeason: Equatable, Codable, Identifiable {
    public var id: Int { year }
    public let year, club: Int
    public let line: PlayerLine
    public var name: String?
    public var position: Position?
    public var grade: Int?
    public var splits: [Int: PlayerLine]?
    public var development: DevelopmentReview?
}

public struct LeagueHonors: Equatable, Codable, Identifiable {
    public var id: Int { year }
    public let year, mvp, defender, rookie: Int
    public let mvpName, defenderName, rookieName: String
}

public struct SalaryComparable: Equatable, Codable {
    public let median, count, cap: Int
    public var lowerQuartile, upperQuartile: Int?
}

public extension Career {
    func priorSeasons(_ playerID: Int) -> [PlayerSeason] { playerHistory?[playerID] ?? [] }

    func currentPersonnel() -> [Int: (player: Athlete, club: Int)] {
        var people: [Int: (Athlete, Int)] = [:]
        for club in clubs {
            let reserves = market?.reserves
            for player in club.players + (reserves?.injured[club.id] ?? []) + (reserves?.practice[club.id] ?? []) {
                people[player.id] = (player, club.id)
            }
        }
        for waiver in market?.reserves?.waivers ?? [] { people[waiver.id] = (waiver.athlete, -1) }
        for player in market?.freeAgents ?? [] { people[player.id] = (player, -1) }
        return people
    }

    mutating func archiveStatistics() {
        guard honors?.contains(where: { $0.year == year }) != true else { return }
        var archive = playerHistory ?? [:]
        var offense: (Athlete, Double)?
        var defense: (Athlete, Double)?
        var rookie: (Athlete, Double)?
        let names = currentPersonnel()
        for id in statistics.keys.sorted() {
            guard let line = statistics[id], let (p, club) = names[id] else { continue }
            var splits: [Int: PlayerLine] = [:]
            for (team, records) in teamStatistics ?? [:] {
                if let output = records[id] { splits[team] = output }
            }
            let creditedClub = splits.keys.sorted().max { splits[$0]!.snaps < splits[$1]!.snaps } ?? club
            let observer = userClub ?? max(0, creditedClub)
            archive[id, default: []].append(PlayerSeason(year: year, club: creditedClub, line: line, name: p.name, position: p.position,
                grade: Evaluation.grade(p, observer: observer, evidence: line.positionSnaps(at: p.position)), splits: splits.count > 1 ? splits : nil))
            let passing = Double(line.passYards) / 64 + Double(line.passTD * 3 - line.interceptions * 2)
            let skill = Double(line.rushYards + line.receivingYards) / 15 + Double(line.rushTD + line.receivingTD) * 4
            let defensive = Double(line.defensiveSacks * 4 + line.takeaways * 7) + Double(line.pressures) * 0.38
            let value = max(skill, passing)
            if value > (offense?.1 ?? -.infinity) { offense = (p,value) }
            if defensive > (defense?.1 ?? -.infinity) { defense = (p,defensive) }
            let college = draftArchive?[id]
            let classYear = college?.collegeClassYear ?? college?.selectionProjection?.year
            let firstSeason = classYear.map { $0 == year } ?? (college?.draftSlot != nil && archive[id]?.count == 1)
            if firstSeason || (year == history.first?.year && p.age <= 22) {
                if max(value, defensive) > (rookie?.1 ?? -.infinity) { rookie = (p,max(value,defensive)) }
            }
        }
        playerHistory = archive
        if let off = offense?.0, let def = defense?.0 {
            var previous = honors ?? []
            previous.append(LeagueHonors(year: year, mvp: off.id, defender: def.id, rookie: rookie?.0.id ?? -1,
                                         mvpName: off.name, defenderName: def.name, rookieName: rookie?.0.name ?? "Unawarded"))
            honors = previous
        }
    }

    mutating func updateComparables() {
        guard var ledger = market else { return }
        var samples: [String: [Int]] = [:]
        for club in clubs {
            for player in club.players {
                guard let deal = ledger.contracts[player.id], deal.years > 0 else { continue }
                let band = "\(player.position.rawValue)-\(player.grade / 8)"
                samples[band, default: []].append(deal.originalAnnual)
            }
        }
        ledger.comparables = samples.mapValues { values in
            let ordered = values.sorted()
            return SalaryComparable(median: ordered[ordered.count / 2], count: ordered.count, cap: ledger.cap,
                                    lowerQuartile: ordered[(ordered.count - 1) / 4], upperQuartile: ordered[(ordered.count - 1) * 3 / 4])
        }
        market = ledger
    }
}
