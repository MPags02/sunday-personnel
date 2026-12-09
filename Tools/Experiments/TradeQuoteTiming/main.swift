import Foundation

struct Sample {
    let game: Career
    let offer: TradeProposal
}

func cases(seed: UInt64) throws -> [Sample] {
    var game = Career(seed: seed)
    let user = game.openings[0]
    try game.acceptJob(user)
    var samples: [Sample] = []
    for (phase, week) in [(LeaguePhase.season, 1), (.season, 9), (.retention, 23), (.freeAgency, 23), (.draft, 23), (.camp, 23)] {
        game.market?.phase = phase
        game.week = week
        for partner in [(user + 1) % 32, (user + 9) % 32, (user + 20) % 32] {
            let ours = game.clubs[user].players.filter { (game.market?.contracts[$0.id]?.years ?? 0) > 0 }
            let theirs = game.clubs[partner].players.filter { (game.market?.contracts[$0.id]?.years ?? 0) > 0 }
            let picks = game.availablePicks(user), theirPicks = game.availablePicks(partner)
            precondition(!ours.isEmpty && !theirs.isEmpty && !picks.isEmpty && !theirPicks.isEmpty)
            for index in 0..<12 {
                let ourPick = picks[index % picks.count].id
                let theirPick = theirPicks[index % theirPicks.count].id
                let held = ours[(index * 5) % ours.count].id
                let target = theirs[(index * 4) % theirs.count].id
                let offered = TradeAssets(players: index % 4 == 0 ? [] : [held],
                                          picks: index % 4 == 0 || index % 3 != 0 ? [ourPick] : [])
                let wanted = index % 4 == 3 ? TradeAssets(picks: [theirPick]) : TradeAssets(players: [target])
                samples.append(Sample(game: game, offer: TradeProposal(id: 0, buyer: user, seller: partner,
                                                                      offered: offered, wanted: wanted,
                                                                      year: game.year, week: game.week)))
            }
        }
    }
    return samples
}

typealias Read = (Sample) -> TradeQuote?

@inline(never) func trial(_ samples: [Sample], read: Read) -> (nanoseconds: UInt64, checksum: Int) {
    let start = DispatchTime.now().uptimeNanoseconds
    var sum = 0
    for sample in samples {
        guard let quote = read(sample) else { preconditionFailure("Timed quote suddenly unavailable") }
        sum &+= quote.price.asking &+ quote.price.shortfall
    }
    return (DispatchTime.now().uptimeNanoseconds - start, sum)
}

func median(_ samples: [Double]) -> Double {
    let sorted = samples.sorted()
    return sorted[sorted.count / 2]
}

let legacy: Read = { $0.game.legacyTradeQuote($0.offer) }
let revised: Read = { $0.game.tradeQuote($0.offer) }
let proposals = try cases(seed: 918) + cases(seed: 4_641)
var available = [Sample](), blocked = [Sample]()
var unavailable = 0
for sample in proposals {
    let previous = legacy(sample)
    precondition(previous == revised(sample), "Trade quote changed for \(sample.offer)")
    if let quote = previous {
        if quote.blocker == nil { available.append(sample) } else { blocked.append(sample) }
    } else {
        unavailable += 1
    }
}

var invalid = proposals[0].offer
invalid.wanted = TradeAssets(players: [-1])
let wrongOwner = Sample(game: proposals[0].game, offer: invalid)
invalid.wanted = TradeAssets()
let incomplete = Sample(game: proposals[0].game, offer: invalid)
var closed = proposals[0].game
closed.market?.phase = .season
closed.week = 12
var lateOffer = proposals[0].offer
lateOffer.week = closed.week
for sample in [wrongOwner, incomplete, Sample(game: closed, offer: lateOffer)] {
    precondition(legacy(sample) == nil && revised(sample) == nil)
}

print("# Quote timing on identical trade packages")
print()
print("Both implementations matched every quote, price and blocker across \(proposals.count) proposals. \(unavailable) returned no quote.")
print("The separate wrong-owner, incomplete and past-deadline proposals also matched.")
print()
print("| Quote group | Proposals per pass | Baseline median | Revised median | Median paired change | Revised faster |")
print("| --- | ---: | ---: | ---: | ---: | ---: |")
for (title, group) in [("Feasible", available), ("Blocked", blocked)] {
    precondition(!group.isEmpty, "Insufficient proposals for \(title)")
    var prior = [Double](), next = [Double]()
    for pair in 0..<7 {
        let first = trial(group, read: pair.isMultiple(of: 2) ? legacy : revised)
        let second = trial(group, read: pair.isMultiple(of: 2) ? revised : legacy)
        precondition(first.checksum == second.checksum, "Timed quote checksum changed")
        if pair.isMultiple(of: 2) {
            prior.append(Double(first.nanoseconds) / 1_000_000)
            next.append(Double(second.nanoseconds) / 1_000_000)
        } else {
            prior.append(Double(second.nanoseconds) / 1_000_000)
            next.append(Double(first.nanoseconds) / 1_000_000)
        }
    }
    let differences = zip(prior, next).map { $1 - $0 }
    print("| \(title) | \(group.count) | \(String(format: "%.3f ms", median(prior))) | "
          + "\(String(format: "%.3f ms", median(next))) | \(String(format: "%+.3f ms", median(differences))) | "
          + "\(differences.filter { $0 < 0 }.count) of 7 |")
}
