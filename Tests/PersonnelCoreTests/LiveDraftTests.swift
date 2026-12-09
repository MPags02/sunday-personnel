import XCTest
@testable import PersonnelCore

/// A draft the GM watches pick by pick (#490) is the same draft as one skipped to his turns.
final class LiveDraftTests: XCTestCase {
    private static var opened: [UInt64: Career] = [:]

    /// A career one season in, with the first bidding round resolved and the draft not yet begun.
    private func careerAtTheDraft(seed: UInt64) throws -> Career {
        if let ready = Self.opened[seed] { return ready }
        var game = Career(seed: seed)
        try game.acceptJob(game.openings[0])
        game.staffOffice?.secureJob = true
        for _ in 1...22 { try game.advanceWeek() }
        try game.openRetention()
        try game.openFreeAgency()
        try game.resolveMarketRound()
        Self.opened[seed] = game
        return game
    }

    private func withoutTheWatchFlag(_ game: Career) -> Career {
        var copy = game
        copy.draft?.live = nil
        return copy
    }

    /// The best available prospect on the public board, which both drafts can name without any club's read.
    private func publicChoice(_ game: Career) throws -> Int {
        let open = try XCTUnwrap(game.draft).board.filter { $0.teamID == nil }
        return try XCTUnwrap(open.min { ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id) }).id
    }

    /// Lets rival picks in one at a time until the GM is on the clock or the draft has ended.
    private func watchToTheNextTurn(_ game: inout Career, user: Int) throws -> Int {
        var watched = 0
        while game.market?.phase == .draft, let board = game.draft, board.onClock?.owner != user {
            let selections = board.selected.count
            let userPlayers = game.clubs[user].players.map(\.id)
            try game.advanceDraftOnePick()
            watched += 1
            // One step is one selection, and never one of the GM's.
            XCTAssertEqual(game.draft?.selected.count, selections + 1)
            XCTAssertNotEqual(game.draft?.selected.last?.teamID, user)
            if game.market?.phase == .draft { XCTAssertEqual(game.clubs[user].players.map(\.id), userPlayers) }
        }
        return watched
    }

    func testAWatchedDraftMatchesASkippedDraftAtEveryTurn() throws {
        for seed: UInt64 in [5_117, 88_203] {
            let start = try careerAtTheDraft(seed: seed)
            let user = try XCTUnwrap(start.userClub)
            var skipped = start, watched = start
            try skipped.beginDraft()
            try watched.beginDraft(live: true)
            var steps = try watchToTheNextTurn(&watched, user: user)
            var turns = 0, acceptedACall = false
            while skipped.market?.phase == .draft {
                XCTAssertEqual(withoutTheWatchFlag(watched), skipped, "seed \(seed), turn \(turns)")
                guard watched.market?.phase == .draft else { break }
                turns += 1
                let before = watched.draft?.selected.count ?? 0
                // Take the first call that comes in, so a GM trade is on both paths; otherwise pick from the public board.
                if !acceptedACall, let bid = skipped.currentClockBid {
                    acceptedACall = true
                    try skipped.acceptDraftClockBid(bid.key)
                    try watched.acceptDraftClockBid(bid.key)
                } else {
                    let choice = try publicChoice(skipped)
                    try skipped.chooseProspect(choice)
                    try watched.chooseProspect(choice)
                }
                // A watched draft waits on the next club's clock; nothing is picked until the GM lets it in.
                if watched.market?.phase == .draft, let board = watched.draft, board.onClock?.owner != user {
                    XCTAssertEqual(board.live, true)
                    XCTAssertEqual(board.selected.count, before + 1, "seed \(seed), turn \(turns)")
                }
                steps += try watchToTheNextTurn(&watched, user: user)
            }
            XCTAssertEqual(withoutTheWatchFlag(watched), skipped, "seed \(seed) after the draft")
            XCTAssertEqual(watched.market?.phase, .camp)
            XCTAssertGreaterThan(turns, 3)
            XCTAssertGreaterThan(steps, 150)
        }
    }

    func testLiveStepCacheMatchesFreshQuotesAfterAnEditAndReopen() throws {
        var watched = try careerAtTheDraft(seed: 5_117)
        try watched.beginDraft(live: true)
        let user = try XCTUnwrap(watched.userClub)
        var control = watched
        var session = DraftPickSession()

        for index in 0..<12 {
            if watched.draft?.onClock?.owner == user {
                let choice = try publicChoice(control)
                try watched.chooseProspect(choice)
                try control.chooseProspect(choice)
            }
            let before = watched
            try session.advance(&watched)
            try control.advanceDraftOnePick()
            XCTAssertEqual(watched, control, "rival step \(index)")
            XCTAssertEqual(watched.draft?.selected.count, (before.draft?.selected.count ?? 0) + 1)

            if index == 2 {
                // Resume the same cursor with a different eligible veteran pool.
                watched.market?.freeAgents = []
                control.market?.freeAgents = []
            } else if index == 5 {
                // Replaying a predecessor also covers retrying a step whose save failed.
                watched = before
                control = before
            } else if index == 8 {
                watched = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(watched))
                XCTAssertEqual(watched, control)
                session = DraftPickSession()
            }
        }
        XCTAssertEqual(watched.random, control.random)
        XCTAssertEqual(watched.draft?.clockTransactions, control.draft?.clockTransactions)
    }

    func testTheGMCanStopWatchingAndSkipToHisTurn() throws {
        let start = try careerAtTheDraft(seed: 5_117)
        let user = try XCTUnwrap(start.userClub)
        var skipped = start, watched = start
        try skipped.beginDraft()
        try watched.beginDraft(live: true)
        if watched.draft?.onClock?.owner != user {
            XCTAssertEqual(watched.draft?.selected.count, 0)
            try watched.advanceDraftOnePick()
            XCTAssertEqual(watched.draft?.selected.count, 1)
        }
        // Skipping ahead from the middle of a run lands on the same turn as never having watched.
        try watched.advanceDraft()
        XCTAssertEqual(withoutTheWatchFlag(watched), skipped)
        watched.watchDraft(false)
        try watched.chooseProspect(try publicChoice(watched))
        try skipped.chooseProspect(try publicChoice(skipped))
        XCTAssertEqual(watched, skipped)
    }

    func testADraftSavedBeforeWatchingExistedStillSkipsToTheGMsTurns() throws {
        var game = try careerAtTheDraft(seed: 5_117)
        try game.beginDraft()
        let saved = try JSONEncoder().encode(game)
        XCTAssertFalse(String(decoding: saved, as: UTF8.self).contains("\"live\""))
        let reopened = try JSONDecoder().decode(Career.self, from: saved)
        XCTAssertEqual(reopened, game)
        XCTAssertNil(reopened.draft?.live)
    }
}
