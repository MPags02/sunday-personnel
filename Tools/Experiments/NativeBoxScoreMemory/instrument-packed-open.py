"""Insert diagnostic spans into a copy of the released CareerDisk."""
from pathlib import Path
import sys

path = Path(sys.argv[1])
original = path.read_text()
edits = [
    (
        r'''        var draftClasses: [Int: Prospect] = [:]

        var isEmpty: Bool {''',
        r'''        var draftClasses: [Int: Prospect] = [:]

        private enum CodingKeys: String, CodingKey {
            case cutoff, film, filedFilm, playoffBooks, leagueGames, transactions, filedTransactions
            case injuries, filedMedical, retirees, draftClasses
        }

        init() {}

        init(from decoder: Decoder) throws {
            let values = try PackedOpenTrace.measure("vault-field-container") {
                try decoder.container(keyedBy: CodingKeys.self)
            }
            func read<Value: Decodable>(_ type: Value.Type, _ key: CodingKeys) throws -> Value {
                try PackedOpenTrace.measure("vault-field-\(key.rawValue)") { try values.decode(type, forKey: key) }
            }
            func readOptional<Value: Decodable>(_ type: Value.Type, _ key: CodingKeys) throws -> Value? {
                try PackedOpenTrace.measure("vault-field-\(key.rawValue)") { try values.decodeIfPresent(type, forKey: key) }
            }
            cutoff = try read(Int.self, .cutoff)
            film = try read([FilmEntry].self, .film)
            filedFilm = try readOptional([FilmEntry.Filed].self, .filedFilm)
            playoffBooks = try read([PlayoffGameBook].self, .playoffBooks)
            leagueGames = try read([Int: ArchivedLeagueGames].self, .leagueGames)
            transactions = try read([Int: [LeagueTransaction]].self, .transactions)
            filedTransactions = try readOptional([Int: FiledTransactionYear].self, .filedTransactions)
            injuries = try read([Int: [InjuryRecord]].self, .injuries)
            filedMedical = try readOptional([Int: FiledMedicalReports].self, .filedMedical)
            retirees = try read([RetiredPlayer].self, .retirees)
            draftClasses = try read([Int: Prospect].self, .draftClasses)
        }

        var isEmpty: Bool {''',
    ),
    (
        r'''                        let stored = try decoder.decode(SeasonVault.self, from: page.read())
                        let transactionsAreFiled = transactionsAreRequired || (medicalIsRequired && stored.filedTransactions != nil)
                        try stored.validateTransactions(filed: transactionsAreFiled)
                        try stored.validateMedical(filed: medicalIsRequired)
                        let filmIsFiled = filmIsRequired || (filedVault && stored.filedFilm != nil)
                        let vault = try stored.openingFilm(filed: filmIsFiled)
''',
        r'''                        let stored: SeasonVault
                        do {
                            let expanded = try PackedOpenTrace.measure("vault-expand") { try page.read() }
                            stored = try PackedOpenTrace.measure("vault-decode") {
                                try decoder.decode(SeasonVault.self, from: expanded)
                            }
                        }
                        let transactionsAreFiled = transactionsAreRequired || (medicalIsRequired && stored.filedTransactions != nil)
                        try PackedOpenTrace.measure("vault-validate-transactions") {
                            try stored.validateTransactions(filed: transactionsAreFiled)
                        }
                        try PackedOpenTrace.measure("vault-validate-medical") {
                            try stored.validateMedical(filed: medicalIsRequired)
                        }
                        let filmIsFiled = filmIsRequired || (filedVault && stored.filedFilm != nil)
                        let vault = try PackedOpenTrace.measure("vault-open-film") { try stored.openingFilm(filed: filmIsFiled) }
''',
    ),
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
