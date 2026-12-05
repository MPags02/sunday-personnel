import Foundation

extension PlayerSeason {
    func workByClub(in completedYear: Int, hasTeamLines: Bool) -> [Int: PlayerLine]? {
        guard year == completedYear else { return nil }
        if let splits { return splits }
        return hasTeamLines && club >= 0 ? [club: line] : nil
    }
}

extension LeagueMarket {
    // The credited club in a season line is the team with most snaps, which can differ
    // from the last employer that taught the player. Existing saves have dated releases.
    func releasingClubsForUnsignedPlayers(in year: Int, clubs: [GameClub]) -> [Int: Int] {
        guard let moves = transactionSeasons?[year] else { return [:] }
        let names = Dictionary(uniqueKeysWithValues: freeAgents.map { ($0.id, $0.name) })
        var released: [Int: Int] = [:]
        for move in moves where move.phase == .season {
            guard move.playerIDs?.count == 1, let player = move.playerIDs?.first, let name = names[player],
                  move.clubIDs?.count == 1, let club = move.clubIDs?.first, clubs.indices.contains(club) else { continue }
            let team = clubs[club].name
            if move.summary == "\(team) released \(name)." || move.summary == "\(team) released \(name) from its practice squad." {
                released[player] = club
            }
        }
        return released
    }

    /// The club that last released each free agent from its active roster since the spring market closed, at camp or in
    /// season (#308). Read from the season's transaction record, so careers saved before the rule carry it too. A spring
    /// cap release is left out: a club may cut a veteran then and bring him back on a new deal, as NFL clubs do.
    func activeReleasesSinceSpring(clubs: [GameClub]) -> [Int: Int] {
        guard phase == .camp || phase == .season, let season = newsYear, let moves = transactionSeasons?[season] else { return [:] }
        var released: [Int: Int] = [:]
        for move in moves where move.phase == .camp || move.phase == .season {
            guard move.playerIDs?.count == 1, let player = move.playerIDs?.first,
                  move.clubIDs?.count == 1, let club = move.clubIDs?.first, clubs.indices.contains(club) else { continue }
            if move.summary.hasPrefix("\(clubs[club].name) released ") && !move.summary.hasSuffix(" from its practice squad.") {
                released[player] = club
            }
        }
        return released
    }
}

/// Only the parts of the installed staff that affect regular-season instruction.
struct ClubInstruction: Codable, Equatable {
    let club: Int
    var name: String?
    var coachID, teaching: Int?
    var specialty: Position?
    var plan: StaffPlan?

    init(club: Int, coach: StaffMember?, plan: StaffPlan?) {
        self.club = club
        name = coach?.name
        coachID = coach?.id
        teaching = coach?.teaching
        specialty = coach?.specialty
        if let plan {
            var scheme = StaffPlan(offense: plan.offense, defense: plan.defense, aggression: plan.aggression)
            scheme.extraProtection = plan.extraProtection
            scheme.blitzRate = plan.blitzRate
            scheme.nickelRate = plan.nickelRate
            scheme.directionalPunts = plan.directionalPunts
            self.plan = scheme
        }
    }
}

struct PlayerInstruction {
    struct Term {
        let staff: ClubInstruction
        let weeks: Int
        var gameWork: CoachedRoleWork?
    }
    let terms: [Term]
    let earlierWeeks: Int

    func average(_ value: (ClubInstruction) -> Double) -> Double {
        if terms.count == 1 { return value(terms[0].staff) }
        let weeks = terms.reduce(0) { $0 + $1.weeks }
        return terms.reduce(0) { $0 + value($1.staff) * Double($1.weeks) } / Double(weeks)
    }

    func reportingStaff(at club: Int) -> ClubInstruction {
        let local = terms.filter { $0.staff.club == club }
        return (local.isEmpty ? terms : local).max { $0.weeks < $1.weeks }!.staff
    }

    func sample(at club: Int, position: Position) -> String? {
        let observed = terms.dropFirst(earlierWeeks > 0 ? 1 : 0)
        guard !observed.isEmpty, terms.count > 1 else { return nil }
        var labels: [String] = [], weeks: [String: Int] = [:], snaps: [String: Int] = [:]
        for term in observed {
            let role = term.staff.plan.map { PlayerRole.preferred(at: position, in: $0).name.lowercased() }
            let staff = term.staff.club == club ? [term.staff.name, role].compactMap { $0 }.joined(separator: " · ") : "Other club"
            if weeks[staff] == nil { labels.append(staff) }
            weeks[staff, default: 0] += term.weeks
            if term.staff.club == club, let work = term.gameWork { snaps[staff, default: 0] += work.snaps }
        }
        guard labels.count > 1 || earlierWeeks > 0 else { return nil }
        return labels.map { name in
            let term = "\(name) · \(weeks[name, default: 0]) \(weeks[name] == 1 ? "week" : "weeks")"
            return term + (snaps[name].map { ", \($0) \($0 == 1 ? "snap" : "snaps")" } ?? "")
        }.joined(separator: " / ")
    }
}

struct SeasonInstruction: Codable, Equatable {
    let year: Int
    var earlierWeeks = 0
    var earlierStaff: [ClubInstruction] = []
    var earlierClubs: [Int: Int] = [:]
    var uncertainEarlierPlayers: Set<Int> = []
    private var profiles: [ClubInstruction] = []
    private var attendance: [Int: [Int: Int]] = [:]
    // The season total supplies the original staff's work. Only a changed club's later
    // profiles need separate game totals. A missing field means this save predates them.
    private var changedRoleFilm: [Int: [Int: CoachedRoleWork]]?

    init(year: Int) { self.year = year; changedRoleFilm = [:] }

    @discardableResult
    mutating func record(_ staff: ClubInstruction, active: [Athlete], practice: [Athlete], injured: [Athlete]) -> Int? {
        let index: Int
        if let known = profiles.lastIndex(of: staff) { index = known }
        else { index = profiles.count; profiles.append(staff) }
        for group in [active, practice, injured] {
            for athlete in group { attendance[athlete.id, default: [:]][index, default: 0] += 1 }
        }
        guard earlierWeeks == 0, changedRoleFilm != nil,
              index != profiles.firstIndex(where: { $0.club == staff.club }) else { return nil }
        if changedRoleFilm?[index] == nil { changedRoleFilm?[index] = [:] }
        return index
    }

    mutating func fileRoleWork(_ players: [Athlete], game: [Int: PlayerLine], profile: Int) {
        for player in players {
            guard let line = game[player.id], line.snaps > 0 else { continue }
            let work = CoachedRoleWork(line, at: player.position)
            if work.snaps + work.assignments > 0 {
                changedRoleFilm?[profile, default: [:]][player.id, default: CoachedRoleWork()].add(work)
            }
        }
    }

    func instruction(for player: Int, at position: Position? = nil, clubLines: [Int: PlayerLine]? = nil) -> PlayerInstruction? {
        let entries = (attendance[player] ?? [:]).sorted { $0.key < $1.key }
        var terms = entries.map {
            PlayerInstruction.Term(staff: profiles[$0.key], weeks: $0.value)
        }
        if terms.count > 1, let position, let clubLines, let changedRoleFilm, !changedRoleFilm.isEmpty {
            for (club, slots) in Dictionary(grouping: terms.indices, by: { terms[$0].staff.club }) where slots.count > 1 {
                guard let line = clubLines[club], let original = profiles.firstIndex(where: { $0.club == club }) else { continue }
                var rest = CoachedRoleWork(line, at: position)
                var known: [Int: CoachedRoleWork] = [:]
                for slot in slots where entries[slot].key != original {
                    guard let film = changedRoleFilm[entries[slot].key] else { continue }
                    let work = film[player] ?? CoachedRoleWork()
                    known[slot] = work
                    rest.snaps -= work.snaps
                    rest.assignments -= work.assignments
                }
                guard rest.snaps >= 0, rest.assignments >= 0 else { continue }
                if let slot = slots.first(where: { entries[$0].key == original }) { known[slot] = rest }
                else if rest.snaps + rest.assignments != 0 { continue }
                if known.count == slots.count {
                    for (slot, work) in known { terms[slot].gameWork = work }
                }
            }
        }
        if earlierWeeks > 0, let earlierClub = earlierClubs[player], earlierStaff.indices.contains(earlierClub) {
            let prior = uncertainEarlierPlayers.contains(player) ? ClubInstruction(club: earlierClub, coach: nil, plan: nil)
                : earlierStaff[earlierClub]
            terms.insert(.init(staff: prior, weeks: earlierWeeks), at: 0)
        }
        return terms.isEmpty ? nil : PlayerInstruction(terms: terms, earlierWeeks: earlierClubs[player] == nil ? 0 : earlierWeeks)
    }
}

extension Career {
    mutating func prepareSeasonInstruction() {
        guard (market?.phase == .season || market?.phase == .review), seasonInstruction?.year != year else { return }
        var record = SeasonInstruction(year: year)
        record.earlierWeeks = max(0, min(regularSeasonWeeks, week - 1))
        if record.earlierWeeks > 0 {
            let changes = (staffOffice?.appointments ?? []).filter { $0.year == year }
            record.earlierStaff = clubs.map { team in
                let changed = changes.filter { $0.club == team.id }.map(\.role)
                let teacher = changed.contains(.development) ? nil : staffMember(.development, club: team.id)
                let schemeChanged = changed.contains { [.head, .offense, .defense, .special].contains($0) }
                return ClubInstruction(club: team.id, coach: teacher, plan: schemeChanged ? nil : team.plan)
            }
            for team in clubs {
                let groups = [team.players, market?.reserves?.practice[team.id] ?? [], market?.reserves?.injured[team.id] ?? []]
                for group in groups {
                    for player in group { record.earlierClubs[player.id] = team.id }
                }
            }
            for (club, players) in teamStatistics ?? [:] {
                for (player, line) in players where line.snaps > 0 {
                    if let current = record.earlierClubs[player], current != club {
                        record.uncertainEarlierPlayers.insert(player)
                    } else if record.earlierClubs[player] == nil, line.snaps == statistics[player]?.snaps {
                        // A released player's former club is only clear when all his recorded work was there.
                        record.earlierClubs[player] = club
                    }
                }
            }
        }
        seasonInstruction = record
    }

    @discardableResult
    mutating func recordInstructionWeek() -> [Int: Int] {
        prepareSeasonInstruction()
        var changed: [Int: Int] = [:]
        for team in clubs {
            let staff = ClubInstruction(club: team.id, coach: staffMember(.development, club: team.id), plan: team.plan)
            changed[team.id] = seasonInstruction?.record(staff, active: team.players, practice: market?.reserves?.practice[team.id] ?? [],
                                                         injured: market?.reserves?.injured[team.id] ?? [])
        }
        return changed
    }
}
