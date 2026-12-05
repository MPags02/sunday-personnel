import SwiftUI

struct ClubReportRoom: View {
    let career: Career
    let club: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let standing = Standings.table(career.schedule)[club]
        List {
            Section(ClubIdentity.all[club].colorNames) { ClubKits(club: ClubIdentity.all[club]) }
            // The club's standing and money as figures (#462), ahead of the written report.
            Section {
                let tiles = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                tiles {
                    OfficeTile(value: standing.label, label: "Record")
                    OfficeTile(value: standing.pointsFor.formatted(), label: "Points for")
                    OfficeTile(value: standing.pointsAgainst.formatted(), label: "Points against")
                }
                if let market = career.market {
                    tiles {
                        OfficeTile(value: "\(career.clubs[club].players.count)", label: "Active roster")
                        OfficeTile(value: money(market.capRoom(for: career.clubs[club])), label: "Cap room")
                        OfficeTile(value: money(market.committed(career.clubs[club], year: 1)), label: "Next year committed")
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)).listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            NavigationLink("View depth chart and player cards") {
                DepthChart(career: career, club: club, editable: club == career.userClub)
            }
            NavigationLink("Club leaders") { StatLeadersRoom(game: career, club: club, showsTeam: true) }
                .accessibilityIdentifier("club-report-leaders")
            NavigationLink("Club stats") { SeasonStatsRoom(game: career, club: club) }
                .accessibilityIdentifier("club-report-season-stats")
            if !career.history.isEmpty {
                NavigationLink("Club history") { ClubHistoryRoom(game: career, club: club) }
            }
            // The tiles above carry the roster and cap figures.
            ForEach(career.clubReport(club).filter { $0.title != "Roster and cap" }) { section in
                Section(section.title) {
                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in Text(line) }
                }
            }
        }.navigationTitle(career.clubs[club].name).navigationBarTitleDisplayMode(.inline)
    }
}
