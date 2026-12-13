from pathlib import Path
import re
import subprocess
import sys


destination = Path(sys.argv[1])
base = sys.argv[2]
product = Path("App/GameSheet.swift").read_text()
baseline = subprocess.check_output(["git", "show", f"{base}:App/GameSheet.swift"], text=True)


def before_loader(source):
    parts = source.split("/// Loads a game's sheet, then shows the screen built from it.")
    if len(parts) != 2:
        raise ValueError("Expected exactly one boundary before SwiftUI game views")
    return parts[0]


(destination / "GameSheet.swift").write_text(before_loader(product).replace("import SwiftUI", "import Foundation", 1))
baseline = before_loader(baseline)
baseline = baseline[baseline.index("/// Everything the Game day screens"):]
featured = baseline.index("extension PlayEvent {")
reader = baseline.index("actor GameSheetReader {")
baseline = baseline[:featured] + baseline[reader:]
baseline = re.sub(r"\bGameSheet(?=\b|Reader\b)", "PreviousGameSheet", baseline)
(destination / "PreviousGameSheet.swift").write_text("import Foundation\n" + baseline)

source = Path("App/BroadcastRoom.swift").read_text()
line = source.index("extension PlayerLine {")
line_end = source.index("// MARK: - Pieces", line)
start = source.index("struct BroadcastPerson: Identifiable {")
end = source.index("struct PersonRow: View {", start)
(destination / "BroadcastPerson.swift").write_text("import Foundation\n" + source[line:line_end] + source[start:end])
