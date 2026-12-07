import Foundation

public struct InjuryRecord: Codable, Equatable {
    public let year, week, club, expectedWeeks: Int
    public let preseason: Bool
    var followUp: MedicalFollowUp?
    var exit: MedicalExit?
    /// Hurt in practice or camp rather than in a game (#332). Older records have none.
    var practice: Bool? = nil
    /// What he hurt and the medical staff's opening range of games (#353). Older records have neither.
    public var kind: InjuryKind? = nil
    public var estimate: MedicalEstimate? = nil
}

/// What the GM is told about a player who is out: the injury and the staff's range of games left (#353).
public struct InjuryStatus: Equatable {
    public let kind: InjuryKind?
    public let remaining: ClosedRange<Int>

    /// "Out 3-5 wk", or one number when the staff is sure. Keeps the "Out" lead older screens used.
    public var short: String {
        remaining.lowerBound == remaining.upperBound ? "Out \(remaining.lowerBound) wk"
            : "Out \(remaining.lowerBound)-\(remaining.upperBound) wk"
    }
    /// "Out 3-5 wk · Fracture". The lead stays "Out" so injury rows read and match as before.
    public var label: String { kind.map { short + " · " + $0.name } ?? short }
    /// "out 3-5 wk (fracture)", for the middle of a sentence.
    public var phrase: String {
        let out = short.replacingOccurrences(of: "Out", with: "out")
        return kind.map { out + " (" + $0.name.lowercased() + ")" } ?? out
    }
    /// "Projected to miss 3 to 5 more weeks."
    public var sentence: String {
        let span = remaining.lowerBound == remaining.upperBound ? "\(remaining.lowerBound)"
            : "\(remaining.lowerBound) to \(remaining.upperBound)"
        return "Projected to miss \(span) more \(remaining.upperBound == 1 ? "week" : "weeks")."
    }
}

extension Career {
    /// The injury a player is out with, as the medical staff reports it. An older injury without a saved
    /// estimate shows the exact weeks the game has always shown.
    public func injuryStatus(of athlete: Athlete) -> InjuryStatus? {
        guard athlete.weeksOut > 0 else { return nil }
        guard let report = medicalArchive.records(for: athlete.id)?.last(where: { $0.expectedWeeks > 0 }),
              report.followUp?.clearance == nil, let estimate = report.estimate else {
            return InjuryStatus(kind: nil, remaining: athlete.weeksOut...athlete.weeksOut)
        }
        let elapsed = report.followUp?.elapsed ?? max(0, report.expectedWeeks - athlete.weeksOut)
        return InjuryStatus(kind: report.kind, remaining: estimate.remaining(after: elapsed))
    }
}

struct MedicalExit: Codable, Equatable {
    struct Cover: Codable, Equatable {
        let job: String
        let id: Int
        let name: String
    }
    let clock: String
    let next: Cover?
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
    /// The next player observed in the injured athlete's assignment on that unit.
    func nextAssignment(after event: PlayEvent, player: Int, club: Int) -> (String, Int)? {
        guard let index = events.firstIndex(where: { $0.id == event.id }) else { return nil }
        let remaining = events.suffix(from: index + 1)
        let attack = event.offenseID == club
        if let slots = event.assignments(onOffense: attack) {
            let lineup = Array(slots)
            guard let slot = lineup.firstIndex(where: { $0.1 == player }) else { return nil }
            let followingDown = remaining.first { play in
                guard play.offenseID == event.offenseID else { return false }
                switch play.kind {
                case .kickoff, .punt, .fieldGoal, .missedKick: return false
                default: return true
                }
            }
            guard let next = followingDown?.assignments(onOffense: attack) else { return nil }
            let replacement = Array(next)[slot]
            guard replacement.0 == lineup[slot].0, replacement.1 != player else { return nil }
            return (replacement.0.rawValue, replacement.1)
        }

        let fieldGoal = event.kind == .fieldGoal || event.kind == .missedKick
        let next = remaining.first { play in
            guard play.offenseID == event.offenseID else { return false }
            if fieldGoal { return play.kind == .fieldGoal || play.kind == .missedKick }
            if event.kind == .kickoff, (play.safetyKick == nil) != (event.safetyKick == nil) { return false }
            return play.kind == event.kind
        }
        guard let next else { return nil }
        switch event.kind {
        case .punt where attack && event.carrierID == player:
            return next.carrierID.map { ("punter", $0) }
        case .fieldGoal, .missedKick:
            guard attack && event.carrierID == player else { return nil }
            return next.carrierID.map { ("placekicker", $0) }
        case .kickoff where !attack && event.defensiveUnit.first == player:
            return next.defensiveUnit.first.map { ("kickoff kicker", $0) }
        case .punt, .kickoff:
            guard event.returnerID == player else { return nil }
            let nextFielder = next.returnerID ?? next.puntFairCatch?.receiverID
            return nextFielder.map { (event.kind == .punt ? "punt returner" : "kick returner", $0) }
        default: return nil
        }
    }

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
    mutating func recordInjury(_ event: PlayEvent, home: Int, away: Int, preseason: Bool, game: GameRecord? = nil) {
        guard let player = event.injuredID, let weeks = event.recoveryWeeks, weeks >= 0 else { return }
        let club = clubs[home].players.contains { $0.id == player } ? home : away
        guard let athlete = clubs[club].players.first(where: { $0.id == player }) else { return }
        let next = game?.nextAssignment(after: event, player: player, club: club).flatMap { job, id -> MedicalExit.Cover? in
            guard id != player, let peer = clubs[club].players.first(where: { $0.id == id }) else { return nil }
            return .init(job: job, id: id, name: peer.name)
        }
        let follow = weeks > 0 ? medicalFollowUp(for: athlete, club: club, incident: event.id) : nil
        var report = InjuryRecord(year: preseason ? year + 1 : year, week: preseason ? (campGamesPlayed ?? 1) : week,
                                  club: club, expectedWeeks: weeks, preseason: preseason, followUp: follow,
                                  exit: MedicalExit(clock: event.filmClock, next: next))
        if let kind = event.injuryKind {
            report.kind = kind
            report.estimate = MedicalEstimate.opening(kind: kind, weeks: weeks, treatment: clubs[club].plan.recovery ?? 0.65,
                                                      age: athlete.age, seed: Self.estimateSeed(player: player, year: report.year,
                                                                                               week: report.week, incident: event.id))
        }
        if medicalArchive.live == nil { medicalArchive.live = [:] }
        medicalArchive.live?[player, default: []].append(report)
    }

    /// One week of practice for one club (#332). Each healthy player carries his own risk, set by how much
    /// running and contact his position does in practice and by his age. Camp weeks are padded and longer.
    /// Draws come from a stream of their own, so no other decision's random numbers move.
    /// Returns the players hurt and how many games each will miss, starting with the club's next game.
    mutating func practiceWeek(for club: Int, intensity: Double, camp: Bool) -> [Int: Int] {
        var draws = RandomSource(seed: random.state ^ (UInt64(club + 1) &* 0x9e3779b97f4a7c15)
                                 ^ (UInt64(week + 40 * (campGamesPlayed ?? 0)) &* 0xbf58476d1ce4e5b9)
                                 ^ (camp ? 0x94d049bb133111eb : 0x2545f4914f6cdd1d))
        let treatment = clubs[club].plan.recovery ?? 0.65
        var hurt: [Int: Int] = [:]
        for athlete in clubs[club].players.sorted(by: { $0.id < $1.id }) where athlete.weeksOut == 0 {
            let roll = draws.unit()
            guard roll < PracticeInjury.weeklyRisk(athlete, camp: camp) * intensity else { continue }
            let injury = InGameInjury.injury(kind: draws.unit(), length: draws.unit(), rounding: draws.unit(),
                                             treatment: treatment, age: athlete.age, practice: true)
            let weeks = injury.weeks
            hurt[athlete.id] = weeks
            let preseason = market?.phase == .camp
            var report = InjuryRecord(year: preseason ? year + 1 : year,
                                      week: preseason ? (campGamesPlayed ?? 0) : week, club: club,
                                      expectedWeeks: weeks, preseason: preseason,
                                      followUp: medicalFollowUp(for: athlete, club: club, incident: 50_000 + week),
                                      exit: nil, practice: true)
            report.kind = injury.kind
            report.estimate = MedicalEstimate.opening(kind: injury.kind, weeks: weeks, treatment: treatment, age: athlete.age,
                                                      seed: Self.estimateSeed(player: athlete.id, year: report.year,
                                                                              week: report.week, incident: 50_000 + week))
            if medicalArchive.live == nil { medicalArchive.live = [:] }
            medicalArchive.live?[athlete.id, default: []].append(report)
        }
        for index in clubs[club].players.indices {
            if let weeks = hurt[clubs[club].players[index].id] { clubs[club].players[index].weeksOut = weeks }
        }
        return hurt
    }

    /// The staff's estimate has a stream of its own, keyed to the injury, so no other draw moves.
    static func estimateSeed(player: Int, year: Int, week: Int, incident: Int) -> UInt64 {
        UInt64(truncatingIfNeeded: player) &* 0x9e3779b97f4a7c15 ^ UInt64(truncatingIfNeeded: year * 64 + week) &* 0xbf58476d1ce4e5b9
            ^ UInt64(truncatingIfNeeded: incident) &* 0x94d049bb133111eb
    }

    private func medicalFollowUp(for athlete: Athlete, club: Int, incident: Int) -> MedicalFollowUp {
        let depth = clubs[club].depth(at: athlete.position).filter { $0.weeksOut == 0 }
        let starters = depth.prefix(athlete.position.startingJobs(in: clubs[club].plan)).map(\.id)
        // Keep the medical review reproducible without taking a draw from another game or decision.
        var review = RandomSource(seed: random.state ^ UInt64(truncatingIfNeeded: athlete.id) ^ UInt64(incident))
        let response = review.unit()
        let early = 0.12 + (clubs[club].plan.recovery ?? 0.65) * 0.12
        return MedicalFollowUp(position: athlete.position,
                               otherStarters: starters.contains(athlete.id) ? starters.filter { $0 != athlete.id } : nil,
                               adjustment: response < early ? -1 : response > 0.86 ? 1 : 0)
    }

    mutating func observeMedicalAbsences(in game: GameRecord) {
        for id in [game.homeID, game.awayID] {
            let team = clubs[id]
            let unavailable = team.players.filter { $0.weeksOut > 0 } + (market?.reserves?.injured[id] ?? []).filter { $0.weeksOut > 0 }
            lazy var assignments = game.scrimmageWork(for: id)
            for athlete in unavailable {
                guard let index = medicalArchive.live?[athlete.id]?.indices.last,
                      let report = medicalArchive.live?[athlete.id]?[index],
                      var follow = report.followUp, follow.clearance == nil else { continue }
                follow.games += 1
                if report.club != id {
                    var moved = follow.missedAfterMove ?? [:]
                    moved[id, default: 0] += 1
                    follow.missedAfterMove = moved
                    medicalArchive.live?[athlete.id]?[index].followUp = follow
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
                medicalArchive.live?[athlete.id]?[index].followUp = follow
            }
        }
    }

    /// Whether the player has a medical file without opening any stored reports.
    public func hasMedicalHistory(for player: Int) -> Bool {
        medicalArchive.live?[player]?.isEmpty == false || medicalArchive.filed[player] != nil
    }

    public func medicalHistory(for player: Int) -> [String] {
        guard let reports = medicalArchive.records(for: player) else { return [] }
        lazy var retirement = retirees?.first { $0.id == player }
        return reports.reversed().map { report in
            let club = clubs.indices.contains(report.club) ? clubs[report.club].name : "Former club"
            let date = report.preseason ? "Preseason \(report.week)" : Self.weekName(report.week)
            let estimate = "\(report.expectedWeeks) \(report.expectedWeeks == 1 ? "week" : "weeks")"
            var lines = ["\(report.year) · \(date) · \(club)"]
            if let exit = report.exit {
                var status = "Exit play · " + exit.clock
                if report.expectedWeeks == 0 { status += " · Out for this game only" }
                lines.append(status)
                if let next = exit.next { lines.append("Next at \(next.job) · \(next.name)") }
                if report.expectedWeeks == 0 { return lines.joined(separator: "\n") }
            }
            if let kind = report.kind { lines.append("Injury · \(kind.name)" + (report.practice == true ? " · in practice" : "")) }
            if let range = report.estimate, range.low != range.high {
                lines.append("Opening estimate · \(range.low) to \(range.high) weeks out")
            } else {
                lines.append("Opening estimate · \(estimate) out")
            }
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

enum PracticeInjury {
    /// Chance of a missed-time practice injury in one ordinary in-season week. Practice is mostly
    /// unpadded running, so soft-tissue strains dominate and the positions that sprint carry the most.
    static func weeklyRisk(_ athlete: Athlete, camp: Bool) -> Double {
        let position: Double
        switch athlete.position {
        case .wr, .cb, .rb, .s: position = 1.2
        case .lb, .te: position = 1.1
        case .ot, .og, .c, .edge, .dt: position = 1.0
        case .qb: position = 0.4
        case .k, .p: position = 0.3
        }
        let aging = 1 + 0.04 * Double(max(0, athlete.age - 28))
        return (camp ? 0.016 : 0.0055) * position * aging
    }
}
