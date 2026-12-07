import Foundation

public struct WeeklyGamePlan {
    public let team: GameClub
    public let protectionNote, coverageNote: String
    public let protectionMatchup: ProtectionDuel?
    public let readOptionNote: String?
}

public extension Career {
    /// The special-teams staff's film read of each opposing returner: yards per return above an ordinary return, shrunk
    /// toward ordinary. A coordinator who reads film well needs fewer returns to trust it (#258).
    private func returnFilm(for rival: Int, kickoffs: Bool, reader: Int) -> [Int: Double]? {
        let current = teamStatistics?[rival] ?? [:]
        let ordinary = kickoffs ? OrdinaryKickoff.ordinaryReturn : 10
        let shrink = 12 * StaffPlan.ordinaryAdaptation / max(0.2, staffMember(.special, club: reader).map { Double($0.adaptation) / 100 }
            ?? clubs[reader].plan.specialTeamsAdaptation ?? StaffPlan.ordinaryAdaptation)
        var returns = [Int: Double]()
        for player in clubs[rival].players {
            let recent = kickoffs ? current[player.id]?.returnBreakdown?.kickoffs : current[player.id]?.returnBreakdown?.punts
            let prior = kickoffs ? market?.lastSeason[player.id]?.returnBreakdown?.kickoffs : market?.lastSeason[player.id]?.returnBreakdown?.punts
            let attempts = Double(recent?.attempts ?? 0) + 0.4 * Double(prior?.attempts ?? 0)
            guard attempts > 0 else { continue }
            let yards = Double(recent?.yards ?? 0) + 0.4 * Double(prior?.yards ?? 0)
            returns[player.id] = (yards - ordinary * attempts) / (attempts + shrink)
        }
        return returns.isEmpty ? nil : returns
    }

    /// The club's read of the opponent's healthy players, for game-day choices that weigh them.
    internal func opponentRead(by observer: Int, of opponent: GameClub) -> [Int: Skills] {
        var read: [Int: Skills] = [:]
        // A scripted stand-in (negative id) has no scouting file. The staff takes him as listed.
        // The head coach turns the scouting file into a game plan. A poor evaluator misjudges opposing players in
        // game week, and his calls that weigh them follow the misjudgment (#489). The miss has its own stream.
        let miss = staffMember(.head, club: observer)?.gameWeekMiss ?? 0
        for player in opponent.players where player.weeksOut == 0 && player.id >= 0 {
            var seen = staffSkills(of: player, for: observer)
            if miss > 0 {
                let moment = UInt64(truncatingIfNeeded: year) << 40 ^ UInt64(truncatingIfNeeded: week) << 32 ^ UInt64(truncatingIfNeeded: observer) << 24
                var stream = RandomSource(seed: UInt64(truncatingIfNeeded: player.id) &* 0x9e3779b97f4a7c15 ^ moment ^ 0x51ed270b3a6f9c1d)
                // Four draws make a bell-shaped miss with a spread of one before scaling.
                let offset = (stream.unit() + stream.unit() + stream.unit() + stream.unit() - 2) * 1.732 * miss
                seen.power += offset
                seen.speed += offset
                seen.technique += offset
                seen.awareness += offset
                seen.hands += offset
            }
            read[player.id] = seen
        }
        return read
    }

    func weeklyPlan(for id: Int, against rival: Int) -> WeeklyGamePlan {
        var team = clubs[id]
        team.plan.opponentRead = opponentRead(by: id, of: clubs[rival])
        team.plan.scrimmageLoad = returnWorkload(for: id)
        team.plan.backfieldForm = backfieldForm(for: id)
        if id == userClub { team.plan.gmLineup = true }
        team.plan.opponentPuntReturns = returnFilm(for: rival, kickoffs: false, reader: id)
        team.plan.opponentKickReturns = returnFilm(for: rival, kickoffs: true, reader: id)
        team.plan.opponentPassingDowns = passingDownRead(of: rival)
        team.plan.opponentHeavyRead = heavyPersonnelRead(of: rival)
        let opponent = clubs[rival]
        if team.plan.sneakPreference == nil { team.plan.sneakPreference = staffOffice?.offensiveCaller(at: id)?.sneakPreference }
        if team.plan.receiverMotionPreference == nil {
            team.plan.receiverMotionPreference = staffOffice?.offensiveCaller(at: id)?.receiverMotionPreference
        }
        if team.plan.fourthDownWillingness == nil { team.plan.fourthDownWillingness = staffMember(.head, club: id)?.fourthDownWillingness }
        let adjustment = team.plan.adaptation ?? 0.5
        let coordinator = staffMember(.defense, club: id)
        let defensiveAdjustment = coordinator.map { Double($0.adaptation) / 100 } ?? team.plan.defensiveAdaptation ?? 0.5
        team.plan.defensiveAdaptation = defensiveAdjustment
        if let special = staffMember(.special, club: id) {
            team.plan.specialTeamsTeaching = Double(special.teaching) / 100
            team.plan.specialTeamsAdaptation = Double(special.adaptation) / 100
        }
        func starter(_ club: GameClub, _ position: Position) -> Athlete? {
            club.depth(at: position).first { $0.weeksOut == 0 }
        }

        // Use the same mirrored front and healthy lineup that the opening series will use.
        var matchups: [ProtectionDuel] = []
        if let offense = try? AvailableRoster(team), let defense = try? AvailableRoster(opponent) {
            for left in [true, false] {
                let group = Formation(attackers: offense, defenders: defense, nickel: false, heavy: false,
                                      targetDraw: 0, leftEdge: left, offensiveWear: [:], defensiveWear: [:])
                // The staff weighs the opposing rushers through its film read, not their true ratings.
                matchups += [group.plannedEdgeMatchup, group.plannedInteriorMatchup(overCenter: false),
                             group.plannedInteriorMatchup(overCenter: true)]
            }
        }
        func pressureRisk(_ duel: ProtectionDuel) -> Double {
            guard let film = statistics[duel.blocker.id]?.film, film.passBlocks >= 25 else { return duel.advantage }
            let expected = film.blockingReference.expectedPressures(total: film.passBlocks, legacyRate: 0.20)
            let excess = (Double(film.firstPressuresAllowed) - expected) / Double(film.passBlocks + 35)
            return duel.advantage + min(8, max(-8, excess * 65))
        }
        let matchup = matchups.max { pressureRisk($0) < pressureRisk($1) }
        // The notes are read on the GM's screens, so each player named carries the GM's staff read of him.
        let reader = userClub ?? id
        // A scripted stand-in (negative id) has no scouting file, so he is named alone.
        func named(_ player: Athlete) -> String { player.id < 0 ? player.name : inlineNameWithOverall(player, observer: reader) }
        let baseShare = Int((team.plan.baseProtectionShare * 100).rounded())
        var protection = "No rusher needs special attention this week. The staff keeps its base plan of extra blockers on \(baseShare)% of dropbacks."
        var coverage = "The defense expects to use its normal pressure and coverage mix."
        if let quarterback = starter(team, .qb), let matchup {
            let blocker = matchup.blocker, rusher = matchup.rusher
            let risk = pressureRisk(matchup)
            if risk > 5 {
                if matchup.lane == .interior {
                    let earlier = team.plan.offense == .quick || quarterback.style.vertical > 0.55 ? 0.13 : 0.08
                    team.plan.verticalReadAdjustment = -earlier * adjustment
                    protection = "\(named(rusher)) threatens \(named(blocker)) inside. The coach wants an earlier first read, giving up some downfield shots."
                } else if team.plan.offense == .quick {
                    team.plan.verticalReadAdjustment = -0.10 * adjustment
                    team.plan.extraProtection = max(0.04, team.plan.baseProtectionShare - 0.09 * adjustment)
                    protection = "To help \(named(blocker)) against \(named(rusher)), the coach wants earlier throws and an available outlet."
                } else {
                    let extra = (quarterback.style.vertical > 0.55 ? 0.24 : 0.16) * adjustment
                    team.plan.extraProtection = min(0.94, team.plan.baseProtectionShare + extra)
                    protection = "The coach will keep a back or tight end in more often to help \(named(blocker)) against \(named(rusher)). That costs \(named(quarterback)) an outlet."
                }
            } else if risk < -6 && quarterback.style.vertical > 0.55 {
                team.plan.verticalReadAdjustment = 0.09 * adjustment
                protection = "The staff trusts its protection and gives \(named(quarterback)) more downfield reads."
            }
        }
        if let passer = starter(opponent, .qb) {
            let line = statistics[passer.id]
            let chartedThrows = line?.frequentlyThrowsDownfield
            let vertical = chartedThrows ?? (passer.style.vertical > 0.64)
            let reads = line?.film?.quarterbackReads
            let attackFirstRead = team.plan.defense == .press && reads?.oftenPressuredOnDownfieldReads == true
            if team.plan.defense == .press && (vertical || attackFirstRead) {
                team.plan.blitzRate = min(0.85, (team.plan.blitzRate ?? 0.48) + 0.12 * defensiveAdjustment)
                coverage = "More five-man rushes against \(named(passer)). Corners get less help outside."
            } else if vertical {
                team.plan.nickelRate = min(0.92, team.plan.baseNickelRate + 0.16 * defensiveAdjustment)
                team.plan.blitzRate = max(0.06, (team.plan.blitzRate ?? 0.25) - 0.09 * defensiveAdjustment)
                coverage = "More snaps with five defensive backs against \(named(passer)). Fewer pressure calls."
            } else {
                coverage = "Base pressure and coverage calls against \(named(passer))."
            }
            if attackFirstRead, let pressure = reads?.pressureSummary {
                coverage += "\n" + pressure
            } else {
                if let line, line.routeAttempts >= 30, let evidence = line.downfieldThrowEvidence {
                    coverage += "\n" + evidence
                }
                if chartedThrows == nil { coverage += "\nScouting · " + passer.style.firstReadPreference }
            }
        }
        if let back = starter(opponent, .rb), let line = statistics[back.id], line.rushes >= 18, line.rushYards >= line.rushes * 5 {
            coverage += " \(named(back)) has \(line.rushYards) yards on \(line.rushes) carries. If he keeps finding room, the staff can send a safety forward and leave less help over the top."
        }
        var readOptionNote: String?
        if let qb = starter(team, .qb), let back = starter(team, .rb), let end = starter(opponent, .edge),
           ReadOption.callShare(quarterback: qb, back: back, plan: team.plan, edge: end) >= 0.12 {
            readOptionNote = "\(named(qb)) can keep outside when the end chases \(named(back))."
        }
        return WeeklyGamePlan(team: team, protectionNote: protection, coverageNote: coverage, protectionMatchup: matchup,
                              readOptionNote: readOptionNote)
    }
}

private extension Career {
    /// Each back's carries and yards for this club this season, as his staff has seen them (#474).
    func backfieldForm(for club: Int) -> [Int: RunForm]? {
        guard let lines = teamStatistics?[club] else { return nil }
        var form: [Int: RunForm] = [:]
        for player in clubs[club].players where player.position == .rb {
            guard let line = lines[player.id], line.rushes > 0 else { continue }
            form[player.id] = RunForm(carries: line.rushes, yards: line.rushYards)
        }
        return form.isEmpty ? nil : form
    }

    func returnWorkload(for club: Int) -> [Int: Double]? {
        let completed = schedule.lazy.filter { $0.week <= 18 && $0.week < self.week && $0.played && $0.includes(club) }.count
        let current = teamStatistics?[club] ?? [:]
        let trust = min(1, Double(completed) / 4)
        func load(_ line: PlayerLine?, games: Int) -> Double {
            guard let line, games > 0 else { return 0 }
            let split = line.returnBreakdown
            let teams = line.specialSnaps ?? ((split?.kickoffs.attempts ?? 0) + (split?.punts.attempts ?? 0))
            return min(1, Double(max(0, line.snaps - teams)) / (45 * Double(games)))
        }
        var work: [Int: Double] = [:]
        for player in clubs[club].players where [.wr, .rb, .cb, .s].contains(player.position) {
            let previous = load(market?.lastSeason[player.id], games: 17)
            let recent = load(current[player.id], games: completed)
            let expected = (1 - trust) * previous + trust * recent
            if expected > 0 { work[player.id] = expected }
        }
        return work.isEmpty ? nil : work
    }
}
