import Foundation

/// What kind of move a filed transaction is, for the League wire's tables.
public enum WireMoveKind: String, CaseIterable, Identifiable {
    case signed = "Signed", extended = "Extended", traded = "Trade", released = "Released", claimed = "Claimed"
    case drafted = "Drafted", injured = "Injured reserve", activated = "Activated", practice = "Practice squad"
    case tagged = "Tagged", option = "Option", restructured = "Restructured", holdout = "Holdout", staff = "Staff"
    case note = "Note"
    public var id: Self { self }

    /// The short label a table row carries.
    public var tag: String {
        switch self {
        case .signed: return "SIGN"
        case .extended: return "EXT"
        case .traded: return "TRADE"
        case .released: return "CUT"
        case .claimed: return "CLAIM"
        case .drafted: return "DRAFT"
        case .injured: return "IR"
        case .activated: return "ACT"
        case .practice: return "PS"
        case .tagged: return "TAG"
        case .option: return "OPT"
        case .restructured: return "RSTR"
        case .holdout: return "HOLD"
        case .staff: return "STAFF"
        case .note: return "NOTE"
        }
    }
}

/// One thing a club received in a trade: a player on file, or a draft pick as the wire named it.
public struct WireTradePiece: Identifiable, Equatable {
    public let id: Int
    public let player: Int?
    public let name: String
    public let position: Position?
}

/// One side of a trade: the club and what it received.
public struct WireTradeSide: Identifiable, Equatable {
    public let club: Int
    public let pieces: [WireTradePiece]
    public var id: Int { club }
}

/// A filed transaction as a table row: its kind, who moved, between which clubs and for what.
public struct WireMove: Identifiable, Equatable {
    public let id: Int
    public let year: Int
    public let phase: LeaguePhase
    public let week: Int
    public let kind: WireMoveKind
    /// The sentence as filed, for a move the wire cannot break into columns.
    public let summary: String
    public let clubs: [Int]
    public let player: Int?
    public let name: String?
    public let position: Position?
    /// The club the player left and the club he joined; nil for a free agent or an unknown club.
    public let from, to: Int?
    /// Whole thousands of dollars; nil when the move has no such figure on file.
    public let years, annual, guaranteed, dead: Int?
    public let weeks, pick: Int?
    public let sides: [WireTradeSide]

    public var period: String {
        phase == .season && week > 0 ? Career.weekName(week) : phase.rawValue
    }

    public func involves(_ club: Int) -> Bool { clubs.contains(club) || from == club || to == club }
}

/// A retired player's career as one table row.
public struct RetiredCareerLine: Identifiable, Equatable {
    public let player: Int
    public let name: String
    public let position: Position
    public let club: Int
    public let year: Int
    public let seasons, proBowls, allPros, championships: Int
    public let hallOfFame: Int?
    /// His career total in the statistic his position is known by; nil when he has no recorded seasons.
    public let stat: Double?
    public let statLabel: String
    public var id: Int { player }
}

/// The fields the Retired table needs from a saved PlayerSeason and its club splits.
private struct RetiredTableSeason: Decodable {
    private enum CodingKeys: String, CodingKey { case year, club, line, splits }
    private enum LineKeys: String, CodingKey {
        case snaps, passYards, rushYards, receivingYards, defensiveSacks, interceptionsMade, recordedTackles, fieldGoals
    }

    private struct Split: Decodable {
        let snaps: Int

        var line: PlayerLine {
            var line = PlayerLine()
            line.snaps = snaps
            return line
        }
    }

    let season: PlayerSeason

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let figures = try values.nestedContainer(keyedBy: LineKeys.self, forKey: .line)
        var line = PlayerLine()
        line.snaps = try figures.decode(Int.self, forKey: .snaps)
        line.passYards = try figures.decode(Int.self, forKey: .passYards)
        line.rushYards = try figures.decode(Int.self, forKey: .rushYards)
        line.receivingYards = try figures.decode(Int.self, forKey: .receivingYards)
        line.defensiveSacks = try figures.decode(Double.self, forKey: .defensiveSacks)
        line.interceptionsMade = try figures.decodeIfPresent(Int.self, forKey: .interceptionsMade)
        line.recordedTackles = try figures.decodeIfPresent(TackleLine.self, forKey: .recordedTackles)
        line.fieldGoals = try figures.decode(Int.self, forKey: .fieldGoals)
        let splits = try values.decodeIfPresent([Int: Split].self, forKey: .splits)
        season = try PlayerSeason(year: values.decode(Int.self, forKey: .year),
                                  club: values.decode(Int.self, forKey: .club), line: line,
                                  splits: splits?.mapValues(\.line))
    }

    static func read(_ file: FiledPlayerSeasons, category: RecordCategory) -> [PlayerSeason]? {
        switch category {
        case .passYards, .rushYards, .receivingYards, .sacks, .interceptions, .tackles, .fieldGoals:
            return file.read([Self].self)?.map(\.season) ?? file.read()
        default:
            return file.read()
        }
    }
}

/// One mentor and the coaches hired from his staff.
public struct CoachingTreeLine: Identifiable, Equatable {
    public let mentor: String
    public let hired, headCoaches, coordinators: Int
    public var id: String { mentor }
}

struct WireSentence {
    let kind: WireMoveKind
    var from: Int?, to: Int?
    var years: Int?, annual: Int?, guaranteed: Int?, dead: Int?
    var weeks: Int?, pick: Int?
    var give: String?, get: String?

    init(_ kind: WireMoveKind) { self.kind = kind }

    /// "$12.50M" or "$1,250,000" as whole thousands.
    static func thousands(_ text: Substring) -> Int? {
        let digits = text.filter { $0.isNumber || $0 == "." }
        guard !digits.isEmpty else { return nil }
        if text.hasSuffix("M") { return Double(digits).map { Int(($0 * 1_000).rounded()) } }
        return Int(digits.filter(\.isNumber)).map { $0 / 1_000 }
    }

    /// The first dollar figure after `marker` in `text`.
    static func money(in text: String, after marker: String = "") -> Int? {
        var rest = Substring(text)
        if !marker.isEmpty {
            guard let found = text.range(of: marker) else { return nil }
            rest = text[found.upperBound...]
        }
        guard let start = rest.firstIndex(of: "$") else { return nil }
        let figure = rest[start...].prefix { $0 == "$" || $0.isNumber || $0 == "," || $0 == "." || $0 == "M" }
        var trimmed = figure
        while trimmed.last == "." || trimmed.last == "," { trimmed = trimmed.dropLast() }
        return thousands(trimmed)
    }

    /// The dollar figure that ends right before `marker`.
    static func money(in text: String, before marker: String) -> Int? {
        guard let found = text.range(of: marker) else { return nil }
        let head = text[..<found.lowerBound]
        guard let start = head.lastIndex(of: "$") else { return nil }
        return thousands(head[start...])
    }

    static func years(in text: String) -> Int? {
        if text.contains("one year") { return 1 }
        for marker in [" years", "-year"] {
            guard let found = text.range(of: marker) else { continue }
            let digits = text[..<found.lowerBound].reversed().prefix { $0.isNumber }
            if let count = Int(String(digits.reversed())) { return count }
        }
        return nil
    }

    static func number(in text: String, before marker: String) -> Int? {
        guard let found = text.range(of: marker) else { return nil }
        let digits = text[..<found.lowerBound].reversed().prefix { $0.isNumber }
        return Int(String(digits.reversed()))
    }

    /// Reads a filed sentence. `names` are the league's club names by id.
    static func read(_ text: String, names: [String], clubs: [Int]) -> WireSentence {
        func club(startingAt index: String.Index) -> Int? {
            let rest = text[index...]
            return names.indices.filter { rest.hasPrefix(names[$0]) }.max { names[$0].count < names[$1].count }
        }
        func club(after marker: String) -> Int? {
            text.range(of: marker).flatMap { club(startingAt: $0.upperBound) }
        }
        let lead = club(startingAt: text.startIndex)
        let first = clubs.first

        if let lead, text.contains(" traded "), let partner = club(after: " to "),
           let giveStart = text.range(of: " traded "),
           let middle = text.range(of: " to \(names[partner]) for ", range: giveStart.upperBound..<text.endIndex) {
            var move = WireSentence(.traded)
            move.from = lead
            move.to = partner
            move.give = String(text[giveStart.upperBound..<middle.lowerBound])
            move.get = String(text[middle.upperBound...])
            return move
        }
        if text.contains(" chose "), text.contains(" for ") {
            var move = WireSentence(.signed)
            move.to = club(after: " chose ") ?? first
            move.years = years(in: text)
            move.annual = money(in: text, before: " per year") ?? money(in: text, before: "/yr")
            // A signing during the season states the weeks it pays for.
            move.weeks = number(in: text, before: " salary week")
            return move
        }
        if text.hasSuffix(" to the opening roster.") {
            var move = WireSentence(.signed)
            move.to = lead ?? first
            return move
        }
        if text.contains(" retained ") {
            var move = WireSentence(.extended)
            move.to = lead ?? first
            move.years = years(in: text)
            move.annual = money(in: text, before: " per year") ?? money(in: text, before: "/yr")
            move.guaranteed = money(in: text, before: " guaranteed")
            return move
        }
        if text.contains(" ended his holdout") || text.contains(" is holding out of ") {
            var move = WireSentence(.holdout)
            move.to = first
            if text.contains("extension") || text.contains(" · ") {
                move.years = years(in: text)
                move.annual = money(in: text, before: " per year")
                move.guaranteed = money(in: text, before: " guaranteed")
            }
            return move
        }
        if text.contains("-year extension with ") {
            var move = WireSentence(.extended)
            move.to = club(after: " extension with ") ?? first
            move.years = years(in: text)
            return move
        }
        if text.contains(" claimed "), text.contains(" on waivers") {
            var move = WireSentence(.claimed)
            move.to = lead ?? clubs.last
            move.from = club(after: " on waivers from ")
            return move
        }
        if text.hasSuffix(" from its practice squad.") {
            var move = WireSentence(.released)
            move.from = lead ?? first
            return move
        }
        if text.contains(" released ") {
            var move = WireSentence(.released)
            move.from = lead ?? first
            return move
        }
        if text.hasPrefix("Pick "), text.contains(" selected ") {
            var move = WireSentence(.drafted)
            move.pick = number(in: text, before: ":")
            move.to = club(after: ": ") ?? first
            return move
        }
        if text.contains(" to injured reserve") {
            var move = WireSentence(.injured)
            move.to = lead ?? first
            move.weeks = number(in: text, before: " weeks projected")
            return move
        }
        if text.contains(" activated ") {
            var move = WireSentence(.activated)
            move.to = lead ?? first
            return move
        }
        if text.hasSuffix(" practice squad.") {
            var move = WireSentence(.practice)
            move.to = club(after: " joined the ") ?? first
            return move
        }
        if text.contains(" franchise tag on ") {
            var move = WireSentence(.tagged)
            move.to = lead ?? first
            move.years = 1
            move.annual = money(in: text, after: " for ")
            move.guaranteed = move.annual
            return move
        }
        if text.contains("fifth-year option") {
            var move = WireSentence(.option)
            move.to = lead ?? first
            if text.contains(" exercised ") {
                move.years = 1
                move.annual = money(in: text)
            }
            return move
        }
        if text.contains(" restructured ") {
            var move = WireSentence(.restructured)
            move.to = lead ?? first
            move.annual = money(in: text, before: " in cap room")
            return move
        }
        if lead != nil, text.contains(" hired ") || text.contains(" promoted ") && text.contains(" as ") {
            var move = WireSentence(.staff)
            move.to = lead
            return move
        }
        var move = WireSentence(.note)
        move.to = first
        return move
    }
}

public extension Career {
    /// Whether a filed line is a move at all. Exhibition scores share the file but are results.
    internal static func isWireMove(_ entry: LeagueTransaction) -> Bool {
        !entry.summary.hasPrefix("Preseason ")
    }

    /// A league year's transactions as table rows, newest first.
    func wireMoves(in season: Int) -> [WireMove] {
        wireMoves(in: season, checkingCancellation: {})
    }

    func wireMoves(in season: Int, checkingCancellation: () throws -> Void) rethrows -> [WireMove] {
        try checkingCancellation()
        let entries = market?.transactions(in: season) ?? []
        guard !entries.isEmpty else { return [] }
        let names = clubs.map(\.name)
        let active = currentPersonnel()
        let retired = Dictionary((retirees ?? []).map { ($0.id, $0.athlete) }, uniquingKeysWith: { _, last in last })
        var filed: [Int: (name: String, position: Position?)?] = [:]
        func person(_ id: Int) -> (name: String, position: Position?)? {
            if let athlete = active[id]?.player ?? retired[id] { return (athlete.name, athlete.position) }
            if let known = filed[id] { return known }
            let rows = priorSeasons(id)
            let found = rows.last { $0.name != nil }?.name.map { ($0, rows.last { $0.position != nil }?.position) }
            filed[id] = .some(found)
            return found
        }

        var moves: [WireMove] = []
        for (index, entry) in entries.enumerated().reversed() where Career.isWireMove(entry) {
            try checkingCancellation()
            let ids = entry.playerIDs ?? []
            let read = WireSentence.read(entry.summary, names: names, clubs: entry.clubIDs ?? [])
            var sides: [WireTradeSide] = []
            if read.kind == .traded, let buyer = read.from, let seller = read.to {
                let people = ids.compactMap { id in person(id).map { (id, $0.name, $0.position) } }
                func pieces(_ list: String, base: Int) -> [WireTradePiece] {
                    var text = list
                    var found: [WireTradePiece] = []
                    for (id, name, position) in people.sorted(by: { $0.1.count > $1.1.count }) {
                        guard let range = text.range(of: name) else { continue }
                        found.append(WireTradePiece(id: id, player: id, name: name, position: position))
                        text.replaceSubrange(range, with: "")
                    }
                    // What is left names draft picks, each as "2031 R2 (Club)".
                    var count = 0
                    for part in text.components(separatedBy: ", ") {
                        guard let start = part.firstIndex(where: \.isNumber), let end = part.firstIndex(of: ")"),
                              start < end, part[start...].contains(" R") else { continue }
                        count += 1
                        found.append(WireTradePiece(id: base - count, player: nil, name: String(part[start...end]), position: nil))
                    }
                    return found
                }
                // The first club named sends the first list and receives the second.
                sides = [WireTradeSide(club: buyer, pieces: pieces(read.get ?? "", base: -1_000)),
                         WireTradeSide(club: seller, pieces: pieces(read.give ?? "", base: -2_000))]
            }
            let lead = read.kind == .traded || read.kind == .staff ? nil : ids.first
            let known = lead.flatMap(person)
            let figures = entry.figures
            moves.append(WireMove(id: index, year: season, phase: entry.phase, week: entry.week, kind: read.kind,
                                  summary: entry.summary, clubs: entry.clubIDs ?? [read.from, read.to].compactMap { $0 },
                                  player: known == nil ? nil : lead, name: known?.name, position: known?.position,
                                  from: read.from, to: read.to,
                                  years: figures?.years ?? read.years, annual: figures?.annual ?? read.annual,
                                  guaranteed: figures?.guaranteed ?? read.guaranteed, dead: figures?.dead ?? read.dead,
                                  weeks: read.weeks, pick: read.pick, sides: sides))
        }
        return moves
    }

    /// Every retired player with his career on one row, newest retirement first.
    func retiredCareers() -> [RetiredCareerLine] { retiredCareers(checkingCancellation: {}) }

    func retiredCareers(checkingCancellation: () throws -> Void) rethrows -> [RetiredCareerLine] {
        try checkingCancellation()
        let directory = retirementDirectory
        guard !directory.isEmpty else { return [] }
        // Saved selections and championship clubs supply the table's honor totals.
        var archive = HonorArchive()
        for finish in history {
            try checkingCancellation()
            archive.champions[finish.year] = finish.champion
            archive.rolls[finish.year] = try honorRoll(year: finish.year, checkingCancellation: checkingCancellation)
        }
        try checkingCancellation()
        var inducted: [Int: Int] = [:]
        for group in hallOfFame ?? [] {
            for member in group.inductees { inducted[member.player] = group.year }
        }
        var resumes: [Int: HallOfFameResume] = [:]
        var totals: [Int: Double] = [:]
        let categories = Dictionary(directory.map { ($0.id, Career.careerCategory(for: $0.athlete.position)) },
                                    uniquingKeysWith: { _, last in last })
        func record(_ id: Int, category: RecordCategory, seasons: [PlayerSeason]) {
            resumes[id] = archive.resume(for: id, seasons: seasons).resume
            guard seasons.contains(where: { $0.line.snaps > 0 }) else { return }
            totals[id] = seasons.reduce(0) { $0 + category.value($1.line) }
        }
        let filedHistory = historyArchive
        for (id, seasons) in filedHistory.active ?? [:] {
            guard let category = categories[id] else { continue }
            try checkingCancellation()
            record(id, category: category, seasons: seasons)
        }
        for (id, file) in filedHistory.filed {
            guard let category = categories[id] else { continue }
            try checkingCancellation()
            if let seasons = RetiredTableSeason.read(file, category: category) {
                record(id, category: category, seasons: seasons)
            }
        }
        return directory.map { retiree in
            let resume = resumes[retiree.id] ?? HallOfFameResume()
            let category = Career.careerCategory(for: retiree.athlete.position)
            return RetiredCareerLine(player: retiree.id, name: retiree.athlete.name, position: retiree.athlete.position,
                                     club: retiree.clubID, year: retiree.year, seasons: resume.seasons,
                                     proBowls: resume.proBowls, allPros: resume.firstTeam + resume.secondTeam,
                                     championships: resume.championships, hallOfFame: inducted[retiree.id],
                                     stat: totals[retiree.id], statLabel: category.shortLabel)
        }
    }

    internal static func careerCategory(for position: Position) -> RecordCategory {
        switch position {
        case .qb: return .passYards
        case .rb: return .rushYards
        case .wr, .te: return .receivingYards
        case .edge, .dt: return .sacks
        case .cb, .s: return .interceptions
        case .k: return .fieldGoals
        case .ot, .og, .c, .lb, .p: return .tackles
        }
    }

    /// Mentors by the number of coaches hired off their staffs, most first.
    var coachingTrees: [CoachingTreeLine] {
        var hired: [String: Set<Int>] = [:], heads: [String: Set<Int>] = [:], coordinators: [String: Set<Int>] = [:]
        for move in staffOffice?.appointments ?? [] {
            guard let mentor = move.mentor, move.acting != true else { continue }
            hired[mentor, default: []].insert(move.person)
            if move.role == .head { heads[mentor, default: []].insert(move.person) }
            if move.role == .offense || move.role == .defense { coordinators[mentor, default: []].insert(move.person) }
        }
        return hired.map { mentor, people in
            CoachingTreeLine(mentor: mentor, hired: people.count, headCoaches: heads[mentor]?.count ?? 0,
                             coordinators: coordinators[mentor]?.count ?? 0)
        }.sorted { $0.hired != $1.hired ? $0.hired > $1.hired : $0.mentor < $1.mentor }
    }
}

extension RecordCategory {
    var shortLabel: String {
        switch self {
        case .passYards: return "Pass yds"
        case .rushYards: return "Rush yds"
        case .receivingYards: return "Rec yds"
        case .sacks: return "Sacks"
        case .interceptions: return "Int"
        case .tackles: return "Tackles"
        case .fieldGoals: return "FG"
        default: return rawValue
        }
    }
}
