"""Build a read-only, same-play probe for the original pressure decision."""
import argparse
from pathlib import Path


def replace_once(source, before, after):
    if source.count(before) != 1:
        raise ValueError(f"Cannot identify the original source boundary {before!r}")
    return source.replace(before, after)


def generate(output):
    here = Path(__file__).resolve().parent
    source = (here.parents[2] / "Sources/PersonnelCore/Football/PassPlay.swift").read_text(encoding="utf-8")
    resolver = source[source.index("public enum Passing {"):]
    resolver = replace_once(resolver, "public enum Passing {", "enum ObservedPassing {")
    resolver = replace_once(resolver, "onTackle: (Int) -> Void) -> PassEvidence {",
                            "onTackle: (Int) -> Void, inspect: ([String]) -> Void = { _ in }) -> PassEvidence {")
    # This display-only setter is private to the source file. The probe checks box outcome and yardage.
    resolver = replace_once(resolver, "play.secondRead?.targeted = secondTarget != nil", "")
    decision = "            if sawPressure && !runsOnSight {"
    instrumentation = (here / "trace.swift.txt").read_text(encoding="utf-8")
    resolver = replace_once(resolver, decision, instrumentation + decision)
    runner = (here / "runner.swift.txt").read_text(encoding="utf-8")
    output.write_text(replace_once(runner, "// GENERATED_RESOLVER", resolver), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    generate(parser.parse_args().output)
