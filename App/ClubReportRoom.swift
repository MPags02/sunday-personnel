import SwiftUI

struct ClubReportRoom: View {
    let career: Career
    let club: Int
    var body: some View {
        List {
            // The club is the subject of this screen, so its name leads in the club serif (#287).
            HStack(spacing: 10) {
                ClubCrest(club: club).frame(width: 36, height: 36)
                Text(career.clubs[club].name).font(.clubName(.title2)).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            Section(ClubIdentity.all[club].colorNames) { ClubKits(club: ClubIdentity.all[club]) }
            NavigationLink("View depth chart and player cards") {
                DepthChart(career: career, club: club, editable: club == career.userClub)
            }
            if !career.history.isEmpty {
                NavigationLink("Club history") { ClubHistoryRoom(game: career, club: club) }
            }
            ForEach(career.clubReport(club)) { section in
                Section(section.title) {
                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in Text(line) }
                }
            }
        }.roomTitle(career.clubs[club].name)
    }
}
