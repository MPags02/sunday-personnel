import Foundation

struct Read: Encodable {
    let current, low, high, calibratedLow, calibratedHigh: Int
    let ageOnly, depthAndWork, depthWithoutMaintenance: Double
}

struct SeasonForecast: Encodable {
    let year, proYear, age, club: Int
    let position: String
    let depth: Int
    let starting: Bool
    let previousWork: Double?
    let teaching, ceiling: Double
    let own, independent: Read
}

struct Grade: Encodable {
    let year, age, overall: Int
    let stage: String
    let rostered: Bool
}

struct Trace: Encodable {
    let id, drafted, slot: Int
    var forecasts: [SeasonForecast] = []
    var grades: [Grade] = []
}

struct League: Encodable {
    let seed: UInt64
    let completedSeasons: Int
    let draftClasses: [Int: Int]
    let players: [Trace]
}

// Estimate game work before a season starts. The depth chart and last season's play
// are known at the forecast date. The final club and later participation are outcomes.
func workload(_ position: Position, snaps: Int) -> Double {
    min(1, Double(snaps) / ([.k, .p].contains(position) ? 100 : 600))
}

func estimatedRoom(_ game: Career, player: Athlete, current: Int, owner: Int, seasons: Int) -> Double {
    let top = game.hiddenCeiling(of: player)
    #if COACHING_REACH
    let reachable = DevelopmentReach.applies(to: player) ? DevelopmentReach.ordinaryReach(top, position: player.position) : top
    #else
    let reachable = top
    #endif
    let available = max(0, reachable.grade(at: player.position) - player.skills.grade(at: player.position))
    let typical = 0.9 * PlayerCeiling.typicalRoom(age: player.age, position: player.position)
        * PlayerCeiling.positionRoomFactor(player.position)
    #if COACHING_REACH
    let average = typical * PlayerCeiling.headroom(Double(current))
    #else
    let average = typical
    #endif
    let trust = 0.5 + 0.4 * min(1, Double(seasons) / 4)
    let teachingRead = game.proScoutQuality(for: player.position, club: owner)
    let margin = max(1.5, (5.0 + Double(65 - teachingRead) * 0.10) / (1 + Double(seasons) * 0.5))
    var draw = RandomSource(seed: UInt64(bitPattern: Int64(player.id)) &* 0x6a09_e667_f3bc_c909
                            &+ UInt64(bitPattern: Int64(owner + 2)) &* 0xbb67_ae85_84ca_a73b)
    return max(0, average + trust * (available - average) + (draw.unit() * 2 - 1) * margin)
}

func realizedGrowth(age: Int, position: Position, estimatedRoom: Double, work: Double,
                    teaching: Double, maintenance: Bool) -> Double {
    let decline = PlayerCeiling.declineAge(position)
    guard age < decline else { return 0 }
    var gain = 0.0, best = 0.0, reachable = estimatedRoom
    for nextAge in (age + 1)...decline {
        let loss = Aging.expectedLoss(age: nextAge, position: position)
        reachable -= loss
        let room = max(0, reachable - gain)
        let rate = DevelopmentWork.growthRate(age: nextAge, position: position, workload: work, teaching: teaching,
                                              preparation: CampWork.ordinaryPreparation, practiceAccess: 1,
                                              shareAway: 0, mentor: 0)
        let practice = maintenance ? (0.45 + work * 0.65) * teaching : 0
        gain += min(room, room * rate + practice) - loss
        best = max(best, gain)
    }
    return best
}

func observe(_ career: Career, stage: String, traces: inout [Int: Trace], forecasts: Bool = false) {
    var seen = Set<Int>()
    for club in career.clubs {
        let staff = career.staffMember(.development, club: club.id)
        let observer = career.clubs.first { $0.id != club.id && $0.id / 4 == club.id / 4 }?.id
            ?? career.clubs.first { $0.id != club.id }!.id
        for player in club.players where traces[player.id] != nil {
            precondition(seen.insert(player.id).inserted, "A drafted player can have one active club")
            guard var trace = traces[player.id] else { continue }
            trace.grades.append(Grade(year: career.year, age: player.age, overall: player.grade, stage: stage, rostered: true))
            if forecasts {
                let depth = club.depth(at: player.position).firstIndex { $0.id == player.id } ?? club.players.count
                let starting = depth < player.position.startingJobs(in: club.plan)
                let recent = career.priorSeasons(player.id).last { $0.year < career.year }
                let recentWork = recent.map { workload(player.position, snaps: $0.line.positionSnaps(at: player.position)) }
                let defaultWork = starting ? 0.76 : 0.23
                let gameWork = recentWork.map { 0.55 * $0 + 0.45 * defaultWork } ?? defaultWork
                let teaching = Double((staff?.teaching ?? 65) + (staff?.specialty == player.position ? 7 : 0)) / 65
                let prior = career.priorSeasons(player.id).count
                func read(for clubID: Int, current: Int, seasons: Int) -> Read {
                    let previous = career.potentialRead(of: player, current: current, seasons: seasons, observer: clubID,
                                                       quality: career.proScoutQuality(for: player.position, club: clubID))
                    let forecast = career.potentialRead(of: player, observer: clubID)
                    let room = estimatedRoom(career, player: player, current: current, owner: clubID, seasons: seasons)
                    func peak(work: Double, teacher: Double, maintenance: Bool) -> Double {
                        return min(99, Double(current) + realizedGrowth(age: player.age, position: player.position,
                            estimatedRoom: room, work: work, teaching: teacher, maintenance: maintenance))
                    }
                    return Read(current: current, low: previous.low, high: previous.high,
                                calibratedLow: forecast.low, calibratedHigh: forecast.high,
                                ageOnly: peak(work: 0.48, teacher: 1, maintenance: true),
                                depthAndWork: peak(work: gameWork, teacher: teaching, maintenance: true),
                                depthWithoutMaintenance: peak(work: gameWork, teacher: teaching, maintenance: false))
                }
                trace.forecasts.append(SeasonForecast(year: career.year, proYear: career.year - trace.drafted + 1,
                    age: player.age, club: club.id, position: player.position.rawValue, depth: depth + 1, starting: starting,
                    previousWork: recentWork, teaching: teaching, ceiling: career.hiddenCeiling(of: player).grade(at: player.position),
                    own: read(for: club.id, current: player.grade, seasons: prior + 1),
                    independent: read(for: observer, current: career.staffGrade(of: player, for: observer), seasons: prior)))
            }
            traces[player.id] = trace
        }
    }
    let inactive = (career.market?.freeAgents ?? []) + (career.market?.reserves?.practice.values.flatMap { $0 } ?? [])
    for player in inactive where traces[player.id] != nil && seen.insert(player.id).inserted {
        traces[player.id]?.grades.append(Grade(year: career.year, age: player.age, overall: player.grade,
                                               stage: stage, rostered: false))
    }
}

let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
let identifier = UUID(uuidString: "00000000-0000-4000-8000-000000000425")!
let seasons = 8
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    var career = Career(seed: seed, id: identifier)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    var traces: [Int: Trace] = [:]
    var draftClasses: [Int: Int] = [:]
    for season in 1...seasons {
        observe(career, stage: "opening", traces: &traces, forecasts: true)
        while !career.seasonEnded { try career.advanceWeek() }
        observe(career, stage: "seasonEnd", traces: &traces)
        precondition(career.history.count == season)
        if season == seasons { break }
        try career.openRetention()
        observe(career, stage: "afterDevelopment", traces: &traces)
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let prospect = career.draft?.board.filter({ $0.teamID == nil }).max(by: {
                $0.report(observer: user).high < $1.report(observer: user).high
            }) else { fatalError("The GM needs an available prospect") }
            try career.chooseProspect(prospect.id)
        }
        guard let draft = career.draft else { fatalError("The class must be available before camp") }
        precondition(!draft.selected.isEmpty)
        draftClasses[draft.year] = draft.selected.count
        for pick in draft.selected {
            guard let slot = pick.draftSlot else { continue }
            precondition(traces[pick.id] == nil, "Each player is drafted once")
            traces[pick.id] = Trace(id: pick.id, drafted: draft.year, slot: slot)
        }
        try career.completeCampRoster(for: user)
        try career.startNextSeason()
    }
    precondition(traces.count == draftClasses.values.reduce(0, +), "Every filed draft selection has a trace")
    let report = League(seed: seed, completedSeasons: career.history.count, draftClasses: draftClasses,
                        players: traces.values.sorted { $0.id < $1.id })
    print(String(decoding: try encoder.encode(report), as: UTF8.self))
    struct Totals {
        var count = 0
        var inside = 0
        var below = 0
        var above = 0
        var absoluteError = 0.0
        var width = 0

        mutating func record(peak: Int, low: Int, high: Int) {
            count += 1
            if peak < low { below += 1 }
            else if peak > high { above += 1 }
            else { inside += 1 }
            absoluteError += abs(Double(low + high) / 2 - Double(peak))
            width += high - low
        }

        func write(seed: UInt64, observer: String, version: String) {
            fputs("seed=\(seed) \(observer) \(version) n=\(count) inside=\(inside) below=\(below) above=\(above) absolute_error=\(absoluteError) width=\(width)\n", stderr)
        }
    }

    let observers: [(label: String, read: KeyPath<SeasonForecast, Read>)] = [
        ("own", \.own), ("independent", \.independent)
    ]
    for (label, key) in observers {
        var legacy = Totals()
        var calibrated = Totals()
        for trace in report.players {
            let rostered = trace.grades.filter(\.rostered)
            guard rostered.contains(where: { $0.age >= 27 }) else { continue }
            for forecast in trace.forecasts where forecast.proYear == 1 {
                guard let peak = rostered.filter({ $0.year >= forecast.year }).map(\.overall).max() else { continue }
                let read = forecast[keyPath: key]
                legacy.record(peak: peak, low: read.low, high: read.high)
                calibrated.record(peak: peak, low: read.calibratedLow, high: read.calibratedHigh)
            }
        }
        precondition(legacy.count > 0 && legacy.count == calibrated.count)
        legacy.write(seed: seed, observer: label, version: "legacy")
        calibrated.write(seed: seed, observer: label, version: "calibrated")
    }
}
