import Foundation
@testable import PersonnelCore

enum Arm: String, CaseIterable {
    case opening, halfPower, halfPowerSpeedAwareness

    func clubs(from opening: [GameClub]) -> [GameClub] {
        guard self != .opening else { return opening }
        let backs = opening.flatMap(\.players).filter { $0.position == .rb }
        let count = Double(backs.count)
        let power = backs.map(\.skills.power).reduce(0, +) / count
        let speed = backs.map(\.skills.speed).reduce(0, +) / count
        let awareness = backs.map(\.skills.awareness).reduce(0, +) / count
        return opening.map { original in
            var club = original
            for index in club.players.indices where club.players[index].position == .rb {
                club.players[index].skills.power = (club.players[index].skills.power + power) / 2
                if self == .halfPowerSpeedAwareness {
                    club.players[index].skills.speed = (club.players[index].skills.speed + speed) / 2
                    club.players[index].skills.awareness = (club.players[index].skills.awareness + awareness) / 2
                }
            }
            return club
        }
    }
}

let arguments = CommandLine.arguments
guard arguments.count > 1, arguments.dropFirst().allSatisfy({ UInt64($0) != nil }) else {
    fputs("Usage: back-impact SEED [SEED ...] > carries.csv\n", stderr)
    exit(2)
}
let out = FileHandle.standardOutput
out.write(Data("seed,arm,game,club,player,yards,down,toGo,goal,firstContact,fumble,contactKind,lane\n".utf8))
for seed in arguments.dropFirst().compactMap(UInt64.init) {
    let career = Career(seed: seed)
    let fixtures = career.schedule.filter { (1...18).contains($0.week) }
    precondition(fixtures.count == 272)
    let backs = Set(career.clubs.flatMap(\.players).filter { $0.position == .rb }.map(\.id))
    for arm in Arm.allCases {
        let clubs = arm.clubs(from: career.clubs)
        var points = 0
        for fixture in fixtures {
            let gameSeed = seed &* 65_537 &+ UInt64(fixture.id) &* 1_009
            var game = try FootballGame(home: clubs[fixture.home], away: clubs[fixture.away], seed: gameSeed)
            let record = game.finish()
            precondition(record.final)
            points += record.homePoints + record.awayPoints
            var lines = ""
            for play in record.events {
                guard play.handoffConcept != nil, play.scrimmageTry == nil,
                      play.kind == .run || play.kind == .fumble,
                      let player = play.carrierID, backs.contains(player) else { continue }
                let first = play.runRead?.firstContact
                let contact = first?.yardsFromLine.map(String.init) ?? ""
                let contactKind: String
                if let first {
                    if first.yardsFromLine == nil {
                        contactKind = first.escaped ? "unmarkedEscaped" : "unmarkedHeld"
                    } else {
                        contactKind = first.escaped ? "chartedEscaped" : "chartedHeld"
                    }
                } else {
                    contactKind = "noContact"
                }
                let lane: String
                switch play.runRead?.lane {
                case .penetration: lane = "penetration"
                case .developing: lane = "developing"
                case .open: lane = "open"
                case nil: lane = "unrecorded"
                }
                let fumble = play.kind == .fumble || play.contactFumble != nil ? 1 : 0
                lines += "\(seed),\(arm.rawValue),\(fixture.id),\(play.offenseID),\(player),\(play.yards),"
                lines += "\(play.down),\(play.toGo),\(100 - play.spot),\(contact),\(fumble),\(contactKind),\(lane)\n"
            }
            out.write(Data(lines.utf8))
        }
        fputs("\(seed),\(arm.rawValue),\(fixtures.count),\(points)\n", stderr)
    }
}
