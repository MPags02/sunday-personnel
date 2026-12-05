import SwiftUI

struct PlayoffPictureRoom: View {
    let career: Career
    @State private var conference: Int

    init(career: Career, conference: Int) {
        self.career = career
        _conference = State(initialValue: conference)
    }

    var body: some View {
        let field = PlayoffPicture(schedule: career.schedule, conference: conference)
        List {
            Picker("Conference", selection: $conference) {
                Text("Continental").tag(0)
                Text("Federation").tag(1)
            }.pickerStyle(.segmented)
            if let cut = field.cutLine(name: { career.clubs[$0].name }) { Text(cut).font(.subheadline) }
            if !field.hasResults { Text("The race opens after the first regular-season results.") }
            ForEach(field.hasResults ? [0, 1, 2] : [], id: \.self) { group in
                let range = [0..<4, 4..<7, 7..<16][group]
                Section(["Division leaders", "Wild cards", "Outside the field"][group]) {
                    ForEach(Array(field.order[range]), id: \.self) { club in
                        DisclosureGroup {
                            if let tie = field.tieNote(for: club, name: { career.clubs[$0].name }) {
                                Text(tie).font(.caption)
                            }
                            NavigationLink("Club report") { ClubReportRoom(career: career, club: club) }
                        } label: {
                            VStack(alignment: .leading) {
                                LabeledContent(career.clubs[club].name, value: field.record(for: club))
                                Text(field.status(for: club, entering: career.week, name: { career.clubs[$0].name }))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }.navigationTitle(field.title).navigationBarTitleDisplayMode(.inline)
    }
}
