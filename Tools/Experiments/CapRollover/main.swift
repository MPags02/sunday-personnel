import Foundation
@testable import PersonnelCore

struct ClubPayroll: Encodable {
    let id, previousWins, payroll, room, carried: Int
    let salaries: [String: [Int]]
}

struct Checkpoint: Encodable {
    let seed: UInt64
    let rollover, baseCap: Int
    let clubs: [ClubPayroll]
    var failure: String?
    var restructures: Int? = nil
}

let args = CommandLine.arguments
guard args.count >= 3, let seasons = Int(args[1]), seasons > 0 else {
    fputs("Usage: cap-study SEASONS SEED [SEED ...]\n", stderr)
    exit(2)
}
let seeds = args.dropFirst(2).compactMap(UInt64.init)
guard seeds.count == args.count - 2 else {
    fputs("Use unsigned seeds.\n", stderr)
    exit(2)
}
let encoder = JSONEncoder()
func emit(_ row: Checkpoint) throws {
    FileHandle.standardOutput.write(try encoder.encode(row))
    FileHandle.standardOutput.write(Data([10]))
}

for seed in seeds {
    var game = Career(seed: seed)
    for index in 0..<seasons {
        do {
            while !game.seasonEnded { try game.playWeek() }
            try game.openRetention()
            try game.openFreeAgency()
            for _ in 0..<6 { try game.resolveMarketRound(settlingWaivers: true) }
            try game.beginDraft()
            try game.rollCalendar()
            guard let market = game.market else { break }
            let clubs = game.clubs.map { club in
                let salaries = Dictionary(grouping: club.players, by: { $0.position.rawValue })
                    .mapValues { players in players.compactMap { market.contracts[$0.id]?.regularMarketAnnual } }
                let payroll = market.committed(club)
                #if ROLLOVER
                let carried = market.capRollover?.amount(for: club.id) ?? 0
                let room = market.capRoom(for: club)
                #else
                let carried = 0
                let room = market.cap - payroll
                #endif
                return ClubPayroll(id: club.id, previousWins: game.offices[club.id].lastWins,
                                   payroll: payroll, room: room, carried: carried, salaries: salaries)
            }
            var checkpoint = Checkpoint(seed: seed, rollover: index + 1, baseCap: market.cap, clubs: clubs)
            #if RESTRUCTURES
            checkpoint.restructures = market.transactionSeasons?[game.personnelYear]?.count {
                $0.summary.contains(" restructured ")
            } ?? 0
            #endif
            try emit(checkpoint)
        } catch {
            let phase = game.market?.phase.rawValue ?? "Unknown phase"
            try emit(Checkpoint(seed: seed, rollover: index + 1, baseCap: game.market?.cap ?? 0, clubs: [],
                                failure: "\(phase) · \(error.localizedDescription)"))
            break
        }
    }
}
