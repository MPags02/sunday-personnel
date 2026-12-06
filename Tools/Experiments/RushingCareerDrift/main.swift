import Foundation

struct SkillTotals: Encodable {
    var count = 0
    var power = 0.0, speed = 0.0, technique = 0.0, awareness = 0.0, stamina = 0.0

    mutating func add(_ skills: Skills, comparedWith prior: Skills? = nil) {
        count += 1
        power += skills.power - (prior?.power ?? 0)
        speed += skills.speed - (prior?.speed ?? 0)
        technique += skills.technique - (prior?.technique ?? 0)
        awareness += skills.awareness - (prior?.awareness ?? 0)
        stamina += skills.stamina - (prior?.stamina ?? 0)
    }
}

struct ContactOutcomes: Encodable {
    var runs = 0, yards = 0, stuffed = 0, ten = 0, twenty = 0
    var chartedDistance = 0, yardsBeforeContact = 0, yardsAfterContact = 0

    mutating func add(_ yards: Int, beforeContact: Int?) {
        runs += 1
        self.yards += yards
        if yards <= 0 { stuffed += 1 }
        if yards >= 10 { ten += 1 }
        if yards >= 20 { twenty += 1 }
        if let beforeContact {
            chartedDistance += 1
            yardsBeforeContact += beforeContact
            yardsAfterContact += yards - beforeContact
        }
    }
}

struct RushTotals: Encodable {
    var runs = 0, yards = 0, stuffed = 0, ten = 0, twenty = 0, carryContact = 0
    var contactBeforeLine = 0, yardsBeforeContact = 0, yardsAfterContact = 0
    var byFirstContact: [String: ContactOutcomes] = [:]

    mutating func add(_ play: PlayEvent) {
        runs += 1
        yards += play.yards
        if play.yards <= 0 { stuffed += 1 }
        if play.yards >= 10 { ten += 1 }
        if play.yards >= 20 { twenty += 1 }
        let contact = play.firstRunContact
        let outcome = contact.map { $0.escaped ? "escaped" : "held" } ?? "uncharted"
        byFirstContact[outcome, default: ContactOutcomes()].add(play.yards, beforeContact: contact?.yardsFromLine)
        if let before = contact?.yardsFromLine {
            carryContact += 1
            if before <= 0 { contactBeforeLine += 1 }
            yardsBeforeContact += before
            yardsAfterContact += play.yards - before
        }
    }
}

struct ScheduledResult: Encodable {
    let fixture, week, home, away, homePoints, awayPoints: Int
}

struct BackfieldAgeTotals: Encodable {
    var active = 0, starters = 0, atLeast85 = 0
    var openingSpeed = 0.0
    var carries = 0, yards = 0, ten = 0, stuffed = 0
}

struct SeasonReport: Encodable {
    var games = 0
    var results: [ScheduledResult] = []
    var backfieldByAge: [Int: BackfieldAgeTotals] = [:]
    var passAttempts = 0, sacksTaken = 0, chartedDropbacks = 0
    var passSkills = [String: SkillTotals]()
    var rushing = [String: RushTotals]()
    var actualSkills = [String: SkillTotals]()
    var opening = [String: SkillTotals]()
    var end = [String: SkillTotals]()
    var seasonGrowth = [String: SkillTotals]()
    var offseasonGrowth = [String: SkillTotals]()
    var arrivals = [String: SkillTotals]()
    var newDraftClass = [String: SkillTotals]()
    var departed = [String: SkillTotals]()
}

enum RushingCareerAudit {
    static var report = SeasonReport()
    static var origin = Set<Int>()
    static var drafted = Set<Int>()
    static var undrafted = Set<Int>()

    static func group(_ position: Position) -> String? {
        switch position {
        case .qb, .rb, .ot, .og, .c, .edge, .dt, .lb: return position.rawValue
        default: return nil
        }
    }

    static func cohort(_ player: Athlete) -> String {
        if origin.contains(player.id) { return "opening roster" }
        if drafted.contains(player.id) { return "later draft" }
        if undrafted.contains(player.id) { return "undrafted rookie pool" }
        return "other arrival"
    }

    static func skillSample(_ player: Athlete, in group: String) {
        report.actualSkills[group, default: .init()].add(player.skills)
        report.actualSkills["\(group) · \(cohort(player))", default: .init()].add(player.skills)
    }

    static func openingBackfield(_ clubs: [GameClub]) {
        for club in clubs {
            let starter = club.depth(at: .rb).first?.id
            for back in club.players where back.position == .rb {
                var age = report.backfieldByAge[back.age, default: .init()]
                age.active += 1
                age.openingSpeed += back.skills.speed
                if back.id == starter { age.starters += 1 }
                if back.grade >= 85 { age.atLeast85 += 1 }
                report.backfieldByAge[back.age] = age
            }
        }
    }

    static func record(_ game: GameRecord, home: GameClub, away: GameClub) {
        guard case let .scheduled(_, week, fixture)? = game.playedFixture else {
            preconditionFailure("The observer requires a scheduled regular-season game")
        }
        report.results.append(ScheduledResult(fixture: fixture, week: week, home: game.homeID, away: game.awayID,
                                              homePoints: game.homePoints, awayPoints: game.awayPoints))
        report.games += 1
        for line in game.players.values {
            report.passAttempts += line.attempts
            report.sacksTaken += line.sacksTaken
        }
        let athletes = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        for play in game.events {
            if let evidence = play.pass {
                recordDropback(play, evidence: evidence, athletes: athletes)
            }
            guard let type = play.rushingType, type != .scramble, type != .kneel else { continue }
            report.rushing["All designed runs", default: .init()].add(play)
            report.rushing[type.rawValue, default: .init()].add(play)
            if let concept = play.handoffConcept {
                report.rushing[concept.rawValue, default: .init()].add(play)
            }
            if let id = play.carrierID, let runner = athletes[id] {
                skillSample(runner, in: "carrier \(runner.position.rawValue)")
                report.rushing["Carrier · \(cohort(runner))", default: .init()].add(play)
                if runner.position == .rb {
                    var age = report.backfieldByAge[runner.age, default: .init()]
                    age.carries += 1
                    age.yards += play.yards
                    if play.yards >= 10 { age.ten += 1 }
                    if play.yards <= 0 { age.stuffed += 1 }
                    report.backfieldByAge[runner.age] = age
                }
            }
            for id in play.offensiveUnit.dropFirst(2).prefix(5) {
                if let lineman = athletes[id] { skillSample(lineman, in: "blocking OL") }
            }
            for id in play.defensiveUnit.prefix(7) {
                guard let player = athletes[id], [.edge, .dt, .lb].contains(player.position) else { continue }
                skillSample(player, in: "run defense \(player.position.rawValue)")
            }
        }
    }

    static func recordDropback(_ play: PlayEvent, evidence: PassEvidence, athletes: [Int: Athlete]) {
        report.chartedDropbacks += 1
        if let id = play.passerID, let player = athletes[id] {
            report.passSkills["passer", default: .init()].add(player.skills)
        }
        for id in play.offensiveUnit.dropFirst(2).prefix(5) {
            if let player = athletes[id] {
                report.passSkills["protection \(player.position.rawValue)", default: .init()].add(player.skills)
            }
        }
        let trackedRushers = [play.rusherID, evidence.otherRush?.rusherID, evidence.oppositeEdge?.rusherID,
                              evidence.oppositeInterior?.rusherID]
        var counted = Set<Int>()
        for id in trackedRushers.compactMap({ $0 }) where counted.insert(id).inserted {
            if let player = athletes[id] {
                report.passSkills["rush \(player.position.rawValue)", default: .init()].add(player.skills)
            }
        }
    }

    static func roster(_ clubs: [GameClub]) -> [String: SkillTotals] {
        var result = [String: SkillTotals]()
        for club in clubs {
            for position in Position.allCases {
                guard let role = group(position) else { continue }
                let depth = club.depth(at: position)
                let starters = position.startingJobs(in: club.plan)
                for (rank, player) in depth.enumerated() {
                    result[role, default: .init()].add(player.skills)
                    result["\(role) · \(cohort(player))", default: .init()].add(player.skills)
                    if rank < starters {
                        result["starting \(role)", default: .init()].add(player.skills)
                        result["starting \(role) · \(cohort(player))", default: .init()].add(player.skills)
                    }
                }
            }
        }
        return result
    }

    static func changes(from before: [Int: Athlete], to after: [Int: Athlete])
        -> (growth: [String: SkillTotals], arrivals: [String: SkillTotals], departed: [String: SkillTotals]) {
        var growth = [String: SkillTotals](), arrivals = [String: SkillTotals](), departed = [String: SkillTotals]()
        for id in after.keys.sorted() {
            guard let player = after[id], let role = group(player.position) else { continue }
            if let original = before[id], original.position == player.position {
                growth[role, default: .init()].add(player.skills, comparedWith: original.skills)
                let age = original.age < 25 ? "under 25" : (original.age < 30 ? "25–29" : "30 plus")
                growth["\(role) · \(age)", default: .init()].add(player.skills, comparedWith: original.skills)
            } else {
                arrivals[role, default: .init()].add(player.skills)
                arrivals["\(role) · \(cohort(player))", default: .init()].add(player.skills)
            }
        }
        for id in before.keys.sorted() {
            guard let player = before[id], let role = group(player.position), after[id]?.position != player.position else { continue }
            departed[role, default: .init()].add(player.skills)
        }
        return (growth, arrivals, departed)
    }
}

func rosterByID(_ career: Career) -> [Int: Athlete] {
    Dictionary(uniqueKeysWithValues: career.clubs.flatMap(\.players).map { ($0.id, $0) })
}

struct RecordedSeason: Encodable {
    let seed: UInt64
    let season: Int
    let report: SeasonReport
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    var career = Career(seed: seed)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    RushingCareerAudit.origin = Set(rosterByID(career).keys)
    RushingCareerAudit.drafted = []
    RushingCareerAudit.undrafted = []
    for season in 1...6 {
        let before = rosterByID(career)
        RushingCareerAudit.report = SeasonReport()
        RushingCareerAudit.report.opening = RushingCareerAudit.roster(career.clubs)
        RushingCareerAudit.openingBackfield(career.clubs)
        for _ in 1...22 { try career.advanceWeek() }
        precondition(career.history.count == season && RushingCareerAudit.report.games == 272)
        let after = rosterByID(career)
        RushingCareerAudit.report.end = RushingCareerAudit.roster(career.clubs)
        RushingCareerAudit.report.seasonGrowth = RushingCareerAudit.changes(from: before, to: after).growth
        if season < 6 {
            try career.openRetention()
            let retained = rosterByID(career)
            RushingCareerAudit.report.offseasonGrowth = RushingCareerAudit.changes(from: after, to: retained).growth
            try career.openFreeAgency()
            try career.resolveMarketRound()
            try career.beginDraft()
            while career.market?.phase == .draft {
                guard let board = career.draft, let player = board.board.filter({ $0.teamID == nil }).max(by: {
                    $0.report(observer: user).high < $1.report(observer: user).high
                }) else { fatalError("The user has a draft pick with no eligible player") }
                try career.chooseProspect(player.id)
            }
            let selected = career.draft?.selected ?? []
            precondition(!selected.isEmpty)
            for prospect in selected {
                guard let role = RushingCareerAudit.group(prospect.athlete.position) else { continue }
                RushingCareerAudit.report.newDraftClass[role, default: .init()].add(prospect.athlete.skills)
                if let slot = prospect.draftSlot, slot <= 96 {
                    RushingCareerAudit.report.newDraftClass["\(role) · first three rounds", default: .init()]
                        .add(prospect.athlete.skills)
                }
            }
            try career.completeCampRoster(for: user)
            try career.startNextSeason()
            let archive = career.draftArchive ?? [:]
            precondition(selected.allSatisfy { archive[$0.id]?.draftSlot != nil })
            for entry in archive.values {
                if entry.draftSlot != nil {
                    RushingCareerAudit.drafted.insert(entry.athlete.id)
                } else {
                    RushingCareerAudit.undrafted.insert(entry.athlete.id)
                }
            }
            let turnover = RushingCareerAudit.changes(from: retained, to: rosterByID(career))
            RushingCareerAudit.report.arrivals = turnover.arrivals
            RushingCareerAudit.report.departed = turnover.departed
        }
        let record = RecordedSeason(seed: seed, season: season, report: RushingCareerAudit.report)
        let backs = record.report.backfieldByAge.values
        precondition(record.report.results.count == record.report.games)
        precondition(backs.map(\.active).reduce(0, +) == record.report.opening["RB"]?.count)
        precondition(backs.map(\.carries).reduce(0, +) == record.report.actualSkills["carrier RB"]?.count)
        for run in record.report.rushing.values {
            let outcomes = run.byFirstContact.values
            precondition(outcomes.map(\.runs).reduce(0, +) == run.runs)
            precondition(outcomes.map(\.yards).reduce(0, +) == run.yards)
            precondition(outcomes.map(\.chartedDistance).reduce(0, +) == run.carryContact)
            precondition(outcomes.map(\.yardsAfterContact).reduce(0, +) == run.yardsAfterContact)
            precondition(outcomes.map(\.ten).reduce(0, +) == run.ten)
            precondition(outcomes.map(\.twenty).reduce(0, +) == run.twenty)
        }
        print(String(decoding: try encoder.encode(record), as: UTF8.self))
        for label in ["All designed runs", RushingType.handoff.rawValue] {
            guard let run = record.report.rushing[label] else { continue }
            fputs("season=\(season) seed=\(seed) \(label) runs=\(run.runs) yards=\(run.yards) stuffed=\(run.stuffed) ten=\(run.ten) twenty=\(run.twenty)\n", stderr)
        }
        for label in ["carrier RB", "blocking OL", "run defense LB", "run defense DT", "run defense EDGE"] {
            guard let skills = record.report.actualSkills[label] else { continue }
            fputs("season=\(season) seed=\(seed) \(label) samples=\(skills.count) speed=\(skills.speed) technique=\(skills.technique) awareness=\(skills.awareness)\n", stderr)
        }
    }
}
