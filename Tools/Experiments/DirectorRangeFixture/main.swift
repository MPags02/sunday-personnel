import Foundation

struct DirectorFixture: Encodable {
    let name: String
    let range: String
    let leadingPlayers: [String: Int]
}

struct BoardProof: Encodable {
    let player: Int
    let name: String
    let variants: [DirectorFixture]
}

enum FixtureError: Error {
    case expectedSourceAndDirectory
    case missingDraftContext
    case noDistinctUnvisitedProspect
    case changedDuringImport
}

guard CommandLine.arguments.count == 3 else { throw FixtureError.expectedSourceAndDirectory }
let original = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: root) }
let sourceDisk = CareerDisk(directory: root.appendingPathComponent("reference"))
let incoming = try (Data(contentsOf: original) as NSData).decompressed(using: .lzma) as Data
let originalCareer = try sourceDisk.install(sourceDisk.previewImport(incoming))
guard let club = originalCareer.userClub, let board = originalCareer.draft?.board,
      let director = originalCareer.staffOffice?.staffs[club].firstIndex(where: { $0.role == .scouting }) else {
    throw FixtureError.missingDraftContext
}

var sharp = originalCareer, weak = originalCareer
sharp.staffOffice?.staffs[club][director].evaluation = 93
weak.staffOffice?.staffs[club][director].evaluation = 46
func estimate(_ career: Career, prospect: Prospect) -> MarketLine {
    career.marketLine(for: prospect, observer: club)
}
guard let prospect = board.first(where: { player in
    player.teamID == nil && player.visits.isEmpty && player.otherClubFiles?[club] == nil
        && player.athlete.name.unicodeScalars.allSatisfy { $0.isASCII }
        && sharp.prospectEstimate(for: player, observer: club).uncertainty
            < weak.prospectEstimate(for: player, observer: club).uncertainty
        && estimate(sharp, prospect: player).range != estimate(weak, prospect: player).range
}) else { throw FixtureError.noDistinctUnvisitedProspect }

var variants: [DirectorFixture] = []
for (name, variant) in [("director-weak", weak), ("director-sharp", sharp)] {
    let disk = CareerDisk(directory: root.appendingPathComponent(name))
    try disk.save(variant)
    let file = try disk.export(variant.id)
    let transfer = CareerDisk(directory: root.appendingPathComponent(name + "-imported"))
    let reopened = try transfer.install(transfer.previewImport(file.data))
    guard !file.fromBackup, reopened.userClub == club,
          let saved = reopened.draft?.board.first(where: { $0.id == prospect.id }), saved.visits.isEmpty,
          estimate(reopened, prospect: saved) == estimate(variant, prospect: prospect) else {
        throw FixtureError.changedDuringImport
    }
    let contents = try (file.data as NSData).compressed(using: .lzma) as Data
    try contents.write(to: output.appendingPathComponent(name + ".career.lzma"), options: .atomic)
    let available = reopened.draft?.board.filter { $0.teamID == nil } ?? []
    guard let publicLeader = available.min(by: { ($0.publicRank ?? $0.id) < ($1.publicRank ?? $1.id) }) else {
        throw FixtureError.missingDraftContext
    }
    let plan = reopened.clubs[club].plan
    let overall = available.map { player in
        (id: player.id, estimate: reopened.prospectEstimate(for: player, observer: club))
    }
    let byRole = available.map { player in
        (id: player.id, estimate: reopened.prospectEstimate(for: player, observer: club, role: player.evaluationRole(in: plan)))
    }
    func higherGrade(_ first: (id: Int, estimate: ScoutingEstimate), _ second: (id: Int, estimate: ScoutingEstimate)) -> Bool {
        if first.estimate.midpoint != second.estimate.midpoint { return first.estimate.midpoint > second.estimate.midpoint }
        return first.id < second.id
    }
    guard let staff = overall.min(by: higherGrade), let fit = byRole.min(by: higherGrade),
          let confidence = overall.min(by: { a, b in
              if a.estimate.uncertainty != b.estimate.uncertainty { return a.estimate.uncertainty < b.estimate.uncertainty }
              return higherGrade(a, b)
          }) else { throw FixtureError.missingDraftContext }
    let leaders = ["Public board": publicLeader.id, "Staff projection": staff.id,
                   "Staff confidence": confidence.id, "Board role grade": fit.id]
    variants.append(DirectorFixture(name: name, range: estimate(reopened, prospect: saved).range, leadingPlayers: leaders))
}
let proof = BoardProof(player: prospect.id, name: prospect.athlete.name, variants: variants)
let data = try JSONEncoder().encode(proof)
try data.write(to: output.appendingPathComponent("scouting-director.json"), options: .atomic)
print(String(decoding: data, as: UTF8.self))
