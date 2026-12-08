"""Insert diagnostic spans into a copy of the released CareerDisk."""
from pathlib import Path
import sys

path = Path(sys.argv[1])
original = path.read_text()
edits = [
    (
        "    private func decode(_ data: Data, expectedID: UUID?) throws -> (career: Career, history: HistoryCache?, savedAt: Date?) {\n        let envelope: Envelope\n",
        "    private func decode(_ data: Data, expectedID: UUID?) throws -> (career: Career, history: HistoryCache?, savedAt: Date?) {\n"
        '        let decodePhase = PackedOpenTrace.begin("decode")\n'
        "        defer { decodePhase?.finish() }\n"
        '        let envelopePhase = PackedOpenTrace.begin("envelope")\n'
        "        let envelope: Envelope\n",
    ),
    (
        "        var career: Career\n        var history: HistoryCache?\n        switch envelope.version {",
        "        envelopePhase?.finish()\n"
        "        var career: Career\n        var history: HistoryCache?\n        switch envelope.version {",
    ),
    (
        "            DispatchQueue.concurrentPerform(iterations: dynasty.pages.count + 3) { index in\n",
        '            let archivePhase = PackedOpenTrace.begin("parallel-archives")\n'
        "            DispatchQueue.concurrentPerform(iterations: dynasty.pages.count + 3) { index in\n"
        '                let names = ["player-shard-0", "player-shard-1", "player-shard-2", "player-shard-3",\n'
        '                             "live-career", "season-vault", "retired-histories"]\n'
        "                let worker = PackedOpenTrace.begin(names[index])\n"
        "                defer { worker?.finish() }\n",
    ),
    (
        "            if let failure = restored.failure { throw failure }",
        "            archivePhase?.finish()\n"
        "            if let failure = restored.failure { throw failure }",
    ),
    (
        "            try restored.vault?.restore(into: &career)\n",
        '            let restorePhase = PackedOpenTrace.begin("vault-restore")\n'
        "            try restored.vault?.restore(into: &career)\n"
        "            restorePhase?.finish()\n",
    ),
    (
        "        let indices = career.clubs.indices\n",
        '        let finalPhase = PackedOpenTrace.begin("live-validation")\n'
        "        defer { finalPhase?.finish() }\n"
        "        let indices = career.clubs.indices\n",
    ),
]
text = original
for before, after in edits:
    assert text.count(before) == 1, before
    text = text.replace(before, after)
restored = text
for before, after in reversed(edits):
    assert restored.count(after) == 1, after
    restored = restored.replace(after, before)
assert restored == original
path.write_text(text)
