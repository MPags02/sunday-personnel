import SwiftUI

struct ClubReportRoom: View {
    let career: Career
    let club: Int
    var body: some View {
        List {
            Section(ClubIdentity.all[club].colorNames) { ClubKits(club: ClubIdentity.all[club]) }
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
            ForEach(career.clubReport(club)) { section in
                Section(section.title) {
                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in Text(line) }
                }
            }
        }.navigationTitle(career.clubs[club].name).navigationBarTitleDisplayMode(.inline)
    }
}
