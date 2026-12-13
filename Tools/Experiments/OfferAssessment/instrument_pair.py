"""Add the exact old salary paths and switch only inside the disposable replay."""
import sys
from pathlib import Path

current, original = map(Path, sys.argv[1:])

contracts = "Contracts.swift"
bidding = "RivalBidding.swift"


def cut(source, start, end):
    assert source.count(start) == source.count(end) == 1
    start_pos = source.index(start)
    return source[start_pos:source.index(end, start_pos)]


def inject(source, anchor, branch):
    assert source.count(anchor) == 1, anchor
    return source.replace(anchor, anchor + "\n        if !PairReplay.prepared {\n            " + branch + "\n        }", 1)


old_contract = (original / contracts).read_text()
new_contract = (current / contracts).read_text()
assess = cut(old_contract, "    public static func appeal(of deal:", "}\n\nprivate extension FilmCounts")
retention = cut(old_contract, "    static func fundedRetentionTerms(", "    /// What a player under contract")
counter = cut(old_contract, "    static func counter(to offer:", "    public static func grade(")

for anchor, call in (
    ("static func assess(_ deal: Deal, for player: Athlete, club: GameClub, value: Valuation) -> OfferAppeal {",
     "return originalAssess(deal, for: player, club: club, value: value)"),
    ("target: Double, maximumAnnual: Int, room: [Int]) -> Deal? {",
     "return originalRetention(counter, player: player, club: club, value: value, target: target, maximumAnnual: maximumAnnual, room: room)"),
    ("target: Double, cap: Int, signingWeek: Int = 1) -> (terms: Deal, reason: String)? {",
     "return originalCounter(to: offer, player: player, club: club, value: value, target: target, cap: cap, signingWeek: signingWeek)"),
):
    new_contract = inject(new_contract, anchor, call)

# The candidate's single-offer entry point originally used an implicit return.
implicit = "        OfferAssessment(player: player, club: club, value: value).appeal(of: deal)"
assert new_contract.count(implicit) == 1
new_contract = new_contract.replace(implicit, "        return " + implicit.strip(), 1)
baseline_code = (assess + retention + counter).replace("public static func appeal(", "static func appeal(")
baseline_code = (baseline_code.replace("func assess(", "func originalAssess(")
                 .replace("assess(deal", "originalAssess(deal")
                 .replace("func appeal(", "func originalAppeal(")
                 .replace("appeal(of: $0", "originalAppeal(of: $0")
                 .replace("func fundedRetentionTerms(", "func originalRetention(")
                 .replace("func counter(", "func originalCounter("))
(current / contracts).write_text(new_contract + "\nextension Evaluation {\n" + baseline_code + "}\n")

old_bidding = (original / bidding).read_text()
new_bidding = (current / bidding).read_text()
baseline_code = cut(old_bidding, "    static func restructureTerms(", "}\n\nstruct SpringReserveCandidate")
for old, original_name, anchor, call in (
    ("restructureTerms", "originalRestructure",
     "club: GameClub, value: Valuation, market: LeagueMarket) -> Deal? {",
     "return originalRestructure(maximum: maximum, room: room, guaranteePercent: guaranteePercent, player: player, club: club, value: value, market: market)"),
    ("reserveOffer", "originalReserve",
     "read: Skills? = nil, assessment: Int? = nil) -> (terms: Deal, priority: Double, note: String?)? {",
     "return originalReserve(initial, player: player, club: club, value: value, personal: personal(), market: market, funding: funding, budget: budget, read: read, assessment: assessment)"),
    ("startingOffer", "originalStarting",
     "value: Valuation, agent: @autoclosure () -> Valuation, funding: [Int], market: LeagueMarket) -> (deal: Deal, priority: Double, note: String?) {",
     "return originalStarting(initial, player: player, club: club, gradeOfIncumbent: gradeOfIncumbent, value: value, agent: agent(), funding: funding, market: market)"),
):
    new_bidding = inject(new_bidding, anchor, call)
    baseline_code = baseline_code.replace(f"func {old}(", f"func {original_name}(")

baseline_code = (baseline_code.replace("Evaluation.counter(", "Evaluation.originalCounter(")
                 .replace("Evaluation.appeal(", "Evaluation.originalAppeal("))
(current / bidding).write_text(new_bidding + "\nextension RivalMarketSearch {\n" + baseline_code + "}\n")
