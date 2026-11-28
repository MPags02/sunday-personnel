import SwiftUI

private enum LeaderStat: String, CaseIterable {
    case passing = "Passing yards", rushing = "Rushing yards", receiving = "Receiving yards"
    case touchdowns = "Scrimmage TD", sacks = "Defensive sacks", pressures = "Pressures", takeaways = "Takeaways"
    func count(_ line: PlayerLine) -> Int {
        switch self {
        case .passing: return line.passYards
        case .rushing: return line.rushYards
        case .receiving: return line.receivingYards
        case .touchdowns: return line.rushTD + line.receivingTD
        case .sacks: return line.defensiveSacks
        case .pressures: return line.pressures
        case .takeaways: return line.takeaways
        }
    }
}

struct LeagueLeaders: View {
    let game: Career
    @State private var stat: LeaderStat = .passing
    @State private var allTime = false
    private struct Entry: Identifiable { let id: Int; let name: String; let value: Int }
    private var leaders: [Entry] {
        let roster = game.clubs.flatMap(\.players) + (game.market?.freeAgents ?? [])
        let names = Dictionary(roster.map { ($0.id,$0.name) }, uniquingKeysWith: { first,_ in first })
        var entries: [Entry] = []
        if allTime {
            var totals: [Int:Int] = [:]
            for (id, rows) in game.playerHistory ?? [:] {
                totals[id] = rows.reduce(0) { $0 + stat.count($1.line) }
            }
            // Once the current season is archived its regular-season lines are already included.
            if !game.seasonEnded {
                for (id,line) in game.statistics { totals[id, default: 0] += stat.count(line) }
            }
            for (id,value) in totals where value > 0 {
                entries.append(Entry(id: id, name: names[id] ?? game.playerHistory?[id]?.last?.name ?? "Former player", value: value))
            }
        } else {
            for (id,line) in game.statistics {
                let count = stat.count(line)
                if count > 0 { entries.append(Entry(id: id, name: names[id] ?? game.playerHistory?[id]?.last?.name ?? "Free agent", value: count)) }
            }
        }
        return Array(entries.sorted { $0.value == $1.value ? $0.id < $1.id : $0.value > $1.value }.prefix(50))
    }

    var body: some View {
        List {
            Picker("Window", selection: $allTime) {
                Text("This season").tag(false)
                Text("Career totals").tag(true)
            }.pickerStyle(.segmented)
            Picker("Statistic", selection: $stat) {
                ForEach(LeaderStat.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            let rows = leaders
            if rows.isEmpty { Text("No qualifying plays yet.").foregroundStyle(.secondary) }
            ForEach(Array(rows.enumerated()), id: \.element.id) { rank,row in
                LabeledContent("\(rank + 1). \(row.name)", value: String(row.value))
            }
        }.navigationTitle("League leaders")
    }
}
