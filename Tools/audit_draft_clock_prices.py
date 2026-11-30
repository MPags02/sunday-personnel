"""Compare an exact pick's purchase price with observed current-year one-for-two packages.

Input is the JSON output of audit_draft_clock_trades.py. The public game's
slot curve is the control. Each league year is then held out of a fit to the
remaining three, so a reported error uses none of that year's prices.
"""
import argparse
import json
from math import exp, log
from pathlib import Path
from statistics import median


def three_known_rights(row):
    if not row["oneForTwo"]:
        return None
    picks = [p for receipts in row["receipts"].values() for p in receipts]
    if any(p["year"] != row["year"] or p["slot"] is None for p in picks):
        return None
    extra = next(p["slot"] for p in row["receipts"][row["seller"]] if p["slot"] != row["back"])
    return row["year"], row["round"], row["target"], row["back"], extra


def log_errors(rows, values):
    return [log(values[extra] / (values[lead] - values[back])) for _, _, lead, back, extra in rows]


def slot_prices(power, decay, max_slot, offset=16):
    # One yardstick across both sides of the transaction. The monetary unit cancels.
    return [exp(-power * log(1 + slot/offset) - decay*slot) for slot in range(max_slot + 1)]


def fit(training, max_slot):
    best = None
    for power_step in range(0, 49):
        power = power_step / 40
        for decay_step in range(1, 41):
            decay = decay_step / 1000
            prices = slot_prices(power, decay, max_slot)
            errors = log_errors(training, prices)
            cost = sum((1 + error*error)**0.5 - 1 for error in errors)
            if best is None or cost < best[0]:
                best = cost, power, decay
    _, power, decay = best
    return power, decay, slot_prices(power, decay, max_slot)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ledger", type=Path)
    args = parser.parse_args()
    deals = json.loads(args.ledger.read_text(encoding="utf8"))
    rows = [terms for r in deals if (terms := three_known_rights(r))]
    max_slot = max(max(r[2:]) for r in rows)
    # Existing expectedPickValue for an exact slot is a constant times (15.5 + slot)^-1.25.
    existing = slot_prices(1.25, 0, max_slot, offset=15.5)
    held_errors = []
    print("Year | held-out packages | fitted power | fitted decay | median absolute log error, current / fitted")
    for year in sorted({r[0] for r in rows}):
        training = [r for r in rows if r[0] != year]
        held = [r for r in rows if r[0] == year]
        power, decay, values = fit(training, max_slot)
        old = log_errors(held, existing)
        new = log_errors(held, values)
        held_errors.extend(zip(held, old, new))
        print(year, len(held), f"{power:.3f}", f"{decay:.3f}", f"{median(map(abs,old)):.3f} / {median(map(abs,new)):.3f}", sep=" | ")
    print("Round | packages | supplemental value / marginal price, current / held-out fit")
    for rd in range(1, 8):
        pairs = [(old,new) for row,old,new in held_errors if row[1] == rd]
        print(rd, len(pairs), f"{median(exp(a) for a,b in pairs):.2f} / {median(exp(b) for a,b in pairs):.2f}", sep=" | ")
    print("Across all held-out prices", len(held_errors), "packages.",
          f"Median absolute log error {median(abs(a) for _,a,b in held_errors):.3f} / {median(abs(b) for _,a,b in held_errors):.3f}.")
    power,decay,_ = fit(rows,max_slot)
    print("All-years fitted shape", power, decay, "with offset 16. Absolute pick or player value is unidentified.")


if __name__ == "__main__":
    main()
