import Foundation

/// The additional value of work the coach expects this player to do on kicks.
/// It never changes his grade, targets, defensive snaps or scrimmage depth.
struct ReturnJobValue: Equatable {
    let kickoff, punt: Double

    private var share: Double { min(1, kickoff + punt) }
    var depthMerit: Double { 8 * share }
    var bidPriority: Double { 0.33 * share }
    var label: String { kickoff > 0 ? (punt > 0 ? "KR/PR" : "KR") : "PR" }

    func annual(cap: Int, durability: Double) -> Int {
        let specialist = Double(Position.p.starterSalary) * Double(cap) / Double(LeagueMarket.standardCap)
        return Int(share * specialist * durability / 50) * 50
    }

    /// `read` is the observer's overall read, used to place a newcomer on the projected depth chart.
    static func assess(_ player: Athlete, club: GameClub, film: PlayerLine, weeks: Int,
                       filmFor: (Int) -> PlayerLine, read: (Athlete) -> Int) -> Self? {
        guard let split = film.returnBreakdown, player.weeksOut < weeks,
              split.kickoffs.attempts >= 3 || split.punts.attempts >= 3 else { return nil }
        var depth = club
        let existing = depth.players.firstIndex { $0.id == player.id }
        if let existing {
            depth.players[existing] = player
        } else {
            let peers = depth.depth(at: player.position)
            depth.players.append(player)
            // Rivals actually place a signing here. The same proposed position
            // is offered to the GM; this projection never edits his depth chart.
            if let rank = depth.preferredNewcomerRank(for: player, aheadOf: peers[...], grade: read) {
                depth.move(player.id, to: rank)
            }
        }
        let positions: [Position] = [.wr, .rb, .cb, .s]
        guard positions.contains(player.position) else { return nil }
        let returns = Set(depth.players.compactMap { peer in
            positions.contains(peer.position) && peer.weeksOut > player.weeksOut && peer.weeksOut < weeks ? peer.weeksOut : nil
        }).sorted()
        var start = player.weeksOut, kick = 0.0, punt = 0.0
        for end in returns + [weeks] {
            var signed = depth
            if start > 0 {
                for i in signed.players.indices {
                    signed.players[i].weeksOut = max(0, signed.players[i].weeksOut - start)
                }
            }
            guard let active = try? AvailableRoster(signed) else { break }
            let kickJob = split.kickoffs.attempts >= 3 && active.returner(for: .kickoff).id == player.id
            let puntJob = split.punts.attempts >= 3 && active.returner(for: .punt).id == player.id
            if kickJob || puntJob {
                signed.players.removeAll { $0.id == player.id }
                if let backup = try? AvailableRoster(signed) {
                    let duration = Double(end - start) / Double(weeks)
                    if kickJob {
                        let other = filmFor(backup.returner(for: .kickoff).id)
                        kick += duration * edge(on: .kickoff, film: film, backup: other)
                    }
                    if puntJob {
                        let other = filmFor(backup.returner(for: .punt).id)
                        punt += duration * edge(on: .punt, film: film, backup: other)
                    }
                }
            }
            start = end
        }
        guard kick + punt >= 0.02 else { return nil }
        return Self(kickoff: kick, punt: punt)
    }

    private static func edge(on duty: ReturnDuty, film: PlayerLine, backup: PlayerLine) -> Double {
        let isPunt = duty == .punt
        // Roughly half a season's work. A long first return carries little weight.
        let common = isPunt ? 10.0 : 25.0, prior = isPunt ? 16.0 : 26.0
        func sample(_ line: PlayerLine) -> (attempts: Double, rate: Double) {
            let part = isPunt ? line.returnBreakdown?.punts : line.returnBreakdown?.kickoffs
            guard let part, part.attempts > 0 else { return (0, common) }
            // Distance already credits a touchdown. A lost muff also cost a possession.
            let lost = isPunt ? line.puntMuffs?.lost ?? 0 : 0
            return (Double(part.attempts), Double(part.yards - 35 * lost) / Double(part.attempts))
        }
        let a = sample(film), b = sample(backup)
        let alternative = common + min(10, max(-10, b.rate - common)) * b.attempts / (b.attempts + prior)
        let advantage = min(10, max(0, a.rate - alternative)) / 10
        let confidence = a.attempts / (a.attempts + prior) * min(1, a.attempts / 8)
        return advantage * confidence
    }
}
