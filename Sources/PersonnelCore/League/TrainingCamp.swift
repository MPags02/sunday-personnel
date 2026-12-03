import Foundation

/// The part of a player's yearly change that shows up in training camp (#267).
///
/// When the offseason opens a player's year is computed as before, then split: the growth his season's work
/// earned (snaps, role film, coaching, mentor, scheme fit) applies at once, while the rest waits for camp.
/// What waits is his offseason preparation (how far his yearly preparation roll took him above or below an
/// ordinary offseason) and the physical side of aging. Camp adds it back, so the year's total is unchanged.
struct CampWork: Codable, Equatable {
    /// The season the camp prepares for.
    let year: Int
    var change: Skills
    /// The yearly preparation roll that set how his offseason went.
    let preparation: Double

    static let physicalSkills: [PersonnelSkill] = [.speed, .power, .stamina]
    static let ordinaryPreparation = 0.5

    /// Split a year of development into the season's work, applied now, and camp work, applied later.
    /// `work` trains the player with the given preparation override and physical aging switch.
    /// The full year always draws from `random`, so the shared draws are unchanged.
    static func deferring(_ player: inout Athlete, year: Int, random: inout RandomSource,
                          work: (inout Athlete, Double?, Bool, inout RandomSource) -> Void) -> CampWork {
        var seasonOnly = player, seasonDraws = random, peek = random
        let preparation = peek.unit()
        work(&seasonOnly, ordinaryPreparation, false, &seasonDraws)
        work(&player, nil, true, &random)
        let full = player.skills
        var change = Skills.zero
        for skill in PersonnelSkill.allSkills {
            let now = min(99, max(0, seasonOnly.skills[keyPath: skill.key]))
            player.skills[keyPath: skill.key] = now
            change[keyPath: skill.key] = full[keyPath: skill.key] - now
        }
        return CampWork(year: year, change: change, preparation: preparation)
    }
}

extension Skills {
    static let zero = Skills(power: 0, speed: 0, technique: 0, awareness: 0, hands: 0, stamina: 0)
}

extension PersonnelSkill {
    static let allSkills: [PersonnelSkill] = [.power, .speed, .technique, .awareness, .hands, .stamina]
}

/// One player's training camp, as the GM's club sees it.
public struct CampChange: Codable, Equatable, Identifiable {
    public let playerID: Int
    public let name: String
    public let position: Position
    public let age: Int
    /// Overall before and after camp. For the GM's own players these are true ratings (#237, #239);
    /// for other clubs' players they are his staff's read.
    public let before, after: Int
    public let reason: String
    public let rookie: Bool
    public var id: Int { playerID }
    public var change: Int { after - before }
}

public struct CampReport: Codable, Equatable {
    public let year: Int
    public let club: Int
    /// The GM's own players, by size of change.
    public var players: [CampChange]
    /// Notable camp stories from other clubs, as the GM's staff read them.
    public var aroundTheLeague: [CampChange]

    /// Players whose overall moved by at least `points` either way.
    public func movers(atLeast points: Int) -> [CampChange] { players.filter { abs($0.change) >= points } }
}

enum CampStory {
    /// A plain reason for a player's camp change, drawn from the parts that made it.
    static func reason(for player: Athlete, change: Skills, preparation: Double?, rookie: Bool) -> String {
        let names = Dictionary(uniqueKeysWithValues: PersonnelSkill.report(at: player.position))
        let ranked = PersonnelSkill.report(at: player.position).map { ($0.0, change[keyPath: $0.0.key]) }
        let best = ranked.max { $0.1 < $1.1 }, worst = ranked.min { $0.1 < $1.1 }
        let overall = change.grade(at: player.position)
        func named(_ skill: PersonnelSkill?) -> String { skill.flatMap { names[$0]?.lowercased() } ?? "his game" }
        if rookie {
            if overall >= 0.5 { return "Rookie picked up the pro game quickly, sharper \(named(best?.0))" }
            if overall <= -0.5 { return "Rookie adjusting to the speed of the pro game" }
            return "Rookie held his own in his first camp"
        }
        let onset = Aging.profile(player.position).onset
        let physical = CampWork.physicalSkills.reduce(0) { $0 + change[keyPath: $1.key] }
        let lostAStep = player.age >= onset && physical <= -1.0
        let prepared = preparation ?? CampWork.ordinaryPreparation
        if lostAStep {
            if prepared >= 0.7 { return "Strong offseason, but lost a step at \(player.age)" }
            return "Lost a step at \(player.age)"
        }
        if overall >= 0.5, let best, best.1 > 0 { return "Strong offseason, added \(named(best.0))" }
        if overall <= -0.5, let worst, worst.1 < 0 {
            if worst.0 == .stamina { return "Reported to camp out of shape" }
            return "Light offseason, \(named(worst.0)) slipped"
        }
        return "Ordinary offseason"
    }

    /// A first camp for a drafted or undrafted rookie, from his own seeded stream. Most rookies look like
    /// the player they were drafted as; a few surprise in either direction. His ceiling still caps him.
    static func rookieChange(for player: Athlete, leagueSeed: UInt64, year: Int) -> Skills {
        var stream = RandomSource(seed: leagueSeed ^ (UInt64(year) &* 0xd1b54a32d192ed03) ^ (UInt64(player.id) &* 0x8cb92ba72f3d8dd7))
        let swing = stream.unit() * 2 - 1
        let size = abs(swing) * abs(swing) * (swing < 0 ? -1 : 1)
        var change = Skills.zero
        for skill in PersonnelSkill.allSkills {
            let weight = [.technique, .awareness].contains(skill) ? 3.0 : 1.2
            let wobble = stream.unit() * 0.6 - 0.3
            change[keyPath: skill.key] = size * weight + wobble
        }
        return change
    }
}

extension Career {
    /// The training camp step after the draft and before preseason games and cutdown (#267).
    /// Players add the offseason work held back when the offseason opened; rookies take a first camp step.
    /// Runs once a year. Older saves have no held-back work, since their full year already applied.
    mutating func runTrainingCamp() {
        let campYear = year + 1
        guard campReport?.year != campYear else { return }
        let pending = campWork ?? [:]
        let rookies = Set((draft?.year == campYear ? draft?.board.map(\.id) : nil) ?? [])
        let seed = leagueSeed
        let observer = userClub
        var readsBefore: [Int: Int] = [:]
        if let observer {
            for club in clubs.indices where club != observer {
                for player in clubs[club].players { readsBefore[player.id] = staffGrade(of: player, for: observer) }
            }
        }
        var own: [CampChange] = []
        func step(_ player: inout Athlete, club: Int?) {
            let change: Skills, preparation: Double?
            let rookie = rookies.contains(player.id)
            if let work = pending[player.id], work.year == campYear {
                change = work.change
                preparation = work.preparation
            } else if rookie {
                change = CampStory.rookieChange(for: player, leagueSeed: seed, year: campYear)
                preparation = nil
            } else {
                return
            }
            let before = player.grade
            for skill in PersonnelSkill.allSkills {
                let current = player.skills[keyPath: skill.key]
                var next = current + change[keyPath: skill.key]
                // Held-back work restores the year the offseason computed. A rookie's camp cannot pass his ceiling.
                if rookie, pending[player.id] == nil, let top = player.ceiling?[keyPath: skill.key] {
                    next = min(next, max(top, current))
                }
                player.skills[keyPath: skill.key] = min(99, max(0, next))
            }
            guard let club, club == observer else { return }
            own.append(CampChange(playerID: player.id, name: player.name, position: player.position, age: player.age,
                                  before: before, after: player.grade,
                                  reason: CampStory.reason(for: player, change: change, preparation: preparation, rookie: rookie),
                                  rookie: rookie))
        }
        for club in clubs.indices {
            for index in clubs[club].players.indices { step(&clubs[club].players[index], club: club) }
        }
        if var m = market {
            for index in m.freeAgents.indices { step(&m.freeAgents[index], club: nil) }
            if var lists = m.reserves {
                for club in lists.practice.keys.sorted() {
                    for index in lists.practice[club]!.indices { step(&lists.practice[club]![index], club: club) }
                }
                for club in lists.injured.keys.sorted() {
                    for index in lists.injured[club]!.indices { step(&lists.injured[club]![index], club: club) }
                }
                for index in lists.waivers.indices { step(&lists.waivers[index].athlete, club: nil) }
                m.reserves = lists
            }
            market = m
        }
        campWork = nil
        guard let observer else { campReport = nil; return }
        var around: [CampChange] = []
        for club in clubs.indices where club != observer {
            for player in clubs[club].players {
                guard let before = readsBefore[player.id] else { continue }
                let after = staffGrade(of: player, for: observer)
                guard abs(after - before) >= 3 else { continue }
                let onset = Aging.profile(player.position).onset
                let reason: String
                if rookies.contains(player.id) {
                    reason = after > before ? "\(clubs[club].name) rookie impressed in camp" : "\(clubs[club].name) rookie struggled in camp"
                } else if after < before {
                    reason = player.age >= onset ? "\(clubs[club].name) camp reports: looked a step slower" : "\(clubs[club].name) camp reports: a slow start"
                } else {
                    reason = "\(clubs[club].name) camp reports: strong offseason"
                }
                around.append(CampChange(playerID: player.id, name: player.name, position: player.position, age: player.age,
                                         before: before, after: after, reason: reason, rookie: rookies.contains(player.id)))
            }
        }
        func order(_ a: CampChange, _ b: CampChange) -> Bool {
            abs(a.change) != abs(b.change) ? abs(a.change) > abs(b.change) : a.change != b.change ? a.change > b.change : a.playerID < b.playerID
        }
        campReport = CampReport(year: campYear, club: observer, players: own.sorted(by: order),
                                aroundTheLeague: Array(around.sorted(by: order).prefix(12)))
    }
}
