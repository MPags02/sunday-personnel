"""Summarize completed sign-and-trades and ordinary rival trade activity."""

import argparse
from collections import Counter
import json
from pathlib import Path


def summarize(samples):
    totals = Counter()
    trades = []
    buyer_context = Counter()
    for sample in samples:
        totals["observed_markets"] += 1
        totals["regular_season_rival_trades"] += sample["regularSeasonRivalTrades"]
        for control in sample["incumbentControls"]:
            totals["incumbent_controls"] += 1
            totals["incumbents_receiving_a_pick_offer"] += bool(control["pickOffers"])
        for candidate in sample["candidates"]:
            totals["quotes"] += 1
            if candidate["signing"] == "Signed elsewhere":
                totals["signed_elsewhere"] += 1
            if candidate["signing"] != "Signed":
                continue
            totals["signed_by_user"] += 1
            totals["shop_returned_a_pick"] += bool(candidate["shopPickOffers"])
            if (trade := candidate.get("trade")) is None:
                continue
            cap_change = trade["tradedCap"] - trade["controlCap"]
            pick_change = trade["tradedPickCount"] - trade["controlPickCount"]
            totals["completed_trades"] += 1
            totals["net_picks"] += pick_change
            totals["pick_gain_without_higher_cap_charge"] += pick_change > 0 and cap_change <= 0
            trades.append({
                "seed": sample["seed"], "player": candidate["name"], "position": candidate["position"],
                "annual": candidate["quotedAnnual"], "guarantee": candidate["guarantee"], "pick": trade["pick"],
                "pick_value": trade["ownerValue"], "net_picks": pick_change, "additional_cap_charge": cap_change,
            })
            if (buyer := trade.get("buyerRead")) is not None:
                buyer_context["observed_buyers"] += 1
                buyer_context["below_60_percent_expected_role"] += buyer["expectedRole"] < 0.6
                buyer_context["player_signed_without_gm_bid"] += buyer.get("directSigningClub") is not None
                buyer_context["buyer_signed_player_without_gm_bid"] += buyer.get("directSigningClub") == trade["buyer"]
                alternative = buyer.get("alternativeGrade")
                buyer_context["affordable_alternative"] += alternative is not None
                buyer_context["alternative_within_three_grade_points"] += (
                    alternative is not None and alternative >= buyer["projectedGrade"] - 3
                )
                trades[-1]["buyer_context"] = buyer
    report = {"totals": dict(totals), "completed_trades": trades}
    if buyer_context:
        report["buyer_context_totals"] = dict(buyer_context)
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", nargs="+", type=Path)
    arguments = parser.parse_args()
    samples = [json.loads(path.read_text()) for path in arguments.runs]
    keys = {(sample["seed"], sample["year"], sample["user"]) for sample in samples}
    if len(keys) != len(samples):
        parser.error("Supply each market once for a given valuation rule.")
    if len({sample.get("quotePercent", 108) for sample in samples}) != 1:
        parser.error("Supply one quote percentage per report.")
    if len({sample.get("springRound", 1) for sample in samples}) != 1:
        parser.error("Supply one spring round per report.")
    print(json.dumps(summarize(samples), indent=2))
