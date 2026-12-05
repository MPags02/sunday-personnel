import Foundation

/// Every player has a hidden ceiling for each skill. Development closes part of the gap each
/// offseason and can never pass it. No screen, ordering or club decision reads the ceiling itself;
/// clubs see only their own potential read (`Career.potentialRead`).
enum PlayerCeiling {
    private static let salt: UInt64 = 0x51a7_c3e1_0b2d_9f47

    /// The first offseason at which a player no longer grows toward his ceiling.
    static func declineAge(_ position: Position) -> Int {
        [.qb, .k, .p].contains(position) ? 30 : 28
    }

    /// Expected overall headroom at this age for a player of average upside.
    /// Veterans keep a little room, so practice can still restore a skill after a down year.
    static func typicalRoom(age: Int, position: Position) -> Double { growthScale * baseRoom(age: age, position: position) }

    /// How much of the age table a typical player realizes as room (#251). With rookies entering at their usual
    /// growth below their prime, this sets how far a draft class climbs past where it entered.
    static let growthScale = 0.7

    private static func baseRoom(age: Int, position: Position) -> Double {
        // Passers and specialists keep learning about two years longer.
        let effective = age - ([.qb, .k, .p].contains(position) ? 2 : 0)
        switch effective {
        case ...20: return 21
        case 21: return 19
        case 22: return 16
        case 23: return 12.5
        case 24: return 9.5
        case 25: return 7
        case 26: return 4.5
        default: return 2.5
        }
    }

    /// Mental and technical skills have the most room to grow; speed has the least.
    static let skillRoom: [(PersonnelSkill, Double)] = [
        (.power, 0.8), (.speed, 0.35), (.technique, 1.3), (.awareness, 1.3), (.hands, 0.9), (.stamina, 0.7)
    ]

    /// Expected overall room at a position for one point of skill room.
    static func positionRoomFactor(_ position: Position) -> Double {
        var unit = Skills(power: 0, speed: 0, technique: 0, awareness: 0, hands: 0, stamina: 0)
        for (skill, weight) in skillRoom { unit[keyPath: skill.key] = weight }
        return unit.grade(at: position)
    }

    /// Each point is harder to add near the top of the scale: a skill up to 74 keeps its full room, one at 87
    /// about half and one at 94 a fifth, so few players grow into the top tier (#251).
    static func headroom(_ level: Double) -> Double {
        min(1, max(0.1, (99 - level) / 25))
    }

    /// Rookies enter below the level a typical player of their age grows into, so their prime matches today's league.
    /// The amount is the growth such a player usually realizes in the learning years he has left,
    /// which shrinks near the top of the scale like his room does.
    static func rookieHeadStart(age: Int, position: Position, level: Double) -> Double {
        let learningYears = Double(max(0, declineAge(position) - age))
        return typicalRoom(age: age, position: position) * positionRoomFactor(position) * min(0.6, 0.1 * learningYears) * headroom(level)
    }

    /// Where a player of this age enters so that a typical career takes him to `prime`.
    /// The growth he has left depends on where he enters, so the entry level is settled in two steps.
    static func entryLevel(prime: Double, age: Int, position: Position) -> Double {
        let rough = prime - rookieHeadStart(age: age, position: position, level: prime)
        return prime - rookieHeadStart(age: age, position: position, level: rough)
    }

    /// A deterministic ceiling from the league seed and player id. It never touches a shared random stream.
    static func generate(for player: Athlete, leagueSeed: UInt64) -> Skills {
        var random = RandomSource(seed: leagueSeed ^ salt ^ (UInt64(bitPattern: Int64(player.id)) &* 0x9e37_79b9_7f4a_7c15))
        // Most players have ordinary upside. A few have a great deal more than their age suggests.
        let upside = 0.25 + 1.1 * random.unit() + pow(random.unit(), 4)
        let room = typicalRoom(age: player.age, position: player.position) * upside
        var ceiling = player.skills
        for (skill, weight) in skillRoom {
            let spread = 0.6 + 0.8 * random.unit()
            let current = player.skills[keyPath: skill.key]
            let natural = max(current, min(99, current + room * weight * spread * headroom(current)))
            // Room an ordinary situation leaves out of reach (#331), so a typical career reaches what it did before.
            let margin = DevelopmentReach.shortfall(skill, ceiling: natural, position: player.position,
                                                    quality: DevelopmentReach.ordinaryQuality)
            ceiling[keyPath: skill.key] = min(99, natural + margin)
        }
        return ceiling
    }

    /// A major injury can take away speed and power for good. Mental skills keep their ceiling.
    static func afterMajorInjury(_ ceiling: Skills, player: Int, year: Int, leagueSeed: UInt64) -> Skills {
        var random = RandomSource(seed: leagueSeed ^ salt ^ 0x7c3b_a5e9_d2f1_0486 ^ (UInt64(bitPattern: Int64(player)) &* 31 &+ UInt64(year)))
        var lowered = ceiling
        lowered.speed = max(25, ceiling.speed - (1.5 + 3.5 * random.unit()))
        lowered.power = max(25, ceiling.power - (1 + 3 * random.unit()))
        return lowered
    }

    /// An expected-weeks estimate at or beyond this marks a season-altering injury.
    static let majorInjuryWeeks = 10
}

/// A visible attribute: how willing a veteran is to teach younger players at his position.
/// It changes with age and status and affects mentoring alone.
enum Mentoring {
    private static let salt: UInt64 = 0x2e94_b0c7_61d3_a85f

    static func disposition(of player: Int, leagueSeed: UInt64) -> Double {
        var random = RandomSource(seed: leagueSeed ^ salt ^ (UInt64(bitPattern: Int64(player)) &* 0x9e37_79b9_7f4a_7c15))
        return 20 + 55 * random.unit()
    }

    /// `standing` is the overall the rating is judged on: the true grade inside the club, its read outside it.
    /// `declining` is true when the player's recent season-end grades have fallen.
    static func rating(age: Int, standing: Int, declining: Bool, disposition: Double) -> Int {
        let experience = Double(min(8, max(0, age - 26))) * 3
        // A star in his prime guards his job. Past 33 he worries less about it.
        let star = Double(max(0, standing - 80)) * (age < 33 ? 1.6 : 0.5)
        let fringe = Double(max(0, 72 - standing)) * 0.5
        let value = disposition + experience - star + fringe + (declining ? 8 : 0)
        return Int(min(99, max(1, value)).rounded())
    }

    /// Mentoring lifts the yearly learning rate of a younger player at the same position.
    /// Teaching depends on the veteran's willingness and on how good he is himself.
    static func strength(rating: Int, mentorGrade: Int) -> Double {
        let quality = min(1, max(0, Double(mentorGrade - 60) / 25))
        return 0.10 * Double(rating) / 99 * quality
    }

    static func isVeteranMentor(_ mentor: Athlete, for player: Athlete) -> Bool {
        mentor.id != player.id && mentor.position == player.position && mentor.age >= 27 && mentor.age - player.age >= 4
    }
}

/// One club's read of how high a player could still go.
public struct PotentialRead: Equatable {
    public let low, high: Int
    public let peaked: Bool

    public var text: String { peaked ? "At peak" : (low == high ? String(low) : "\(low)–\(high)") }
    public var midpoint: Int { (low + high) / 2 }
}

extension Career {
    /// The league's permanent development seed. Older saves derive it from the career id.
    var leagueSeed: UInt64 {
        developmentSeed ?? id.uuidString.utf8.reduce(UInt64(0)) { ($0 &* 31) &+ UInt64($1) }
    }

    /// The player's hidden ceiling. Older saves and players created before it was assigned get the same
    /// deterministic ceiling the next offseason will store.
    func hiddenCeiling(of player: Athlete) -> Skills {
        player.ceiling ?? PlayerCeiling.generate(for: player, leagueSeed: leagueSeed)
    }

    /// Store a ceiling for every player who lacks one. Current ratings never change here.
    static func fillCeilings(_ players: inout [Athlete], leagueSeed: UInt64) {
        for index in players.indices where players[index].ceiling == nil {
            players[index].ceiling = PlayerCeiling.generate(for: players[index], leagueSeed: leagueSeed)
            players[index].ceilingAllowsForSituation = true
        }
    }

    /// Lower the physical ceilings of players whose season ended with a major injury.
    static func lowerCeilings(_ players: inout [Athlete], injuries: [Int: [InjuryRecord]], season: Int, leagueSeed: UInt64) {
        for index in players.indices {
            let id = players[index].id
            guard injuries[id]?.contains(where: { $0.year == season && $0.expectedWeeks >= PlayerCeiling.majorInjuryWeeks }) == true else { continue }
            let ceiling = players[index].ceiling ?? PlayerCeiling.generate(for: players[index], leagueSeed: leagueSeed)
            players[index].ceiling = PlayerCeiling.afterMajorInjury(ceiling, player: id, year: season, leagueSeed: leagueSeed)
        }
    }

    /// Store ceilings for a newly created league or draft class.
    mutating func assignCeilings() {
        let seed = leagueSeed
        for club in clubs.indices { Self.fillCeilings(&clubs[club].players, leagueSeed: seed) }
        if market != nil { Self.fillCeilings(&market!.freeAgents, leagueSeed: seed) }
        if var office = draft {
            for index in office.board.indices where office.board[index].athlete.ceiling == nil {
                office.board[index].athlete.ceiling = PlayerCeiling.generate(for: office.board[index].athlete, leagueSeed: seed)
                office.board[index].athlete.ceilingAllowsForSituation = true
            }
            draft = office
        }
    }

    /// The visible mentoring rating as one club reads it. A nil observer is the public read.
    public func mentoringRating(of player: Athlete, observer: Int?) -> Int {
        let standing = observer.map { club in
            clubs.indices.contains(club) && clubs[club].players.contains { $0.id == player.id } ? player.grade : overallRead(of: player, by: club)
        } ?? overallRead(of: player, by: nil)
        return Mentoring.rating(age: player.age, standing: standing, declining: isDeclining(player.id),
                                disposition: Mentoring.disposition(of: player.id, leagueSeed: leagueSeed))
    }

    /// The engine's own mentoring rating for a rostered veteran, from his true grade.
    func clubMentoringRating(of player: Athlete) -> Int {
        Mentoring.rating(age: player.age, standing: player.grade, declining: isDeclining(player.id),
                         disposition: Mentoring.disposition(of: player.id, leagueSeed: leagueSeed))
    }

    /// Two filed season-end grades show a drop of at least three points.
    func isDeclining(_ player: Int) -> Bool {
        let grades = priorSeasons(player).compactMap(\.grade)
        guard grades.count >= 2 else { return false }
        return grades[grades.count - 1] <= grades[grades.count - 2] - 3
    }

    /// For each young player, the best willing veteran teammate at his position and the boost he gives.
    /// Each pairing stands on its own, so a player's mentor does not depend on who else is in the room.
    func mentoring(on club: GameClub) -> [Int: (mentor: Athlete, boost: Double)] {
        var best: [Int: (mentor: Athlete, strength: Double)] = [:]
        for player in club.players where player.age < PlayerCeiling.declineAge(player.position) - 1 {
            for veteran in club.players where Mentoring.isVeteranMentor(veteran, for: player) {
                let strength = Mentoring.strength(rating: clubMentoringRating(of: veteran), mentorGrade: veteran.grade)
                guard strength > 0 else { continue }
                if strength > (best[player.id]?.strength ?? 0)
                    || (strength == best[player.id]?.strength && veteran.id < best[player.id]!.mentor.id) {
                    best[player.id] = (veteran, strength)
                }
            }
        }
        return best.mapValues { ($0.mentor, $0.strength) }
    }

    /// One club's projection of the best overall it expects the player to reach as he develops.
    /// Its own players' current overall is known exactly; a rival starts from its scout's grade.
    public func potentialRead(of player: Athlete, observer: Int) -> PotentialRead {
        let employingClub = clubs.first { $0.players.contains { $0.id == player.id } }
        let own = employingClub?.id == observer
        let current = own ? player.grade : staffGrade(of: player, for: observer)
        let history = priorSeasons(player.id)
        let seasons = history.count + (own ? 1 : 0)
        let forecast = potentialCareerPath(for: player, at: employingClub, observer: observer, recent: history.last)
        return potentialRead(of: player, current: current, seasons: seasons, observer: observer,
                             quality: proScoutQuality(for: player.position, club: observer), forecast: forecast)
    }

    private func potentialCareerPath(for player: Athlete, at club: GameClub?, observer: Int, recent: PlayerSeason?) -> PotentialCareerPath {
        let position = player.position
        var expectedWork = 0.48
        if let club, let depth = club.depth(at: position).firstIndex(where: { $0.id == player.id }) {
            expectedWork = depth < position.startingJobs(in: club.plan) ? 0.76 : 0.23
        }
        let specialist = position == .k || position == .p
        let recordedWork = recent.map { min(1, Double($0.line.positionSnaps(at: position)) / (specialist ? 100 : 600)) }
        let workload = recordedWork.map { 0.55 * $0 + 0.45 * expectedWork } ?? expectedWork
        let coach = club?.id == observer ? staffMember(.development, club: observer) : nil
        let teaching = Double((coach?.teaching ?? 65) + (coach?.specialty == position ? 7 : 0)) / 65
        return PotentialCareerPath(age: player.age, position: position, workload: workload, teaching: teaching,
                                   workloadUncertainty: recordedWork == nil ? 0.32 : 0.22)
    }

    /// A draft prospect's potential read, built on the club's current college estimate.
    public func potentialRead(of prospect: Prospect, observer: Int) -> PotentialRead {
        let estimate = prospect.scoutingEstimate(observer: observer)
        let forecast = potentialCareerPath(for: prospect.athlete, at: nil, observer: observer, recent: nil)
        return potentialRead(of: prospect.athlete, current: (estimate.low + estimate.high) / 2, seasons: 0, observer: observer,
                             quality: proScoutQuality(for: prospect.athlete.position, club: observer), forecast: forecast)
    }

    func potentialRead(of player: Athlete, current: Int, seasons: Int, observer: Int, quality: Int,
                       forecast: PotentialCareerPath? = nil) -> PotentialRead {
        let decline = PlayerCeiling.declineAge(player.position)
        guard player.age < decline else { return PotentialRead(low: current, high: current, peaked: true) }
        let position = player.position
        let ceiling = hiddenCeiling(of: player)
        // Scouts project an ordinary development situation (#331).
        let reachable = DevelopmentReach.applies(to: player) ? DevelopmentReach.ordinaryReach(ceiling, position: position) : ceiling
        let trueRoom = max(0, reachable.grade(at: position) - player.skills.grade(at: position))
        // Upside is skewed: a few players have far more room, so the usual player has a little less than the average.
        let typical = 0.9 * PlayerCeiling.typicalRoom(age: player.age, position: position) * PlayerCeiling.positionRoomFactor(position)
            * PlayerCeiling.headroom(Double(current))
        let evidence = min(1, Double(seasons) / 4)
        // Scouts read headroom from what the tape shows, so outliers are pulled toward the typical player.
        let trust = 0.5 + 0.4 * evidence
        let estimatedRoom = typical + trust * (trueRoom - typical)
        let margin = max(1.5, (5.0 + Double(65 - quality) * 0.10) / (1 + Double(seasons) * 0.5))
        var random = RandomSource(seed: UInt64(bitPattern: Int64(player.id)) &* 0x6a09_e667_f3bc_c909
                                  &+ UInt64(bitPattern: Int64(observer + 2)) &* 0xbb67_ae85_84ca_a73b)
        let error = (random.unit() * 2 - 1) * margin
        if let forecast {
            return forecast.range(current: current, room: max(0, estimatedRoom + error), scoutingMargin: margin)
        }
        // Rival draft valuation uses the staff's developmental upside read.
        // Fewer learning years left means less of the room can still be reached.
        let time = min(1, Double(decline - player.age) / 4)
        let center = min(99, Double(current) + max(0, (estimatedRoom + error) * time))
        let radius = max(1, (0.85 * margin * time).rounded())
        let low = min(99, max(current, Int((center - radius).rounded())))
        let high = max(low, min(99, Int((center + radius).rounded())))
        return PotentialRead(low: low, high: high, peaked: false)
    }
}

/// A forecast uses the club's expected work now and allows for both less and more game exposure.
/// The same age curve that drives a player's actual development bounds the gain each year.
struct PotentialCareerPath {
    let age: Int
    let position: Position
    let workload, teaching, workloadUncertainty: Double

    func range(current: Int, room: Double, scoutingMargin: Double) -> PotentialRead {
        let lowWork = max(0, workload - workloadUncertainty)
        let highWork = min(1, workload + workloadUncertainty)
        let lowGain = peak(estimatedRoom: max(0, room - scoutingMargin * 0.65), gameWork: lowWork)
        let highGain = peak(estimatedRoom: room + scoutingMargin * 0.65, gameWork: highWork)
        let low = min(99, current + Int(lowGain.rounded(.down)))
        let high = max(low, min(99, current + Int(highGain.rounded(.up))))
        return PotentialRead(low: low, high: high, peaked: false)
    }

    func peak(estimatedRoom: Double, gameWork: Double) -> Double {
        let decline = PlayerCeiling.declineAge(position)
        guard age < decline else { return 0 }
        var gain = 0.0, best = 0.0, reachable = estimatedRoom
        for nextAge in (age + 1)...decline {
            let loss = Aging.expectedLoss(age: nextAge, position: position)
            reachable -= loss
            let room = max(0, reachable - gain)
            let rate = DevelopmentWork.growthRate(age: nextAge, position: position, workload: gameWork, teaching: teaching,
                                                  preparation: CampWork.ordinaryPreparation, practiceAccess: 1,
                                                  shareAway: 0, mentor: 0)
            // Ordinary club drills and film add some learning even without a starting job.
            let practice = (0.45 + gameWork * 0.65) * teaching
            gain += min(room, room * rate + practice) - loss
            best = max(best, gain)
        }
        return best
    }
}

/// How much of his ceiling a player can ever reach where he is (#331). Coaching and the fit between his
/// game and the role his scheme gives him decide it: with the strongest teachers and a role built on his best
/// skills he can reach his ceiling, while weak teaching in a role that wastes him leaves him a few points short.
/// Playing time still sets how fast he closes the room; this sets where the room ends.
enum DevelopmentReach {
    /// Overall points left short of the ceiling with the weakest coaching and the worst fit, for typical headroom.
    static let fullShortfall = 6.0
    /// How much of the situation coaching decides; scheme fit decides the rest.
    static let coachingShare = 0.6
    /// A little above the middle of the league: strong staffs build more stars than weak ones cost, so the margin
    /// is set where the league's tiers stay where they were (#251).
    static let ordinaryQuality = 0.75

    /// 0 for the weakest development teaching in the league, 1 for the strongest. `teaching` is the
    /// ratio used in development, (teaching + specialty bonus) / 65.
    static func coachingQuality(teaching: Double) -> Double {
        min(1, max(0, (teaching * 65 - 45) / 45))
    }

    /// How well a role uses the skills his ceiling is built on, against the other jobs at his position.
    /// 0.5 is an ordinary fit; a role built on his best skills is near 1, one built on his weakest near 0.
    static func fit(of player: Athlete, ceiling: Skills, in role: PlayerRole) -> Double {
        var future = player
        future.skills = ceiling
        let jobs = PlayerRole.options(at: player.position).filter { !$0.chartsBackfieldProtection && !$0.chartsRunFits }
        guard jobs.count > 1 else { return 0.5 }
        let mean = jobs.map { $0.execution(on: future) }.reduce(0, +) / Double(jobs.count)
        return min(1, max(0, 0.5 + (role.execution(on: future) - mean) / 6))
    }

    /// Whether this player's ceiling leaves room for his situation. A ceiling not yet stored will.
    static func applies(to player: Athlete) -> Bool {
        player.ceiling == nil || player.ceilingAllowsForSituation == true
    }

    /// The skills an ordinary situation can reach under this ceiling.
    static func ordinaryReach(_ ceiling: Skills, position: Position) -> Skills {
        var reach = ceiling
        for (skill, _) in PlayerCeiling.skillRoom {
            reach[keyPath: skill.key] -= shortfall(skill, ceiling: ceiling[keyPath: skill.key], position: position, quality: ordinaryQuality)
        }
        return reach
    }

    static func quality(coaching: Double, fit: Double) -> Double {
        coachingShare * coaching + (1 - coachingShare) * fit
    }

    /// The part of a skill's ceiling out of reach in this situation. Near the top of the scale, where room is scarce,
    /// the shortfall shrinks with it.
    static func shortfall(_ skill: PersonnelSkill, ceiling: Double, position: Position, quality: Double) -> Double {
        let weight = PlayerCeiling.skillRoom.first { $0.0 == skill }?.1 ?? 1
        return fullShortfall / PlayerCeiling.positionRoomFactor(position) * weight * PlayerCeiling.headroom(ceiling) * (1 - quality)
    }
}
