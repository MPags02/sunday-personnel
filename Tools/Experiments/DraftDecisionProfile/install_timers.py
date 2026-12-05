"""Time the real draft decisions on an untouched career scenario. Edit only the hosted source copy."""

from pathlib import Path
import sys

engine, scenario = map(Path, sys.argv[1:])
league = engine / "Sources/PersonnelCore/League"


def replace(source, before, after):
    text = source.read_text()
    if text.count(before) != 1:
        raise ValueError(f"Unexpected source for {source.name}: {before}")
    source.write_text(text.replace(before, after))


def timer(file, signature, scope):
    replace(league / file, signature, signature + f"""
        let profileStart = DraftDecisionProfile.start()
        defer {{ DraftDecisionProfile.finish("{scope}", profileStart) }}""")


timer("Draft.swift",
      "internal mutating func recordPick(_ id: Int) throws {", "recordPick")
timer("Draft.swift",
      "-> (reports: [Int: ScoutingEstimate], later: [Position: [(id: Int, grade: Int)]]) {", "rivalDraftReads")
timer("DraftClockMarket.swift",
      "init(game: Career) {", "clockPriceInitialization")
timer("DraftClockMarket.swift",
      "mutating func offer(for game: Career, draft: DraftOffice) -> DraftClockBid? {", "clockOffers")
timer("DraftClockMarket.swift",
      "mutating func room(_ owner: Int, game: Career, draft: DraftOffice) -> [Int: Double] {", "clockRooms")
timer("DraftCapital.swift",
      "func affordableDraftAlternatives(for club: GameClub) -> [Position: Int] {", "affordableVeterans")

replace(league / "DraftCapital.swift",
        """            let candidates = players.map { (player: $0, grade: staffGrade(of: $0, for: club.id)) }
                .sorted { $0.grade == $1.grade ? $0.player.id < $1.player.id : $0.grade > $1.grade }""",
        """            let candidates = DraftDecisionProfile.measure("rankVeterans") {
                players.map { (player: $0, grade: staffGrade(of: $0, for: club.id)) }
                    .sorted { $0.grade == $1.grade ? $0.player.id < $1.player.id : $0.grade > $1.grade }
            }""")
replace(league / "DraftCapital.swift",
        "                let value = evaluation(of: candidate.player, for: club.id)",
        """                let value = DraftDecisionProfile.measure("clubVeteranValuation") {
                    evaluation(of: candidate.player, for: club.id)
                }""")
replace(league / "DraftCapital.swift",
        "                let personal = agentEvaluation(of: candidate.player, for: club.id)",
        """                let personal = DraftDecisionProfile.measure("agentVeteranValuation") {
                    agentEvaluation(of: candidate.player, for: club.id)
                }""")
replace(league / "DraftClockMarket.swift",
        "                guard let review = try? game.assess(game.proposal(for: bid)), review.feasible && review.acceptable else { continue }",
        """                let review = try? DraftDecisionProfile.measure("candidateClockTradeAssessment") {
                    try game.assess(game.proposal(for: bid))
                }
                guard let review, review.feasible && review.acceptable else { continue }""")

replace(scenario,
        "        picks.append(try elapsed { try career.chooseProspect(choice.id) })",
        """        DraftDecisionProfile.active = [1, 5, 10].contains(season)
        picks.append(try elapsed {
            try DraftDecisionProfile.measure("entireGmPick") { try career.chooseProspect(choice.id) }
        })
        DraftDecisionProfile.active = false""")
replace(scenario, "    let camp = try elapsed {",
        """    if [1, 5, 10].contains(season) {
        try DraftDecisionProfile.write(season: season, picks: picks.count, agents: freeAgents)
    }
    let camp = try elapsed {""")
