import Foundation
@testable import PersonnelCore

struct Trial {
    let name: String
    let teaching: Int
    let adaptation: Int?
    let newScheme: Bool
}

let trials = [
    Trial(name: "new-50", teaching: 50, adaptation: nil, newScheme: true),
    Trial(name: "new-70", teaching: 70, adaptation: nil, newScheme: true),
    Trial(name: "new-90", teaching: 90, adaptation: nil, newScheme: true),
    Trial(name: "installed-50", teaching: 50, adaptation: nil, newScheme: false),
    Trial(name: "installed-90", teaching: 90, adaptation: nil, newScheme: false),
    Trial(name: "adaptation-50", teaching: 70, adaptation: 50, newScheme: false),
    Trial(name: "adaptation-90", teaching: 70, adaptation: 90, newScheme: false)
]

enum StudyError: Error {
    case usage
    case invalidOpening(String)
    case missingCoordinator(Int)
    case nickelChanged(Int)
}

func run(_ trial: Trial, opening: Career, club: Int, draws: Int, calendar: String) throws {
    var career = opening
    guard let index = career.staffOffice?.staffs[club].firstIndex(where: { $0.role == .defense }) else {
        throw StudyError.missingCoordinator(club)
    }
    let nickel = career.clubs[club].plan.baseNickelRate
    career.staffOffice?.staffs[club][index].teaching = trial.teaching
    if let adaptation = trial.adaptation { career.staffOffice?.staffs[club][index].adaptation = adaptation }
    career.refreshScheme(club)
    guard abs(career.clubs[club].plan.baseNickelRate - nickel) < 1e-9 else { throw StudyError.nickelChanged(club) }
    career.clubs[club].plan.defensiveFamiliarity = trial.newScheme ? StaffPlan.newSchemeFamiliarity : 1
    for _ in 0..<MedicalCalendar.exhibitions { career.practiceInstalledSchemes(for: [club]) }

    let fixtures = opening.schedule.filter { $0.week <= 18 && $0.includes(club) }.sorted { $0.week < $1.week }
    var nextPracticeWeek = 1
    for fixture in fixtures {
        while nextPracticeWeek < fixture.week {
            career.practiceInstalledSchemes(for: [club])
            nextPracticeWeek += 1
        }
        career.week = fixture.week
        let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
        let familiarity = career.clubs[club].plan.defensiveFamiliarity ?? 1
        for draw in 0..<draws {
            let seed = UInt64(921_027 + fixture.id * 13_139 + draw * 71)
            var game = try FootballGame(home: home, away: away, seed: seed)
            let result = game.finish()
            let pointsFor = fixture.home == club ? result.homePoints : result.awayPoints
            let pointsAgainst = fixture.home == club ? result.awayPoints : result.homePoints
            print("\(calendar),\(club),\(fixture.week),\(draw),\(trial.name),\(familiarity),\(pointsFor),\(pointsAgainst)")
        }
    }
}

let arguments = CommandLine.arguments.dropFirst()
guard let draws = arguments.first.flatMap(Int.init), draws > 0, arguments.count > 1 else {
    FileHandle.standardError.write(Data("usage: coordinator-install DRAWS open-YEAR.plist [...]\n".utf8))
    throw StudyError.usage
}

print("calendar,club,week,draw,trial,familiarity,pointsFor,pointsAgainst")
for path in arguments.dropFirst() {
    let source = URL(fileURLWithPath: path)
    let calendar = source.deletingLastPathComponent().lastPathComponent + "/" + source.deletingPathExtension().lastPathComponent
    var opening = try PropertyListDecoder().decode(Career.self, from: Data(contentsOf: source))
    guard opening.week == 1, opening.userClub != nil, opening.schedule.filter({ $0.week <= 18 }).count == 272 else {
        throw StudyError.invalidOpening(path)
    }
    opening.restoreCoordinatorNickelLeans()
    for club in opening.clubs.indices where club != opening.userClub {
        for trial in trials { try run(trial, opening: opening, club: club, draws: draws, calendar: calendar) }
    }
}
