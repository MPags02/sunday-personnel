import Foundation
@testable import PersonnelCore

struct Opening: Decodable {
    let seed: UInt64
    let interview: Int
    let club: String
}

struct Witness: Codable {
    let week, play, down, toGo: Int
    let otherEnd, selected, reserve: String
    let selectedDepth, reserveDepth: Int
    let blockGain, receivingCost: Double
}

struct Counts: Codable {
    var snaps = 0, healthyThird = 0, keptStarter = 0, strongerReserve = 0
    var smallReceivingCost = 0, largerReceivingCost = 0
    var extraProtection = 0, chosenEndActuallyProtected = 0
}

struct Season: Codable {
    let seed: UInt64, interview: Int, club: String
    var games = 0, categories = [String: Counts]()
    var bestExamples = [Witness]()
}

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let openings = try JSONDecoder().decode([Opening].self, from: Data(contentsOf: source))
let jobs = PlayerRole.options(at: .te)
let block = jobs.first { $0.name == "In-line blocker" }!
let receive = jobs.first { $0.name == "Receiving tight end" }!
var results = [Season]()

for opening in openings {
    var career = Career(seed: opening.seed)
    let club = career.openings[opening.interview - 1]
    try career.acceptJob(club)
    precondition(career.clubs[club].name == opening.club)
    var season = Season(seed: opening.seed, interview: opening.interview, club: opening.club)
    while career.week <= 18 {
        let week = career.week
        guard let fixture = career.schedule.first(where: { $0.week == week && $0.includes(club) }) else {
            try career.advanceWeek()
            continue
        }
        let opponent = fixture.home == club ? fixture.away : fixture.home
        let team = career.weeklyPlan(for: club, against: opponent).team
        let ends = team.players.filter { $0.position == .te && $0.weeksOut == 0 }
        try career.advanceWeek()
        let game = career.latestGame!
        let stillOnClub = Set(career.clubs[club].players.map(\.id))
        var injured = Set<Int>()
        season.games += 1
        for snap in game.events {
            defer { if let id = snap.injuredID { injured.insert(id) } }
            guard snap.offenseID == club, snap.quarter <= 4, snap.spike != true,
                  snap.personnel?.twoTightEnds == true, snap.offensiveUnit.count == 11,
                  [.run,.completion,.incompletion,.scramble,.interception,.fumble,.sack].contains(snap.kind) else { continue }
            let onField = Set(snap.offensiveUnit)
            let selected = ends.filter { onField.contains($0.id) }
            guard selected.count == 2 else { continue }
            let situation = snap.spot >= 95 || snap.toGo <= 2 ? "Short yardage or inside five" :
                (snap.down >= 3 && snap.toGo >= 6 ? "Third or fourth and six-plus" : "Other downs")
            var c = season.categories[situation] ?? Counts()
            defer { season.categories[situation] = c }
            c.snaps += 1
            let eligible = ends.filter { stillOnClub.contains($0.id) && !injured.contains($0.id) }
            let reserves = eligible.filter { !onField.contains($0.id) }
            guard !reserves.isEmpty else { continue }
            c.healthyThird += 1
            guard let lead = eligible.first, selected.contains(where: { $0.id == lead.id }),
                  let partner = selected.first(where: { $0.id != lead.id }) else { continue }
            c.keptStarter += 1
            if let pickup = snap.pass?.pickup {
                c.extraProtection += 1
                if pickup.playerID == partner.id { c.chosenEndActuallyProtected += 1 }
            }
            let options = reserves.sorted { block.execution(on: $0) > block.execution(on: $1) }
            guard let reserve = options.first else { continue }
            let gain = block.execution(on: reserve) - block.execution(on: partner)
            let cost = receive.execution(on: partner) - receive.execution(on: reserve)
            guard gain >= 5 else { continue }
            c.strongerReserve += 1
            if cost <= 3 { c.smallReceivingCost += 1 } else { c.largerReceivingCost += 1 }
            guard cost <= 3 else { continue }
            let item = Witness(week: week, play: snap.id, down: snap.down, toGo: snap.toGo,
                otherEnd: lead.name, selected: partner.name, reserve: reserve.name,
                selectedDepth: ends.firstIndex(where: { $0.id == partner.id })! + 1,
                reserveDepth: ends.firstIndex(where: { $0.id == reserve.id })! + 1,
                blockGain: gain, receivingCost: cost)
            if !season.bestExamples.contains(where: { $0.selected == item.selected && $0.reserve == item.reserve }) {
                season.bestExamples.append(item)
            }
        }
    }
    precondition(season.games == 17)
    results.append(season)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(results).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
