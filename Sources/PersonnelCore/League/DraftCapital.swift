import Foundation

/// One grade describes execution at a position. Draft capital also buys the work available at that position.
enum DraftCapital {
    static func talent(_ grade: Int, at position: Position) -> Double {
        let starterCost = Double(position.starterSalary)
        let reserveShare = Double(position.rosterSize - position.startingJobs) / Double(position.rosterSize)
        let starterWeight = min(1, sqrt(starterCost / 10_000))
        let work = starterWeight + (1 - starterWeight) * reserveShare
        return 48 + Double(grade - 48) * work + 3 * log(starterCost / 5_000)
    }

    static func scarcity(grade: Int, alternative: Int?) -> Double {
        // A room without another scouted option still has the league's vacancy baseline.
        let fallback = alternative ?? 43
        return max(-4, min(4, Double(grade - fallback - 10) * 0.22))
    }

    static func incumbent(grade: Int, age: Int, control: Int, at position: Position) -> Int {
        let laterPeak = [.qb, .k, .p].contains(position) ? 4 : 0
        let succession = min(5, max(0, age - 30 - laterPeak)) + (control <= 1 ? 2 : 0)
        return grade - succession
    }

    static func competition(grade: Int, at position: Position, seats: Int, incumbent: Int, veteran: Int?, later: Int? = nil) -> Double {
        let floor = max(incumbent, veteran ?? 43)
        let need = max(-4, min(6, Double(72 - floor) * 0.36))
        // A reserve can rotate or cover an injury when the club carries multiple players at the position.
        let concentration = Double(seats) / Double(position.rosterSize)
        let alternative = max(floor, later ?? 43)
        let sameJob = max(0, Double(alternative + 15 - grade)) * concentration * concentration
        return need - min(18, sameJob)
    }

    /// Only one quarterback plays on a normal snap. Consider which funded reserve job this prospect can actually win.
    static func quarterbackReserveCompetition(_ estimate: ScoutingEstimate, rankedRoom: [Int]) -> Double {
        guard rankedRoom.count >= 2 else { return 0 }
        let backup = rankedRoom[1]
        // An overlapping report leaves a chance to win the backup job. A clearly superior player has a clear path.
        let backupMargin = Double(max(0, backup - estimate.low) + max(0, backup - estimate.high)) / 2
        let emergencyMargin = rankedRoom.count >= 3 ? max(0, rankedRoom[2] - estimate.midpoint) : 0
        return backupMargin + Double(emergencyMargin)
    }
}

extension Career {
    func draftQuarterbackRoom(on roster: [Athlete], for club: GameClub, selected: [Prospect], scout: StaffMember?) -> [Int] {
        let role = PlayerRole.preferred(at: .qb, in: club.plan)
        // Nobody has practiced between picks. A club still has the report it used to select this quarterback.
        let rookies = Dictionary(uniqueKeysWithValues: selected.filter {
            $0.teamID == club.id && $0.athlete.position == .qb
        }.map { ($0.id, $0.rivalDraftGrade(for: role, club: club.id, scout: scout)) })
        return roster.compactMap { player in
            let years = (market?.contracts[player.id]?.years ?? 0) + (market?.extensions[player.id]?.years ?? 0)
            guard years > 0 else { return nil }
            let grade = rookies[player.id] ?? Evaluation.grade(player, observer: club.id, scoutQuality: scout?.evaluation ?? 65)
            return DraftCapital.incumbent(grade: grade, age: player.age, control: years, at: .qb)
        }.sorted(by: >)
    }

    func affordableDraftAlternatives(for club: GameClub, quality: Int) -> [Position: Int] {
        guard let market else { return [:] }
        let room = market.cap - market.committed(club)
        guard room >= 750 else { return [:] }
        let recovery = MedicalCalendar.beforeContract(phase: .draft, week: week, played: completedPreseasonGames, offset: 0)
        let options = Dictionary(grouping: market.freeAgents.filter { $0.weeksOut <= recovery }, by: \.position)
        var fallback: [Position: Int] = [:]
        for (position, players) in options {
            let budget = min(room, max(750, min(2_500, position.starterSalary / 2)))
            let candidates = players.map { (player: $0, grade: Evaluation.grade($0, observer: club.id, scoutQuality: quality)) }
                .sorted { $0.grade == $1.grade ? $0.player.id < $1.player.id : $0.grade > $1.grade }
            let bridge = try! Deal(annual: budget, years: 1, guaranteed: budget, shape: .even)
            let available = candidates.first { candidate in
                let value = evaluation(of: candidate.player, for: club.id)
                return value.estimate <= budget &&
                    Evaluation.appeal(of: bridge, to: candidate.player, club: club, value: value) >= market.acceptanceTarget(for: value)
            }
            fallback[position] = available?.grade
        }
        return fallback
    }
}
