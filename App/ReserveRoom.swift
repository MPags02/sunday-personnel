import SwiftUI

struct ReserveRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    var body: some View {
        List {
            if let career = store.career, let m = career.market {
                let lists = m.reserves ?? ReserveLists()
                Section("Injured reserve") {
                    let players = lists.injured[club] ?? []
                    if players.isEmpty { Text("No players on injured reserve.").foregroundStyle(.secondary) }
                    ForEach(players) { p in
                        NavigationLink {
                            AthleteCard(athlete: p, line: career.statistics[p.id])
                        } label: {
                            LabeledContent(p.name, value: p.weeksOut > 0 ? "\(p.weeksOut) wk" : "Cleared")
                        }
                        if p.weeksOut == 0 { Button("Activate \(p.name)") { store.edit { try $0.activateReserve(p.id) } } }
                    }
                    if m.phase == .season {
                        ForEach(career.clubs[club].players.filter { $0.weeksOut >= 2 }) { p in
                            Button("Place \(p.name) on IR · \(p.weeksOut) wk") { store.edit { try $0.placeOnIR(p.id) } }
                        }
                    }
                }
                Section("Practice squad") {
                    ForEach(lists.practice[club] ?? []) { p in
                        NavigationLink("Player file · \(p.name)") { AthleteCard(athlete: p, line: career.statistics[p.id]) }
                        Button("Promote \(p.name) · \(p.position.rawValue)") { store.edit { try $0.activateReserve(p.id) } }
                    }
                    if [.season,.camp].contains(m.phase) {
                        NavigationLink("Find developmental players") {
                            List(m.freeAgents.filter { $0.age <= 25 }.sorted { $0.name < $1.name }) { p in
                                Button {
                                    store.edit { try $0.signPracticePlayer(p.id) }
                                } label: {
                                    LabeledContent(p.name, value: "\(p.position.rawValue) · Age \(p.age)")
                                }
                            }.navigationTitle("Practice signings")
                        }
                    }
                }
                Section("Waiver wire") {
                    if lists.waivers.isEmpty { Text("No pending waivers.").foregroundStyle(.secondary) }
                    ForEach(lists.waivers) { w in
                        VStack(alignment: .leading) {
                            NavigationLink("\(w.athlete.position.rawValue) · \(w.athlete.name)") {
                                AthleteCard(athlete: w.athlete, line: career.statistics[w.id])
                            }
                            Text("\(career.clubs[w.formerClub].name) · \(money(w.contract.current)) cap hit")
                            if w.formerClub != club {
                                Button(w.claims.contains(club) ? "Claim filed" : "File claim") { store.edit { try $0.claim(w.id) } }
                                    .disabled(w.claims.contains(club))
                            }
                        }
                    }
                }
            }
        }.navigationTitle("Reserve lists")
    }
}
