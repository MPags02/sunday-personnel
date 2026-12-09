"""Add the exact published trade quote and assessment as a timing control."""

from pathlib import Path
import sys

baseline, review = map(Path, sys.argv[1:])
source = baseline.read_text()
quote_start = source.index("    func tradeQuote(")
quote_end = source.index("\n    private func tradePrice", quote_start)
quote = source[quote_start:quote_end]
assert quote.count("try? assess(") == 2
assess_start = source.index("    func assess(_ trade: TradeProposal")
assess_end = source.index("\n    mutating func submitTrade", assess_start)
assess = source[assess_start:assess_end]
legacy_quote = quote.replace("func tradeQuote(", "func legacyTradeQuote(", 1).replace("try? assess(", "try? legacyAssessment(")
legacy_assess = assess.replace("    func assess(", "    private func legacyAssessment(", 1)
with review.open("a") as destination:
    destination.write("\nextension Career {\n" + legacy_quote + "\n" + legacy_assess + "}\n")
