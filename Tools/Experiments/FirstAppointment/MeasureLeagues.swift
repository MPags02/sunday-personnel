// Build against the release PersonnelCore module. Pass one or more unsigned seed numbers.
import Foundation
import PersonnelCore

struct Opening: Encodable {
    let team: String
    let previousWins: Int
    let mandate: String
    let departure: String
}

struct Trial: Encodable {
    let seed: UInt64
    let seconds: Double
    let regularGames: Int
    let playoffGames: Int
    let openings: [Opening]
    let smallestCapRoom: Int
}

for argument in CommandLine.arguments.dropFirst() {
    guard let seed = UInt64(argument) else { fatalError("Expected a numeric seed") }
    let start = Date()
    let league = try Career.firstAppointment(seed: seed)
    let market = league.market!
    let tape = league.filmArchive!
    let regular = tape.filter { $0.week <= 18 }.count
    let leastRoom = league.clubs.map { market.cap - market.committed($0) }.min()!
    precondition(league.week == 1 && league.userClub == nil && league.gmHistory.tenures.isEmpty)
    precondition(league.clubs.allSatisfy { $0.players.count == 53 } && leastRoom >= 0)
    precondition(regular == 272 && tape.count == 285 && Set(league.openings).count == 3)
    let openings = league.openings.map { id in
        let job = league.offices[id]
        return Opening(team: league.clubs[id].name, previousWins: league.lastSeasonWins(for: id),
                       mandate: job.mandate, departure: job.reason)
    }
    let row = Trial(seed: seed, seconds: Date().timeIntervalSince(start), regularGames: regular,
                    playoffGames: tape.count - regular, openings: openings, smallestCapRoom: leastRoom)
    print(String(decoding: try JSONEncoder().encode(row), as: UTF8.self))
}
