"""Time both exact trade alternative implementations in temporary engine source."""

from pathlib import Path
import sys


def once(source, before, after):
    if source.count(before) != 1:
        raise ValueError(f"Expected one match for {before!r}")
    return source.replace(before, after, 1)


path = Path(sys.argv[1])
source = path.read_text()
base = Path(sys.argv[2]).read_text()
signature = "    func rivalTradeMinimumGrade(for need: RivalTradeNeed, in market: LeagueMarket) -> Int {"
eager_body = base[base.index("        let room = signingRoom(market, club: buyer, signing: pos)"):
                  base.index("        var targets: [(club: Int, player: Athlete, score: Int)]")]
eager_body = once(eager_body, "let minimum = ", "return ")
eager_body = once(eager_body, ".filter { evaluation(of: $0, for: buyer.id).estimate",
                  ".filter { player in AlternativeProbe.quote { evaluation(of: player, for: buyer.id).estimate }")
source = once(source, ".first { evaluation(of: $0.player, for: buyer.id).estimate",
              ".first { candidate in AlternativeProbe.quote { evaluation(of: candidate.player, for: buyer.id).estimate }")
wrapper = signature + """
        AlternativeProbe.threshold {
            AlternativeProbe.useRanking ? rankedTradeMinimumGrade(for: need, in: market)
                : eagerTradeMinimumGrade(for: need, in: market)
        }
    }

    private func eagerTradeMinimumGrade(for need: RivalTradeNeed, in market: LeagueMarket) -> Int {
        let buyer = clubs[need.club]
        let pos = need.position
""" + eager_body + """    }

    private func rankedTradeMinimumGrade(for need: RivalTradeNeed, in market: LeagueMarket) -> Int {"""
path.write_text(once(source, signature, wrapper))
