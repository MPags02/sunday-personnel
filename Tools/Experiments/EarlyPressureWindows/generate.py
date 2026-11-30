"""Generate an observation-only or counterfactual Swift replay linked to the baseline library."""
import argparse
from pathlib import Path


def substitute(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Expected one source boundary for {old!r}")
    return text.replace(old, new)


def make(mode, output):
    here = Path(__file__).resolve().parent
    source = (here.parents[2] / "Sources/PersonnelCore/Football/PassPlay.swift").read_text(encoding="utf-8")
    code = source[source.index("public enum Passing {"):]
    # Decisions, coverage and yards are still in the peer. The scored game owns the secondary-target display flag.
    code = substitute(code, "play.secondRead?.targeted = secondTarget != nil", "")
    decision_mode = "windows" if mode == "windows" else "alert"
    decision = (here / f"{decision_mode}_decision.swift.txt").read_text(encoding="utf-8")
    if mode == "windows":
        code = substitute(code, "public enum Passing {", "enum ObservedPassing {")
        signature = "onTackle: (Int) -> Void, inspect: ([String]) -> Void = { _ in }) -> PassEvidence {"
        anchor = "            if sawPressure && !runsOnSight {"
        code = substitute(code, anchor, decision + anchor)
    else:
        code = substitute(code, "public enum Passing {", "enum AlertPassing {")
        signature = ("onTackle: (Int) -> Void, staffAlert: Bool = false, knownLoss: Bool = false, "
                     "onAlert: (String, Int, Int, Bool) -> Void = { _,_,_,_ in }) -> PassEvidence {")
        code = substitute(code, "        let next = open || matchup.screen", "        var next = open || matchup.screen")
        code = substitute(code, "        let pressured = pressure <= plannedRelease", "        var pressured = pressure <= plannedRelease")
        code = substitute(code, "        if pressured && !inMotion {", decision.rstrip())
    code = substitute(code, "onTackle: (Int) -> Void) -> PassEvidence {", signature)
    template = (here / f"{mode}_main.swift.txt").read_text(encoding="utf-8")
    output.write_text(substitute(template, "// GENERATED_RESOLVER", code), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["windows", "alert", "controls"])
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    make(args.mode, args.output)
