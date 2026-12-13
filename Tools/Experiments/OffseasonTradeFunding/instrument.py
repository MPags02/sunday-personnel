from pathlib import Path
import sys


source, baseline = map(Path, sys.argv[1:3])
leading = "    func offseasonFloorsHold(after proposal: TradeProposal) -> Bool {\n"
guard = "        guard let buyerBefore = saleFloorRoom(proposal.buyer), let sellerBefore = saleFloorRoom(proposal.seller) else { return true }\n"
trailing = "\n    }"
start = leading + guard


def implementation(body):
    if body.count(start) != 1:
        raise ValueError("The offseason funding check has moved")
    return body.split(start, 1)[1].split(trailing, 1)[0]


original = implementation(baseline.read_text())
product = source.read_text()
preview = implementation(product)
if "after.transferAssets(proposal)" not in original or "offseasonTradeFloorRooms(after: proposal)" not in preview:
    raise ValueError("The pinned implementations do not match the projected and full trade paths")


def indent(text, count):
    return "\n".join(" " * count + line for line in text.splitlines())


observed = (
    "        return TradeFundingProbe.measure {\n"
    "            if TradeFundingProbe.useSettlement {\n"
    f"{indent(original, 8)}\n"
    "            }\n"
    f"{indent(preview, 4)}\n"
    "        }"
)
source.write_text(product.replace(start + preview + trailing, start + observed + trailing, 1))
