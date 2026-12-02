import XCTest
@testable import PersonnelCore

final class SecondReadReleaseTests: XCTestCase {
    private func matchup(rush: Double) -> PassMatchup {
        let skills = Skills(power: 72, speed: 67, technique: 73, awareness: 70, hands: 74, stamina: 79)
        let style = Tendencies(vertical: 0.40, risk: 0.54, patience: 0.90)
        let cover = Skills(power: 66, speed: 72, technique: 78, awareness: 70, hands: 66, stamina: 79)
        let qb = Athlete(id: 1, name: "Eli Mercer", position: .qb, age: 26, skills: skills, style: style)
        let wr = Athlete(id: 2, name: "Felix Wynn", position: .wr, age: 24, skills: skills, style: style)
        let back = Athlete(id: 3, name: "Silas Price", position: .rb, age: 26, skills: skills, style: style)
        let slot = Athlete(id: 4, name: "Owen Hale", position: .wr, age: 25, skills: skills, style: style)
        let corner = Athlete(id: 5, name: "Reid Cole", position: .cb, age: 25, skills: cover, style: style)
        var pass = PassMatchup(quarterback: qb, receiver: wr, outlet: back, protection: 64,
                               rush: rush, coverage: 78, attack: .spread, shell: .disguise)
        pass.secondRoute = SecondRoute(receiver: slot, defender: corner, deep: false)
        return pass
    }

    /// Without rush personnel a sack lands when the first rusher reaches the passer: pressure plus his last step.
    /// The second throw leaves no later than the read's ready time plus the passer's release.
    func testAnOpenSecondReadWhoseThrowBeatsContactIsNeverSacked() {
        var beatenOpenReads = 0, finishedUnderPressure = 0
        for rush in [70.0, 78, 86] {
            let pass = matchup(rush: rush)
            let qb = pass.quarterback
            for seed in 0..<12_000 {
                let play = Passing.resolve(pass, seed: UInt64(seed))
                guard let read = play.secondRead, read.open == true else { continue }
                let latestRelease = Passing.releaseTime(qb, window: read.readyTime)
                if play.result == .sacked {
                    // The rush reached him first, so the throw could not have left before contact.
                    XCTAssertGreaterThan(latestRelease, play.actionTime, "seed \(seed), rush \(rush)")
                    if latestRelease <= play.actionTime { beatenOpenReads += 1 }
                } else if play.pressured, read.targeted, play.releasedUnderPressure == true {
                    finishedUnderPressure += 1
                    XCTAssertNotNil(play.target)
                    XCTAssertGreaterThan(play.actionTime, play.pressureTime)
                }
            }
        }
        XCTAssertEqual(beatenOpenReads, 0)
        XCTAssertGreaterThan(finishedUnderPressure, 0)
    }

    func testTheFirstReadKeepsItsOwnThrowBeforeContact() {
        let pass = matchup(rush: 86)
        var finished = 0
        for seed in 0..<12_000 {
            let play = Passing.resolve(pass, seed: UInt64(seed))
            guard play.separated, play.secondRead == nil, play.pressured, play.releasedUnderPressure == true else { continue }
            finished += 1
            XCTAssertNotEqual(play.result, .sacked)
            XCTAssertNotNil(play.target)
        }
        XCTAssertGreaterThan(finished, 0)
    }
}
