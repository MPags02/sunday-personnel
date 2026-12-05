import Foundation

struct OpeningReview: Encodable {
    let club: Int
    let starter: Int
    let technique: Double
    let scoutedTechnique: Double
    let starterCapCharge: Int?
    let releaseCost: Int?
    let capRoom: Int
    let betterByStaffRead: [Int]
    let betterByActualSkill: [Int]
    let eligibleForRelease: Bool
    let kickerOnlyBids: [Int]
    let openMarketKickerBids: [Int]
    let fullSearchOtherBids: Int
    var signedKicker: Int? = nil
    var originalStarterStillActive = true
}

struct OpeningLeague: Encodable {
    let seed: UInt64
    let availableKickers: [Int]
    let reviews: [OpeningReview]
}

func likelihood(_ kicker: Athlete, read: Skills? = nil) -> Double {
    var player = kicker
    if let read { player.skills = read }
    let profile = Placekicking(player)
    return (profile.accuracy(from: 35) + profile.accuracy(from: 45) + profile.accuracy(from: 55)) / 3
}

let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
let seeds: [UInt64] = [40_801, 40_819, 40_823, 40_841, 50_801, 50_821, 50_839, 50_849]
for seed in seeds {
    var career = Career(seed: seed)
    let user = career.openings[0]
    try career.acceptJob(user)
    guard let ledger = career.market else { fatalError("Missing opening market") }
    let listing = LeagueMarket.neutralListing(ledger.freeAgents)
    let kickers = listing.filter { $0.position == .k && $0.weeksOut == 0 }
    let available = Set(kickers.map(\.id))
    let full = try career.rivalReplacementSearches(in: ledger, priority: listing, user: user)
    let limited = try career.rivalReplacementSearches(in: ledger, priority: kickers, user: user)
    let allSearches = Dictionary(uniqueKeysWithValues: full.map { ($0.club, $0.candidates.map(\.playerID)) })
    let kickerSearches = Dictionary(uniqueKeysWithValues: limited.map { ($0.club, $0.candidates.map(\.playerID)) })
    var reviews: [OpeningReview] = []
    for club in career.clubs where club.id != user {
        guard let incumbent = club.depth(at: .k).first(where: { $0.weeksOut == 0 }),
              incumbent.skills.technique < 65 else { continue }
        let read = career.staffSkills(of: incumbent, for: club.id)
        let scouted = likelihood(incumbent, read: read)
        let actual = likelihood(incumbent)
        let staffUpgrades = kickers.filter { player in
            likelihood(player, read: career.staffSkills(of: player, for: club.id)) >= scouted + 0.04
        }.map(\.id)
        let trueUpgrades = kickers.filter { likelihood($0) >= actual + 0.04 }.map(\.id)
        let contract = ledger.contracts[incumbent.id]
        let plans = allSearches[club.id] ?? []
        reviews.append(OpeningReview(club: club.id, starter: incumbent.id, technique: incumbent.skills.technique,
            scoutedTechnique: read.technique, starterCapCharge: contract?.current, releaseCost: contract?.releaseCharges.first,
            capRoom: ledger.capRoom(for: club), betterByStaffRead: staffUpgrades, betterByActualSkill: trueUpgrades,
            eligibleForRelease: career.canReleaseReserve(incumbent, club: club, ledger: ledger),
            kickerOnlyBids: kickerSearches[club.id] ?? [], openMarketKickerBids: plans.filter { available.contains($0) },
            fullSearchOtherBids: plans.filter { !available.contains($0) }.count))
    }
    try career.advanceWeek()
    for index in reviews.indices {
        let original = reviews[index]
        let active = career.clubs[original.club].depth(at: .k)
        reviews[index].signedKicker = active.first { available.contains($0.id) }?.id
        reviews[index].originalStarterStillActive = active.contains { $0.id == original.starter }
    }
    let output = OpeningLeague(seed: seed, availableKickers: available.sorted(), reviews: reviews)
    print(String(decoding: try encoder.encode(output), as: UTF8.self))
}
