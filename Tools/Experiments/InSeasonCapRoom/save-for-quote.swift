import Foundation

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
var career = try Career.firstAppointment(seed: 31913)
guard let gm = career.openings.first else { throw CareerError.noVacancy }
try career.acceptJob(gm)
let encoder = PropertyListEncoder()
for week in 1...17 {
    precondition(career.week == week)
    if week == 16 || week == 17 {
        let path = destination.appendingPathComponent("week-\(week).plist")
        try encoder.encode(career).write(to: path, options: .atomic)
    }
    try career.advanceWeek()
}
