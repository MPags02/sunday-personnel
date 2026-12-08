"""Add child timings to the disposable packed-open source on the hosted runner."""
from pathlib import Path
import sys

league = Path(sys.argv[1])
edits = {
    "CareerDisk.swift": (
        "            film = try read([FilmEntry].self, .film)\n",
        "            film = try PackedFilmReads.withinVaultFilm { try read([FilmEntry].self, .film) }\n",
    ),
    "FilmArchive.swift": (
        "        values = try [PlayEvent](from: decoder)\n",
        "        values = try PackedFilmReads.measure(.keyPlays, units: { $0.count }) {\n"
        "            try [PlayEvent](from: decoder)\n"
        "        }\n",
    ),
    "ArchivedGameBook.swift": (
        "        let raw = try fields.decode(Data.self, forKey: .data)\n"
        "        page = CareerArchivePage.storing(raw, trimBackingStorage: true)\n",
        "        let raw = try PackedFilmReads.measure(.boxBytes, units: { $0.count }) {\n"
        "            try fields.decode(Data.self, forKey: .data)\n"
        "        }\n"
        "        page = PackedFilmReads.measure(.boxPacking, units: { _ in raw.count }) {\n"
        "            CareerArchivePage.storing(raw, trimBackingStorage: true)\n"
        "        }\n",
    ),
}
for name, (old, new) in edits.items():
    path = league / name
    original = path.read_text()
    assert original.count(old) == 1, name
    edited = original.replace(old, new)
    assert edited.replace(new, old) == original
    path.write_text(edited)
