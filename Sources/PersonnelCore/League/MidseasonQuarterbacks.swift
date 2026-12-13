import Foundation

/// A rival staff's practice projections for its healthy passers, valid while the same offense would take the field.
struct RivalPracticeRead: Codable, Equatable {
    let lineup: [Int]
    let reads: [Int: PassingProjection]
}

private final class PracticeWeek: @unchecked Sendable {
    let lock = NSLock()
    var reads: [RivalPracticeRead?]
    init(clubs: Int) { reads = Array(repeating: nil, count: clubs) }
}

private final class PracticeRoom: @unchecked Sendable {
    let lock = NSLock()
    var reads: [PassingProjection?]
    init(passers: Int) { reads = Array(repeating: nil, count: passers) }
}

struct QuarterbackOpponentWork {
    let club, opponent: Int
    let plays, yards: Double
}

extension QuarterbackOpponentWork: Equatable {}

extension PlayerLine {
    /// Passing practice includes scrambles. Allow for a proven designed-running role if the
    /// same staff would call fewer keeps with the challenger. A large passing edge can outweigh it.
    func missingKeeperYards(currentShare: Double, challengerShare: Double) -> Double {
        guard let keeps = rushUsage?.runs[.optionKeep], keeps.carries >= 12, keeps.firstDowns >= 3,
              currentShare > 0 else { return 0 }
        let lostShare = max(0, 1 - challengerShare / currentShare)
        return Double(max(0, keeps.yards)) * lostShare / Double(max(1, attempts + sacksTaken + rushes))
    }
}

extension Career {
    /// A weekly review from Week 5 through Week 17, after signings and before the next opponent (#356). A new
    /// starter needs enough local film of his own before the staff has grounds to reopen the competition.
    mutating func reviewRivalQuarterbackRooms() {
        // The season simulated before the GM's first appointment skips these reviews: nobody watches it, and
        // weekly practice simulations for every club made starting a career slow.
        guard userClub != nil, (5...17).contains(week), let local = teamStatistics, var recorded = leagueGameStats else { return }
        var work: [QuarterbackOpponentWork] = []
        for index in recorded.indices where recorded[index].year == year && recorded[index].week < week {
            work += recorded[index].memoizedQuarterbackWork()
        }
        leagueGameStats = recorded
        let byClub = Dictionary(grouping: work, by: \.club)
        let byOpponent = Dictionary(grouping: work, by: \.opponent)
        // The film on a starter does not depend on any other club's decision this week, so it is read first.
        var underReview: [(club: Int, film: Double)] = []
        for club in clubs where club.id != userClub {
            let room = club.depth(at: .qb)
            guard let incumbent = room.first, incumbent.weeksOut == 0,
                  let line = local[club.id]?[incumbent.id], line.attempts >= 140,
                  Double(line.attempts) >= 0.8 * Double(local[club.id]?.values.reduce(0) { $0 + $1.attempts } ?? 0),
                  let fixtures = byClub[club.id], fixtures.count >= 6 else { continue }
            var plays = 0.0, gap = 0.0
            for fixture in fixtures {
                let others = (byOpponent[fixture.opponent] ?? []).filter { $0.club != club.id }
                guard others.count >= 4 else { continue }
                let reference = others.reduce(0) { $0 + $1.yards } / others.reduce(0) { $0 + $1.plays }
                plays += fixture.plays
                gap += fixture.yards - reference * fixture.plays
            }
            let film = gap / plays
            guard plays >= 140, film < -0.6 else { continue }
            underReview.append((club.id, film))
        }
        // Clubs that need new practice games run them side by side (#576). A promotion changes the practice games
        // of that club's division, so a division rival reviewed after one runs its own again, as it always did.
        let stale = underReview.map(\.club).filter { rivalPracticeReads?[$0]?.lineup != practiceLineup(for: clubs[$0]) }
        let fresh = PracticeWeek(clubs: stale.count)
        let snapshot = self
        DispatchQueue.concurrentPerform(iterations: stale.count) { index in
            let read = snapshot.practiceRead(for: snapshot.clubs[stale[index]])
            fresh.lock.withLock { fresh.reads[index] = read }
        }
        var changedDivisions: Set<Int> = []
        for (id, film) in underReview {
            let club = clubs[id]
            let room = club.depth(at: .qb)
            guard let incumbent = room.first, let line = local[id]?[incumbent.id] else { continue }
            if !changedDivisions.contains(id / 4), let index = stale.firstIndex(of: id), let read = fresh.reads[index] {
                rivalPracticeReads = (rivalPracticeReads ?? [:]).merging([id: read]) { $1 }
            }
            let reads = practiceReads(for: club)
            guard let current = reads[incumbent.id] else { continue }
            let upcoming = schedule.first { $0.week >= week && $0.includes(club.id) && !$0.played }
            let opponent = upcoming.map { $0.home == club.id ? $0.away : $0.home }
            let edge = opponent.flatMap { clubs[$0].depth(at: .edge).first { $0.weeksOut == 0 } }
            let back = club.depth(at: .rb).first { $0.weeksOut == 0 }
            var winner: (Athlete, PassingProjection)?
            // The incumbent's film counts against him in yards per play, the practice comparison's own unit: each
            // yard he trails other offenses beyond the 0.6 threshold lowers the practice edge a reserve needs (#356).
            // The staff knows its own players exactly, so it never promotes a reserve who practices worse.
            var bestEdge = max(0, 1.0 + (film + 0.6))
            for reserve in room.dropFirst() where reserve.weeksOut == 0 {
                var missingRun = 0.0
                if let back, let edge {
                    let oldShare = ReadOption.callShare(quarterback: incumbent, back: back, plan: club.plan, edge: edge)
                    let newShare = ReadOption.callShare(quarterback: reserve, back: back, plan: club.plan, edge: edge)
                    missingRun = line.missingKeeperYards(currentShare: oldShare, challengerShare: newShare)
                }
                guard let read = reads[reserve.id] else { continue }
                let practiceEdge = read.turnoverAdjustedPracticeYards - current.turnoverAdjustedPracticeYards - missingRun
                guard practiceEdge > bestEdge else { continue }
                winner = (reserve, read)
                bestEdge = practiceEdge
            }
            guard let (passer, read) = winner else { continue }
            clubs[club.id].move(passer.id, to: 0)
            changedDivisions.insert(club.id / 4)
            let reason = String(format: "Staff film · %.1f adjusted yards per QB play behind other teams against the same defenses.", -film)
            market?.appendNews("\(club.name) promoted \(passer.name) over \(incumbent.name) at QB. \(reason) Same practice calls · " +
                read.campComparison(with: current), clubs: [club.id], players: [passer.id, incumbent.id])
        }
    }

    /// The staff reuses its division practice read while the same healthy passers, offensive starters and scheme
    /// would take the field this season. Any change to that lineup reruns the practice games.
    mutating func practiceReads(for club: GameClub) -> [Int: PassingProjection] {
        if let saved = rivalPracticeReads?[club.id], saved.lineup == practiceLineup(for: club) { return saved.reads }
        let read = practiceRead(for: club)
        rivalPracticeReads = (rivalPracticeReads ?? [:]).merging([club.id: read]) { $1 }
        return read.reads
    }

    /// What the practice read is valid for: the season, the scheme, the healthy passers and the offensive starters.
    func practiceLineup(for club: GameClub) -> [Int] {
        func available(_ position: Position) -> [Athlete] { club.depth(at: position).filter { $0.weeksOut == 0 } }
        let passers = available(.qb)
        let slots: [(Position, Int)] = [(.ot, 2), (.og, 2), (.c, 1), (.wr, 2), (.rb, 1), (.te, 1)]
        return [year, Attack.allCases.firstIndex(of: club.plan.offense) ?? -1, passers.count] + passers.map(\.id) +
            slots.flatMap { position, count in available(position).prefix(count).map(\.id) }
    }

    /// Runs the division practice games and reads every healthy passer on the same calls.
    func practiceRead(for club: GameClub) -> RivalPracticeRead {
        let passers = club.depth(at: .qb).filter { $0.weeksOut == 0 }
        let practice = passingEnvironment(for: club.id)
        // Each passer works through the same calls on his own, so the room is read side by side (#576).
        let room = PracticeRoom(passers: passers.count)
        DispatchQueue.concurrentPerform(iterations: passers.count) { index in
            let read = practice.rosterProjection(for: passers[index].id)
            room.lock.withLock { room.reads[index] = read }
        }
        var reads: [Int: PassingProjection] = [:]
        for (index, passer) in passers.enumerated() { reads[passer.id] = room.reads[index] }
        return RivalPracticeRead(lineup: practiceLineup(for: club), reads: reads)
    }
}
