"""Apply the published route-depth control to one disposable ReceivingPlay source file."""

import re
from pathlib import Path
import sys


SHARES = re.compile(rb"(?m)^    static let underneathDepthShares = \[([0-9.\s,]+)\]$")
PATH = "Sources/PersonnelCore/Football/ReceivingPlay.swift"


def distribution(source):
    matches = list(SHARES.finditer(source))
    if len(matches) != 1:
        raise ValueError("Expected a single underneath-route distribution")
    values = [float(item) for item in matches[0][1].split(b",")]
    if len(values) != 19 or any(value <= 0 for value in values) or abs(sum(values) - 1) > 0.005:
        raise ValueError("Expected nineteen positive underneath-route weights")
    return matches[0], values


def full_drop_share(rates):
    return sum(rates[9:]) / sum(rates)


def restore(destination, reference):
    current = destination.read_bytes()
    prior = reference.read_bytes()
    current_table, current_rates = distribution(current)
    prior_table, prior_rates = distribution(prior)
    if current_table[0] == prior_table[0]:
        raise ValueError("The control must have a distinct underneath-route distribution")

    altered = current[:current_table.start()] + prior_table[0] + current[current_table.end():]
    restored_table, restored_rates = distribution(altered)
    if restored_rates != prior_rates:
        raise ValueError("The trial must use the published reference weights exactly")
    if altered[:restored_table.start()] + current_table[0] + altered[restored_table.end():] != current:
        raise ValueError("Reversing the route distribution must recover the full original source")
    destination.write_bytes(altered)
    print(f"Ten to nineteen yards among the underneath-route draws {full_drop_share(current_rates):.2%} "
          f"published, {full_drop_share(prior_rates):.2%} control.")


if __name__ == "__main__":
    checkout, reference = (Path(root).resolve() for root in sys.argv[1:])
    restore(checkout / PATH, reference / PATH)
