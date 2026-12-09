import Foundation

/// How fast one club expects a player to develop at the next offseason, and why (#269).
/// It comes from his situation alone: age against his position's learning years, the snaps his depth
/// role should bring, the club's development coach, a veteran mentor, the coaches' role drills, and the
/// club's own potential read. The hidden ceiling never enters, and the yearly preparation roll stays random.
public struct DevelopmentOutlook: Equatable {
    public enum Pace: String, CaseIterable {
        case fast = "Fast", steady = "Steady", slow = "Slow", declining = "Declining"
    }

    public let pace: Pace
    public let reason: String
    /// The overall change the club expects at the next offseason for an ordinary year.
    let expectedChange: Double

    public var text: String { "\(pace.rawValue) · \(reason)" }
}

/// The situation the outlook reads. Every input is something the observing club can see.
struct DevelopmentSituation {
    enum Role: Equatable {
        case starter, rotation, reserve, practiceSquad, injuredReserve, unsigned
    }

    var age: Int
    var position: Position
    var current: Double
    var potential: PotentialRead
    var role: Role
    var teaching: Double
    var strongCoach, weakCoach: Bool
    /// The mentor as the observing club names him, with its overall beside his name.
    var mentor: (name: String, boost: Double)?
    var roleFit: Double

    /// The share of a full season's snaps this role usually brings.
    var workload: Double {
        let specialist = position == .k || position == .p
        switch role {
        case .starter: return specialist ? 1 : 0.85
        case .rotation: return specialist ? 0 : ([.dt, .edge, .wr, .rb].contains(position) ? 0.4 : 0.25)
        case .reserve: return specialist ? 0 : 0.06
        case .practiceSquad, .injuredReserve, .unsigned: return 0
        }
    }

    var expectedChange: Double {
        // Development happens at the next offseason, a year older.
        let next = age + 1
        let loss = Aging.expectedLoss(age: next, position: position)
        let room = potential.peaked ? 0 : max(0, Double(potential.low + potential.high) / 2 - current)
        let access = role == .injuredReserve ? 0.55 : 1
        let away = role == .unsigned ? 1.0 : 0
        let rate = DevelopmentWork.growthRate(age: next, position: position, workload: workload, teaching: teaching,
                                              preparation: 0.5, practiceAccess: access, shareAway: away,
                                              mentor: (mentor?.boost ?? 0) * 0.85)
        return max(0, room - loss) * min(0.45, rate * roleFit) - loss
    }

    var pace: DevelopmentOutlook.Pace {
        let change = expectedChange
        if change <= -0.6 { return .declining }
        if age + 1 >= PlayerCeiling.declineAge(position) || potential.peaked { return .steady }
        if change >= 2.4 { return .fast }
        return change >= 0.9 ? .steady : .slow
    }

    var outlook: DevelopmentOutlook {
        DevelopmentOutlook(pace: pace, reason: reason, expectedChange: expectedChange)
    }

    var reason: String {
        let next = age + 1
        var parts = ["Age \(age)"]
        if pace == .declining { return parts[0] + ", past the age \(position.rawValue)s start to slip" }
        if Aging.expectedLoss(age: next, position: position) > 0 { return parts[0] + ", age starting to cost him" }
        if next >= PlayerCeiling.declineAge(position) || potential.peaked { return parts[0] + ", done learning and holding his peak" }
        if next > PlayerCeiling.declineAge(position) - 4 { parts[0] += ", learning years closing" }
        let room = Double(potential.low + potential.high) / 2 - current
        if room < 2 { parts.append("little room left") }
        switch role {
        case .starter: parts.append("starting snaps")
        case .rotation: parts.append("rotation snaps")
        case .reserve: parts.append("few snaps")
        case .practiceSquad: parts.append("practice squad, no game snaps")
        case .injuredReserve: parts.append("injured reserve, limited practice")
        case .unsigned: parts.append("unsigned, no club coaching")
        }
        if role != .unsigned {
            if strongCoach { parts.append("strong development coach") }
            else if weakCoach { parts.append("weak development coach") }
        }
        if let mentor { parts.append("mentor \(mentor.name)") }
        return parts.joined(separator: ", ")
    }
}

public extension Career {
    /// One club's development outlook for a player: its true current rating for its own players and its staff read
    /// for everyone else, with room to grow from its potential read. Retired players and draft prospects have none.
    func developmentOutlook(of player: Athlete, observer: Int) -> DevelopmentOutlook? {
        guard clubs.indices.contains(observer), let situation = developmentSituation(of: player, observer: observer) else { return nil }
        return situation.outlook
    }

    internal func developmentSituation(of player: Athlete, observer: Int) -> DevelopmentSituation? {
        let affiliation = playerAffiliation(player.id)
        guard !affiliation.retired else { return nil }
        let own = clubs[observer].players.contains { $0.id == player.id }
        let current = own ? player.skills.grade(at: player.position) : Double(staffGrade(of: player, for: observer))
        let role: DevelopmentSituation.Role
        var club: GameClub?
        switch (affiliation.club, affiliation.status) {
        case (nil, _), (_, "On waivers"?): role = .unsigned
        case (_, "Injured reserve"?): role = .injuredReserve
        case (_, "Practice squad"?): role = .practiceSquad
        case let (id?, _):
            let team = clubs[id]
            club = team
            let rank = team.depth(at: player.position).firstIndex { $0.id == player.id } ?? 0
            let jobs = player.position.startingJobs(in: team.plan)
            role = rank < jobs ? .starter : rank == jobs ? .rotation : .reserve
        }
        let teacher = affiliation.club.flatMap { staffMember(.development, club: $0) }
        let strength = Double((teacher?.teaching ?? 65) + (teacher?.specialty == player.position ? 7 : 0))
        let teaching = role == .unsigned ? 1 : strength / 65
        var fit = 1.0
        if let club {
            // The coaches' role drills speed the skills they emphasize. Weigh them by how much each skill
            // usually has to grow and how much it counts at his position.
            let drills = PlayerRole.preferred(at: player.position, in: club.plan)
            var weighted = Skills(power: 0, speed: 0, technique: 0, awareness: 0, hands: 0, stamina: 0)
            for (skill, room) in PlayerCeiling.skillRoom {
                weighted[keyPath: skill.key] = room * (0.8 + 0.4 * drills.filmWeight(for: skill.key))
            }
            let factor = PlayerCeiling.positionRoomFactor(player.position)
            if factor > 0 { fit = weighted.grade(at: player.position) / factor }
        }
        return DevelopmentSituation(age: player.age, position: player.position, current: current,
                                    potential: potentialRead(of: player, observer: observer), role: role,
                                    teaching: teaching, strongCoach: strength >= 75, weakCoach: strength <= 55,
                                    mentor: club.flatMap { mentorRead(for: player, on: $0, observer: observer) },
                                    roleFit: fit)
    }

    /// The veteran a club expects to mentor a player and how much he should help. Inside the player's own club
    /// this is the engine's pairing from true grades; another club judges the same room by its own reads.
    internal func mentorRead(for player: Athlete, on club: GameClub, observer: Int) -> (name: String, boost: Double)? {
        guard player.age < PlayerCeiling.declineAge(player.position) - 1 else { return nil }
        if club.id == observer {
            return mentoring(on: club)[player.id].map { (inlineNameWithOverall($0.mentor, observer: observer), $0.boost) }
        }
        var best: (mentor: Athlete, strength: Double)?
        for veteran in club.players where Mentoring.isVeteranMentor(veteran, for: player) {
            let strength = Mentoring.strength(rating: mentoringRating(of: veteran, observer: observer),
                                              mentorGrade: overallRead(of: veteran, by: observer))
            guard strength > 0 else { continue }
            if strength > (best?.strength ?? 0) || (strength == best?.strength && veteran.id < best!.mentor.id) {
                best = (veteran, strength)
            }
        }
        return best.map { (inlineNameWithOverall($0.mentor, observer: observer), $0.strength) }
    }
}
