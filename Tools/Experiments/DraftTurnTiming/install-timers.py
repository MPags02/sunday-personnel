"""Add timers to the disposable copy of the released draft engine."""
from pathlib import Path
import sys

league = Path(sys.argv[1]) / "Sources/PersonnelCore/League"


def add_timer(filename, signature, phase):
    path = league / filename
    source = path.read_text()
    if source.count(signature) != 1:
        raise ValueError(f"Wrong source for {phase}")
    added = (f'\n        let timing = DraftTurnProfile.start("{phase}")'
             '\n        defer { DraftTurnProfile.finish(timing) }')
    changed = source.replace(signature, signature + added)
    if changed.replace(added, "") != source:
        raise ValueError(f"An existing source line changed for {phase}")
    path.write_text(changed)


for filename, signature, phase in (
    ("DraftClockMarket.swift", "init(game: Career) {", "Initialize pick prices"),
    ("DraftClockMarket.swift", "mutating func offer(for game: Career, draft: DraftOffice) -> DraftClockBid? {", "Evaluate clock offers"),
    ("DraftClockMarket.swift", "mutating func room(_ owner: Int, game: Career, draft: DraftOffice) -> [Int: Double] {", "Score draft rooms"),
    ("DraftClockMarket.swift", "func draftTradeFits(_ bid: DraftClockBid, draft board: DraftOffice, user: Int?) -> Bool {", "Check trade funding"),
    ("DraftCapital.swift", "func affordableDraftAlternatives(for club: GameClub) -> [Position: Int] {", "Scan affordable veterans"),
    ("Trades.swift", "func assess(_ trade: TradeProposal, ignoringLimits: Bool = false, pricingCore: Bool = true) throws -> TradeAssessment {", "Assess trade proposals"),
    ("Draft.swift", "-> (reports: [Int: ScoutingEstimate], later: [Position: [(id: Int, grade: Int)]]) {", "Build rival scouting reads"),
    ("Draft.swift", "internal mutating func advanceDraft(calls: DraftClockMarket) throws {", "Advance rival selections"),
    ("Draft.swift", "internal mutating func recordPick(_ id: Int) throws {", "File selections"),
    ("TrainingCamp.swift", "mutating func runTrainingCamp() {", "Execute camp training"),
    ("RivalSellerDesk.swift", "mutating func runSellerDesk() {", "Run seller desk"),
    ("RivalTradeDesk.swift", "mutating func runOffseasonTradeDesk(window: UInt64) {", "Run offseason trade desk"),
):
    add_timer(filename, signature, phase)
