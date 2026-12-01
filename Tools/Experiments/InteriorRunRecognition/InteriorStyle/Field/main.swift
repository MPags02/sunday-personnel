import Foundation
@testable import PersonnelCore

struct Fixture: Decodable { let opponents: [GameClub]; let defense: GameClub; let players: [Athlete] }
struct Pair: Encodable {
    var games = 0, snaps = 0, shoot = 0, square = 0, chosenCut = 0, guardSeals = 0
    var yardsOnChoices = 0, losses = 0, opportunities = 0, stayedInside = 0
}
struct Witness: Encodable {
    let seed: Int, play: Int, quarter: Int, seconds: Int, down: Int, toGo: Int
    let tackle: String, blocker: String, back: String, opponent: String
    let attackTrack: String, squareTrack: String, attackYards: Int, squareYards: Int
    let attackDefender: String?, squareDefender: String?
    let attackSealed: Bool, squareSealed: Bool
}

let args = CommandLine.arguments
let input = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let subject = input.players.first { $0.id == 332 }!
let slot = input.defense.players.firstIndex { $0.id == input.defense.depth(at: .dt)[1].id }!
var normal = input.defense
normal.players[slot] = subject
var attack = normal, square = normal
attack.players[slot].style.gapAttack = 0.95
square.players[slot].style.gapAttack = 0.05
var output: [String: Pair] = [:]
var witnesses: [String: Witness] = [:]
let playerID = subject.id
for opponent in input.opponents {
    let names = Dictionary(uniqueKeysWithValues: (normal.players + opponent.players).map { ($0.id, $0.name) })
    for i in 0..<Int(args[2])! {
        let seed = 982420 + i
        func finished(_ defense: GameClub, label: String) throws -> GameRecord {
            var game = try FootballGame(home: opponent, away: defense, seed: UInt64(seed))
            let record = game.finish()
            let key = opponent.name + " / " + label
            var summary = output[key] ?? Pair()
            summary.games += 1
            let line = record.players[playerID]
            summary.snaps += line?.positionSnaps(at: .dt) ?? 0
            var samples = 0
            for event in record.events {
                guard let read = event.runRead, let block = read.backsideBlock, block.tackleID == playerID else { continue }
                precondition(event.defensiveUnit.contains(playerID) && event.offensiveUnit.contains(block.guardID))
                precondition(event.shortYardage == nil && event.readOption == nil && read.pressed && read.lane == .developing)
                samples += 1
                summary.opportunities += 1
                if block.approach == .shoot { summary.shoot += 1 } else { summary.square += 1 }
                if block.guardSealed { summary.guardSeals += 1 }
                if read.fitTrack == .cutback { summary.chosenCut += 1 } else { summary.stayedInside += 1 }
                summary.yardsOnChoices += event.yards
                if event.yards < 0 { summary.losses += 1 }
            }
            precondition((line?.interiorRunWork?.shot ?? 0) + (line?.interiorRunWork?.square ?? 0) == samples)
            output[key] = summary
            return record
        }
        let a = try finished(attack, label: "shoot"), b = try finished(square, label: "square")
        for (l, r) in zip(a.events, b.events) {
            var old = l, new = r
            old.runRead?.backsideBlock = nil
            new.runRead?.backsideBlock = nil
            if old == new { continue }
            if let lb = l.runRead?.backsideBlock, let rb = r.runRead?.backsideBlock,
               lb.tackleID == playerID, rb.tackleID == playerID, lb.approach != rb.approach,
               let lt = l.runRead?.fitTrack, let rt = r.runRead?.fitTrack, lt != rt,
               l.down == r.down, l.spot == r.spot, l.seconds == r.seconds, l.carrierID == r.carrierID {
                let gain = l.yards == r.yards ? "same yards" : l.yards > r.yards ? "more yards" : "fewer yards"
                let leverage = lb.guardSealed == rb.guardSealed ? "same shoulder" : "changed shoulder"
                let key = [opponent.name, lt.rawValue, gain, leverage].joined(separator: " / ")
                if witnesses[key] == nil {
                    witnesses[key] = Witness(seed:seed,play:l.id,quarter:l.quarter,seconds:l.seconds,down:l.down,toGo:l.toGo,
                        tackle:subject.name,blocker:names[lb.guardID]!,back:names[l.carrierID!]!,opponent:opponent.name,
                        attackTrack:lt.rawValue,squareTrack:rt.rawValue,attackYards:l.yards,squareYards:r.yards,
                        attackDefender:l.firstRunContact.map { names[$0.defenderID]! },
                        squareDefender:r.firstRunContact.map { names[$0.defenderID]! },
                        attackSealed:lb.guardSealed,squareSealed:rb.guardSealed)
                }
            }
            break
        }
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(output).write(to:URL(fileURLWithPath:args[3]))
try encoder.encode(witnesses).write(to:URL(fileURLWithPath:args[4]))
