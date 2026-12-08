import Foundation

struct Receipt: Encodable {
    let fullNanoseconds, visibleNanoseconds: [UInt64]
    let fullCount, visibleCount, annotatedCount: Int
}

let arguments = CommandLine.arguments
precondition(arguments.count == 5)
let directory = URL(fileURLWithPath: arguments[1], isDirectory: true)
let id = UUID(uuidString: arguments[2])!
let disk = CareerDisk(directory: directory)
let opened = try disk.resume(id)
precondition(opened.notice == nil)
let career = opened.career
guard let market = career.market else { preconditionFailure("Fixture has no market") }
let raw = market.briefingNews
let full = career.briefingWire
let latest = Array(full.suffix(16))
precondition(raw.count == full.count && full.count >= 16)
let annotated = zip(raw, full).filter { $0.0 != $0.1 }.count
precondition(annotated > 0)

func visibleBriefing() -> [String] {
#if BRIEFING_LIMIT
    career.briefingWire(limit: 16)
#else
    Array(career.briefingWire.suffix(16))
#endif
}

func time(_ render: () -> [String], expected: [String]) -> UInt64 {
    let started = DispatchTime.now().uptimeNanoseconds
    let rendered = autoreleasepool(invoking: render)
    let elapsed = DispatchTime.now().uptimeNanoseconds - started
    precondition(rendered == expected && elapsed > 0)
    return elapsed
}

precondition(visibleBriefing() == latest)
var fullTimes: [UInt64] = []
var visibleTimes: [UInt64] = []
for repeatIndex in 0..<12 {
    if repeatIndex.isMultiple(of: 2) {
        fullTimes.append(time({ career.briefingWire }, expected: full))
        visibleTimes.append(time(visibleBriefing, expected: latest))
    } else {
        visibleTimes.append(time(visibleBriefing, expected: latest))
        fullTimes.append(time({ career.briefingWire }, expected: full))
    }
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
try encoder.encode(full).write(to: URL(fileURLWithPath: arguments[3]))
let receipt = Receipt(fullNanoseconds: fullTimes, visibleNanoseconds: visibleTimes,
                      fullCount: full.count, visibleCount: latest.count, annotatedCount: annotated)
try encoder.encode(receipt).write(to: URL(fileURLWithPath: arguments[4]))
