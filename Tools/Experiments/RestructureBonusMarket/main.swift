import Foundation

struct Rollovers {
    var clubs = 0
    var payroll = 0
    var restructureCount = 0
    var minimumRoom = Int.max
    var seasonZeroCap = 0

    mutating func record(_ career: Career, market: LeagueMarket) {
        for club in career.clubs {
            clubs += 1
            payroll += market.committed(club)
            minimumRoom = min(minimumRoom, market.capRoom(for: club))
            if market.capRoom(for: club) == 0 { seasonZeroCap += 1 }
        }
        let news = market.transactionSeasons?[career.personnelYear] ?? []
        restructureCount += news.count { $0.summary.contains(" restructured ") }
    }
}

let seeds: [UInt64] = [63_113, 63_115, 63_117, 63_118]
var years = Array(repeating: Rollovers(), count: 5)
for seed in seeds {
    var career = Career(seed: seed)
    for index in years.indices {
        while !career.seasonEnded { try career.playWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 0..<6 { try career.resolveMarketRound(settlingWaivers: true) }
        try career.beginDraft()
        try career.rollCalendar()
        guard let market = career.market else { preconditionFailure("No market at opening after rollover") }
        years[index].record(career, market: market)
    }
    print("Completed five rollovers for seed \(seed)")
}
for (index, report) in years.enumerated() {
    print("Rollover \(index + 1): \(report.clubs) club openings; payroll \(report.payroll) total ($000); minimum room \(report.minimumRoom) ($000); exactly at cap \(report.seasonZeroCap); restructures \(report.restructureCount)")
}
let clubYears = years.reduce(0) { $0 + $1.clubs }
let payroll = years.reduce(0) { $0 + $1.payroll }
let restructures = years.reduce(0) { $0 + $1.restructureCount }
print("Total: \(clubYears) club openings; mean payroll \(Double(payroll) / Double(clubYears)) ($000); restructures \(restructures)")
