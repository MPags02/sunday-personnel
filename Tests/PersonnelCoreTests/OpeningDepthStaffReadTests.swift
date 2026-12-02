import XCTest
@testable import PersonnelCore

/// A rival's opening depth starts from its staff report of each player, which knows the players it had last season,
/// never from a separate film-weighted read.
final class OpeningDepthStaffReadTests: XCTestCase {
    func testRivalStartsThePasserItsStaffReportPrefers() throws {
        var game = Career(seed: 27)
        let user = game.openings[0]
        try game.acceptJob(user)
        let club = (user + 1) % game.clubs.count
        let evaluator = game.staffMember(.scouting, club: club)
        let quality = (evaluator?.evaluation ?? 65) + (evaluator?.specialty == .qb ? 8 : 0)
        let role = PlayerRole.preferred(at: .qb, in: game.clubs[club].plan)
        var template = try XCTUnwrap(game.clubs[club].depth(at: .qb).first)
        template.weeksOut = 0
        var found = 0
        search: for first in 60_000..<60_040 {
            for second in 61_000..<61_040 {
                for (low, high) in [(70.0, 72.0), (66.0, 68.0)] {
                    var a = template, b = template
                    a.id = first; b.id = second
                    a.skills = Skills(power: high, speed: high, technique: high, awareness: high, hands: high, stamina: high)
                    b.skills = Skills(power: low, speed: low, technique: low, awareness: low, hands: low, stamina: low)
                    var trial = game
                    trial.clubs[club].players.removeAll { $0.position == .qb }
                    trial.clubs[club].players += [b, a]
                    let target = trial.market?.phase == .season ? trial.year - 1 : trial.year
                    trial.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false, playersByClub: [club: [a.id, b.id]])
                    // The staff knows both from last season. A film-weighted read without that knowledge would flip them.
                    let staffFit = [a, b].map { role.estimate($0, baseline: trial.staffGrade(of: $0, for: club), read: trial.staffSkills(of: $0, for: club)) }
                    let blindFit = [a, b].map { role.estimate($0, baseline: Evaluation.grade($0, observer: club, evidence: 0, scoutQuality: quality),
                                                              read: trial.staffSkills(of: $0, for: club)) }
                    guard staffFit[0] > staffFit[1], blindFit[0] < blindFit[1] else { continue }
                    var team = trial.clubs[club]
                    _ = trial.setRivalOpeningDepth(&team, previousSeason: [:])
                    XCTAssertEqual(team.depth(at: .qb).map(\.id), [a.id, b.id], "\(first) \(second)")
                    found += 1
                    if found == 3 { break search }
                }
            }
        }
        XCTAssertEqual(found, 3, "Pairs whose film-weighted read disagrees with the staff report.")
    }
}
