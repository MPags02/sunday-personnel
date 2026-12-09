import Foundation

/// The staff secures two-deep coverage where possible, then allocates the remaining
/// places across positions. Keeping an extra returner can cost a spot in another room.
struct CampDepth {
    var order: [Position: [Athlete]]
    var slots: [Position: Int]
    private let scores: [Int: Double]

    /// `read` and `assessment` are the club's evidence-based read of each skill and of his overall. Without them,
    /// the staff uses a read with no film behind it.
    static func score(_ p: Athlete, club: GameClub, film: PlayerLine?, read: Skills? = nil, assessment: Int? = nil,
                      role: PlayerRole? = nil) -> Double {
        let role = role ?? PlayerRole.preferred(at: p.position, in: club.plan)
        let skills = read ?? Self.neutralRead(p, club: club)
        let grade = role.estimate(p, baseline: assessment ?? Evaluation.grade(p, observer: club.id), read: skills)
        let youth = Double(max(0, 25 - p.age)) * 0.65
        let camp = p.position == .k ? film?.campPlacekickAdjustment ?? 0 : filmAdjustment(film)
        return Double(grade) + youth - Double(min(6, p.weeksOut)) * 1.5 + camp
    }

    private static func neutralRead(_ p: Athlete, club: GameClub) -> Skills {
        Evaluation.skillRead(p, observer: club.id, margin: Evaluation.observationMargin(evidence: 0, scoutQuality: 65))
    }

    /// `pairsTightEnds`: a rival staff keeps the end who best fills the job beside its lead end second (#305).
    /// `plansAhead`: a rival staff weighs a reserve's place by what age will take from him over the next two
    /// seasons (#579). Its starters are still chosen on what they are today.
    init(club: GameClub, film: [Int: PlayerLine], protected: Set<Int>, returnMerit: [Int: Double] = [:],
         reads: [Int: Skills] = [:], assessments: [Int: Int] = [:], pairsTightEnds: Bool = false,
         plansAhead: Bool = false) throws {
        var scores = Dictionary(uniqueKeysWithValues: club.players.map { p in
            (p.id, Self.score(p, club: club, film: film[p.id], read: reads[p.id], assessment: assessments[p.id]) + (returnMerit[p.id] ?? 0))
        })
        if plansAhead {
            let today = scores
            for (position, group) in Dictionary(grouping: club.players, by: \.position) {
                let ranked = group.sorted { a, b in today[a.id] != today[b.id] ? today[a.id]! > today[b.id]! : a.id < b.id }
                for reserve in ranked.dropFirst(position.startingJobs(in: club.plan)) {
                    scores[reserve.id]! -= Aging.reserveOutlook(age: reserve.age, position: position)
                }
            }
        }
        self.scores = scores
        order = Dictionary(grouping: club.players, by: \.position).mapValues { group in
            group.sorted { a, b in
                if protected.contains(a.id) != protected.contains(b.id) { return protected.contains(a.id) }
                if scores[a.id] != scores[b.id] { return scores[a.id]! > scores[b.id]! }
                return a.id < b.id
            }
        }
        if pairsTightEnds, protected.isEmpty, let ends = order[.te], ends.count >= 3 {
            let lead = ends[0]
            let partner = TightEndPair.partnerRole(beside: lead, read: reads[lead.id] ?? Self.neutralRead(lead, club: club))
            func partnerScore(_ p: Athlete) -> Double {
                Self.score(p, club: club, film: film[p.id], read: reads[p.id], assessment: assessments[p.id], role: partner)
                    + (returnMerit[p.id] ?? 0)
            }
            let second = ends.dropFirst().max { a, b in
                let x = partnerScore(a), y = partnerScore(b)
                return x == y ? a.id > b.id : x < y
            }!
            order[.te] = [lead, second] + ends.dropFirst().filter { $0.id != second.id }
        }
        slots = [:]
        for pos in Position.allCases {
            let guaranteed = order[pos]?.filter { protected.contains($0.id) }.count ?? 0
            slots[pos] = max(pos.minimumRosterDepth, guaranteed)
        }
        let reserved = slots.values.reduce(0,+)
        guard reserved <= 53 else { throw CampError.protected }
        for _ in reserved..<53 {
            var best: Position?
            var bestValue = -Double.infinity
            for pos in Position.allCases where pos != .k && pos != .p {
                let count = slots[pos, default: 0], group = order[pos] ?? []
                let next = count < group.count ? scores[group[count].id]! : 48
                let extra = count - (pos.rosterSize - 1)
                let injuries = group.prefix(count).filter { $0.weeksOut > 0 }.count
                let scheme: Double
                switch pos {
                case .cb: scheme = 6 * club.plan.baseNickelRate
                case .wr: scheme = club.plan.offense == .spread ? 4 : 0
                case .te: scheme = club.plan.offense == .protected ? 4 : 0
                case .rb: scheme = club.plan.offense == .zone ? 3 : 0
                default: scheme = 0
                }
                let value = next - Double(extra) * 13 + Double(min(injuries, 2)) * 4 + scheme
                if value > bestValue { best = pos; bestValue = value }
            }
            if let best { slots[best, default: 0] += 1 }
        }
    }

    /// Price the whole proposed chart before releasing anyone. A guaranteed reserve can
    /// cost less to keep than the minimum salary for the player taking his place.
    mutating func affordableRoster(for club: GameClub, ledger: LeagueMarket, protected: Set<Int>) throws -> Set<Int> {
        var seats: [(position: Position, player: Athlete?)] = []
        for pos in Position.allCases {
            let group = order[pos] ?? []
            for i in 0..<slots[pos, default: 0] { seats.append((pos, i < group.count ? group[i] : nil)) }
        }
        var kept = Set(seats.compactMap { $0.player?.id })
        // Incremental cost versus releasing this contract and hiring a minimum-salary player.
        let costs = Dictionary(uniqueKeysWithValues: club.players.map { p in
            let current = ledger.contracts[p.id], later = ledger.extensions[p.id]
            // An agreed extension's unpaid signing bonus comes due on a cut too (#349).
            let due = ledger.releaseCharges(for: p.id).first ?? 0
            return (p.id, (current?.salaries.first ?? later?.current ?? 0) - due - ledger.bonusAcceleration(for: p.id) - 750)
        })
        var spend = ledger.committed(club, everyContract: true) + (53 - club.players.count) * 750
        for p in club.players where !kept.contains(p.id) { spend -= costs[p.id]! }
        let cap = ledger.adjustedCap(for: club.id)
        while spend > cap {
            let gap = spend - cap
            let available: [Athlete?] = [nil] + club.players.filter { !kept.contains($0.id) }
            var best: (seat: Int, player: Athlete?, saving: Int, lossPerDollar: Double)?
            for (index, seat) in seats.enumerated() where !protected.contains(seat.player?.id ?? -1) {
                for candidate in available {
                    if let candidate, candidate.position != seat.position && slots[seat.position, default: 0] <= seat.position.minimumRosterDepth { continue }
                    let saving = (seat.player.flatMap { costs[$0.id] } ?? 0) - (candidate.flatMap { costs[$0.id] } ?? 0)
                    guard saving > 0 else { continue }
                    let loss = (seat.player.flatMap { scores[$0.id] } ?? 48) - (candidate.flatMap { scores[$0.id] } ?? 48)
                    let rate = loss / Double(min(saving, gap))
                    if best == nil || rate < best!.lossPerDollar || (rate == best!.lossPerDollar && saving > best!.saving) {
                        best = (index, candidate, saving, rate)
                    }
                }
            }
            guard let best else { throw protected.isEmpty ? CampError.cap : CampError.protected }
            let previous = seats[best.seat]
            if let p = previous.player { kept.remove(p.id) }
            let pos = best.player?.position ?? previous.position
            slots[previous.position, default: 0] -= 1
            slots[pos, default: 0] += 1
            seats[best.seat] = (pos, best.player)
            if let p = best.player { kept.insert(p.id) }
            spend -= best.saving
        }
        return kept
    }

    static func recruitingGrade(_ player: Athlete, for club: GameClub, camp: PlayerLine?, lastSeason: PlayerLine?,
                                read: Skills? = nil, assessment: Int? = nil) -> Double {
        score(player, club: club, film: camp, read: read, assessment: assessment) + 0.8 * filmAdjustment(lastSeason)
    }

    static func filmAdjustment(_ line: PlayerLine?) -> Double {
        guard let line else { return 0 }
        let teams = min(3, Double(line.specialSnaps ?? 0) / 8) + min(4, Double(line.puntStops ?? 0) * 1.5)
        return positionFilm(line) + teams
    }

    static func positionFilm(_ line: PlayerLine?) -> Double {
        guard let line else { return 0 }
        var football = 0.0
        if line.attempts > 0 {
            football += Double(line.passYards - line.attempts * 6 + line.passTD * 10 - line.interceptions * 32) / Double(line.attempts + 22)
        }
        if line.targets > 0 { football += Double(line.receivingYards - 6 * line.targets) / Double(line.targets + 10) }
        if line.rushes > 0 { football += Double(line.rushYards - 4 * line.rushes) / Double(line.rushes + 8) }
        if let f = line.film {
            if let work = f.assignments?.checkdowns {
                football += work.windowsDeniedAboveExpected * 14 / Double(work.targets + 12)
            }
            if let work = f.assignments?.pickups {
                football += work.contactsAboveExpected * 14 / Double(work.sets + 12)
            }
            let expectedAllowed = f.blockingReference.expectedPressures(total: f.passBlocks, legacyRate: 1.0 / 6)
            football += (expectedAllowed - Double(f.firstPressuresAllowed)) / Double(10 + f.passBlocks) * 18
            let routes = f.assignments?.secondRoutes
            let reads = f.firstReads + (routes?.reads ?? 0)
            football += Double(2 * (f.wonWindow + (routes?.openings ?? 0)) - reads) / Double(8 + reads) * 3
            if let work = f.assignments?.secondCoverage {
                football += work.windowsDeniedAboveExpected * 6 / Double(8 + work.reads)
            }
            football += (f.expectedOpenWindows(legacyRate: 0.50) - Double(f.openWindowsAllowed ?? 0)) / Double(8 + (f.coverageReads ?? 0)) * 6
            let rushes = f.rushOpportunities ?? 0
            let expectedCreated = f.rushingReference.expectedPressures(total: rushes, legacyRate: 0.20)
            football += (Double(line.firstPressures) - expectedCreated) / Double(8 + rushes) * 15
        }
        if let p = line.punting { football += Double(p.net - p.expectedNet) / Double(12 + p.punts) * 0.35 }
        return max(-6, min(6, football))
    }
}

extension Career {
    func campRecruitingGrade(_ player: Athlete, for club: GameClub, ledger: LeagueMarket) -> Double {
        let position = CampDepth.recruitingGrade(player, for: club, camp: preseasonStatistics?[player.id],
                                                  lastSeason: ledger.lastSeason[player.id], read: staffSkills(of: player, for: club.id),
                                                  assessment: staffGrade(of: player, for: club.id))
        return position + campReturnMerit(player, for: club, ledger: ledger)
    }

    func campReturnMerit(_ player: Athlete, for club: GameClub, ledger: LeagueMarket) -> Double {
        func observations(_ id: Int) -> PlayerLine {
            var regular = ledger.lastSeason[id] ?? PlayerLine()
            if let exhibition = preseasonStatistics?[id] { regular.add(exhibition) }
            return regular
        }
        return ReturnJobValue.assess(player, club: club, film: observations(player.id), weeks: 18,
                                     filmFor: observations) { staffGrade(of: $0, for: club.id) }?.depthMerit ?? 0
    }

    /// Price a real offer for the assignment left open after cuts, using the players and guarantees still on the roster.
    func campSigning(at position: Position, for club: GameClub, ledger: LeagueMarket, pool: [Athlete],
                     excluding released: Set<Int>, budget: Int) throws -> (index: Int, terms: Deal)? {
        guard budget >= 750 else { return nil }
        let ranked = pool.indices.compactMap { index -> (index: Int, merit: Double)? in
            let player = pool[index]
            guard player.position == position, player.weeksOut == 0, !released.contains(player.id) else { return nil }
            return (index, campRecruitingGrade(player, for: club, ledger: ledger))
        }.sorted { left, right in
            if left.merit != right.merit { return left.merit > right.merit }
            let a = pool[left.index], b = pool[right.index]
            return a.age == b.age ? a.id < b.id : a.age < b.age
        }

        var buyer = self
        buyer.clubs[club.id] = club
        buyer.market = ledger
        let funding = (0..<RookieScale.undraftedYears).map { buyer.signingRoom(ledger, club: club, signing: position, offset: $0) }
        var best: (index: Int, terms: Deal, merit: Double)?
        for candidate in ranked {
            if let best, candidate.merit < best.merit { break }
            let player = pool[candidate.index]
            let value = buyer.evaluation(of: player, for: club.id)
            let annual = min(budget, value.estimate)
            let terms = try value.undraftedOffer ?? Deal(annual: annual, years: 1, guaranteed: annual / 4, shape: .even)
            guard terms.current <= budget, terms.fits(room: funding) else { continue }
            let personal = buyer.agentEvaluation(of: player, for: club.id)
            guard Evaluation.appeal(of: terms, to: player, club: club, value: personal) >= ledger.acceptanceTarget(for: personal) else { continue }
            if let best, (terms.current, terms.guaranteed) >= (best.terms.current, best.terms.guaranteed) { continue }
            best = (candidate.index, terms, candidate.merit)
        }
        return best.map { ($0.index, $0.terms) }
    }
}

public struct CampPlayer: Identifiable {
    public enum Decision: String { case keep = "Keep", release = "Release", sign = "Sign" }
    public let athlete: Athlete
    public let decision: Decision
    public let protected: Bool
    public let role: String
    public let rosterNote: String
    public let evidence: String
    /// The incumbent's most recent dated regular-season workload. Proposed signings keep it in `evidence`.
    public let previousWork: String?
    public let capHit, releaseCharge: Int
    public let projectedRank: Int?
    public var id: Int { athlete.id }
    public var positionLabel: String {
        guard decision == .sign, let projectedRank else { return athlete.position.rawValue }
        return "\(athlete.position.rawValue)\(projectedRank)"
    }
}

public struct CampProjection {
    public let players: [CampPlayer]
    public let capRoom: Int
    public let protectionChanges: [CampRosterChange]

    public var protectionSummary: String? {
        guard !protectionChanges.isEmpty else { return nil }
        if protectionChanges.count <= 2 { return protectionChanges.map(\.summary).joined(separator: " · ") }
        return "\(protectionChanges.count) changes to the proposed 53"
    }
}

public struct CampRosterChange: Identifiable {
    public enum Decision: String { case keep = "Keep", release = "Release", sign = "Sign", skipSigning = "Drop signing" }
    public let athlete: Athlete
    public let decision: Decision
    public var id: String { "\(decision.rawValue)-\(athlete.id)" }
    public var summary: String {
        switch decision {
        case .keep: return "Keep \(athlete.name)"
        case .release: return "Release \(athlete.name)"
        case .sign: return "Sign \(athlete.name)"
        case .skipSigning: return "Skip signing \(athlete.name)"
        }
    }

    static func compare(staff: [Athlete], proposed: [Athlete], inCamp: Set<Int>) -> [Self] {
        func onChart(_ athlete: Athlete, _ chart: [Athlete]) -> Bool {
            // Two alternative plans can generate different emergency players with the same next ID.
            chart.contains { $0.id == athlete.id && $0.position == athlete.position && $0.name == athlete.name }
        }
        let added = proposed.filter { !onChart($0, staff) }.map {
            Self(athlete: $0, decision: inCamp.contains($0.id) ? .keep : .sign)
        }
        let removed = staff.filter { !onChart($0, proposed) }.map {
            Self(athlete: $0, decision: inCamp.contains($0.id) ? .release : .skipSigning)
        }
        return added + removed
    }
}

public extension Career {
    mutating func setCampProtection(_ id: Int, keep: Bool) throws {
        guard let club = userClub, market?.phase == .camp, clubs[club].players.contains(where: { $0.id == id }) else { throw DealError.notEligible }
        var picks = campProtected ?? []
        if keep {
            guard picks.insert(id).inserted else { return }
            var trial = self
            trial.campProtected = picks
            try trial.completeCampRoster(for: club)
        } else { picks.remove(id) }
        campProtected = picks
    }

    func campProjection(for club: Int) throws -> CampProjection {
        guard market?.phase == .camp, clubs.indices.contains(club) else { throw DealError.wrongPhase }
        var next = self
        try next.completeCampRoster(for: club)
        let team = next.clubs[club], ledger = next.market!
        let old = Set(clubs[club].players.map(\.id)), kept = Set(team.players.map(\.id))
        let all = clubs[club].players + team.players.filter { !old.contains($0.id) }
        let rows: [CampPlayer] = all.map { p in
            let decision: CampPlayer.Decision = !old.contains(p.id) ? .sign : kept.contains(p.id) ? .keep : .release
            let deal = decision == .release ? market?.contracts[p.id] : ledger.contracts[p.id]
            let role = PlayerRole.preferred(at: p.position, in: team.plan).name
            let evidence = campEvidence(for: p, signing: decision == .sign)
            let previousWork = decision == .sign ? nil : latestStatSeason(for: p.id).flatMap { season in
                season.line.snaps > 0 ? "\(season.year) regular season · \(season.line.snapSummary(at: p.position))" : nil
            }
            let depth = team.depth(at: p.position)
            let rank = depth.firstIndex(where: { $0.id == p.id }).map { $0 + 1 }
            let note: String
            if let rank {
                note = "Projects as \(p.position.rawValue)\(rank) on a depth chart carrying \(depth.count) at the position."
            } else {
                let available = depth.filter { $0.weeksOut == 0 }
                let cover = available.last.map { "\(inlineNameWithOverall($0, observer: club)) would be the last healthy \(p.position.rawValue) on the chart." }
                    ?? "The proposed depth chart has no healthy \(p.position.rawValue)."
                let destination = p.age <= 25 && (deal?.years ?? 0) > 0 ? "Subject to waivers." : "Would enter free agency."
                note = "\(cover) \(destination)"
            }
            let releaseCharge = (market?.releaseCharges(for: p.id).first ?? 0) + (market?.remainingBonus(for: p.id) ?? 0)
            return CampPlayer(athlete: p, decision: decision, protected: campProtected?.contains(p.id) == true && club == userClub,
                              role: role, rosterNote: note, evidence: evidence, previousWork: previousWork, capHit: deal?.current ?? 0,
                              releaseCharge: releaseCharge, projectedRank: rank)
        }
        var changes: [CampRosterChange] = []
        if club == userClub, campProtected?.isEmpty == false {
            var staff = self
            staff.campProtected = nil
            if (try? staff.completeCampRoster(for: club)) != nil {
                changes = CampRosterChange.compare(staff: staff.clubs[club].players, proposed: team.players, inCamp: old)
            }
        }
        return CampProjection(players: rows, capRoom: ledger.capRoom(for: team), protectionChanges: changes)
    }

    private func campEvidence(for player: Athlete, signing: Bool) -> String {
        var notes = [player.weeksOut > 0 ? "Out \(player.weeksOut) wk" : "Healthy"]
        guard let line = preseasonStatistics?[player.id], line.snaps > 0 else {
            if signing, let season = latestStatSeason(for: player.id), season.line.snaps > 0 {
                notes.append("\(season.year) regular season")
                notes.append(season.line.headline(at: player.position))
            } else {
                notes.append("No preseason snaps")
            }
            return notes.joined(separator: " · ")
        }
        if player.position == .k {
            return ([line.campPlacekickSummary] + notes).joined(separator: " · ")
        }
        if [.ot, .og, .c].contains(player.position), let headline = line.protectionHeadline {
            return ([headline] + notes + line.supportingFacts(at: player.position)).joined(separator: " · ")
        }
        notes += ["\(line.snaps) snaps", "\(line.specialSnaps ?? 0) on special teams"]
        notes += line.film?.assignments?.summary ?? []
        if let sample = line.film?.blockingReference { notes.append("Protection · " + sample.summary) }
        if let sample = line.film?.rushingReference { notes.append("Rush · " + sample.summary) }
        if line.attempts > 0 { notes.append("\(line.completions)/\(line.attempts) passing, \(line.passYards) yd, \(line.interceptions) INT") }
        if line.targets > 0 { notes.append("\(line.catches)/\(line.targets) receiving, \(line.receivingYards) yd") }
        if line.rushes > 0 { notes.append("\(line.rushYards) yd on \(line.rushes) carries") }
        if let f = line.film {
            if f.passBlocks > 0 { notes.append("\(f.pressuresAllowed) pressures allowed on \(f.passBlocks) blocks") }
            if let firstReads = f.firstReadWindowSummary { notes.append(firstReads) }
            if let rushes = f.rushOpportunities, rushes > 0 { notes.append("\(line.pressures) pressures on \(rushes) rushes") }
        }
        if let returns = line.returns, returns > 0 { notes.append("\(line.returnYards ?? 0) yd on \(returns) returns") }
        if let downed = line.downedPuntFact { notes.append(downed) }
        if let stops = line.puntStops, stops > 0 { notes.append("\(stops) punt coverage stops under 10 yards") }
        if let punting = line.punting { notes.append(punting.summary) }
        if line.fieldGoalAttempts > 0 { notes.append("\(line.fieldGoals)/\(line.fieldGoalAttempts) field goals") }
        return notes.joined(separator: " · ")
    }
}
