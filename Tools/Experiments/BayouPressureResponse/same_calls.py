"""Generate a two-resolver Swift study that links only against the unmodified baseline core."""
import argparse
from pathlib import Path


def main(output):
    here = Path(__file__).resolve().parent
    football = here.parents[2] / "Sources" / "PersonnelCore" / "Football"
    trial = (football / "PassPlay.swift").read_text(encoding="utf-8")
    resolver = trial[trial.index("public enum Passing {"):].replace("public enum Passing {", "enum TrialPassing {")
    resolver = resolver.replace("onTackle: (Int) -> Void) -> PassEvidence {",
                                "onTackle: (Int) -> Void, onStep: (Double?) -> Void = { _ in }) -> PassEvidence {")
    resolver = resolver.replace("play.pocketClimbYards = pocketClimbYards", "onStep(pocketClimbYards)")
    # The pre-trial library makes this film-only setter private. The study compares decisions and yards.
    resolver = resolver.replace("play.secondRead?.targeted = secondTarget != nil", "")
    escape = (football / "QuarterbackEscape.swift").read_text(encoding="utf-8")
    step = escape[escape.index("    /// A stationary"):escape.index("    func gain(")]
    public_study = (here / "main.swift").read_text(encoding="utf-8")
    fixture = public_study[public_study.index("struct Fixture"):public_study.index("struct Tally")]
    runner = (here / "same_calls.swift.txt").read_text(encoding="utf-8")
    output.write_text("import Foundation\n@testable import PersonnelCore\n" + fixture +
                      "\nextension QuarterbackEscape {\n" + step + "}\n" + resolver + "\n" + runner,
                      encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    main(parser.parse_args().output)
