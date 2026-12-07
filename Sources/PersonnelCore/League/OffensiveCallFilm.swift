import Foundation

/// Run and pass calls an offense showed on its regular-season film, by down, distance and personnel.
/// The league's gamebooks are public, so every staff charts the same calls. A defense plans from this film,
/// never from the call on the next snap.
struct OffensiveCallFilm: Codable, Equatable {
    struct Count: Codable, Equatable {
        var passes = 0, plays = 0
        mutating func add(_ other: Count) { passes += other.passes; plays += other.plays }
    }

    var year: Int
    var calls: [Int: Count] = [:]
    /// Last season's calls, which still count for a little before the new season builds its own film.
    var prior: [Int: Count]?

    /// Down and distance groups a defensive staff charts, each split by whether two tight ends were on the field.
    static func situation(down: Int, distance: Int, twoTightEnds: Bool) -> Int {
        let group: Int
        switch down {
        case 1: group = 0
        case 2: group = distance <= 2 ? 1 : distance <= 6 ? 2 : 3
        default: group = distance <= 2 ? 4 : distance <= 6 ? 5 : 6
        }
        return group + (twoTightEnds ? 10 : 0)
    }

    /// The first down from which a passing-down adjustment is measured, with the same personnel.
    static func firstDown(twoTightEnds: Bool) -> Int { twoTightEnds ? 10 : 0 }

    /// Calls a staff charts as tendencies: scrimmage snaps away from the goal lines and the end-of-half clock.
    static func charts(_ play: PlayEvent) -> (pass: Bool, situation: Int)? {
        guard let personnel = play.personnel, play.spike != true, (10...94).contains(play.spot), (1...4).contains(play.down) else { return nil }
        if (play.quarter == 2 && play.seconds <= 120) || (play.quarter >= 4 && play.seconds <= 300) { return nil }
        let pass: Bool
        switch play.kind {
        case .completion, .incompletion, .interception, .sack, .scramble: pass = true
        case .run: pass = false
        case .fumble: pass = play.pass != nil
        default: return nil
        }
        return (pass, situation(down: play.down, distance: play.toGo, twoTightEnds: personnel.twoTightEnds))
    }

    func count(_ situation: Int) -> Count {
        var total = calls[situation] ?? Count()
        // A season-old call counts four tenths of a current one.
        if let old = prior?[situation] {
            total.passes += Int((Double(old.passes) * 0.4).rounded())
            total.plays += Int((Double(old.plays) * 0.4).rounded())
        }
        return total
    }
}

extension Career {
    /// File each offense's charted calls from a regular-season game.
    mutating func fileCallFilm(_ game: GameRecord, year: Int) {
        var films = callFilm ?? [:]
        for play in game.events {
            guard let call = OffensiveCallFilm.charts(play) else { continue }
            var film = films[play.offenseID] ?? OffensiveCallFilm(year: year)
            if film.year != year { film = OffensiveCallFilm(year: year, calls: [:], prior: film.calls) }
            film.calls[call.situation, default: .init()].passes += call.pass ? 1 : 0
            film.calls[call.situation, default: .init()].plays += 1
            films[play.offenseID] = film
        }
        callFilm = films
    }

    /// A defensive staff's read of how much more often this opponent passes in each charted situation than the league
    /// passes on first down with the same personnel. A small sample is shrunk toward the league's calls in that situation,
    /// so a few snaps of film move the read only a little. Nil without any film.
    func passingDownRead(of opponent: Int, priorSnaps: Double = 20) -> [Int: Double]? {
        guard let films = callFilm, !films.isEmpty else { return nil }
        let situations = Set(films.values.flatMap { Array($0.calls.keys) + Array(($0.prior ?? [:]).keys) })
        var league: [Int: OffensiveCallFilm.Count] = [:]
        for film in films.values { for situation in situations { league[situation, default: .init()].add(film.count(situation)) } }
        func rate(_ count: OffensiveCallFilm.Count) -> Double? { count.plays > 0 ? Double(count.passes) / Double(count.plays) : nil }
        let own = films[opponent]
        var read: [Int: Double] = [:]
        for situation in situations {
            guard let usual = rate(league[situation] ?? .init()),
                  let firstDown = rate(league[OffensiveCallFilm.firstDown(twoTightEnds: situation >= 10)] ?? .init()),
                  firstDown > 0 else { continue }
            let seen = own?.count(situation) ?? .init()
            // The league's tendency stands in for film the staff has not seen yet.
            let shrunk = (Double(seen.passes) + priorSnaps * usual) / (Double(seen.plays) + priorSnaps)
            read[situation] = min(2, max(0.5, shrunk / firstDown))
        }
        return read.isEmpty ? nil : read
    }

    /// A defensive staff's read of how often this opponent throws from two tight ends, against how often the league
    /// throws in the same down and distance with any personnel. Below one, the heavier group is a run tell for this
    /// offense; near one, it tells little. Shrunk like the passing-down read, keyed by the two-tight-end situation.
    func heavyPersonnelRead(of opponent: Int, priorSnaps: Double = 20) -> [Int: Double]? {
        guard let films = callFilm, !films.isEmpty else { return nil }
        var league: [Int: OffensiveCallFilm.Count] = [:]
        for film in films.values {
            for situation in 0..<20 { league[situation, default: .init()].add(film.count(situation)) }
        }
        func rate(_ count: OffensiveCallFilm.Count) -> Double? { count.plays > 0 ? Double(count.passes) / Double(count.plays) : nil }
        let own = films[opponent]
        var read: [Int: Double] = [:]
        for group in 0..<10 {
            let heavy = group + 10
            var all = league[group] ?? .init()
            all.add(league[heavy] ?? .init())
            guard let usual = rate(league[heavy] ?? .init()), let situation = rate(all), situation > 0 else { continue }
            let seen = own?.count(heavy) ?? .init()
            let shrunk = (Double(seen.passes) + priorSnaps * usual) / (Double(seen.plays) + priorSnaps)
            read[heavy] = min(2, max(0.5, shrunk / situation))
        }
        return read.isEmpty ? nil : read
    }
}
