import SwiftUI

struct ClubReportRoom: View {
    let career: Career
    let club: Int
    var body: some View {
        List {
            NavigationLink("View depth chart and player cards") {
                DepthChart(career: career, club: club, editable: club == career.userClub)
            }
            ForEach(career.clubReport(club)) { section in
                Section(section.title) {
                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in Text(line) }
                }
            }
        }.navigationTitle(career.clubs[club].name)
    }
}
