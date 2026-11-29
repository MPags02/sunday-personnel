import Foundation

public struct InjuryRecord: Codable, Equatable {
    public let year, week, club, expectedWeeks: Int
    public let preseason: Bool
    var followUp: MedicalFollowUp?
}

struct MedicalFollowUp: Codable, Equatable {
    struct Work: Codable, Equatable {
        let name: String
        var snaps: Int
    }

    let position: Position
    let otherStarters: [Int]?
    let adjustment: Int
    var reviewed = false
    var elapsed = 0
    var clearance: String?
    var games = 0
    var missedAfterMove: [Int: Int]?
    // Legacy follow-ups counted the listed position group's workload without recording its assignments.
    var cover: [Int: Work] = [:]
    var chartedCover: [Int: Work]?
}

extension InjuryRecord {
    var weeksForValuation: Int {
        if let followUp, followUp.clearance != nil { return followUp.elapsed }
        return expectedWeeks
    }

    static func recover(_ athlete: inout Athlete, weeks: Int, date: String, reports: inout [Int: [Self]]?) {
        let remaining = athlete.weeksOut
        guard remaining > 0 else { return }
        guard let index = reports?[athlete.id]?.indices.last,
              let original = reports?[athlete.id]?[index], var follow = original.followUp, follow.clearance == nil else {
            athlete.weeksOut = max(0, remaining - weeks)
            return
        }
        var adjusted = remaining
        if original.expectedWeeks >= 3 && !follow.reviewed && remaining - weeks <= 1 {
            follow.reviewed = true
            adjusted += follow.adjustment
        }
        follow.elapsed += min(adjusted, weeks)
        athlete.weeksOut = max(0, adjusted - weeks)
        if athlete.weeksOut == 0 { follow.clearance = date }
        reports?[athlete.id]?[index].followUp = follow
    }
}

private extension GameRecord {
    func scrimmageWork(for club: Int) -> [Position: [Int: Int]]? {
        var counts: [Position: [Int: Int]] = [:]
        for play in events {
            if let extra = play.scrimmageTry {
                let attack = play.scoringTeam == club
                let positions = attack ? extra.personnel.offenseSlots : extra.personnel.defenseSlots
                for (position, id) in zip(positions, attack ? extra.offense : extra.defense) {
                    counts[position, default: [:]][id, default: 0] += 1
                }
            }
            guard let slots = play.assignments(onOffense: play.offenseID == club) else { continue }
            for (position, id) in slots { counts[position, default: [:]][id, default: 0] += 1 }
        }
        return counts.isEmpty ? nil : counts
    }
}

extension Career {
    mutating func recordInjury(_ event: PlayEvent, home: Int, away: Int, preseason: Bool) {
        guard let player = event.injuredID, let weeks = event.recoveryWeeks, weeks > 0 else { return }
        let club = clubs[home].players.contains { $0.id == player } ? home : away
        guard let athlete = clubs[club].players.first(where: { $0.id == player }) else { return }
        let depth = clubs[club].depth(at: athlete.position).filter { $0.weeksOut == 0 }
        let starters = depth.prefix(athlete.position.startingJobs(in: clubs[club].plan)).map(\.id)
        // Keep the medical review reproducible without taking a draw from another game or decision.
        var review = RandomSource(seed: random.state ^ UInt64(truncatingIfNeeded: player) ^ UInt64(event.id))
        let response = review.unit()
        let early = 0.12 + (clubs[club].plan.recovery ?? 0.65) * 0.12
        let follow = MedicalFollowUp(position: athlete.position,
                                     otherStarters: starters.contains(player) ? starters.filter { $0 != player } : nil,
                                     adjustment: response < early ? -1 : response > 0.86 ? 1 : 0)
        let report = InjuryRecord(year: preseason ? year + 1 : year, week: preseason ? (campGamesPlayed ?? 1) : week,
                                  club: club, expectedWeeks: weeks, preseason: preseason, followUp: follow)
        if injuriesByPlayer == nil { injuriesByPlayer = [:] }
        injuriesByPlayer?[player, default: []].append(report)
    }

    mutating func observeMedicalAbsences(in game: GameRecord) {
        for id in [game.homeID, game.awayID] {
            let team = clubs[id]
            let unavailable = team.players.filter { $0.weeksOut > 0 } + (market?.reserves?.injured[id] ?? []).filter { $0.weeksOut > 0 }
            lazy var assignments = game.scrimmageWork(for: id)
            for athlete in unavailable {
                guard let index = injuriesByPlayer?[athlete.id]?.indices.last,
                      let report = injuriesByPlayer?[athlete.id]?[index],
                      var follow = report.followUp, follow.clearance == nil else { continue }
                follow.games += 1
                if report.club != id {
                    var moved = follow.missedAfterMove ?? [:]
                    moved[id, default: 0] += 1
                    follow.missedAfterMove = moved
                    injuriesByPlayer?[athlete.id]?[index].followUp = follow
                    continue
                }
                if let incumbents = follow.otherStarters {
                    let kicking = follow.position == .k || follow.position == .p
                    if kicking || assignments != nil {
                        var work = follow.chartedCover ?? [:]
                        let job = kicking ? [:] : assignments?[follow.position] ?? [:]
                        for peer in team.players where !incumbents.contains(peer.id) {
                            let snaps: Int
                            switch follow.position {
                            case .k: snaps = game.players[peer.id]?.fieldGoalAttempts ?? 0
                            case .p: snaps = game.players[peer.id]?.punting?.punts ?? 0
                            default: snaps = job[peer.id] ?? 0
                            }
                            if snaps > 0 { work[peer.id, default: .init(name: peer.name, snaps: 0)].snaps += snaps }
                        }
                        follow.chartedCover = work
                    } else {
                        for peer in team.depth(at: follow.position) where !incumbents.contains(peer.id) {
                            guard let line = game.players[peer.id] else { continue }
                            let snaps = line.snaps - (line.specialSnaps ?? 0)
                            if snaps > 0 { follow.cover[peer.id, default: .init(name: peer.name, snaps: 0)].snaps += snaps }
                        }
                    }
                }
                injuriesByPlayer?[athlete.id]?[index].followUp = follow
            }
        }
    }

    public func medicalHistory(for player: Int) -> [String] {
        guard let reports = injuriesByPlayer?[player] else { return [] }
        lazy var retirement = retirees?.first { $0.id == player }
        return reports.reversed().map { report in
            let club = clubs.indices.contains(report.club) ? clubs[report.club].name : "Former club"
            let date = report.preseason ? "Preseason \(report.week)" : Self.weekName(report.week)
            let estimate = "\(report.expectedWeeks) \(report.expectedWeeks == 1 ? "week" : "weeks")"
            var lines = ["\(report.year) · \(date) · \(club)", "Opening estimate · \(estimate) out"]
            guard let follow = report.followUp else { return (lines + ["Clearance date unrecorded."]).joined(separator: "\n") }
            if let clearance = follow.clearance {
                lines.append("Cleared · \(clearance) · \(follow.elapsed) \(follow.elapsed == 1 ? "week" : "weeks") out")
            } else if let retirement {
                lines.append("Retired after \(retirement.year) · clearance unrecorded.")
            } else if follow.reviewed && follow.adjustment > 0 {
                lines.append("Staff review · clearance pushed back one week.")
            } else {
                lines.append("Awaiting medical clearance.")
            }
            if let away = follow.missedAfterMove, !away.isEmpty {
                let home = follow.games - away.values.reduce(0, +)
                let totals = ["\(club) \(home)"] + away.keys.sorted().map { id in
                    let name = clubs.indices.contains(id) ? clubs[id].name : "Former club"
                    return "\(name) \(away[id, default: 0])"
                }
                lines.append("Recorded games missed · \(follow.games) · " + totals.joined(separator: " · "))
            } else {
                lines.append("\(follow.games) competitive \(follow.games == 1 ? "game" : "games") missed with \(club).")
            }
            let unit = follow.position == .k ? "field-goal attempts" : follow.position == .p ? "punts" : "scrimmage snaps"
            func credits(_ values: [Int: MedicalFollowUp.Work]) -> String {
                values.sorted { a, b in a.value.snaps == b.value.snaps ? a.key < b.key : a.value.snaps > b.value.snaps }
                    .map { "\($0.value.name) \($0.value.snaps)" }.joined(separator: ", ")
            }
            if let work = follow.chartedCover, !work.isEmpty {
                lines.append("\(follow.position.rawValue) cover during absence · " + credits(work) + " (\(unit))")
            }
            if !follow.cover.isEmpty {
                let priorUnit = follow.position == .k || follow.position == .p ? unit : "snaps"
                lines.append("Earlier \(follow.position.rawValue) room workload · " + credits(follow.cover) + " (\(priorUnit))")
            }
            return lines.joined(separator: "\n")
        }
    }
}
