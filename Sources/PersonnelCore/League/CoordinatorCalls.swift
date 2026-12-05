import Foundation

struct DefensiveCalls: Codable, Equatable {
    var snaps = 0, nickel = 0, dropbacks = 0, blitzes = 0

    struct DimeUsage: Codable, Equatable {
        var plays = 0
        var observed = 0
    }
    var dime: DimeUsage?

    mutating func record(_ play: PlayEvent) {
        guard let package = play.personnel, play.spike != true else { return }
        switch play.kind {
        case .run, .scramble, .sack, .completion, .incompletion, .interception, .fumble, .abortedSnap: break
        default: return
        }
        snaps += 1
        if dime == nil { dime = DimeUsage() }
        dime?.observed += 1
        if package.dimeBack != nil {
            dime?.plays += 1
        } else if package.nickel {
            nickel += 1
        }
        if let pass = play.pass {
            dropbacks += 1
            if pass.blitz != nil { blitzes += 1 }
        }
    }

    mutating func add(_ game: Self) {
        snaps += game.snaps
        nickel += game.nickel
        if let latest = game.dime {
            if dime == nil { dime = DimeUsage() }
            dime?.observed += latest.observed
            dime?.plays += latest.plays
        }
        dropbacks += game.dropbacks
        blitzes += game.blitzes
    }
}

struct CoordinatorCallRecord: Codable, Equatable {
    let year, club, firstWeek: Int
    var lastWeek: Int
    var games = 0
    var calls = DefensiveCalls()
}

extension StaffMember {
    mutating func creditDefense(_ calls: DefensiveCalls, year: Int, club: Int, week: Int, continued: Bool) {
        guard calls.snaps > 0 else { return }
        var records = defensiveCallRecords ?? []
        if !continued || records.last?.year != year || records.last?.club != club {
            records.append(CoordinatorCallRecord(year: year, club: club, firstWeek: week, lastWeek: week))
        }
        let slot = records.count - 1
        records[slot].lastWeek = week
        records[slot].games += 1
        records[slot].calls.add(calls)
        defensiveCallRecords = records
    }
}

extension Career {
    public func recordedDefense(for coach: StaffMember) -> [String] {
        (coach.defensiveCallRecords ?? []).reversed().compactMap { record in
            guard clubs.indices.contains(record.club) else { return nil }
            let range = record.firstWeek == record.lastWeek ? "W\(record.firstWeek)" : "W\(record.firstWeek)–\(record.lastWeek)"
            let games = "\(record.games) charted \(record.games == 1 ? "game" : "games")"
            let calls = record.calls
            let blitz = calls.dropbacks == 0 ? "No charted dropbacks" : "Blitz \(calls.blitzes)/\(calls.dropbacks) dropbacks"
            let extra = calls.dime.map { " · Dime \($0.plays)/\($0.observed)" } ?? ""
            return "\(record.year) · \(clubs[record.club].name) · \(range) · \(games)\n\(blitz) · Nickel \(calls.nickel)/\(calls.snaps) snaps\(extra)"
        }
    }
}
