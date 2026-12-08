import CryptoKit
import Foundation

struct Sample: Encodable {
    let openDraftSeconds: Double
    let gmTurnSeconds: [Double]
    let pickedIDs: [Int]
    let careerSHA256: String
}

let arguments = CommandLine.arguments
precondition(arguments.count == 4)
let compressed = try Data(contentsOf: URL(fileURLWithPath: arguments[1]))
let fixture = try (compressed as NSData).decompressed(using: .lzma) as Data
let disk = CareerDisk(directory: URL(fileURLWithPath: arguments[2], isDirectory: true))
var career = try disk.install(disk.previewImport(fixture))
precondition(career.market?.phase == .freeAgency)
let openStarted = DispatchTime.now().uptimeNanoseconds
try autoreleasepool { try career.beginDraft() }
let openSeconds = Double(DispatchTime.now().uptimeNanoseconds - openStarted) / 1e9
precondition(career.market?.phase == .draft && career.draft?.onClock?.owner == career.userClub)
var times: [Double] = []
while career.market?.phase == .draft {
    guard let board = career.draft,
          let pick = board.board.lazy.filter({ $0.teamID == nil }).min(by: {
              ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
          }) else { fatalError("No draft selection") }
    let start = DispatchTime.now().uptimeNanoseconds
    try autoreleasepool { try career.chooseProspect(pick.id) }
    times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
    precondition(career.market?.phase != .draft || career.draft?.cursor != board.cursor)
}
precondition(career.market?.phase == .camp && !times.isEmpty)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let data = try encoder.encode(career)
let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
let result = Sample(openDraftSeconds: openSeconds, gmTurnSeconds: times, pickedIDs: career.draft!.selected.map(\.id), careerSHA256: digest)
try encoder.encode(result).write(to: URL(fileURLWithPath: arguments[3]))
