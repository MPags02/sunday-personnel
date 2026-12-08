import SwiftUI

/// The playoff bracket and race for one conference, as the League tab shows them (#484).
struct PlayoffPictureRoom: View {
    let career: Career
    @State private var conference: Int

    init(career: Career, conference: Int) {
        self.career = career
        _conference = State(initialValue: conference)
    }

    var body: some View {
        ScrollView {
            LeaguePlayoffBoard(career: career, conference: $conference)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(PlayoffPicture(schedule: career.schedule, conference: conference).title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
