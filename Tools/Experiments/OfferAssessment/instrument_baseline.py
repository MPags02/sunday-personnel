"""Count the exact baseline's appeal calls within each salary search."""
import sys
from pathlib import Path

league = Path(sys.argv[1])


def before_body(path, name, signature):
    source = path.read_text()
    assert source.count(signature) == 1, (path, name, signature)
    instrument = f'\n        let probing = OfferProbe.enter("{name}")\n        defer {{ OfferProbe.leave(probing) }}'
    path.write_text(source.replace(signature, signature + instrument, 1))


for file, searches in {
    "Contracts.swift": {
        "fundedRetentionTerms": "target: Double, maximumAnnual: Int, room: [Int]) -> Deal? {",
        "counter": "target: Double, cap: Int, signingWeek: Int = 1) -> (terms: Deal, reason: String)? {",
    },
    "RivalBidding.swift": {
        "restructureTerms": "club: GameClub, value: Valuation, market: LeagueMarket) -> Deal? {",
        "reserveOffer": "read: Skills? = nil, assessment: Int? = nil) -> (terms: Deal, priority: Double, note: String?)? {",
        "startingOffer": "value: Valuation, agent: @autoclosure () -> Valuation, funding: [Int], market: LeagueMarket) -> (deal: Deal, priority: Double, note: String?) {",
    },
    "VeteranStartingTerms.swift": {
        "veteranStartingTerms": "room: [Int], market: LeagueMarket) -> Deal? {",
    },
}.items():
    for name, signature in searches.items():
        before_body(league / file, name, signature)

contract = league / "Contracts.swift"
source = contract.read_text()
anchor = "static func assess(_ deal: Deal, for player: Athlete, club: GameClub, value: Valuation) -> OfferAppeal {"
assert source.count(anchor) == 1
source = source.replace(anchor, anchor + """
        if OfferProbe.observing {
            OfferProbe.evaluations += 1
            if value.receiving == nil && (player.position == .wr || player.position == .te) {
                OfferProbe.receivingFallbacks += 1
            }
        }""", 1)
contract.write_text(source)
