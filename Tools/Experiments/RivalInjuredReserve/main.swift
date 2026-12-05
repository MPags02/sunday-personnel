import Foundation

struct ReserveUsage {
    var clubSeasons = 0
    var openingPlacements = 0
    var regularPlacements = 0
    var postseasonPlacements = 0
    var regularReturns = 0
    var postseasonReturns = 0
    var clubsWithOpeningReserve = 0
    var clubsWithRegularPlacement = 0
    var minOpeningRoom = Int.max

    mutating func add(_ other: Self) {
        clubSeasons += other.clubSeasons
        openingPlacements += other.openingPlacements
        regularPlacements += other.regularPlacements
        postseasonPlacements += other.postseasonPlacements
        regularReturns += other.regularReturns
        postseasonReturns += other.postseasonReturns
        clubsWithOpeningReserve += other.clubsWithOpeningReserve
        clubsWithRegularPlacement += other.clubsWithRegularPlacement
        minOpeningRoom = min(minOpeningRoom, other.minOpeningRoom)
    }

    func report(_ name: String) {
        let exposure = Double(max(1, clubSeasons))
        let openingRate = Double(openingPlacements) / exposure
        let placementRate = Double(regularPlacements) / exposure
        print("\(name): \(clubSeasons) AI club-seasons")
        print("Opening IR: \(openingPlacements) (\(String(format: "%.3f", openingRate)) per club, \(clubsWithOpeningReserve) clubs with at least one)")
        print("Regular-season placements: \(regularPlacements) (\(String(format: "%.3f", placementRate)) per club, \(clubsWithRegularPlacement) clubs with at least one)")
        print("Regular-season returns: \(regularReturns); postseason placements: \(postseasonPlacements); postseason returns: \(postseasonReturns)")
        print("Lowest opening cap room: $\(minOpeningRoom)K")
    }
}

func owners(ofInjuredPlayers game: Career) -> [Int: Int] {
    var owners = [Int: Int]()
    for (club, reserve) in game.market?.reserves?.injured ?? [:] {
        for player in reserve {
            precondition(owners.updateValue(club, forKey: player.id) == nil, "A player appears on two IR lists")
        }
    }
    return owners
}

func observeSeason(_ game: inout Career) throws -> ReserveUsage {
    precondition(game.week == 1 && game.userClub == nil && game.clubs.count == 32)
    guard let ledger = game.market else { fatalError("No opening ledger") }
    var prior = owners(ofInjuredPlayers: game)
    var usage = ReserveUsage()
    usage.clubSeasons = game.clubs.count
    usage.openingPlacements = prior.count
    usage.clubsWithOpeningReserve = Set(prior.values).count
    usage.minOpeningRoom = game.clubs.map { ledger.capRoom(for: $0) }.min() ?? 0
    var makingRegularPlacements = Set<Int>()

    while !game.seasonEnded {
        let regular = game.week <= 18
        try game.advanceReserveAuditWeek()
        let after = owners(ofInjuredPlayers: game)
        let active = Set(game.clubs.flatMap { $0.players.map(\.id) })
        precondition(active.isDisjoint(with: after.keys), "An IR player still uses an active roster spot")
        let additions = after.filter { prior[$0.key] != $0.value }
        let returns = prior.keys.lazy.filter { after[$0] == nil && active.contains($0) }.count
        if regular {
            usage.regularPlacements += additions.count
            usage.regularReturns += returns
            makingRegularPlacements.formUnion(additions.values)
        } else {
            usage.postseasonPlacements += additions.count
            usage.postseasonReturns += returns
        }
        prior = after
    }

    usage.clubsWithRegularPlacement = makingRegularPlacements.count
    return usage
}

let seeds: [UInt64] = [33_201, 33_202, 33_203, 33_204]
let seasons = 3
var total = ReserveUsage()
for seed in seeds {
    var game = try Career.firstAppointment(seed: seed)
    for season in 0..<seasons {
        let year = game.year
        let usage = try observeSeason(&game)
        usage.report("Seed \(seed), \(year)")
        total.add(usage)
        if season + 1 < seasons {
            try game.openRetention()
            try game.openFreeAgency()
            for _ in 0..<6 { try game.resolveMarketRound(settlingWaivers: true) }
            try game.beginDraft()
            try game.rollCalendar()
        }
    }
}
precondition(total.clubSeasons == seeds.count * seasons * 32)
total.report("Matched sample total")
