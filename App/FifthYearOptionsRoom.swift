import SwiftUI

struct FifthYearOptionsRoom: View {
    @EnvironmentObject private var store: FrontOffice

    var body: some View {
        let options = store.career?.fifthYearOptions ?? []
        List {
            if options.isEmpty {
                Text("There are no pending options.").foregroundStyle(.secondary)
            } else {
                ForEach(options) { option in FifthYearOptionSection(option: option) }
            }
        }
        .navigationTitle("Fifth-year options")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct FifthYearOptionSection: View {
    @EnvironmentObject private var store: FrontOffice
    @State private var confirmExercise = false
    @State private var confirmDecline = false
    let option: FifthYearOption

    var body: some View {
        Section("\(option.position.rawValue) \(option.name)") {
            LabeledContent("Draft pick", value: "#\(option.draftSlot)")
            LabeledContent("Salary tier", value: option.tier.rawValue)
            LabeledContent("\(option.optionYear) option", value: money(option.salary))
            LabeledContent("Current fourth-year guarantee", value: money(option.fourthYearAlreadyGuaranteed))
            LabeledContent("Fourth-year salary guaranteed if exercised", value: money(option.fourthYearSalary))
            LabeledContent("Option-year signing room",
                           value: option.roomAfter < 0 ? "Short " + money(-option.roomAfter) : money(option.roomAfter))
            ForEach(option.seasons) { season in
                let honor = season.proBowl.map { $0 ? "Pro Bowl" : "No Pro Bowl" } ?? "Pro Bowl uncharted"
                LabeledContent(String(season.year), value: "\(season.playingTime) · \(honor)")
            }
            Text("Declining adds no guarantee. The deal ends after \(option.optionYear - 1) unless you extend it.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Exercise option") { confirmExercise = true }
                .disabled(!option.canExercise || store.busy)
                .accessibilityIdentifier("fifth-year-exercise-\(option.id)")
                .confirmationDialog("Exercise \(option.name)'s option?", isPresented: $confirmExercise, titleVisibility: .visible) {
                    Button("Guarantee \(money(option.salary)) for \(option.optionYear)") { decide(true) }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Both remaining seasons become fully guaranteed.")
                }
            Button("Decline option", role: .destructive) { confirmDecline = true }
                .disabled(store.busy)
                .confirmationDialog("Decline \(option.name)'s option?", isPresented: $confirmDecline, titleVisibility: .visible) {
                    Button("Decline option", role: .destructive) { decide(false) }
                    Button("Cancel", role: .cancel) {}
                }
        }
    }

    private func decide(_ exercise: Bool) {
        store.edit { try $0.decideFifthYearOption(for: option.id, exercise: exercise) }
    }
}
