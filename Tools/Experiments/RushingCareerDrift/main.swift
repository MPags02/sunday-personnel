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

struct RushTotals: Encodable {
    var runs = 0, yards = 0, stuffed = 0, ten = 0, twenty = 0, carryContact = 0
    var contactBeforeLine = 0, yardsBeforeContact = 0, yardsAfterContact = 0

    mutating func add(_ play: PlayEvent) {
        runs += 1
        yards += play.yards
        if play.yards <= 0 { stuffed += 1 }
        if play.yards >= 10 { ten += 1 }
        if play.yards >= 20 { twenty += 1 }
        if let before = play.firstRunContact?.yardsFromLine {
            carryContact += 1
            if before <= 0 { contactBeforeLine += 1 }
            yardsBeforeContact += before
            yardsAfterContact += play.yards - before
        }
    }
}

struct SeasonReport: Encodable {
    var games = 0
    var rushing = [String: RushTotals]()
    var actualSkills = [String: SkillTotals]()
    var opening = [String: SkillTotals]()
    var end = [String: SkillTotals]()
    var seasonGrowth = [String: SkillTotals]()
    var offseasonGrowth = [String: SkillTotals]()
    var arrivals = [String: SkillTotals]()
    var newDraftClass = [String: SkillTotals]()
    var departed = [String: SkillTotals]()
    var starterTransitions = [String: SkillTotals]()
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

    static func record(_ game: GameRecord, home: GameClub, away: GameClub) {
        report.games += 1
        let athletes = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        for play in game.events {
            guard let type = play.rushingType, type != .scramble, type != .kneel else { continue }
            report.rushing["All designed runs", default: .init()].add(play)
            report.rushing[type.rawValue, default: .init()].add(play)
            if let concept = play.handoffConcept {
                report.rushing[concept.rawValue, default: .init()].add(play)
            }
            if let id = play.carrierID, let runner = athletes[id] {
                skillSample(runner, in: "carrier \(runner.position.rawValue)")
                report.rushing["Carrier · \(cohort(runner))", default: .init()].add(play)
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

    static func starters(on clubs: [GameClub]) -> [Athlete] {
        clubs.flatMap { club in
            Position.allCases.flatMap { position in
                Array(club.depth(at: position).prefix(position.startingJobs(in: club.plan)))
            }
        }
    }

    static func recordStarterTransitions(previous: [Athlete], next: [Athlete], before: [Int: Athlete],
                                         after: [Int: Athlete], retained: [Int: Athlete]) {
        let previousIDs = Set(previous.map(\.id))
        let nextIDs = Set(next.map(\.id))
        for player in previous where !nextIDs.contains(player.id) {
            guard let role = group(player.position) else { continue }
            report.starterTransitions["\(role) · left starting depth", default: .init()].add(player.skills)
        }
        for player in next {
            guard let role = group(player.position) else { continue }
            guard let original = before[player.id], original.position == player.position else {
                report.starterTransitions["\(role) · new to starting depth · \(cohort(player))", default: .init()].add(player.skills)
                continue
            }
            let path = previousIDs.contains(player.id) ? "retained starter" : "promoted from depth"
            let key = "\(role) · \(path)"
            report.starterTransitions["\(key) · previous opening", default: .init()].add(original.skills)
            report.starterTransitions["\(key) · next opening", default: .init()].add(player.skills)
            if let finish = after[player.id], let spring = retained[player.id],
               finish.position == player.position, spring.position == player.position {
                report.starterTransitions["\(key) · regular season change", default: .init()].add(finish.skills, comparedWith: original.skills)
                report.starterTransitions["\(key) · retention change", default: .init()].add(spring.skills, comparedWith: finish.skills)
                report.starterTransitions["\(key) · spring and camp change", default: .init()].add(player.skills, comparedWith: spring.skills)
            }
        }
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
        let priorStarters = RushingCareerAudit.starters(on: career.clubs)
        RushingCareerAudit.report = SeasonReport()
        RushingCareerAudit.report.opening = RushingCareerAudit.roster(career.clubs)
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
            let newStarters = RushingCareerAudit.starters(on: career.clubs)
            RushingCareerAudit.recordStarterTransitions(previous: priorStarters, next: newStarters,
                                                         before: before, after: after, retained: retained)
            let turnover = RushingCareerAudit.changes(from: retained, to: rosterByID(career))
            RushingCareerAudit.report.arrivals = turnover.arrivals
            RushingCareerAudit.report.departed = turnover.departed
        }
        let record = RecordedSeason(seed: seed, season: season, report: RushingCareerAudit.report)
        print(String(decoding: try encoder.encode(record), as: UTF8.self))
    }
}
