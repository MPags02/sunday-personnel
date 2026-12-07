import SwiftUI

/// Custom league rules for a new career (#279). Standard rules build the league every career has had.
struct CustomLeagueSetup: View {
    @EnvironmentObject var store: FrontOffice
    @State private var rules = LeagueRules.standard
    @State private var settings = CareerSettings()
    @State private var choosingSettings = false

    var body: some View {
        Form {
            // The explanations sit in rows, not footers: footer gray falls just short of the contrast audit in Light.
            Section {
                Stepper(value: $rules.salaryCap, in: LeagueRules.capRange, step: LeagueRules.capStep) {
                    ruleValue("Salary cap", value: rules.capLabel)
                }
                .accessibilityValue(rules.capLabel)
                .accessibilityIdentifier("custom-cap")
                Text("Each club's cap for the whole career. It never grows. Contracts and the market are priced against it.").font(.footnote)
            }
            Section {
                Stepper(value: $rules.activeRoster, in: LeagueRules.activeRosterRange) {
                    ruleValue("Active roster", value: "\(rules.activeRoster) players")
                }
                .accessibilityValue("\(rules.activeRoster) players")
                .accessibilityIdentifier("custom-roster")
                Text("Every club cuts to this many players before opening week. The offseason limit stays at 90 and practice squads keep 12.").font(.footnote)
            }
            Section {
                Stepper(value: $rules.regularSeasonGames, in: LeagueRules.scheduleRange) {
                    ruleValue("Regular-season games", value: "\(rules.regularSeasonGames) per club")
                }
                .accessibilityValue("\(rules.regularSeasonGames) per club")
                .accessibilityIdentifier("custom-schedule")
                Text(rules.regularSeasonGames == LeagueRules.standardGameCount
                     ? "The standard schedule includes a bye for each club."
                     : "Each club plays once per week until the playoffs.").font(.footnote)
            }
            Section {
                Text(rules.summary).font(.headline)
                if !rules.isStandard {
                    Text("Custom leagues are marked on the career shelf and are never used for balance studies.")
                        .font(.footnote)
                    Button("Reset to standard rules") { rules = .standard }
                        .frame(minHeight: 44)
                }
            }
        }
        .navigationTitle("Custom league")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Difficulty and Sandbox sit behind a toolbar button so the rules and the start button share one screen.
            ToolbarItem(placement: .topBarTrailing) {
                Button { choosingSettings = true } label: {
                    Label("General manager settings", systemImage: "person.crop.circle.badge.checkmark")
                }
                .accessibilityValue(settings.label)
                .accessibilityIdentifier("custom-league-settings")
            }
        }
        .sheet(isPresented: $choosingSettings) {
            NavigationStack {
                Form { CareerSettingsFields(settings: $settings) }
                    .navigationTitle("General manager")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { choosingSettings = false } } }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { store.newCareer(settings: settings, rules: rules) } label: {
                Text(rules.isStandard ? "Start a standard career" : "Start custom league").fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal).padding(.vertical, 6).background(.bar)
            .accessibilityIdentifier("start-custom-league")
        }
    }

    private func ruleValue(_ title: LocalizedStringKey, value: String) -> some View {
        LabeledContent {
            Text(value).foregroundStyle(.primary)
        } label: {
            Text(title).foregroundStyle(.primary)
        }
    }
}

/// The league editor's front door. Editing is a separate mode: it shows true ratings for everyone, so the screen says so first.
struct LeagueEditorRoom: View {
    @EnvironmentObject var store: FrontOffice

    var body: some View {
        List {
            if let career = store.career {
                Section {
                    Label {
                        Text("The editor shows every player's true ratings and hidden ceiling, and changes the league directly. Your first saved change marks this career as edited for good.")
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .font(.subheadline)
                    LabeledContent("Status") { Text(career.isEdited ? "Edited" : "Not edited").accessibilityIdentifier("editor-status") }
                    LabeledContent("League rules", value: career.leagueRules.isStandard ? "Standard" : "Custom")
                }
                Section("Edit") {
                    NavigationLink { EditorPlayerList() } label: { Label("Players", systemImage: "person.3") }
                        .accessibilityIdentifier("editor-players")
                    NavigationLink { EditorStaffList() } label: { Label("Staff", systemImage: "person.crop.rectangle.stack") }
                    NavigationLink { EditorClubList() } label: { Label("Clubs", systemImage: "shield") }
                }
                if let log = career.editorLog, !log.entries.isEmpty {
                    Section("Recent changes · \(log.total) in all") {
                        ForEach(Array(log.entries.suffix(30).reversed())) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.summary)
                                Text("\(String(entry.year)) · \(entry.period)").font(.footnote).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
        .navigationTitle("League editor")
    }
}

private struct EditorPlayerList: View {
    @EnvironmentObject var store: FrontOffice
    @State private var query = ""
    @State private var position: Position?

    var body: some View {
        let rows = store.career?.editorPlayers() ?? []
        let matching = rows.filter { row in
            (position == nil || row.athlete.position == position)
                && (query.isEmpty || row.athlete.name.localizedCaseInsensitiveContains(query) || row.place.localizedCaseInsensitiveContains(query))
        }
        List {
            Section {
                Picker("Position", selection: $position) {
                    Text("All positions").tag(Position?.none)
                    ForEach(Position.allCases) { Text($0.rawValue).tag(Position?.some($0)) }
                }
            }
            if matching.isEmpty {
                ContentUnavailableView.search(text: query)
            }
            ForEach(matching.prefix(300)) { row in
                NavigationLink { PlayerEditorForm(playerID: row.id) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.athlete.name).font(.body.weight(.semibold))
                            Text("\(row.athlete.position.rawValue) · age \(row.athlete.age) · \(row.place)")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        RatingChip(range: String(row.athlete.grade)).accessibilityLabel("True overall \(row.athlete.grade)")
                    }
                    .frame(minHeight: 44)
                }
            }
            if matching.count > 300 {
                Text("Showing 300 of \(matching.count). Search by name or club to narrow the list.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .searchable(text: $query, prompt: "Name, club or list")
        .navigationTitle("Edit players")
    }
}

private struct PlayerEditorForm: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let playerID: Int
    @State private var draft: PlayerEdit?
    @State private var original: PlayerEdit?

    var body: some View {
        let row = store.career?.editorPlayers().first { $0.id == playerID }
        Form {
            if let row, let binding = Binding($draft) {
                let fields = PlayerEdit.fields(at: row.athlete.position)
                Section {
                    TextField("Name", text: binding.name).autocorrectionDisabled().frame(minHeight: 44)
                    Stepper(value: binding.age, in: PlayerEdit.ageRange) {
                        LabeledContent("Age", value: String(binding.wrappedValue.age))
                    }
                    LabeledContent("Position", value: row.athlete.position.rawValue)
                    LabeledContent("Now with", value: row.place)
                    LabeledContent("True overall") {
                        RatingChip(range: String(binding.wrappedValue.overall(at: row.athlete.position)))
                    }
                } header: { Text("Player") }
                Section {
                    ForEach(fields) { field in
                        RatingEditorRow(title: field.label, value: binding.skills[dynamicMember: field.key])
                    }
                } header: { Text("True ratings") }
                Section {
                    ForEach(fields) { field in
                        RatingEditorRow(title: field.label, value: binding.ceiling[dynamicMember: field.key],
                                        floor: binding.wrappedValue.skills[keyPath: field.key])
                    }
                } header: {
                    Text("Hidden ceiling")
                } footer: {
                    Text("The most each rating can grow to. A ceiling never sits below the current rating.")
                }
            }
        }
        .navigationTitle(row?.athlete.name ?? "Player")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    guard let draft else { return }
                    store.edit { try $0.applyPlayerEdit(playerID, draft) }
                    dismiss()
                }
                .disabled(draft == nil || draft == original)
                .accessibilityIdentifier("editor-save")
            }
        }
        .onAppear {
            guard draft == nil else { return }
            draft = store.career?.playerEdit(for: playerID)
            original = draft
        }
    }
}

/// One rating with a stepper for single points and the number in large type, so it reads at accessibility sizes.
private struct RatingEditorRow: View {
    let title: String
    @Binding var value: Double
    var floor: Double = PlayerEdit.ratingRange.lowerBound

    var body: some View {
        let range = max(PlayerEdit.ratingRange.lowerBound, floor.rounded())...PlayerEdit.ratingRange.upperBound
        Stepper(value: Binding(get: { max(value, range.lowerBound) }, set: { value = $0 }), in: range, step: 1) {
            LabeledContent(title, value: String(Int(max(value, range.lowerBound).rounded())))
                .monospacedDigit()
        }
        .frame(minHeight: 44)
        .accessibilityValue(String(Int(max(value, range.lowerBound).rounded())))
    }
}

private struct EditorStaffList: View {
    @EnvironmentObject var store: FrontOffice
    @State private var query = ""

    var body: some View {
        let rows = store.career?.editorStaff() ?? []
        let matching = rows.filter {
            query.isEmpty || $0.member.name.localizedCaseInsensitiveContains(query) || $0.place.localizedCaseInsensitiveContains(query)
                || $0.member.role.rawValue.localizedCaseInsensitiveContains(query)
        }
        List {
            if matching.isEmpty { ContentUnavailableView.search(text: query) }
            ForEach(matching, id: \.member.id) { row in
                NavigationLink { StaffEditorForm(staffID: row.member.id) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.member.name).font(.body.weight(.semibold))
                        Text("\(row.member.role.rawValue) · \(row.place)").font(.footnote).foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44, alignment: .leading)
                }
            }
        }
        .searchable(text: $query, prompt: "Name, club or role")
        .navigationTitle("Edit staff")
    }
}

private struct StaffEditorForm: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let staffID: Int
    @State private var draft: StaffEdit?
    @State private var original: StaffEdit?

    var body: some View {
        Form {
            if let binding = Binding($draft) {
                Section("Coach") {
                    TextField("Name", text: binding.name).autocorrectionDisabled().frame(minHeight: 44)
                }
                Section("Ratings") {
                    staffRating("Teaching", binding.teaching)
                    staffRating("Adaptation", binding.adaptation)
                    staffRating("Evaluation", binding.evaluation)
                }
                Section("System and specialty") {
                    Picker("Offense", selection: binding.attack) {
                        ForEach(Attack.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Defense", selection: binding.defense) {
                        ForEach(Coverage.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Specialty", selection: binding.specialty) {
                        ForEach(Position.allCases) { Text($0.rawValue).tag($0) }
                    }
                }
            }
        }
        .navigationTitle(draft?.name ?? "Staff")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    guard let draft else { return }
                    store.edit { try $0.applyStaffEdit(staffID, draft) }
                    dismiss()
                }
                .disabled(draft == nil || draft == original)
            }
        }
        .onAppear {
            guard draft == nil else { return }
            draft = store.career?.staffEdit(for: staffID)
            original = draft
        }
    }

    private func staffRating(_ title: String, _ value: Binding<Int>) -> some View {
        Stepper(value: value, in: StaffEdit.ratingRange) {
            LabeledContent(title, value: String(value.wrappedValue)).monospacedDigit()
        }
        .frame(minHeight: 44)
        .accessibilityValue(String(value.wrappedValue))
    }
}

private struct EditorClubList: View {
    @EnvironmentObject var store: FrontOffice

    var body: some View {
        List {
            if let career = store.career {
                ForEach(career.clubs) { club in
                    NavigationLink { ClubEditorForm(clubID: club.id) } label: {
                        HStack(spacing: 12) {
                            ClubCrest(club: club.id).frame(width: 32, height: 32).accessibilityHidden(true)
                            Text(club.name)
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
        }
        .navigationTitle("Edit clubs")
    }
}

private struct ClubEditorForm: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let clubID: Int
    @State private var name = ""
    @State private var original = ""

    var body: some View {
        Form {
            Section {
                TextField("Club name", text: $name).frame(minHeight: 44)
            } header: {
                Text("Name")
            } footer: {
                Text("Past seasons keep the name the club had then.")
            }
        }
        .navigationTitle(original.isEmpty ? "Club" : original)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    let chosen = name
                    store.edit { try $0.renameClub(clubID, to: chosen) }
                    dismiss()
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || name == original)
            }
        }
        .onAppear {
            guard original.isEmpty, let career = store.career else { return }
            original = career.clubs[clubID].name
            name = original
        }
    }
}
