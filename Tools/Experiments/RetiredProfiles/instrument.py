"""Wire the experiment into a disposable source copy; the published engine stays byte-identical."""
from pathlib import Path
import sys

league = Path(sys.argv[1])
driver = Path(sys.argv[2])


def patch(path, replacements):
    source = path.read_text()
    for old, new in replacements:
        assert source.count(old) == 1, (path, old)
        source = source.replace(old, new, 1)
    path.write_text(source)


patch(league / "Career.swift", [
    ("    public var retirees: [RetiredPlayer]?",
     """    @RetiredProfileStorage public var retirees: [RetiredPlayer]? = nil
    var retiredProfiles: RetiredProfileStorage {
        get { _retirees }
        _modify { yield &_retirees }
    }"""),
])
patch(league / "PlayerHistoryArchive.swift", [
    (r"let candidates = (retirees ?? []).lazy.filter { archive.active?[$0.id] != nil }.map(\.id)",
     "let candidates = retiredProfiles.ids.lazy.filter { archive.active?[$0] != nil }"),
])
patch(league / "Offseason.swift", [
    ("retirees = (retirees ?? []) + [RetiredPlayer(athlete: p, clubID: id, year: year)]",
     "recordRetirement(RetiredPlayer(athlete: p, clubID: id, year: year))"),
    ("retirees = (retirees ?? []) + [RetiredPlayer(athlete: p, clubID: last?.club ?? -1, year: year)]",
     "recordRetirement(RetiredPlayer(athlete: p, clubID: last?.club ?? -1, year: year))"),
])

patch(league / "CareerDisk.swift", [
    ("        var retirees: [RetiredPlayer] = []",
     "        var retirees: [RetiredPlayer] = []\n        var retiredProfiles: [IndexedProfiles]?"),
    ("&& retirees.isEmpty && draftClasses.isEmpty",
     "&& retirees.isEmpty && (retiredProfiles?.isEmpty ?? true) && draftClasses.isEmpty"),
    ("""            if let retired = career.retirees {
                let moved = count(retired, kept: shape?.retirees.count) { $0.year < cutoff }
                vault.retirees = Array(retired.prefix(moved))
                career.retirees = Array(retired.dropFirst(moved))
            }""",
     """            if !career.retiredProfiles.files.isEmpty {
                vault.retiredProfiles = career.retiredProfiles.files
                career.retiredProfiles.files = []
            }
            if let retired = career.retiredProfiles.live {
                let kept = shape?.retiredProfiles == nil ? shape?.retirees.count : nil
                let moved = count(retired, kept: kept) { $0.year < cutoff }
                vault.retirees = Array(retired.prefix(moved))
                career.retiredProfiles.live = Array(retired.dropFirst(moved))
            }"""),
    ("        func filingTransactions() throws -> SeasonVault {",
     """        func packingRetirees(using encoder: PropertyListEncoder) throws -> SeasonVault {
            guard (RetiredProfileExperiment.writePacked || retiredProfiles != nil), !retirees.isEmpty else { return self }
            var prepared = self
            let appended = try IndexedProfiles(retirees, layout: .packed, using: encoder)
            prepared.retiredProfiles = (retiredProfiles ?? []) + [appended]
            prepared.retirees = []
            return prepared
        }

        func validateRetiredProfiles(expected: Bool) throws {
            guard expected == (retiredProfiles != nil) else { throw CocoaError(.fileReadCorruptFile) }
            guard let retiredProfiles else { return }
            guard retirees.isEmpty, !retiredProfiles.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            for profiles in retiredProfiles {
                guard profiles.layout == .packed, profiles.identities.allSatisfy({ $0.year < cutoff }) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                try profiles.validate()
            }
        }

        func filingTransactions() throws -> SeasonVault {"""),
    (r"Set((career.retirees ?? []).lazy.map(\.id).filter { injuries[$0] != nil })",
     "Set(career.retiredProfiles.ids.lazy.filter { injuries[$0] != nil })"),
    ("            if !retirees.isEmpty { career.retirees = retirees + (career.retirees ?? []) }",
     """            if !retirees.isEmpty { career.retiredProfiles.live = retirees + (career.retiredProfiles.live ?? []) }
            if let retiredProfiles { career.retiredProfiles.files = retiredProfiles }"""),
    ("               !cached.vaultFilmIsFiled,",
     "               !cached.vaultFilmIsFiled, (!RetiredProfileExperiment.writePacked || vault.retirees.isEmpty),"),
    ("                    let stored = try vault.filingTransactions().filingMedical(in: packed)",
     """                    vault = try vault.packingRetirees(using: encoder)
                    let stored = try vault.filingTransactions().filingMedical(in: packed)"""),
    ("""                let version = vaultMedicalIsFiled ? 8 : vaultTransactionsAreFiled ? 7
                    : (dynasty.hasCompressedArchives ? 5 : rawVersion)""",
     """                let standardVersion = vaultMedicalIsFiled ? 8 : vaultTransactionsAreFiled ? 7
                    : (dynasty.hasCompressedArchives ? 5 : rawVersion)
                let version = vault.retiredProfiles == nil ? standardVersion : RetiredProfileExperiment.version"""),
    ("            guard version <= 8 else { throw FormatError.newerVersion }",
     "            guard version <= 8 || version == RetiredProfileExperiment.version else { throw FormatError.newerVersion }"),
    ("        case 2, 3, 4, 5, 6, 7, 8:",
     "        case 2, 3, 4, 5, 6, 7, 8, RetiredProfileExperiment.version:"),
    ("            let filedVault = filmIsRequired || transactionsAreRequired || medicalIsRequired",
     """            let profilesAreFiled = envelope.version == RetiredProfileExperiment.version
            let filedVault = filmIsRequired || transactionsAreRequired || medicalIsRequired || profilesAreFiled"""),
    ("                        let transactionsAreFiled = transactionsAreRequired || (medicalIsRequired && stored.filedTransactions != nil)",
     """                        try stored.validateRetiredProfiles(expected: profilesAreFiled)
                        let medicalIsFiled = medicalIsRequired || (profilesAreFiled && stored.filedMedical != nil)
                        let transactionsAreFiled = transactionsAreRequired
                            || ((medicalIsRequired || profilesAreFiled) && stored.filedTransactions != nil)"""),
    ("                        try stored.validateMedical(filed: medicalIsRequired)", "                        try stored.validateMedical(filed: medicalIsFiled)"),
    ("                                   vaultMedicalIsFiled: medicalIsRequired,",
     "                                   vaultMedicalIsFiled: restored.vault?.filedMedical != nil,"),
])

patch(league / "HallOfFame.swift", [
    ("Dictionary((retirees ?? []).map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })",
     "Dictionary(retiredProfiles.identities.map { ($0.player, $0) }, uniquingKeysWith: { _, last in last })"),
    ("retired[id]?.athlete.name", "retired[id]?.name"),
    ("retired[id]?.athlete.position", "retired[id]?.position"),
])

patch(league / "HonorRoll.swift", [
    ("for retired in retirees ?? [] { people[retired.id] = (retired.athlete.name, retired.athlete.position) }",
     "for retired in retiredProfiles.identities { people[retired.player] = (retired.name, retired.position) }"),
    (r"Set(currentPersonnel().keys).union((retirees ?? []).map(\.id))",
     "Set(currentPersonnel().keys).union(retiredProfiles.ids)"),
])

patch(driver, [(
    'case "compare":\n',
    '''case "migrate-retired-profiles":
    precondition(arguments.count == 3)
    try WholeCareerProfileProbe.migrate(folder(arguments[2]), id: id)

case "measure-retired-career":
    precondition(arguments.count == 4)
    try WholeCareerProfileProbe.measure(folder(arguments[3]), arm: arguments[2], id: id)

case "verify-retired-career":
    precondition(arguments.count == 4)
    try WholeCareerProfileProbe.verify(control: folder(arguments[2]), packed: folder(arguments[3]), id: id)

case "verify-profile-rollover":
    precondition(arguments.count == 4)
    try WholeCareerProfileProbe.rollover(control: folder(arguments[2]), packed: folder(arguments[3]), id: id)

case "compare":
''',
)])

# The sampler is only enabled by its dedicated runner command.
patch(league / "CareerDisk.swift", [
    ("            let playerArchive = packed.historyArchive",
     '            RetiredSavePhases.mark("filed histories")\n            let playerArchive = packed.historyArchive'),
    ("            var vaultPage: CareerArchivePage?\n",
     '            RetiredSavePhases.mark("vault split")\n            var vaultPage: CareerArchivePage?\n'),
    ("                vaultPage = page\n", "                RetiredSavePhases.cachedVault()\n                vaultPage = page\n"),
    ("            if let records = playerArchive.active,",
     '            RetiredSavePhases.mark("vault reuse check")\n            if let records = playerArchive.active,'),
    ("                if let cached, cached.records == records {\n                    archived = cached",
     "                if let cached, cached.records == records {\n                    RetiredSavePhases.cachedPlayerPages()\n                    archived = cached"),
    ("                if vaultPage == nil, !vault.isEmpty {",
     '                RetiredSavePhases.mark("active history pages")\n                if vaultPage == nil, !vault.isEmpty {'),
    ("                let retired = playerArchive.filed",
     '                RetiredSavePhases.mark("vault encoding")\n                let retired = playerArchive.filed'),
    ("                        retiredPage = page\n", "                        RetiredSavePhases.cachedRetiredHistory()\n                        retiredPage = page\n"),
    ("                let expandedPages = Dictionary", '                RetiredSavePhases.mark("retired history page")\n                let expandedPages = Dictionary'),
    ("            let data = try encoder.encode(envelope)\n            try write(data, career: career, history: history)",
     '            RetiredSavePhases.mark("live plist and envelope assembly")\n'
     '            let data = try encoder.encode(envelope)\n'
     '            RetiredSavePhases.mark("envelope plist encoding")\n'
     '            try write(data, career: career, history: history)'),
    ("        if let prior {\n            // A file that still matches",
     '        RetiredSavePhases.mark("read previous primary")\n        if let prior {\n            // A file that still matches'),
    ("            if valid {\n                try prior.write",
     '            RetiredSavePhases.mark("validate previous primary")\n            if valid {\n                try prior.write'),
    ("        try data.write(to: current, options: .atomic)\n        session.id = career.id\n",
     '        RetiredSavePhases.mark("backup write")\n        try data.write(to: current, options: .atomic)\n'
     '        RetiredSavePhases.mark("primary write")\n        session.id = career.id\n'),
    ("        session.history = history\n        if let values = try? current.resourceValues",
     '        session.history = history\n        RetiredSavePhases.mark("cache new primary signature")\n'
     '        if let values = try? current.resourceValues'),
    ("            writeSummary(ShelfOverview(career), for: career, size: data.count, modified: date)\n        }",
     '            writeSummary(ShelfOverview(career), for: career, size: data.count, modified: date)\n'
     '        }\n        RetiredSavePhases.mark("shelf summary")'),
])

patch(driver, [(
    'case "compare":\n',
    '''case "profile-retired-saves":
    precondition(arguments.count == 4)
    try RetiredSavePhases.run(control: folder(arguments[2]), packed: folder(arguments[3]), id: id)

case "compare":
''',
)])
