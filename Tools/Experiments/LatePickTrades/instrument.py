from pathlib import Path
import sys

league = Path(sys.argv[1]) / "Sources/PersonnelCore/League"

def traced(file, edits):
    path = league / file
    body = path.read_text()
    for before, after in edits:
        if body.count(before) != 1:
            raise RuntimeError(f"Expected one anchor in {file}: {before}")
        body = body.replace(before, after)
    path.write_text(body)

traced("RivalTradeDesk.swift", [
    ("        guard !shortlist.isEmpty else { return nil }", """        PickTradeAudit.count("Needs without a viable target", shortlist.isEmpty ? 1 : 0)
        guard !shortlist.isEmpty else { return nil }
        PickTradeAudit.count("Shortlisted targets", shortlist.count)
        var viableSwap = false"""),
    ("            for var offered in packages {", """            for var offered in packages {
                PickTradeAudit.count("Packages evaluated")
                let plainOffer = offered"""),
    ("                    guard let pick = picks.first(where: { theirValue + $0.cost >= ask * 1.05 }) else { continue }", """                    guard let pick = picks.first(where: { theirValue + $0.cost >= ask * 1.05 }) else {
                        PickTradeAudit.count("Packages with no single pick meeting the seller price")
                        continue
                    }
                    PickTradeAudit.count("Single-pick quote round " + String(pick.right.round))"""),
    ("                guard cost <= budget else { continue }", """                guard cost <= budget else {
                    PickTradeAudit.count("Packages above buyer budget")
                    if !viableSwap {
                        viableSwap = auditCanBalancePickSwap(buyer: buyer.id, seller: target.club, offered: plainOffer,
                            wanted: wanted, picks: picks, ask: ask, valueToSeller: theirValue, costToBuyer: ourCost, budget: budget)
                    }
                    continue
                }"""),
    ("                guard (try? assess(proposal))?.acceptable == true else { continue }", """                guard let evaluation = try? assess(proposal) else {
                    PickTradeAudit.count("Packages rejected as invalid")
                    continue
                }
                guard evaluation.acceptable else {
                    if evaluation.reason.hasSuffix("needs cap room.") { PickTradeAudit.count("Packages short of cap room") }
                    else if evaluation.reason.hasSuffix("needs a roster spot.") { PickTradeAudit.count("Packages short of roster space") }
                    else { PickTradeAudit.count("Packages declined by the seller") }
                    continue
                }
                PickTradeAudit.count("Needs with an agreed quoted package")"""),
    ("        return nil\n    }\n}", """        if viableSwap { PickTradeAudit.count("Unfilled needs with a mutually affordable legal pick swap") }
        return nil
    }
}""")
])

traced("Trades.swift", [
    ("        for need in needs.prefix(8) where !committed.contains(need.club) {", """        PickTradeAudit.count("Scheduled reviews")
        PickTradeAudit.count("Clubs with a roster need", needs.count)
        for need in needs.prefix(8) where !committed.contains(need.club) {
            PickTradeAudit.count("Club needs reviewed")"""),
    ("            } else { transferAssets(proposal) }", """            } else {
                PickTradeAudit.completed(proposal, in: self)
                transferAssets(proposal)
            }""")
])
