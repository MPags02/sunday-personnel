import Foundation
@testable import PersonnelCore

enum Arm: String, CaseIterable {
    case opening, halfPower, halfSpeed, halfAwareness
    case halfPowerSpeed, halfPowerAwareness, halfSpeedAwareness, halfPowerSpeedAwareness

    private var traits: [WritableKeyPath<Skills, Double>] {
        switch self {
        case .opening: return []
        case .halfPower: return [\.power]
        case .halfSpeed: return [\.speed]
        case .halfAwareness: return [\.awareness]
        case .halfPowerSpeed: return [\.power, \.speed]
        case .halfPowerAwareness: return [\.power, \.awareness]
        case .halfSpeedAwareness: return [\.speed, \.awareness]
        case .halfPowerSpeedAwareness: return [\.power, \.speed, \.awareness]
        }
    }

    func clubs(from opening: [GameClub]) -> [GameClub] {
        guard self != .opening else { return opening }
        let backs = opening.flatMap(\.players).filter { $0.position == .rb }
        let means = traits.map { trait in (trait, backs.reduce(0.0) { sum, player in
            sum + player.skills[keyPath: trait]
        } / Double(backs.count)) }
        return opening.map { original in
            var club = original
            for index in club.players.indices where club.players[index].position == .rb {
                for (trait, leagueMean) in means {
                    let rating = club.players[index].skills[keyPath: trait]
                    club.players[index].skills[keyPath: trait] = (rating + leagueMean) / 2
                }
            }
            return club
        }
    }
}

let arguments = CommandLine.arguments.dropFirst()
let repeatOpening = arguments.first == "--opening-only"
let seedArguments = repeatOpening ? arguments.dropFirst() : arguments
let seeds = seedArguments.compactMap(UInt64.init)
guard !seeds.isEmpty && seeds.count == seedArguments.count else {
    fputs("Usage: back-impact [--opening-only] SEED [SEED ...] > carries.csv\n", stderr)
    exit(2)
}
let arms: [Arm] = repeatOpening ? [.opening] : Arm.allCases
let out = FileHandle.standardOutput
out.write(Data("seed,arm,game,club,player,yards,down,toGo,goal,firstContact,fumble,contactKind,lane\n".utf8))
for seed in seeds {
    let career = Career(seed: seed)
    let fixtures = career.schedule.filter { (1...18).contains($0.week) }
    precondition(fixtures.count == 272)
    let backs = Set(career.clubs.flatMap(\.players).filter { $0.position == .rb }.map(\.id))
    for arm in arms {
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
