"""Add timers to the disposable copy of the prepared draft engine."""
from pathlib import Path
import sys

league = Path(sys.argv[1]) / "Sources/PersonnelCore/League"
restore = len(sys.argv) == 3 and sys.argv[2] == "--restore"

def replace(filename, before, after):
    path = league / filename
    source = path.read_text()
    if restore:
        before, after = after, before
    if source.count(before) != 1:
        raise ValueError(f"Wrong source in {filename}: {before.splitlines()[0]}")
    updated = source.replace(before, after)
    if updated.replace(after, before) != source:
        raise ValueError(f"Cannot reverse the timing splice in {filename}")
    path.write_text(updated)



def add_timer(filename, signature, phase, *, within=(), indent=8):
    parent = ", within: [" + ", ".join(f'"{phase}"' for phase in within) + "]" if within else ""
    whitespace = " " * indent
    added = (f'\n{whitespace}let timing = DraftTurnProfile.start("{phase}"{parent})'
             f'\n{whitespace}defer {{ DraftTurnProfile.finish(timing) }}')
    replace(filename, signature, signature + added)


for filename, signature, phase in (
    ("DraftClockMarket.swift", "init(game: Career) {", "Initialize pick prices"),
    ("DraftClockMarket.swift", "mutating func offer(for game: Career, draft: DraftOffice) -> DraftClockBid? {", "Evaluate clock offers"),
    ("DraftClockMarket.swift", "mutating func room(_ owner: Int, game: Career, draft: DraftOffice) -> [Int: Double] {", "Score draft rooms"),
    ("DraftClockMarket.swift", "func draftTradeFits(_ bid: DraftClockBid, draft board: DraftOffice, user: Int?) -> Bool {", "Check trade funding"),
    ("DraftCapital.swift", "func affordableDraftAlternatives(for club: GameClub, using preparedPool: DraftVeteranPool? = nil) -> [Position: Int] {", "Scan affordable veterans"),
    ("Trades.swift", "func assess(_ trade: TradeProposal, ignoringLimits: Bool = false, pricingCore: Bool = true) throws -> TradeAssessment {", "Assess trade proposals"),
    ("Draft.swift", "-> (reports: [Int: ScoutingEstimate], later: [Position: [(id: Int, grade: Int)]]) {", "Build rival scouting reads"),
    ("Draft.swift", "internal mutating func advanceDraft(calls: DraftClockMarket, limit: Int? = nil) throws {", "Advance rival selections"),
    ("Draft.swift", "internal mutating func recordPick(_ id: Int) throws {", "File selections"),
    ("TrainingCamp.swift", "mutating func runTrainingCamp() {", "Execute camp training"),
    ("RivalSellerDesk.swift", "mutating func runSellerDesk() {", "Run seller desk"),
    ("RivalTradeDesk.swift", "mutating func runOffseasonTradeDesk(window: UInt64) {", "Run offseason trade desk"),
):
    add_timer(filename, signature, phase)

add_timer("DraftCapital.swift", "init(game: Career) {", "Prepare veteran pool")
add_timer("LeagueMarket.swift",
          "-> (price: (Athlete) -> Int, agent: (Athlete) -> Valuation) {",
          "Prepare club quote roster")
add_timer("LeagueMarket.swift", "let agent: (Athlete) -> Valuation = { player in",
          "Quote as agent", indent=12)
add_timer("ContractPriorities.swift",
          "internal func contractSituation(of player: Athlete, club: Int, estimate: Int, expectedRole: Double = 0.8) -> ContractSituation {",
          "Read contract priorities", within=("Quote as agent",))
add_timer("ContractPriorities.swift", "internal func titlesWon(by player: Int) -> Int {",
          "Count past titles", within=("Read contract priorities",))
add_timer("LeagueMarket.swift", "internal func contractMedicalSummary(for player: Int) -> ContractMedicalSummary {",
          "Read medical summary", within=("Prepare veteran pool", "Quote as club", "Quote as agent"))
add_timer("ProScoutingReport.swift", "internal func proScoutingFilm(for player: Athlete) -> ProScoutingFilmEvidence {",
          "Read public film", within=("Prepare veteran pool",))

replace("LeagueMarket.swift",
        "        let price: (Athlete) -> Int = { quote($0, nil).estimate }",
        """        let price: (Athlete) -> Int = { player in
            let priceTiming = DraftTurnProfile.start("Quote as club")
            defer { DraftTurnProfile.finish(priceTiming) }
            return quote(player, nil).estimate
        }""")

replace("DraftCapital.swift",
        "            var candidates: [(player: Athlete, grade: Int)]",
        """            let rankingTiming = DraftTurnProfile.start("Rank eligible veterans")
            var candidates: [(player: Athlete, grade: Int)]""")
replace("DraftCapital.swift",
        "            let bridge = try! Deal(annual: budget, years: 1, guaranteed: budget, shape: .even)",
        """            DraftTurnProfile.finish(rankingTiming)
            let bridge = try! Deal(annual: budget, years: 1, guaranteed: budget, shape: .even)""")
replace("DraftCapital.swift", "                let personal = quotes.agent(candidate.player)",
        """                let personal = quotes.agent(candidate.player)
                let appealTiming = DraftTurnProfile.start("Check veteran offer appeal")
                defer { DraftTurnProfile.finish(appealTiming) }""")
