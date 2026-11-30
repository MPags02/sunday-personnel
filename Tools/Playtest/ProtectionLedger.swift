import Foundation
@testable import PersonnelCore

struct Fixture: Decodable { let seed: UInt64, week, fixture: Int, home, away: GameClub }
struct Line: Codable {
    var games = 0, dropbacks = 0, sacks = 0, pressure = 0, points = 0
    var first = [String:Int](), all = [String:Int](), taken = [String:Int](), allowed = [String:Int]()
    var snaps = [String:Int](), personal = [Int:Int]()
    var benchmarkExpected = [String:Double](), benchmarkFirst = [String:Int]()
    var benchmarkSets = [String:Int]()
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let inputs = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter { $0.lastPathComponent.contains("-match-") && $0.pathExtension == "json" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
var line = Line()
for url in inputs {
    let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    let roster = Dictionary(uniqueKeysWithValues: (f.home.players + f.away.players).map { ($0.id, $0.position.rawValue) })
    var game = try FootballGame(home: f.home, away: f.away, seed: f.seed)
    let book = game.finish()
    line.games += 1
    for e in book.events where e.quarter <= 4 {
        line.points += e.points(for: f.home.id) + e.points(for: f.away.id)
        guard let pass = e.pass, e.spike != true else { continue }
        line.dropbacks += 1
        if pass.pressured, let id=e.rusherID {
            line.pressure += 1; line.first[roster[id]!,default:0] += 1; line.all[roster[id]!,default:0] += 1
            for added in e.additionalPressureParticipants { line.all[roster[added.rusherID]!,default:0] += 1 }
        }
        if e.kind == .sack {
            line.sacks += 1
            if let id = e.sackAllowedBy { line.allowed[roster[id]!,default:0] += 1 }
            if let finish = pass.sackFinish {
                let worth = finish.sharedID == nil ? 2:1
                line.taken[roster[finish.firstID]!,default:0] += worth
                line.personal[finish.firstID,default:0] += worth
                if let other = finish.sharedID {
                    line.taken[roster[other]!,default:0] += 1; line.personal[other,default:0] += 1
                }
            }
        }
    }
    for (id,p) in book.players {
        if let sample=p.film?.sackProtection { line.snaps[roster[id]!, default:0] += sample.sets }
        if let ref=p.film?.blockingReference {
            let position=roster[id]!
            line.benchmarkSets[position,default:0] += ref.sets
            line.benchmarkExpected[position,default:0] += ref.expected
            line.benchmarkFirst[position,default:0] += ref.pressures
        }
    }
}
line.benchmarkExpected = line.benchmarkExpected.mapValues { ($0 * 100).rounded() / 100 }
let encoder=JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
print(String(decoding:try encoder.encode(line),as:UTF8.self))
