import Foundation
@testable import PersonnelCore

struct Matchup: Decodable {
    var offense, defense: GameClub
}

enum Trait: String, CaseIterable {
    case recognition, strength
    func set(_ value: Double, on athlete: inout Athlete) {
        switch self {
        case .recognition: athlete.skills.awareness = value
        case .strength: athlete.skills.power = value
        }
    }
}

struct Contact: Equatable {
    let blocker, defender: Int
    let exchange, contact, depth: Double
    let across: Bool
    init(_ read: RunFrontContact) {
        blocker = read.blocker.id
        defender = read.defender.id
        exchange = read.exchangeTime
        contact = read.contactTime
        depth = read.depth
        across = read.acrossAtExchange
    }
}

struct Count: Encodable {
    var chances = 0, different = 0
    var lowFirst = 0, highFirst = 0, lowAcross = 0, highAcross = 0
    var lowBeforeLine = 0, highBeforeLine = 0, lowDepth = 0.0, highDepth = 0.0
    mutating func add(_ low: Contact?, _ high: Contact?, id: Int) {
        chances += 1
        if low != high { different += 1 }
        if let low, low.defender == id {
            lowFirst += 1
            lowDepth += low.depth
            if low.across { lowAcross += 1 }
            if low.depth < 0 { lowBeforeLine += 1 }
        }
        if let high, high.defender == id {
            highFirst += 1
            highDepth += high.depth
            if high.across { highAcross += 1 }
            if high.depth < 0 { highBeforeLine += 1 }
        }
    }
}

let args = CommandLine.arguments
let fixture = try JSONDecoder().decode(Matchup.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let offense = try AvailableRoster(fixture.offense)
let id = Int(args[2])!
let index = fixture.defense.players.firstIndex { $0.id == id }!
var output: [String: Count] = [:]
for trait in Trait.allCases {
    var low = fixture.defense, high = fixture.defense
    trait.set(45, on: &low.players[index])
    trait.set(95, on: &high.players[index])
    let lowRoster = try AvailableRoster(low)
    let highRoster = try AvailableRoster(high)
    for left in [false, true] {
        func formation(_ roster: AvailableRoster) -> Formation {
            Formation(attackers: offense, defenders: roster, nickel: false, heavy: false,
                      targetDraw: 0.3, leftEdge: left, offensiveWear: [:], defensiveWear: [:])
        }
        let lhs = formation(lowRoster), rhs = formation(highRoster)
        precondition(lhs.defense.map(\.id) == rhs.defense.map(\.id))
        for zone in [false, true] {
            for snap in ["center", "gun", "option"] {
                let key = [trait.rawValue, lhs.defense[left ? 2 : 1].id == id ? "playside" : "opposite",
                           zone ? "wide" : "downhill", snap].joined(separator: "/")
                var count = Count()
                for seed in 0..<4096 {
                    func contact(_ group: Formation) -> Contact? {
                        var random = RandomSource(seed: UInt64(seed))
                        let read = RunRead(space: 0, zone: zone, back: group.back, draw: 0.5)
                        return RunFrontContact(in: group, zone: zone, optionGive: snap == "option",
                            underCenter: snap == "center", read: read, tired: 0, random: &random).map(Contact.init)
                    }
                    count.add(contact(lhs), contact(rhs), id: id)
                }
                output[key] = count
            }
        }
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(output).write(to: URL(fileURLWithPath: args[3]))

// Optional complete games use the same opening clubs and game seeds in every
// arm. Subsequent plays follow their actual results and need not stay paired.
if args.count == 6 {
    struct Games: Encodable {
        var games = 0, carries = 0, yards = 0, losses = 0, explosives = 0
        var onField = 0, first = 0, held = 0, acrossAtMesh = 0, pointsAllowed = 0
    }
    var result: [String: Games] = [:]
    for (key, skill, value) in [("original", Trait.recognition, fixture.defense.players[index].skills.awareness),
                                ("recognition45", .recognition, 45), ("recognition95", .recognition, 95),
                                ("strength45", .strength, 45), ("strength95", .strength, 95)] {
        var defense = fixture.defense, total = Games()
        skill.set(value, on: &defense.players[index])
        for seed in 0..<Int(args[4])! {
            var game = try FootballGame(home: fixture.offense, away: defense, seed: UInt64(seed + 98242))
            let record = game.finish()
            total.games += 1
            total.pointsAllowed += record.homePoints
            for play in record.events where play.offenseID == fixture.offense.id && play.chartedHandoff == true
                && play.shortYardage == nil {
                total.carries += 1
                total.yards += play.yards
                if play.yards < 0 { total.losses += 1 }
                if play.yards >= 10 { total.explosives += 1 }
                if play.defensiveUnit.contains(id) { total.onField += 1 }
                guard let contact = play.runRead?.firstContact, contact.defenderID == id,
                      let block = contact.block else { continue }
                total.first += 1
                if !contact.escaped { total.held += 1 }
                if block.beatenAtExchange { total.acrossAtMesh += 1 }
            }
        }
        result[key] = total
    }
    try encoder.encode(result).write(to: URL(fileURLWithPath: args[5]))
}
