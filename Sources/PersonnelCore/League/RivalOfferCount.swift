import Foundation

enum RivalOfferForecast {
    @TaskLocal static var isCancellable = false

    static func checkCancellation() throws {
        if isCancellable { try Task.checkCancellation() }
    }
}

public extension Career {
    /// How many other clubs bid for each free agent in the spring bidding round now open (#499). The GM sees the
    /// count beside his own offer, never the clubs or their terms.
    ///
    /// The count is read from a copy of the career. The copy plays the round among the rival clubs alone, with the
    /// GM's own offers left out, and reports the clubs whose cap-backed offers reached each player: the same clubs a
    /// signing's "bid this round" figure counts. The career itself, its random state included, is untouched, so
    /// asking changes nothing about the round. The GM's own offers can still change who bids once the round is
    /// played, when a club that loses a player to him turns to someone else.
    ///
    /// Empty outside spring free agency. In season and at camp an offer is answered at once.
    func rivalOfferCounts() -> [Int: Int] {
        guard !Task.isCancelled, let user = userClub, market?.phase == .freeAgency else { return [:] }
        var preview = self
        preview.market?.offers.removeAll { $0.clubID == user }
        var counts: [Int: Int] = [:]
        // A cancelled read discards its copy. Only the read can interrupt a round at these checkpoints.
        try? RivalOfferForecast.$isCancellable.withValue(true) {
            try RivalOfferForecast.checkCancellation()
            try preview.resolveMarketRound(settlingWaivers: true) { bidders in
                counts = bidders.mapValues { $0.subtracting([user]).count }.filter { $0.value > 0 }
            }
        }
        return Task.isCancelled ? [:] : counts
    }
}
