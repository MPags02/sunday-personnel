// Read the Linux process working set before and after opening a normal CareerDisk save.
func workingSet() throws -> [String: Int] {
    let status = try String(contentsOfFile: "/proc/self/status", encoding: .utf8)
    let fields = ["VmRSS", "VmHWM"]
    return Dictionary(uniqueKeysWithValues: status.split(separator: "\n").compactMap { line in
        let parts = line.split(whereSeparator: \.isWhitespace)
        guard let first = parts.first, parts.count >= 2, let amount = Int(parts[1]) else { return nil }
        let key = String(first.dropLast())
        return fields.contains(key) ? (key, amount) : nil
    })
}

func measureOpen(_ folder: String) throws {
    let disk = CareerDisk(directory: URL(fileURLWithPath: folder, isDirectory: true))
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
    let before = try workingSet()
    let start = ProcessInfo.processInfo.systemUptime
    let resumed = try disk.resume(id)
    let seconds = ProcessInfo.processInfo.systemUptime - start
    precondition(resumed.notice == nil)
    let after = try withExtendedLifetime(resumed.career) { try workingSet() }
    let history = resumed.career.playerHistory ?? [:]
    let active = resumed.career.currentPersonnel()
    let report: [String: Any] = [
        "year": resumed.career.year, "openSeconds": seconds,
        "rssBeforeKiB": before["VmRSS"]!, "rssAfterKiB": after["VmRSS"]!, "peakKiB": after["VmHWM"]!,
        "playerHistoryCount": history.count,
        "inactiveHistoryCount": history.keys.filter { active[$0] == nil }.count,
        "playerSeasonCount": history.values.reduce(0) { $0 + $1.count },
        "inactiveSeasonCount": history.reduce(0) { $0 + (active[$1.key] == nil ? $1.value.count : 0) },
        "filmGames": resumed.career.filmArchive?.count ?? 0,
        "playoffBooks": resumed.career.otherPlayoffBooks?.count ?? 0,
    ]
    FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]))
    FileHandle.standardOutput.write(Data([10]))
}
