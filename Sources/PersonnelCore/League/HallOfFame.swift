import Foundation

/// A player's recorded career as Hall of Fame voters weigh it: honors, titles, seasons as a starter and production.
/// No rating, true or scouted, enters it.
public struct HallOfFameResume: Codable, Equatable {
    public var firstTeam = 0, secondTeam = 0, proBowls = 0
    public var mvps = 0, defenders = 0, rookieAwards = 0
    public var championships = 0, starterSeasons = 0, seasons = 0
    /// Each season's production against that year's first-team bar at his spot, summed over the career.
    public var production = 0.0

    public var score: Double {
        let total = 10 * Double(firstTeam) + 5 * Double(secondTeam) + 3 * Double(proBowls)
            + 12 * Double(mvps) + 9 * Double(defenders) + 2 * Double(rookieAwards)
            + 4 * Double(championships) + 1.5 * Double(starterSeasons) + 3 * production
        return (total * 10).rounded() / 10
    }

    public var summary: String {
        var parts: [String] = []
        if mvps > 0 { parts.append("\(mvps) MVP") }
        if defenders > 0 { parts.append("\(defenders) Defender of the year") }
        if firstTeam > 0 { parts.append("\(firstTeam)x first-team All-Pro") }
        if secondTeam > 0 { parts.append("\(secondTeam)x second-team All-Pro") }
        if proBowls > 0 { parts.append("\(proBowls)x Pro Bowl") }
        if championships > 0 { parts.append("\(championships) \(championships == 1 ? "title" : "titles")") }
        parts.append("\(starterSeasons) of \(seasons) recorded \(seasons == 1 ? "season" : "seasons") as a starter")
        return parts.joined(separator: " · ")
    }
}

public struct HallOfFameCandidate: Codable, Equatable, Identifiable {
    public let player: Int
    public let name: String
    public let position: Position?
    /// The club he gave the most recorded snaps.
    public let club: Int
    public let lastSeason: Int
    public let resume: HallOfFameResume
    /// Finish in this year's vote, 1 being the top vote-getter.
    public let voteRank: Int
    public let senior: Bool
    public var id: Int { player }
}

public struct HallOfFameClass: Codable, Equatable, Identifiable {
    public let year: Int
    public let inductees: [HallOfFameCandidate]
    public let finalists: [HallOfFameCandidate]
    public var id: Int { year }
}

public enum HallOfFameVote {
    public static let classSize = 5
    public static let finalistCount = 15
    /// Seasons a player must sit out after his last recorded season.
    public static let waitingSeasons = 5
    public static let seniorWait = 20
    public static let inductionBar = 60.0
    static let seniorBar = 40.0
    static let finalistBar = 30.0

    /// Ranks the eligible players and picks a class. The result depends only on the résumés.
    public static func vote(year: Int, eligible: [HallOfFameCandidate]) -> HallOfFameClass {
        let ranked = eligible.sorted {
            $0.resume.score == $1.resume.score ? $0.player < $1.player : $0.resume.score > $1.resume.score
        }
        func ranking(_ list: [HallOfFameCandidate], senior: Set<Int> = []) -> [HallOfFameCandidate] {
            list.enumerated().map { index, item in
                HallOfFameCandidate(player: item.player, name: item.name, position: item.position, club: item.club,
                                    lastSeason: item.lastSeason, resume: item.resume, voteRank: index + 1,
                                    senior: senior.contains(item.player))
            }
        }
        let seniorPool = ranked.filter { year - $0.lastSeason >= seniorWait }
        let modern = ranked.filter { year - $0.lastSeason < seniorWait }
        let finalists = ranking(Array(modern.filter { $0.resume.score >= finalistBar }.prefix(finalistCount)))
        var inductees = Array(finalists.filter { $0.resume.score >= inductionBar }.prefix(classSize))
        if let senior = seniorPool.first(where: { $0.resume.score >= seniorBar }) {
            inductees += ranking([senior], senior: [senior.player])
        }
        return HallOfFameClass(year: year, inductees: inductees, finalists: finalists)
    }
}

/// Each closed season's honors and production scores, read once for career scoring.
struct HonorArchive {
    var rolls: [Int: SeasonHonorRoll] = [:]
    var scores: [Int: [HonorSlot: [Int: Double]]] = [:]
    var champions: [Int: Int] = [:]
    var awards: [Int: (mvp: Int, defender: Int, rookie: Int)] = [:]

    func resume(for id: Int, seasons: [PlayerSeason]) -> (resume: HallOfFameResume, snapsByClub: [Int: Int]) {
        var resume = HallOfFameResume()
        resume.seasons = seasons.count
        var snapsByClub: [Int: Int] = [:]
        for season in seasons {
            if let roll = rolls[season.year] {
                for pick in roll.selections(for: id) {
                    switch pick.team {
                    case .firstTeam: resume.firstTeam += 1
                    case .secondTeam: resume.secondTeam += 1
                    case .proBowl: resume.proBowls += 1
                    }
                }
                if let position = season.position, let slot = HonorSlot(rawValue: position.rawValue),
                   let scored = scores[season.year]?[slot]?[id] {
                    resume.starterSeasons += 1
                    if let bar = roll.firstTeamBar[slot.rawValue], bar > 0 {
                        resume.production += min(1.5, max(0, scored / bar))
                    }
                }
            }
            let parts = season.splits ?? [season.club: season.line]
            for (club, line) in parts { snapsByClub[club, default: 0] += line.snaps }
            if let champion = champions[season.year], parts.keys.contains(champion) { resume.championships += 1 }
        }
        if let counts = awards[id] { (resume.mvps, resume.defenders, resume.rookieAwards) = counts }
        resume.production = (resume.production * 100).rounded() / 100
        return (resume, snapsByClub)
    }
}

public extension Career {
    internal var honorArchive: HonorArchive {
        var archive = HonorArchive()
        // Keep two ballots in memory at most while sharing the history reads between them.
        for start in stride(from: 0, to: history.count, by: 2) {
            let seasons = history[start..<min(start + 2, history.count)]
            let ballots = honorBallots(for: seasons.map(\.year))
            for season in seasons {
                let year = season.year
                archive.champions[year] = season.champion
                let ballot = ballots[year] ?? []
                let saved = honorRolls?.first(where: { $0.year == year })
                guard let roll = saved ?? (ballot.isEmpty ? nil : HonorBallot.vote(year: year, lines: ballot)) else { continue }
                archive.rolls[year] = roll
                archive.scores[year] = HonorBallot.scores(ballot).mapValues { picks in
                    Dictionary(picks.map { ($0.player, $0.score) }, uniquingKeysWith: { first, _ in first })
                }
            }
        }
        for award in honors ?? [] {
            archive.awards[award.mvp, default: (0, 0, 0)].mvp += 1
            archive.awards[award.defender, default: (0, 0, 0)].defender += 1
            if award.rookie >= 0 { archive.awards[award.rookie, default: (0, 0, 0)].rookie += 1 }
            if let rookie = award.defensiveRookie, rookie >= 0 { archive.awards[rookie, default: (0, 0, 0)].rookie += 1 }
        }
        return archive
    }

    /// A player's recorded career as Hall of Fame voters see it.
    func hallOfFameResume(for player: Int) -> HallOfFameResume {
        honorArchive.resume(for: player, seasons: priorSeasons(player)).resume
    }

    var hallOfFamers: [HallOfFameCandidate] {
        (hallOfFame ?? []).flatMap(\.inductees)
    }

    func hallOfFameInduction(for player: Int) -> Int? {
        hallOfFame?.first { $0.inductees.contains { $0.player == player } }?.year
    }

    /// Players whose last recorded season is at least five seasons back and who are off every roster.
    internal func hallOfFameEligible(in voteYear: Int) -> [HallOfFameCandidate] {
        let active = currentPersonnel()
        let inducted = Set(hallOfFamers.map(\.player))
        let retired = Dictionary((retirees ?? []).map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        var archive: HonorArchive?
        var candidates: [HallOfFameCandidate] = []
        let latestYear = voteYear - HallOfFameVote.waitingSeasons
        func eligible(_ id: Int) -> Bool { active[id] == nil && !inducted.contains(id) }
        historyArchive.visit(in: nil, while: { true }, includingFiled: { id, file in
            eligible(id) && file.lastYear <= latestYear
        }) { id, seasons in
            guard eligible(id), let last = seasons.map(\.year).max(), last <= latestYear else { return }
            let honors = archive ?? honorArchive
            archive = honors
            let (resume, snapsByClub) = honors.resume(for: id, seasons: seasons)
            guard resume.score >= min(HallOfFameVote.finalistBar, HallOfFameVote.seniorBar) else { return }
            let club = snapsByClub.max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }?.key ?? -1
            let named = seasons.last { $0.name != nil }?.name ?? retired[id]?.athlete.name ?? "Player \(id)"
            let position = seasons.last { $0.position != nil }?.position ?? retired[id]?.athlete.position
            candidates.append(HallOfFameCandidate(player: id, name: named, position: position, club: club,
                                                  lastSeason: last,
                                                  resume: resume, voteRank: 0, senior: false))
        }
        return candidates
    }

    internal mutating func voteHallOfFame() {
        guard hallOfFame?.contains(where: { $0.year == year }) != true else { return }
        let vote = HallOfFameVote.vote(year: year, eligible: hallOfFameEligible(in: year))
        // A year with no eligible careers is still a held vote, so it is filed.
        hallOfFame = (hallOfFame ?? []) + [vote]
    }

    /// Hall of Fame status for a player card.
    func hallOfFameLine(for player: Int) -> String? {
        if let year = hallOfFameInduction(for: player) { return "Hall of Fame · Class of \(year)" }
        guard let latest = hallOfFame?.last(where: { $0.finalists.contains { $0.player == player } }),
              let entry = latest.finalists.first(where: { $0.player == player }) else { return nil }
        return "Hall of Fame finalist · \(latest.year) vote, ranked \(entry.voteRank)"
    }
}
