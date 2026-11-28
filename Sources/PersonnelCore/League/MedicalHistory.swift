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
    var cover: [Int: Work] = [:]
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
            for athlete in unavailable {
                guard let index = injuriesByPlayer?[athlete.id]?.indices.last,
                      let report = injuriesByPlayer?[athlete.id]?[index], report.club == id,
                      var follow = report.followUp, follow.clearance == nil else { continue }
                follow.games += 1
                if let incumbents = follow.otherStarters {
                    for peer in team.depth(at: follow.position) where !incumbents.contains(peer.id) {
                        guard let line = game.players[peer.id] else { continue }
                        let snaps: Int
                        switch follow.position {
                        case .k: snaps = line.fieldGoalAttempts
                        case .p: snaps = line.punting?.punts ?? 0
                        default: snaps = line.snaps - (line.specialSnaps ?? 0)
                        }
                        if snaps > 0 {
                            follow.cover[peer.id, default: .init(name: peer.name, snaps: 0)].snaps += snaps
                        }
                    }
                }
                injuriesByPlayer?[athlete.id]?[index].followUp = follow
            }
        }
    }

    public func medicalHistory(for player: Int) -> [String] {
        (injuriesByPlayer?[player] ?? []).reversed().map { report in
            let club = clubs.indices.contains(report.club) ? clubs[report.club].name : "Former club"
            let date = report.preseason ? "Preseason \(report.week)" : Self.weekName(report.week)
            let estimate = "\(report.expectedWeeks) \(report.expectedWeeks == 1 ? "week" : "weeks")"
            var lines = ["\(report.year) · \(date) · \(club)", "Opening estimate · \(estimate) out"]
            guard let follow = report.followUp else { return (lines + ["Clearance date unrecorded."]).joined(separator: "\n") }
            if let clearance = follow.clearance {
                lines.append("Cleared · \(clearance) · \(follow.elapsed) \(follow.elapsed == 1 ? "week" : "weeks") out")
            } else if follow.reviewed && follow.adjustment > 0 {
                lines.append("Staff review · clearance pushed back one week.")
            } else {
                lines.append("Awaiting medical clearance.")
            }
            lines.append("\(follow.games) competitive \(follow.games == 1 ? "game" : "games") missed with \(club).")
            let unit = follow.position == .k ? "field-goal attempts" : follow.position == .p ? "punts" : "scrimmage snaps"
            let peers = follow.cover.sorted { a, b in a.value.snaps == b.value.snaps ? a.key < b.key : a.value.snaps > b.value.snaps }
            if !peers.isEmpty {
                lines.append("\(follow.position.rawValue) cover during absence · " + peers.map { "\($0.value.name) \($0.value.snaps)" }.joined(separator: ", ") + " (\(unit))")
            }
            return lines.joined(separator: "\n")
        }
    }
}
