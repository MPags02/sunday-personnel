"""Combine the existing rushing and fourth-down observers in an isolated checkout."""
from pathlib import Path
import sys


def replace_one(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Expected one observer anchor {old!r}")
    return text.replace(old, new, 1)


def main():
    engine, study = map(Path, sys.argv[1:])
    source = (study / "fourth-down.swift").read_text()
    declarations, separator, _ = source.partition("let seeds = CommandLine.arguments.dropFirst()")
    if not separator:
        raise ValueError("The earlier fourth-down driver entry point is missing")
    declarations = replace_one(declarations, "#if !CAREER_REPLAY\nimport PersonnelCore\n#endif\n", "")
    declarations = replace_one(declarations, "#if CAREER_REPLAY\n", "")
    declarations = replace_one(declarations, "    static let encoder = JSONEncoder()\n", """    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
    static let output: FileHandle = {
        guard let path = ProcessInfo.processInfo.environment["FOURTH_DOWN_LEDGER"] else {
            preconditionFailure("Set FOURTH_DOWN_LEDGER to an existing output file")
        }
        return try! FileHandle(forWritingTo: URL(fileURLWithPath: path))
    }()
""")
    declarations = replace_one(declarations, "FileHandle.standardOutput.write(try! encoder.encode(game))",
                               "output.write(try! encoder.encode(game))")
    declarations = replace_one(declarations, "FileHandle.standardOutput.write(Data([10]))", "output.write(Data([10]))")
    (study / "fourth-down.swift").write_text(declarations)

    driver = study / "main.swift"
    text = replace_one(driver.read_text(), "    for season in 1...4 {\n", """    SettledFourthDownReplay.seed = seed
    for season in 1...4 {
        SettledFourthDownReplay.season = season
        SettledFourthDownReplay.games = 0
""")
    text = replace_one(text, "        let result = SeasonRecord(", """        precondition(SettledFourthDownReplay.games == 272)
        let result = SeasonRecord(""")
    driver.write_text(text)

    career = engine / "League" / "Career.swift"
    original = career.read_text()
    hook = "            if week <= 18 { ShortFieldRunReplay.record(game) }\n"
    both = """            if week <= 18 {
                ShortFieldRunReplay.record(game)
                SettledFourthDownReplay.record(game, fixture: fixture.id, home: fixture.home, away: fixture.away)
            }
"""
    observed = replace_one(original, hook, both)
    if replace_one(observed, both, hook) != original:
        raise ValueError("The fourth-down hook changed the existing rushing observer")
    career.write_text(observed)


if __name__ == "__main__":
    main()
