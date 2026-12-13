import Foundation

public struct PassingProjection: Codable, Equatable {
    public let name, scouting: String
    public let netYards, deepRate, sackRate, pickRate: Double
    public let scrambleRate: Double
    public let yardsPerScramble: Double?
    public let lowYards, highYards: Double
    public let insidePressureRate, edgePressureRate, secondTargetRate, latePressureRate: Double

    public var readings: [String] {
        func number(_ value: Double) -> String { String(format: "%.1f", value) }
        return [number(netYards), lowYards == highYards ? "None" : "\(number(lowYards))–\(number(highYards))",
                number(deepRate), number(sackRate), number(pickRate), "\(number(scrambleRate)) / \(yardsPerScramble.map(number) ?? "none")",
                "\(number(insidePressureRate)) / \(number(edgePressureRate))",
                "\(number(secondTargetRate)) / \(number(latePressureRate))"]
    }
    public static let measures = ["Net yards / passing play", "Skill scenarios · net yards",
                                  "Downfield throws / 100 dropbacks", "Sacks / 100 dropbacks", "Interceptions / 100 dropbacks",
                                  "Scrambles / 100 dropbacks · yards per scramble", "First pressure / 100 · inside / edge",
                                  "Second read / 100 · throws / pressures"]

    public func comparison(with other: Self) -> String {
        if min(highYards, other.highYards) >= max(lowYards, other.lowYards) {
            return "The yardage estimates overlap. Both passers could lead this offense in net yards within today's skill reads."
        }
        let leader = netYards > other.netYards ? name : other.name
        return "\(leader) projects for more net yards throughout the modeled skill scenarios."
    }
}

extension PassingProjection {
    /// Net passing gain already includes sacks. Put scrambles back on the dropback denominator
    /// and value lost possessions on the same yard scale as the club's quarterback film evaluation.
    var practiceYardsPerDropback: Double {
        let runShare = scrambleRate / 100
        return (1 - runShare) * netYards + runShare * (yardsPerScramble ?? 0)
    }

    var turnoverAdjustedPracticeYards: Double { practiceYardsPerDropback - 40 * pickRate / 100 }

    func campComparison(with other: Self) -> String {
        String(format: "%.1f vs %.1f yards/dropback · %.1f vs %.1f INT per 100 dropbacks.",
               practiceYardsPerDropback, other.practiceYardsPerDropback, pickRate, other.pickRate)
    }
}

private struct PracticeCall {
    let matchup: PassMatchup
    let seed: UInt64
}

/// Where practice games running side by side file their calls.
private final class PracticeFilm: @unchecked Sendable {
    let lock = NSLock()
    var calls: [[PracticeCall]]
    init(games: Int) { calls = Array(repeating: [], count: games) }
}

private struct PassingRead {
    let yards, deep, sacks, picks, insidePressure, edgePressure: Double
    let scrambleRate: Double
    let yardsPerScramble: Double?
    let secondThrows, latePressure: Double
    let longReads, longPressures, shortReads, shortPressures: Int
    var protection: String {
        guard longReads > 0, shortReads > 0 else { return "" }
        let long = Int((100 * Double(longPressures) / Double(longReads)).rounded())
        let short = Int((100 * Double(shortPressures) / Double(shortReads)).rounded())
        return "In practice the rush reached him before his planned release on \(long)% of deep reads and \(short)% of short reads."
    }
}

/// Only the club's on-demand scouting exercise keeps the scripted calls in memory.
public struct PassingEnvironment {
    public let club: Int
    public fileprivate(set) var notes: [String] = []
    public fileprivate(set) var opponents: [String] = []
    fileprivate var calls: [PracticeCall] = []
    fileprivate var healthyPassers: [Athlete] = []
    fileprivate var starter: Athlete? { healthyPassers.first }
    public var callCount: Int { calls.count }
    public var starterName: String? { starter?.name }
    public static let method = "Both passers get the same routes, protection and coverages. Net yards includes sack losses and excludes scrambles. The span uses the low and high skill reads in today's file. It describes scouting uncertainty under these calls."

    private func rates(_ passer: Athlete) -> PassingRead {
        var yards = 0, deep = 0, sacks = 0, picks = 0, scrambles = 0, scrambleYards = 0
        var longReads = 0, longPressures = 0, shortPressures = 0
        var insidePressures = 0, secondThrows = 0, latePressures = 0
        let trials = 16
        for call in calls {
            var look = call.matchup
            if look.safetyInRunSupport {
                look.verticalReadAdjustment += (max(0, passer.skills.awareness - 40) -
                                                 max(0, look.quarterback.skills.awareness - 40)) * 0.0015
            }
            look.quarterback = passer
            var draws = RandomSource(seed: call.seed)
            for _ in 0..<trials {
                let snap = Passing.resolve(look, seed: draws.next())
                if snap.chartedPressure && snap.chartedRushLane == .interior { insidePressures += 1 }
                if let second = snap.secondRead {
                    if second.targeted { secondThrows += 1 }
                    if snap.chartedPressure { latePressures += 1 }
                }
                if snap.lookedDeep {
                    longReads += 1
                    if snap.chartedPressure { longPressures += 1 }
                } else if snap.chartedPressure { shortPressures += 1 }
                if snap.target == .downfield { deep += 1 }
                if snap.result == .sacked { sacks += 1 }
                if snap.result == .intercepted { picks += 1 }
                if snap.result == .scrambled {
                    scrambles += 1
                    scrambleYards += min(snap.yards, look.yardsToGoal)
                } else { yards += max(look.yardsToGoal - 100, snap.yards) }
            }
        }
        let total = calls.count * trials
        return PassingRead(yards: Double(yards) / Double(max(1, total - scrambles)), deep: 100 * Double(deep) / Double(total),
                           sacks: 100 * Double(sacks) / Double(total), picks: 100 * Double(picks) / Double(total),
                           insidePressure: 100 * Double(insidePressures) / Double(total),
                           edgePressure: 100 * Double(longPressures + shortPressures - insidePressures) / Double(total),
                           scrambleRate: 100 * Double(scrambles) / Double(total),
                           yardsPerScramble: scrambles > 0 ? Double(scrambleYards) / Double(scrambles) : nil,
                           secondThrows: 100 * Double(secondThrows) / Double(total),
                           latePressure: 100 * Double(latePressures) / Double(total),
                           longReads: longReads, longPressures: longPressures, shortReads: total - longReads, shortPressures: shortPressures)
    }

    public func projection(for file: Prospect, scoutedOverall: ScoutingEstimate? = nil) -> PassingProjection? {
        guard file.athlete.position == .qb, !calls.isEmpty else { return nil }
        let grade = scoutedOverall ?? file.scoutingEstimate(observer: club)
        let ratings = file.individualRatings(observer: club)
        let read = file.quarterbackHabits(observer: club)
        func model(_ fraction: Double) -> Athlete {
            func estimate(_ skill: PersonnelSkill) -> Double {
                let rating = ratings.first { $0.id == skill.rawValue }
                let low = rating?.low ?? max(25, grade.low - 8)
                let high = rating?.high ?? min(99, grade.high + 8)
                return Double(low) + Double(high - low) * fraction
            }
            return Athlete(id: file.id, name: file.athlete.name, position: .qb, age: file.athlete.age,
                           skills: Skills(power: estimate(.power), speed: estimate(.speed), technique: estimate(.technique),
                                          awareness: estimate(.awareness), hands: 65, stamina: estimate(.stamina)),
                           style: read.style)
        }
        let middle = rates(model(0.5)), low = rates(model(0)).yards, high = rates(model(1)).yards
        let missing = ratings.filter { $0.low == nil && $0.id != PersonnelSkill.stamina.rawValue }.map { $0.label.lowercased() }
        let evidence = missing.isEmpty ? "Individual reads on all four passing skills." :
            "Using a broad estimate for " + missing.joined(separator: ", ") + "."
        return PassingProjection(name: file.athlete.name, scouting: [read.note, evidence, middle.protection].joined(separator: " "), netYards: middle.yards,
                                 deepRate: middle.deep, sackRate: middle.sacks, pickRate: middle.picks,
                                 scrambleRate: middle.scrambleRate, yardsPerScramble: middle.yardsPerScramble,
                                 lowYards: min(low, high, middle.yards), highYards: max(low, high, middle.yards),
                                 insidePressureRate: middle.insidePressure, edgePressureRate: middle.edgePressure,
                                 secondTargetRate: middle.secondThrows, latePressureRate: middle.latePressure)
    }

    public func startingProjection() -> PassingProjection? {
        guard let starter else { return nil }
        return rosterProjection(for: starter.id)
    }

    func rosterProjection(for id: Int) -> PassingProjection? {
        guard let passer = healthyPassers.first(where: { $0.id == id }), !calls.isEmpty else { return nil }
        let result = rates(passer)
        let label = passer.id == starter?.id ? "Current QB1" : "Challenger"
        return PassingProjection(name: passer.name, scouting: "\(label) · staff practice estimate. " + result.protection, netYards: result.yards,
                                 deepRate: result.deep, sackRate: result.sacks, pickRate: result.picks,
                                 scrambleRate: result.scrambleRate, yardsPerScramble: result.yardsPerScramble,
                                 lowYards: result.yards, highYards: result.yards,
                                 insidePressureRate: result.insidePressure, edgePressureRate: result.edgePressure,
                                 secondTargetRate: result.secondThrows, latePressureRate: result.latePressure)
    }
}

private extension Prospect {
    /// A categorical tape impression. Both the text and the model use the same read.
    func quarterbackHabits(observer: Int) -> (style: Tendencies, note: String) {
        var scout = RandomSource(seed: UInt64(id) &* 97_341 &+ UInt64(observer + 1) &* 1_013)
        let error = visits.contains { $0.method == .film } ? 0.10 : 0.21
        func band(_ value: Double) -> Int {
            let observed = value + (scout.unit() - scout.unit()) * error
            return observed < 0.34 ? 0 : observed < 0.66 ? 1 : 2
        }
        let depth = band(athlete.style.vertical), risk = band(athlete.style.risk), patience = band(athlete.style.patience)
        let levels = [0.17, 0.5, 0.83]
        let reads = ["looks short first", "mixes route depths", "hunts downfield"]
        let riskReads = ["avoids tight windows", "takes measured risks", "challenges tight windows"]
        let pocket = ["comes off a read early", "varies his release timing", "waits on a route"]
        return (Tendencies(vertical: levels[depth], risk: levels[risk], patience: levels[patience]),
                "Tape impression · \(reads[depth]), \(riskReads[risk]), \(pocket[patience]).")
    }
}

public extension Career {
    func passingEnvironment(for club: Int) -> PassingEnvironment {
        var result = PassingEnvironment(club: club)
        guard clubs.indices.contains(club) else { return result }
        let team = clubs[club]
        func available(_ position: Position) -> [Athlete] { team.depth(at: position).filter { $0.weeksOut == 0 } }
        let tackles = Array(available(.ot).prefix(2)), receivers = Array(available(.wr).prefix(2))
        result.notes.append("\(team.name) · \(team.plan.offense.rawValue).")
        // Each starter carries the club's overall, as on every GM screen outside stats (#260).
        func names(_ players: [Athlete]) -> String {
            players.isEmpty ? "vacant" : players.map { inlineNameWithOverall($0, observer: club) }.joined(separator: " and ")
        }
        result.notes.append("Starting tackles · \(names(tackles)). Outside receivers · \(names(receivers)).")
        let interior = Array(available(.og).prefix(2)) + Array(available(.c).prefix(1))
        let targets = tackles + interior + receivers
        let current = teamStatistics?[club] ?? [:]
        let currentFilm = targets.contains { (current[$0.id]?.film?.passBlocks ?? 0) + (current[$0.id]?.film?.firstReads ?? 0) > 0 }
        let filmYear = currentFilm ? year : targets.compactMap { filedSeasons(for: $0.id)?.last?.year }.max()
        func film(_ player: Athlete) -> FilmCounts? {
            if currentFilm { return current[player.id]?.film }
            guard let last = filedSeasons(for: player.id)?.last, last.year == filmYear else { return nil }
            if let splits = last.splits { return splits[club]?.film }
            return last.club == club ? last.line.film : nil
        }
        let routes = receivers.compactMap(film)
        let reads = routes.reduce(0) { $0 + $1.firstReads }
        var lines: [String] = []
        for (line, label) in [(tackles, "tackle"), (interior, "interior")] {
            let blocks = line.compactMap(film)
            let sets = blocks.reduce(0) { $0 + $1.passBlocks }
            if sets > 0 { lines.append("pressure allowed on \(blocks.reduce(0) { $0 + $1.pressuresAllowed }) of \(sets) charted \(label) sets") }
        }
        if reads > 0 { lines.append("receivers open on \(routes.reduce(0) { $0 + $1.wonWindow }) of \(reads) first reads") }
        let second = routes.compactMap { $0.assignments?.secondRoutes }
        if !second.isEmpty {
            lines.append("receivers open on \(second.reduce(0) { $0 + $1.openings }) of \(second.reduce(0) { $0 + $1.reads }) reached second reads")
        }
        result.notes.append(lines.isEmpty ? "No club film on these starters' pass sets or first reads yet." :
                                "\(filmYear ?? year) club film · " + lines.joined(separator: " · ") + ".")
        let slots: [(Position, Int)] = [(.ot,2),(.og,2),(.c,1),(.wr,2),(.rb,1),(.te,1)]
        let gaps = slots.compactMap { position, count -> String? in
            let missing = count - available(position).count
            return missing > 0 ? "\(missing) \(position.rawValue)" : nil
        }
        guard gaps.isEmpty else {
            result.notes.append("The staff needs healthy starters at \(gaps.joined(separator: ", ")) to model this offense.")
            return result
        }
        let rivals = clubs.filter { $0.id / 4 == club / 4 && $0.id != club }
        var practice = self
        for id in [club] + rivals.map(\.id) {
            for i in practice.clubs[id].players.indices {
                var player = practice.clubs[id].players[i]
                // Staff estimates of veteran personnel are rounded and carry stable observer error.
                var scout = RandomSource(seed: UInt64(player.id) &* 71_369 &+ UInt64(club + 1) &* 317)
                for key in [\Skills.power, \.speed, \.technique, \.awareness, \.hands, \.stamina] {
                    let observed = player.skills[keyPath: key] + (scout.unit() - scout.unit()) * 8
                    player.skills[keyPath: key] = min(99, max(25, (observed / 5).rounded() * 5))
                }
                for key in [\Tendencies.vertical, \.risk, \.patience] {
                    player.style[keyPath: key] = (player.style[keyPath: key] * 4).rounded() / 4
                }
                practice.clubs[id].players[i] = player
            }
        }
        result.healthyPassers = practice.clubs[club].depth(at: .qb).filter { $0.weeksOut == 0 }
        if result.starter == nil {
            let neutral = Skills(power: 65, speed: 65, technique: 65, awareness: 65, hands: 65, stamina: 65)
            practice.clubs[club].players.append(Athlete(id: -1, name: "Practice passer", position: .qb, age: 25,
                                                         skills: neutral, style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5)))
            result.notes.append("The starting QB job is open. The coach scripted calls for a neutral practice passer.")
        }
        // The six practice games share nothing, so they run side by side and are filed in their usual order (#576).
        var games: [(home: GameClub, away: GameClub, seed: UInt64)] = []
        for rival in rivals {
            let offense = practice.weeklyPlan(for: club, against: rival.id).team
            let defense = practice.weeklyPlan(for: rival.id, against: club).team
            let seed = UInt64(year) &* 1_000_003 &+ UInt64(club * 32 + rival.id)
            games.append((offense, defense, seed))
            games.append((defense, offense, seed ^ 0xd426be171e3f90b5))
        }
        let filed = PracticeFilm(games: games.count)
        DispatchQueue.concurrentPerform(iterations: games.count) { index in
            var calls: [Int: PracticeCall] = [:]
            guard var game = try? FootballGame(home: games[index].home, away: games[index].away, seed: games[index].seed) else { return }
            game.observePass = { id, play, matchup, draw in
                if id == club { calls[play] = PracticeCall(matchup: matchup, seed: draw) }
            }
            let record = game.finish()
            let kept = record.events.filter { $0.offenseID == club && $0.pass != nil }.compactMap { calls[$0.id] }
            filed.lock.withLock { filed.calls[index] = kept }
        }
        for (index, rival) in rivals.enumerated() {
            let before = result.callCount
            result.calls += filed.calls[2 * index] + filed.calls[2 * index + 1]
            if result.callCount > before { result.opponents.append(rival.name) }
        }
        if result.calls.isEmpty { result.notes.append("No division practice calls available with today's rosters.") }
        else {
            let help = result.calls.filter { $0.matchup.holdsOutlet == true }
            result.notes.append("\(result.callCount) practice calls against \(result.opponents.joined(separator: ", ")). The coach kept an extra blocker on \(help.count) calls, giving up the outlet.")
            let groups = Dictionary(grouping: help, by: { $0.matchup.outlet.id })
            if let mostUsed = groups.values.max(by: { ($0.count, $0[0].matchup.outlet.id) < ($1.count, $1[0].matchup.outlet.id) }) {
                let player = mostUsed[0].matchup.outlet
                result.notes.append("\(player.position.rawValue) \(player.name) stayed in most often, on \(mostUsed.count) of those calls.")
            }
        }
        return result
    }
}
