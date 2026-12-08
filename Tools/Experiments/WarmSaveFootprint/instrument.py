"""Instrument exact released save code in scratch and check that the splice reverses."""

from pathlib import Path
import sys

path = Path(sys.argv[1])
original = path.read_text()
source = original
edits = (
    ("let page = CareerArchivePage.storing(try encoder.encode(records))",
     "let page = CareerArchivePage.storing(try SaveWindowProbe.encode(records, with: encoder))"),
    ("            var packed = career\n            let legacyRows",
     "            SaveWindowProbe.enter(.retiredHistory)\n            var packed = career\n            let legacyRows"),
    ("            var vault = SeasonVault.split(&live, like: cached?.vault)",
     "            SaveWindowProbe.enter(.vaultSplit)\n            var vault = SeasonVault.split(&live, like: cached?.vault)"),
    ("            if let records = playerArchive.active, playerArchive.count",
     "            SaveWindowProbe.enter(.archivePages)\n            if let records = playerArchive.active, playerArchive.count"),
    ("groups.map { CareerArchivePage.storing(try encoder.encode($0)) }",
     "groups.map { CareerArchivePage.storing(try SaveWindowProbe.encode($0, with: encoder)) }"),
    ("vaultPage = CareerArchivePage.storing(try encoder.encode(stored))",
     "vaultPage = CareerArchivePage.storing(try SaveWindowProbe.encode(stored, with: encoder))"),
    ("                let dynasty = Dynasty(live: try encoder.encode(live),",
     "                SaveWindowProbe.enter(.livePlist)\n                let dynasty = Dynasty(live: try SaveWindowProbe.encode(live, with: encoder),"),
    ("                envelope = Envelope(version: 1, career: career)\n            }\n            let data = try encoder.encode(envelope)",
     "                SaveWindowProbe.enter(.livePlist)\n                envelope = Envelope(version: 1, career: career)\n"
     "            }\n            SaveWindowProbe.enter(.envelopePlist)\n            let data = try SaveWindowProbe.encode(envelope, with: encoder)"),
    ('        let current = url(career.id, "career")\n        let prior: Data?',
     '        SaveWindowProbe.enter(.backup)\n        let current = url(career.id, "career")\n        let prior: Data?'),
    ("        try data.write(to: current, options: .atomic)\n        session.id = career.id",
     "        SaveWindowProbe.enter(.primaryWrite)\n        try data.write(to: current, options: .atomic)\n"
     "        SaveWindowProbe.enter(.metadata)\n        session.id = career.id"),
)
for before, after in edits:
    assert source.count(before) == 1, before
    source = source.replace(before, after, 1)
restored = source
for before, after in reversed(edits):
    assert restored.count(after) == 1, after
    restored = restored.replace(after, before, 1)
assert restored == original
path.write_text(source)
