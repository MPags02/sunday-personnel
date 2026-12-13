from pathlib import Path
import subprocess
import sys


def section(source, start, end):
    first = source.index(start)
    return source[first:source.index(end, first)]


path = "App/BroadcastRoom.swift"
old, new = (subprocess.check_output(["git", "show", f"{ref}:{path}"], text=True) for ref in sys.argv[2:4])
starts = "    private func person("
ends = "    private var playRows:"
person = section(new, "struct BroadcastPerson:", "struct PersonRow:")
line = section(new, "extension PlayerLine {", "// MARK: - Pieces")
featured = section(new, "    private func featured(", starts)
previous = section(old, starts, ends).replace(starts, "    func original(", 1)
current = section(new, starts, ends).replace(starts, "    func preview(", 1)
assert all(part in new for part in (
    "visible.suffix(20).reversed()", "face: featured(event).first.map { person($0, includesDetails: false) }",
))
assert "face: featured(event).first.map(person)" in old
Path(sys.argv[1]).write_text(
    "import Foundation\n" + person + line
    + "\nstruct Snapshot {\n"
    + "    let career: Career\n    let game: GameRecord\n    let boxScore: BroadcastBoxScore\n"
    + "    let cast: [Int: (player: Athlete, club: Int)]\n    let filmNames: ((Int) -> String)?\n"
    + featured
    + "    var featuredIDs: [Int] { boxScore.record.events.suffix(20).reversed().compactMap { featured($0).first } }\n"
    + previous + current + "}\n"
)
