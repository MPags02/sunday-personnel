import XCTest
@testable import PersonnelCore

/// A prospect's role projection, a rival's draft grade without a visit and a film visit's finding come from the
/// club's college scouting read, never from the prospect's true skills or hidden overall.
final class ProspectRoleReadTests: XCTestCase {
    /// A new career whose draft class has no college assignments on file, as in a class filed by an older save.
    private func newCareer() throws -> (Career, Int) {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        for i in try XCTUnwrap(game.draft?.board.indices) { game.draft?.board[i].collegeAssignments = nil }
        return (game, user)
    }

    /// Prospects and roles with no college assignment on file, so the projection rests on the club's reads alone.
    private func unchartedRoles(_ game: Career) throws -> [(prospect: Prospect, role: PlayerRole)] {
        let board = try XCTUnwrap(game.draft?.board.filter { $0.teamID == nil })
        let pairs = board.flatMap { prospect in
            PlayerRole.options(at: prospect.athlete.position).compactMap { role -> (prospect: Prospect, role: PlayerRole)? in
                guard prospect.assignment(for: role) == nil, !role.chartsBackfieldProtection else { return nil }
                return (prospect, role)
            }
        }
        XCTAssertGreaterThan(pairs.count, 20, "The example needs prospects without college tape for a role.")
        return pairs
    }

    /// The club's overall read moved only by the role's observed tendency (a back's needs charted run timing).
    private func tendencyRead(_ prospect: Prospect, role: PlayerRole, base: Int) -> Int {
        let fit = prospect.athlete.position == .rb ? 0 : role.tendencyFit(prospect.athlete)
        return max(25, min(99, Int((Double(base) + fit).rounded())))
    }

    func testRoleProjectionWithoutMeasurementsMovesOnlyByObservedTendency() throws {
        let (game, user) = try newCareer()
        var differsFromTrueSkills = 0
        for (prospect, role) in try unchartedRoles(game) where prospect.visits.isEmpty {
            let base = Evaluation.grade(prospect.scoutedAthlete, observer: user, evidence: 0)
            let estimate = prospect.scoutingEstimate(observer: user, role: role).midpoint
            XCTAssertEqual(estimate, tendencyRead(prospect, role: role, base: base), "\(prospect.athlete.name) \(role.name)")
            if estimate != role.estimate(prospect.athlete, baseline: base) { differsFromTrueSkills += 1 }
        }
        XCTAssertGreaterThan(differsFromTrueSkills, 0)
    }

    func testRivalDraftGradeWithoutAVisitMovesOnlyByObservedTendency() throws {
        let (game, user) = try newCareer()
        let rival = (user + 1) % game.clubs.count
        let scout = game.staffMember(.scouting, club: rival)
        var differsFromTrueSkills = 0
        for (prospect, role) in try unchartedRoles(game) where prospect.visits.isEmpty && prospect.otherClubFiles?[rival] == nil {
            // A director who specializes in the position reads it more sharply, as on a professional read.
            let quality = (scout?.evaluation ?? 65) + (scout?.specialty == prospect.athlete.position ? 8 : 0)
            let base = Evaluation.grade(prospect.scoutedAthlete, observer: rival, scoutQuality: quality)
            let grade = prospect.rivalDraftGrade(for: role, club: rival, scout: scout)
            XCTAssertEqual(grade, tendencyRead(prospect, role: role, base: base), "\(prospect.athlete.name) \(role.name)")
            if grade != role.estimate(prospect.athlete, baseline: base) { differsFromTrueSkills += 1 }
        }
        XCTAssertGreaterThan(differsFromTrueSkills, 0)
    }

    func testFilmVisitWithoutCollegeTapeReadsTheSkillsItMeasured() throws {
        let (fresh, user) = try newCareer()
        var game = fresh
        let candidates = try unchartedRoles(game).filter { !$0.role.chartsRunFits && $0.prospect.visits.isEmpty }
        var checked = 0, differsFromOldSignal = 0
        for (prospect, role) in candidates.prefix(30) {
            game.draft?.remainingVisits = 6
            try game.scout(prospect.id, method: .film, roleName: role.name)
            let filed = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
            let visit = try XCTUnwrap(filed.visits.last)
            let scout = game.staffMember(.scouting, club: user)
            let observed = Evaluation.grade(prospect.scoutedAthlete, observer: user, evidence: visit.weight ?? 160,
                                            scoutQuality: scout?.evaluation ?? 65)
            // Sum the skill shifts first, as the scouting file does, so rounding matches exactly.
            let signal = Double(observed) + prospect.individualRatings(observer: user, using: [visit]).reduce(0.0) { total, rating in
                guard let low = rating.low, let high = rating.high, let skill = PersonnelSkill(rawValue: rating.id) else { return total }
                return total + role.contribution(of: skill) * (Double(low + high) / 2 - Double(observed))
            }
            XCTAssertEqual(visit.gradeAdjustment, min(5, max(-5, (Int(signal) - observed) / 4)), prospect.athlete.name)
            XCTAssertEqual(visit.finding, role.filmFinding(observed: signal))
            let truth = role.execution(on: prospect.athlete) + Double(observed - prospect.athlete.grade)
            if visit.gradeAdjustment != min(5, max(-5, (Int(truth) - prospect.athlete.grade) / 4)) { differsFromOldSignal += 1 }
            checked += 1
        }
        XCTAssertGreaterThan(checked, 5)
        XCTAssertGreaterThan(differsFromOldSignal, 0)
    }
}
