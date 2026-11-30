import Foundation

@testable import PersonnelCore

struct Fixture: Decodable {
    let seed: UInt64
    let week, fixture: Int
    let home, away: GameClub
}

struct ProtectionPair {
    let blocker: Int?
    let lane: RushLane?
    let original: Bool
}

func gradedPairs(on play: PlayEvent, pass: PassEvidence) -> [ProtectionPair] {
    var pairs = [ProtectionPair(blocker:play.blockerID, lane:pass.rushLane, original:pass.blitz?.arrivedFirst != true)]
    if let other = pass.otherRush, let first = pass.rushLane {
        pairs.append(ProtectionPair(blocker:other.blockerID, lane:first == .edge ? .interior : .edge, original:true))
    }
    if let fifth = pass.blitz {
        if let displaced = fifth.displaced {
            pairs.append(ProtectionPair(blocker:displaced.blockerID, lane:fifth.lane, original:true))
        } else {
            pairs.append(ProtectionPair(blocker:fifth.blockerID, lane:fifth.lane, original:false))
        }
    }
    return pairs
}

func write(_ text: String) {
    FileHandle.standardOutput.write(Data(text.utf8))
}

func report(_ game: GameRecord, league: String, year: Int, week: Int, fixture: Int, players: [Int: Athlete]) {
    var output = ""
    for play in game.events {
        guard let pass = play.pass, play.spike != true, let qbID = play.passerID, let qb = players[qbID] else { continue }
        var snap = GameRecord(homeID:game.homeID, awayID:game.awayID)
        snap.chartsMultiplePressures = game.chartsMultiplePressures
        snap.chartsSackProtection = game.chartsSackProtection
        snap.append(play)
        for pair in gradedPairs(on:play, pass:pass) {
            guard pair.original, pair.lane == .edge, let id = pair.blocker, let blocker = players[id],
                  let counts = snap.players[id]?.film, let reference = counts.blockingReference else { continue }
            precondition(reference.sets == 1, "Two graded sets for one blocker on a snap")
            let helped = pass.blitz?.helperPicksUp != true && play.extraBlocker == true
            let lane = pass.pickup?.lane ?? .edge
            let help = helped ? (lane == .edge ? "edge" : "inside") : "solo"
            let expected = PressureReference(deep:pass.lookedDeep, helped:helped, manPressure:play.coverage == .press,
                                            pressured:false, lane:.edge, helpLane:lane)
            precondition(abs(expected.expected-reference.expected) < 0.0001, "Reference for observed edge assignment differs")
            let kind = pass.screen != nil ? "screen" : pass.lookedDeep ? "deep" : "short"
            let first = Int((Passing.releaseTime(qb, window:pass.routeTime) * 1000).rounded())
            let route = Int((pass.routeTime * 1000).rounded())
            let actual = Int((pass.decisionTime * 1000).rounded())
            let expectedPct = Int((reference.expected * 100).rounded())
            let row = [league, String(year), String(week), String(fixture), String(play.id), String(play.offenseID),
                       String(id), blocker.position.rawValue, blocker.name, String(qb.id), kind,
                       pass.blitz == nil ? "4" : "5", help, String(route), String(first), String(actual),
                       String(reference.pressures), String(counts.pressuresAllowed-reference.pressures), String(expectedPct)]
            output += row.joined(separator:"\t") + "\n"
        }
    }
    write(output)
}

write("league\tyear\tweek\tfixture\tplay\tclub\tblocker\tposition\tname\tqb\tread\trushers\thelp\troute_ms\tfirst_release_ms\tactual_decision_ms\tfirst_pressure\tadditional_pressure\told_percent\n")
let args = Array(CommandLine.arguments.dropFirst())
if args.first == "fixtures" {
    let folder = URL(fileURLWithPath:args[1])
    let files = try FileManager.default.contentsOfDirectory(at:folder, includingPropertiesForKeys:nil)
        .filter { $0.lastPathComponent.contains("-match-") && $0.pathExtension == "json" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    for url in files {
        let fixture = try JSONDecoder().decode(Fixture.self, from:Data(contentsOf:url))
        let players = Dictionary(uniqueKeysWithValues:(fixture.home.players+fixture.away.players).map { ($0.id,$0) })
        var match = try FootballGame(home:fixture.home, away:fixture.away, seed:fixture.seed)
        report(match.finish(), league:"frozen", year:2027, week:fixture.week, fixture:fixture.fixture, players:players)
    }
} else {
    guard args.first == "careers", let years = Int(args[1]), years > 0 else { fatalError("Expected fixtures DIR or careers YEARS SEEDS") }
    for word in args.dropFirst(2) {
        guard let seed = UInt64(word) else { fatalError("Provide numeric career seeds") }
        var career = Career(seed:seed)
        let club = career.openings[0]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        for season in 0..<years {
            var players = [Int:Athlete]()
            for team in career.clubs { for player in team.players { players[player.id] = player } }
            while career.week <= 18 {
                let week = career.week
                try career.advanceWeek()
                for team in career.clubs { for player in team.players { players[player.id] = player } }
                if let game = career.latestGame, case let .scheduled(year, playedWeek, id)? = game.playedFixture,
                   playedWeek == week {
                    report(game, league:word, year:year, week:week, fixture:id, players:players)
                }
            }
            if season+1 == years { continue }
            while !career.seasonEnded { try career.advanceWeek() }
            try career.openRetention()
            try career.openFreeAgency()
            try career.resolveMarketRound()
            try career.beginDraft()
            while career.market?.phase == .draft {
                guard let prospect = career.draft?.board.first(where: { $0.teamID == nil }) else { fatalError("No available prospect") }
                try career.chooseProspect(prospect.id)
            }
            try career.completeCampRoster(for:club)
            try career.startNextSeason()
        }
    }
}
