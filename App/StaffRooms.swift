import SwiftUI

// The coaching staff screens (#483): one table of the staff, a file for each coach, a candidate table for
// replacing him and an appointment screen that shows what changes. Hiring rules and salaries are the engine's.

/// A coach's three ratings. Each says in plain words what it does in a given job, or nothing when the job
/// does not use it, so a number is never shown without its meaning.
enum CoachRating: String, CaseIterable, Identifiable {
    case teaching = "Teaching", adaptability = "Adaptability", evaluation = "Evaluation"

    var id: Self { self }

    var short: String {
        switch self {
        case .teaching: return "Tch"
        case .adaptability: return "Adp"
        case .evaluation: return "Evl"
        }
    }

    /// The rating in general, for the key under the staff table.
    var meaning: String {
        switch self {
        case .teaching: return "Players improve faster, learn a new scheme sooner and make fewer mistakes."
        case .adaptability: return "Better adjustments and decisions during a game."
        case .evaluation: return "More accurate scouting, sharper fourth-down calls, and injured players back sooner."
        }
    }

    func value(_ coach: StaffMember) -> Int {
        switch self {
        case .teaching: return coach.teaching
        case .adaptability: return coach.adaptation
        case .evaluation: return coach.evaluation
        }
    }

    /// What the rating does in this job. Nil when the job does not use it.
    func effect(as role: StaffRole, callsPlays: Bool) -> String? {
        switch (self, role) {
        case (.teaching, .head):
            // The head coach's Teaching is his club's ball security and discipline whoever calls the plays (#489).
            return callsPlays ? "Fewer fumbles and pre-snap flags, sturdier pass protection, a new offense learned sooner"
                : "Fewer fumbles and pre-snap flags"
        case (.teaching, .offense):
            return callsPlays ? "Sturdier pass protection plans, and the offense learns a new scheme sooner" : nil
        case (.adaptability, .head):
            // The head coach manages the clock whoever calls the plays (#489).
            return callsPlays ? "Better play-call adjustments and fewer wasted timeouts" : "Fewer wasted timeouts"
        case (.evaluation, .head): return "Better fourth-down and two-point decisions"
        case (.adaptability, .offense):
            return callsPlays ? "Better play-call adjustments during a game" : nil
        case (.teaching, .defense): return "The defense learns a new scheme sooner"
        case (.adaptability, .defense): return "More blitzes, stunts and package changes"
        case (.teaching, .special): return "Better kick, coverage and return technique"
        case (.adaptability, .special): return "A sharper weekly special teams plan"
        case (.teaching, .development): return "Players improve faster"
        case (.evaluation, .scouting): return "More accurate ratings on prospects and other clubs' players"
        case (.evaluation, .medical): return "Injured players return sooner"
        default: return nil
        }
    }
}

private extension StaffRole {
    var abbreviation: String {
        switch self {
        case .head: return "HC"
        case .offense: return "OC"
        case .defense: return "DC"
        case .special: return "ST"
        case .development: return "Dev"
        case .scouting: return "Scout"
        case .medical: return "Med"
        }
    }
}

private extension StaffMember {
    var winLoss: String { games == 0 ? "No games" : "\(wins)-\(games - wins)" }

    var playoffLine: String {
        guard let record = playoffRecord, record.wins + record.losses > 0 else { return "0-0" }
        return "\(record.wins)-\(record.losses)"
    }

    /// The scheme a coach brings to a job, when the job has one.
    func scheme(as role: StaffRole) -> String? {
        switch role {
        case .head: return callsOffense ? attack.rawValue : nil
        case .offense: return attack.rawValue
        case .defense: return defense.rawValue
        default: return nil
        }
    }
}

private extension Career {
    /// Whether this coach would call the offense in this job at this club.
    func callsPlays(_ coach: StaffMember, as role: StaffRole, at club: Int) -> Bool {
        switch role {
        case .head: return coach.callsOffense
        case .offense: return staffMember(.head, club: club)?.callsOffense != true
        default: return false
        }
    }

    /// His place among the league's coaches in the same job, 1 being the best.
    func leagueRank(of rating: CoachRating, for coach: StaffMember) -> (place: Int, of: Int)? {
        guard let office = staffOffice else { return nil }
        let peers = office.staffs.compactMap { staff in staff.first { $0.role == coach.role } }
        guard peers.count > 1 else { return nil }
        let better = peers.filter { rating.value($0) > rating.value(coach) }.count
        return (better + 1, peers.count)
    }
}

private func share(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

private func ordinal(_ n: Int) -> String {
    let tens = n % 100
    if (11...13).contains(tens) { return "\(n)th" }
    switch n % 10 {
    case 1: return "\(n)st"
    case 2: return "\(n)nd"
    case 3: return "\(n)rd"
    default: return "\(n)th"
    }
}

private func sentence(_ text: String) -> String { text.prefix(1).uppercased() + String(text.dropFirst()) }

private func signedMoney(_ thousands: Int) -> String {
    thousands == 0 ? "No change" : (thousands > 0 ? "+" : "-") + money(abs(thousands))
}

/// A coach rating as a chip in its tier's color. A rating his job does not use is faded.
private struct CoachRatingChip: View {
    let value: Int
    var matters = true

    var body: some View {
        let tier = RatingTier(overall: value)
        Text(verbatim: String(value))
            .font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1)
            .foregroundStyle(tier.ink)
            .frame(width: 32, height: 26)
            .background(tier.fill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .opacity(matters ? 1 : 0.6)
    }
}

/// A thin bar from 0 to 1, with an optional tick for the league average.
private struct ShareBar: View {
    let value: Double
    var average: Double? = nil
    var tint: Color = Color("PitchAccent")

    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(uiColor: .tertiarySystemFill))
                Capsule().fill(tint).frame(width: max(4, box.size.width * min(1, max(0, value))))
                if let average {
                    Rectangle().fill(Color.primary).frame(width: 2, height: 12)
                        .offset(x: box.size.width * min(1, max(0, average)) - 1)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

/// The column heads over a coach table. The clear box at the end stands where a row shows its chevron.
private struct StaffTableHeader: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    var chevron = true

    var body: some View {
        if !typeSize.isAccessibilitySize {
            HStack(spacing: 4) {
                Text(verbatim: title).frame(maxWidth: .infinity, alignment: .leading)
                ForEach(CoachRating.allCases) { rating in
                    Text(verbatim: rating.short).frame(width: 32)
                }
                Text(verbatim: "Pay").frame(width: 62, alignment: .trailing)
                if chevron { Color.clear.frame(width: 16, height: 1) }
            }
            .font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
            .accessibilityHidden(true)
        }
    }
}

/// One coach as a table row: face, name and a short line, his three ratings, and pay.
private struct StaffTableRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let career: Career
    let club: Int
    let coach: StaffMember
    /// The job his ratings are read for, which for a candidate is the job on offer.
    let role: StaffRole
    let detail: String
    let pay: Int
    var payNote: String? = nil
    var overBudget = false

    var body: some View {
        let calls = career.callsPlays(coach, as: role, at: club)
        let chips = HStack(spacing: 4) {
            ForEach(CoachRating.allCases) { rating in
                CoachRatingChip(value: rating.value(coach), matters: rating.effect(as: role, callsPlays: calls) != nil)
            }
        }
        let title = HStack(spacing: 8) {
            CoachHeadshot(coach: coach, career: career, affiliation: career.clubs[club].name, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: coach.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text(verbatim: detail).font(.caption).foregroundStyle(Color.secondary)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        let figures = VStack(alignment: .trailing, spacing: 2) {
            Text(verbatim: money(pay)).font(.footnote.weight(.semibold)).foregroundStyle(Color.primary)
            if let payNote {
                Text(verbatim: payNote).font(.caption2).foregroundStyle(overBudget ? Palette.alert : Color.secondary)
            }
        }
        .monospacedDigit()
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    title
                    HStack { chips; Spacer(); figures }
                }
            } else {
                HStack(spacing: 4) {
                    title.frame(maxWidth: .infinity, alignment: .leading)
                    chips
                    figures.frame(width: 62, alignment: .trailing)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(coach.name), \(detail)"))
        .accessibilityValue(Text(verbatim: "Teaching \(coach.teaching), adaptability \(coach.adaptation), "
            + "evaluation \(coach.evaluation), \(money(pay)) a year" + (payNote.map { ", \($0)" } ?? "")))
    }
}

/// The head coach and the two coordinators as the staff table shows them, for the Office's Club cards (#529):
/// face, name, the scheme he runs and his three ratings. A save from before the staff office names the head coach.
struct ClubStaffCard: View {
    let career: Career
    let club: Int

    var body: some View {
        let plan = career.clubs[club].plan
        let jobs = [StaffRole.head, .offense, .defense].compactMap { role in
            career.staffMember(role, club: club).map { (role: role, coach: $0) }
        }
        VStack(alignment: .leading, spacing: 10) {
            if jobs.isEmpty {
                SheetFact(label: "Head coach", value: career.offices[club].coach)
                SheetFact(label: "Attack", value: plan.offense.rawValue)
                SheetFact(label: "Coverage", value: plan.defense.rawValue)
            } else {
                StaffTableHeader(title: "Coach", chevron: false)
                ForEach(jobs, id: \.coach.id) { job in
                    StaffTableRow(career: career, club: club, coach: job.coach, role: job.role,
                                  detail: line(job.coach, as: job.role, plan: plan), pay: job.coach.salary)
                    .accessibilityIdentifier("club-staff-\(job.coach.id)")
                }
            }
        }
    }

    private func line(_ coach: StaffMember, as role: StaffRole, plan: StaffPlan) -> String {
        switch role {
        case .head: return "HC · " + (coach.callsOffense ? "Calls the plays" : "Coordinator calls the plays")
        case .offense: return "OC · " + plan.offense.rawValue
        case .defense: return "DC · " + plan.defense.rawValue
        default: return role.abbreviation
        }
    }
}

/// The pinned action at the foot of a staff screen. Off, it stays readable and the line above says why.
private struct StaffActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(enabled ? Color(uiColor: .systemBackground) : Color.primary)
            .background(enabled ? Color("PitchAccent") : Color(uiColor: .systemGray5), in: shape)
            .overlay { if !enabled { shape.strokeBorder(Color.secondary, lineWidth: 1) } }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private enum StaffTab: String, CaseIterable, Identifiable {
    case staff = "Staff", schemes = "Schemes", moves = "Moves"
    var id: Self { self }
}

struct StaffRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var tab = StaffTab.staff

    var body: some View {
        List {
            if let career = store.career, let office = career.staffOffice {
                Section {
                    StaffBudgetCard(payroll: office.staffs[club].reduce(0) { $0 + $1.salary }, budget: office.budgets[club],
                                    coaches: office.staffs[club].count)
                    Picker("Staff view", selection: $tab) {
                        ForEach(StaffTab.allCases) { Text(verbatim: $0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("staff-view")
                }
                switch tab {
                case .staff: staffTable(career, office)
                case .schemes: StaffSchemes(career: career, office: office, club: club)
                case .moves: StaffMoves(career: career, office: office)
                }
            } else {
                ContentUnavailableView("No staff on file", systemImage: "person.2",
                                       description: Text("This career has no coaching staff records."))
            }
        }
        .navigationTitle("Staff").navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func staffTable(_ career: Career, _ office: StaffOffice) -> some View {
        Section {
            StaffTableHeader(title: "Coach")
            ForEach(office.staffs[club]) { member in
                if let job = career.actingCoordinatorJobs.first(where: { $0.interim == member.id }) {
                    CoordinatorOpeningLink(game: career, job: job)
                } else {
                    NavigationLink {
                        CoachFile(club: club, role: member.role)
                    } label: {
                        StaffTableRow(career: career, club: club, coach: member, role: member.role,
                                      detail: "\(member.role.abbreviation) · \(member.winLoss)", pay: member.salary)
                    }
                    .accessibilityIdentifier("staff-member-\(member.id)")
                }
            }
        } footer: {
            RatingKey()
        }
        let former = office.candidates.filter { office.returningRole(for: $0, at: club) != nil }
        if !former.isEmpty {
            Section("Former coordinators") {
                ForEach(former) { person in
                    if let role = office.returningRole(for: person, at: club) {
                        NavigationLink {
                            StaffHireReview(person: person, route: .available(person.id, as: role))
                        } label: {
                            StaffTableRow(career: career, club: club, coach: person, role: role,
                                          detail: "Was our \(role.abbreviation)", pay: person.salary(as: role))
                        }
                        .accessibilityIdentifier("returning-coordinator-\(person.id)")
                    }
                }
            }
            .accessibilityIdentifier("former-coordinators")
        }
    }
}

/// What the three numbers mean, in a few plain words under the table.
private struct RatingKey: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(CoachRating.allCases) { rating in
                Text(verbatim: "\(rating.short): \(rating.rawValue). \(rating.meaning)")
            }
            Text(verbatim: "A faded number matters little in that coach's job.")
        }
        .font(.footnote)
        .padding(.top, 4)
        .accessibilityIdentifier("staff-rating-key")
    }
}

private struct StaffBudgetCard: View {
    let payroll, budget, coaches: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Coaching staff").font(.system(.title2, design: .serif).bold())
                    Text(verbatim: "\(coaches) coaches").font(.footnote).foregroundStyle(Color.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(verbatim: money(budget - payroll)).font(.system(.title2, design: .serif).bold()).monospacedDigit()
                        .foregroundStyle(budget < payroll ? Palette.alert : Color.primary)
                    Text(verbatim: "Budget room").font(.footnote).foregroundStyle(Color.secondary)
                }
            }
            ShareBar(value: budget > 0 ? Double(payroll) / Double(budget) : 0)
            HStack {
                Text(verbatim: "Payroll \(money(payroll))")
                Spacer()
                Text(verbatim: "Owner's budget \(money(budget))")
            }
            .font(.footnote).monospacedDigit().foregroundStyle(Color.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("staff-budget-room")
    }
}

/// One line of a scheme's tendencies: a name, a bar with the league average marked, and the figure.
private struct TendencyRow: View {
    let name: String
    let value: Double
    var average: Double? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: name).font(.footnote).foregroundStyle(Color.secondary)
                .frame(width: 108, alignment: .leading)
            ShareBar(value: value, average: average)
            Text(verbatim: share(value)).font(.footnote.weight(.semibold)).monospacedDigit()
                .frame(width: 44, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: share(value) + (average.map { ", league average \(share($0))" } ?? "")))
    }
}

/// How well the players know a scheme, with the weeks left when it is still going in.
private struct FamiliarityRow: View {
    let familiarity: Double
    let weeks: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: "Players know it").font(.footnote).foregroundStyle(Color.secondary)
                Spacer()
                Text(verbatim: familiarity >= 1 ? "100%" : "\(share(familiarity)), about \(weeks) \(weeks == 1 ? "week" : "weeks") left")
                    .font(.footnote.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(familiarity >= 1 ? Color.primary : Palette.alert)
            }
            ShareBar(value: familiarity, tint: familiarity >= 1 ? Color("PitchAccent") : Palette.alert)
        }
        .accessibilityElement(children: .combine)
    }
}

private func installWeeks(from familiarity: Double, step: Double) -> Int {
    familiarity >= 1 ? 0 : max(1, Int(ceil((1 - familiarity) / max(0.01, step) - 1e-9)))
}

/// The offense learns a new scheme at the same pace under any caller.
private let offensiveInstallStep = 0.07

private struct StaffSchemes: View {
    let career: Career
    let office: StaffOffice
    let club: Int

    var body: some View {
        let plan = career.clubs[club].plan
        if let caller = office.offensiveCaller(at: club) {
            Section("Offense") {
                schemeHead(plan.offense.rawValue, caller: caller,
                           job: caller.role == .head ? "Head coach calls plays" : "Coordinator calls plays")
                FamiliarityRow(familiarity: plan.offensiveFamiliarity ?? 1,
                               weeks: installWeeks(from: plan.offensiveFamiliarity ?? 1, step: offensiveInstallStep))
                TendencyRow(name: "Pass rate", value: plan.offense.passRate,
                            average: league { $0.offense.passRate })
                TendencyRow(name: "Extra protection", value: plan.baseProtectionShare,
                            average: league { $0.baseProtectionShare })
            }
        }
        if let coordinator = career.staffMember(.defense, club: club) {
            Section {
                schemeHead(plan.defense.rawValue, caller: coordinator, job: "Coordinator calls plays")
                FamiliarityRow(familiarity: plan.defensiveFamiliarity ?? 1,
                               weeks: installWeeks(from: plan.defensiveFamiliarity ?? 1, step: coordinator.defensiveInstallStep))
                TendencyRow(name: "Blitz rate", value: plan.baseBlitzRate,
                            average: league { $0.baseBlitzRate })
                TendencyRow(name: "Nickel rate", value: plan.baseNickelRate,
                            average: league { $0.baseNickelRate })
                TendencyRow(name: "Man coverage", value: CoverageCall.manShare(scheme: plan.defense, fiveRushers: false),
                            average: league { CoverageCall.manShare(scheme: $0.defense, fiveRushers: false) })
            } header: {
                Text("Defense")
            } footer: {
                Text("The dark tick is the league average. A scheme comes with its play caller.")
            }
        }
    }

    private func league(_ figure: (StaffPlan) -> Double) -> Double {
        let plans = career.clubs.map(\.plan)
        return plans.isEmpty ? 0 : plans.map(figure).reduce(0, +) / Double(plans.count)
    }

    private func schemeHead(_ scheme: String, caller: StaffMember, job: String) -> some View {
        NavigationLink {
            CoachFile(club: club, role: caller.role)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: scheme).font(.system(.title3, design: .serif).bold()).foregroundStyle(Color.primary)
                    Text(verbatim: "\(caller.name) · \(job)").font(.caption).foregroundStyle(Color.secondary)
                }
                Spacer(minLength: 4)
                CoachHeadshot(coach: caller, career: career, affiliation: career.clubs[club].name, height: 36)
            }
        }
    }
}

/// League coaching changes, newest first, as a table: year, coach, job and club.
private struct StaffMoves: View {
    let career: Career
    let office: StaffOffice

    var body: some View {
        let moves = Array((office.appointments ?? []).reversed().prefix(60).enumerated())
        Section {
            if moves.isEmpty {
                Text("No coaching changes yet.").foregroundStyle(Color.secondary)
            } else {
                HStack(spacing: 8) {
                    Text(verbatim: "Year").frame(width: 44, alignment: .leading)
                    Text(verbatim: "Coach").frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: "Job").frame(width: 44, alignment: .leading)
                }
                .font(.caption.weight(.semibold)).foregroundStyle(Color.secondary).accessibilityHidden(true)
                ForEach(moves, id: \.offset) { _, move in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: String(move.year)).font(.footnote).monospacedDigit().foregroundStyle(Color.secondary)
                            .frame(width: 44, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: move.name).font(.subheadline.weight(.semibold))
                            Text(verbatim: line(move)).font(.caption)
                                .foregroundStyle(move.club == career.userClub ? Color("PitchAccent") : Color.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: (move.acting == true ? "Act " : "") + move.role.abbreviation).font(.footnote.weight(.semibold))
                            .frame(width: 44, alignment: .leading)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(String(move.year)), \(move.name), \(move.jobTitle), \(line(move))"))
                }
            }
        } header: {
            Text("Coaching changes")
        }
    }

    private func line(_ move: CoachAppointment) -> String {
        let club = career.clubs[move.club].name
        if let source = move.previousClub, source != move.club { return "\(club), from \(career.clubs[source].name)" }
        return club
    }
}

struct CoordinatorOpeningLink: View {
    let game: Career
    let job: ActingCoordinator
    var body: some View {
        NavigationLink {
            StaffSearch(club: job.club, role: job.role)
        } label: {
            VStack(alignment: .leading) {
                Text("\(job.abbreviation) opening").font(.headline)
                Text(job.departure(in: game)).foregroundStyle(.secondary)
            }
        }
    }
}

/// One rating in a coach's file: the number, its bar, his league rank in the job, and what it does there.
private struct CoachRatingRow: View {
    let rating: CoachRating
    let value: Int
    let effect: String?
    let rank: (place: Int, of: Int)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CoachRatingChip(value: value, matters: effect != nil)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(verbatim: rating.rawValue).font(.subheadline.weight(.semibold))
                    Spacer()
                    if let rank {
                        Text(verbatim: "\(ordinal(rank.place)) of \(rank.of)").font(.footnote).monospacedDigit()
                            .foregroundStyle(Color.secondary)
                    }
                }
                ShareBar(value: Double(value) / 100)
                Text(verbatim: effect ?? "Matters little in this job").font(.footnote)
                    .foregroundStyle(effect == nil ? Color.secondary : Color.primary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(rating.rawValue) \(value)"))
        .accessibilityValue(Text(verbatim: (effect ?? "Matters little in this job")
            + (rank.map { ", \(ordinal($0.place)) of \($0.of) in the league at his job" } ?? "")))
    }
}

private struct FigureTile: View {
    let figure, label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: figure).font(.system(.title3, design: .serif).bold()).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: label).font(.caption).foregroundStyle(Color.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct DefensiveCallHistory: View {
    let records: [String]

    var body: some View {
        if !records.isEmpty {
            DisclosureGroup("Defensive calls") {
                ForEach(records, id: \.self) { Text($0) }
            }
        }
    }
}

/// A coach on the GM's staff: who he is, what his ratings do in his job, how he calls it, and where he has worked.
private struct CoachFile: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    let role: StaffRole

    var body: some View {
        List {
            if let career = store.career, let office = career.staffOffice,
               let coach = career.staffMember(role, club: club) {
                let calls = career.callsPlays(coach, as: role, at: club)
                Section {
                    SheetHero(kicker: role.rawValue, name: coach.name,
                              detail: [coach.scheme(as: role), "Age \(career.age(of: coach))", calls ? "Calls the plays" : nil].compactMap { $0 }.joined(separator: " · "),
                              figures: [("Per year", money(coach.salary)), ("On staff", coach.winLoss), ("Playoffs", coach.playoffLine)]) {
                        CoachHeadshot(coach: coach, career: career, affiliation: career.clubs[club].name, height: 64)
                    } trailing: {
                        EmptyView()
                    }
                }
                Section {
                    ForEach(CoachRating.allCases) { rating in
                        CoachRatingRow(rating: rating, value: rating.value(coach),
                                       effect: rating.effect(as: role, callsPlays: calls),
                                       rank: career.leagueRank(of: rating, for: coach))
                    }
                } header: {
                    Text("Ratings and league rank at his job")
                } footer: {
                    if (role == .head || role == .offense) && !calls {
                        Text(role == .head ? "He hands the play calls to his coordinator, so his ratings count for little."
                             : "The head coach calls the plays, so his ratings count for little.")
                    }
                }
                profile(coach, career: career, office: office, calls: calls)
                history(coach, career: career, office: office)
            }
        }
        .navigationTitle(role.rawValue).navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let coach = store.career?.staffMember(role, club: club) {
                NavigationLink {
                    StaffSearch(club: club, role: role)
                } label: {
                    Text(verbatim: "Replace \(coach.name)")
                }
                .buttonStyle(StaffActionStyle())
                .padding(.horizontal).padding(.vertical, 8)
                .background(.bar)
                .accessibilityIdentifier("staff-replace")
            }
        }
    }

    @ViewBuilder private func profile(_ coach: StaffMember, career: Career, office: StaffOffice, calls: Bool) -> some View {
        let plan = career.clubs[club].plan
        Section("How he works") {
            switch role {
            case .head:
                SheetFact(label: "Play calls", value: coach.callsOffense ? "His own" : "Coordinator's")
                TendencyRow(name: "Goes on 4th", value: coach.fourthDownWillingness)
                if calls { TendencyRow(name: "Pass rate", value: coach.attack.passRate) }
            case .offense:
                SheetFact(label: "Play calls", value: calls ? "His own" : "Head coach's")
                TendencyRow(name: "Pass rate", value: coach.attack.passRate)
                if calls {
                    FamiliarityRow(familiarity: plan.offensiveFamiliarity ?? 1,
                                   weeks: installWeeks(from: plan.offensiveFamiliarity ?? 1, step: offensiveInstallStep))
                }
            case .defense:
                TendencyRow(name: "Blitz rate", value: plan.baseBlitzRate)
                TendencyRow(name: "Nickel rate", value: plan.baseNickelRate)
                TendencyRow(name: "Man coverage", value: CoverageCall.manShare(scheme: plan.defense, fiveRushers: false))
                FamiliarityRow(familiarity: plan.defensiveFamiliarity ?? 1,
                               weeks: installWeeks(from: plan.defensiveFamiliarity ?? 1, step: coach.defensiveInstallStep))
                DefensiveCallHistory(records: career.recordedDefense(for: coach))
            case .special:
                SheetFact(label: "Punts", value: coach.directionalPunts ? "Directional" : "Distance")
                SheetFact(label: "Coverage", value: coach.directionalPunts ? "Boundary" : "Open field")
            case .development:
                SheetFact(label: "Background", value: coach.specialty.rawValue)
            case .scouting:
                SheetFact(label: "Region", value: coach.scoutingRegion)
                SheetFact(label: "Specialty", value: coach.specialty.rawValue)
            case .medical:
                SheetFact(label: "Focus", value: "Availability")
            }
            if let mentor = coach.mentor { SheetFact(label: "Came up under", value: mentor) }
        }
    }

    @ViewBuilder private func history(_ coach: StaffMember, career: Career, office: StaffOffice) -> some View {
        let jobs = Array((office.appointments ?? []).filter { $0.person == coach.id }.reversed().enumerated())
        if !jobs.isEmpty {
            Section("Jobs") {
                HStack(spacing: 8) {
                    Text(verbatim: "Year").frame(width: 44, alignment: .leading)
                    Text(verbatim: "Job").frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: "Club")
                }
                .font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
                .accessibilityHidden(true)
                ForEach(jobs, id: \.offset) { _, job in
                    HStack(spacing: 8) {
                        Text(verbatim: String(job.year)).font(.footnote).monospacedDigit().foregroundStyle(Color.secondary)
                            .frame(width: 44, alignment: .leading)
                        Text(verbatim: job.jobTitle).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: career.clubs[job.club].name).font(.footnote).foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private enum CandidateSort: String, CaseIterable, Identifiable {
    case total = "All", teaching = "Tch", adaptability = "Adp", evaluation = "Evl", pay = "Pay"
    var id: Self { self }
}

private struct StaffCandidate: Identifiable {
    let person: StaffMember
    let route: StaffHireRoute
    let source: String
    let key: String
    var id: String { key }
}

/// Replacing a coach: the man in the job on top, then every candidate in one sortable table with the pay change.
private struct StaffSearch: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    let role: StaffRole
    @State private var sort = CandidateSort.total

    var body: some View {
        List {
            if let career = store.career, let front = career.staffOffice,
               let incumbent = career.staffMember(role, club: club) {
                let job = career.actingCoordinatorJobs.first { $0.role == role }
                let payroll = front.staffs[club].reduce(0) { $0 + $1.salary }
                let room = front.budgets[club] - payroll
                Section(job == nil ? "In the job now" : "Interim appointment") {
                    StaffTableHeader(title: "Coach", chevron: false)
                    StaffTableRow(career: career, club: club, coach: incumbent, role: role,
                                  detail: "\(role.abbreviation) · \(incumbent.winLoss)", pay: incumbent.salary)
                    if let job, let acting = front.staffs[club].first(where: { $0.id == job.interim }) {
                        Text(job.coverage(in: career)).font(.footnote)
                        NavigationLink("Review permanent appointment") {
                            StaffHireReview(person: acting, route: .confirmActing(acting.id, as: role))
                        }
                    }
                    SheetFact(label: "Budget room", value: money(room))
                }
                Section {
                    Picker("Sort candidates", selection: $sort) {
                        ForEach(CandidateSort.allCases) { Text(verbatim: $0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("staff-candidate-sort")
                    StaffTableHeader(title: "Candidate")
                    let people = sorted(candidates(career, front))
                    if people.isEmpty { Text("No candidates are available.").foregroundStyle(Color.secondary) }
                    ForEach(people) { candidate in
                        let pay = candidate.person.salary(as: role)
                        let change = pay - incumbent.salary
                        NavigationLink {
                            StaffHireReview(person: candidate.person, route: candidate.route)
                        } label: {
                            StaffTableRow(career: career, club: club, coach: candidate.person, role: role,
                                          detail: candidate.source, pay: pay, payNote: signedMoney(change),
                                          overBudget: change > room)
                        }
                        .accessibilityIdentifier("staff-candidate-\(candidate.person.id)")
                    }
                } header: {
                    Text("Candidates")
                } footer: {
                    if role == .head && !offseason(career) {
                        Text("Other clubs' coordinators can be interviewed in the offseason. The pay change is against the coach in the job now.")
                    } else {
                        Text("The pay change is against the coach in the job now.")
                    }
                }
            }
        }
        .navigationTitle("Replace \(role.rawValue.lowercased())").navigationBarTitleDisplayMode(.inline)
    }

    private func offseason(_ career: Career) -> Bool {
        [.retention, .freeAgency, .draft, .camp].contains(career.market?.phase ?? .season)
    }

    private func candidates(_ career: Career, _ front: StaffOffice) -> [StaffCandidate] {
        var list = front.coordinatorCandidates(for: role, at: club).map { person in
            StaffCandidate(person: person, route: .available(person.id, as: role),
                           source: person.role == role ? free(person) : "Free, was our \(role.abbreviation)",
                           key: "free-\(person.id)")
        }
        guard role == .head else { return list }
        let coordinators: [StaffRole] = [.offense, .defense, .special]
        for assistant in front.staffs[club] where coordinators.contains(assistant.role) {
            list.append(StaffCandidate(person: assistant, route: .promotion(assistant.id, from: club),
                                       source: "Our \(assistant.role.abbreviation)", key: "own-\(assistant.id)"))
        }
        for person in front.candidates where person.role != .head && person.role.isCoordinator {
            list.append(StaffCandidate(person: person, route: .available(person.id, as: .head),
                                       source: "Free, was \(person.role.abbreviation)", key: "free-\(person.id)"))
        }
        if offseason(career) {
            for other in career.clubs where other.id != club {
                for coach in front.staffs[other.id] where coordinators.contains(coach.role) {
                    list.append(StaffCandidate(person: coach, route: .promotion(coach.id, from: other.id),
                                               source: "\(other.name) \(coach.role.abbreviation)", key: "club-\(coach.id)"))
                }
            }
        }
        return list
    }

    private func free(_ person: StaffMember) -> String {
        let parts = [person.scheme(as: role), person.games == 0 ? nil : person.winLoss].compactMap { $0 }
        return parts.isEmpty ? "Free" : parts.joined(separator: " · ")
    }

    private func sorted(_ list: [StaffCandidate]) -> [StaffCandidate] {
        func score(_ c: StaffCandidate) -> Int {
            switch sort {
            case .total: return c.person.teaching + c.person.adaptation + c.person.evaluation
            case .teaching: return c.person.teaching
            case .adaptability: return c.person.adaptation
            case .evaluation: return c.person.evaluation
            case .pay: return -c.person.salary(as: role)
            }
        }
        return list.sorted { score($0) != score($1) ? score($0) > score($1) : $0.person.id < $1.person.id }
    }
}

/// One rating on the appointment screen: the man going out, the man coming in, and the gain or loss.
private struct RatingChangeRow: View {
    let rating: CoachRating
    let old: Int?
    let new: Int
    let effect: String?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let old { CoachRatingChip(value: old, matters: effect != nil) }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(verbatim: rating.rawValue).font(.subheadline.weight(.semibold))
                    Spacer()
                    if let old, old != new {
                        Text(verbatim: (new > old ? "+" : "-") + String(abs(new - old)))
                            .font(.subheadline.weight(.bold)).monospacedDigit()
                            .foregroundStyle(new > old ? Color("PitchAccent") : Palette.alert)
                    }
                }
                if let old { ShareBar(value: Double(old) / 100, tint: Color.secondary) }
                ShareBar(value: Double(new) / 100)
                Text(verbatim: effect ?? "Matters little in this job").font(.footnote).foregroundStyle(Color.secondary)
            }
            CoachRatingChip(value: new, matters: effect != nil)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: rating.rawValue))
        .accessibilityValue(Text(verbatim: (old.map { "\($0) now, " } ?? "") + "\(new) with him. "
            + (effect ?? "Matters little in this job")))
    }
}

private struct StaffHireReview: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let person: StaffMember
    let route: StaffHireRoute
    private var appointed: Bool {
        guard let game = store.career, let club = game.userClub else { return false }
        if case .confirmActing = route, game.actingCoordinatorJobs.contains(where: { $0.interim == person.id }) { return false }
        return game.staffMember(route.role, club: club)?.id == person.id
    }

    var body: some View {
        List {
            if let game = store.career, let club = game.userClub, let preview = game.previewStaffHire(route) {
                let incumbent = game.staffMember(route.role, club: club).flatMap { $0.id == person.id ? nil : $0 }
                let calls = route.role == .head || route.role == .offense ? preview.caller.id == preview.hire.id : false
                Section {
                    HStack(alignment: .center) {
                        if let incumbent {
                            face(incumbent, tag: "Out", game: game, club: club)
                            Image(systemName: "arrow.right").font(.headline).foregroundStyle(Palette.lime)
                                .accessibilityHidden(true)
                        }
                        face(preview.hire, tag: "In", game: game, club: club)
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(Palette.clubGreen)
                    ForEach(CoachRating.allCases) { rating in
                        RatingChangeRow(rating: rating, old: incumbent.map { rating.value($0) }, new: rating.value(preview.hire),
                                        effect: rating.effect(as: route.role, callsPlays: calls))
                    }
                }
                if route.role == .head || route.role == .offense {
                    Section("Offense") {
                        SheetFact(label: "Scheme", value: preview.caller.attack.rawValue)
                        SheetFact(label: "Change", value: sentence(preview.install.offense.label),
                                  tone: (preview.install.offense.familiarity ?? 1) >= 1 ? .good : .bad)
                        SheetFact(label: "Play caller", value: "\(preview.caller.role.abbreviation) \(preview.caller.name)")
                        FamiliarityRow(familiarity: preview.install.offense.familiarity ?? 1,
                                       weeks: installWeeks(from: preview.install.offense.familiarity ?? 1, step: offensiveInstallStep))
                    }
                }
                if route.role == .head || route.role == .defense {
                    Section("Defense") {
                        SheetFact(label: "Scheme", value: preview.defensiveCoordinator.defense.rawValue)
                        SheetFact(label: "Change", value: sentence(preview.install.defense.label),
                                  tone: (preview.install.defense.familiarity ?? 1) >= 1 ? .good : .bad)
                        SheetFact(label: "Play caller", value: "DC \(preview.defensiveCoordinator.name)")
                        FamiliarityRow(familiarity: preview.install.defense.familiarity ?? 1,
                                       weeks: installWeeks(from: preview.install.defense.familiarity ?? 1,
                                                           step: preview.defensiveCoordinator.defensiveInstallStep))
                    }
                }
                Section("Money") {
                    SheetFact(label: "Salary", value: money(preview.hire.salary) + " a year")
                    SheetFact(label: "Payroll change", value: signedMoney(preview.change))
                    VStack(alignment: .leading, spacing: 6) {
                        SheetFact(label: "Payroll after", value: "\(money(preview.payroll)) of \(money(preview.budget))")
                        SheetBar(value: Double(preview.payroll) / Double(max(1, preview.budget)),
                                 tint: preview.budget < preview.payroll ? Palette.alert : Color("PitchAccent"))
                    }
                    SheetFact(label: "Budget room after", value: money(preview.budget - preview.payroll), strong: true,
                              alert: preview.budget < preview.payroll)
                        .accessibilityIdentifier("staff-hire-room-after")
                    if let replacement = preview.replacement, let home = preview.replacementClub {
                        SheetFact(label: "\(home) \(replacement.role.abbreviation)", value: replacement.name)
                    }
                }
                .monospacedDigit()
                Section(person.role == .head && route.role != .head ? "Most recent job" : "Current job") {
                    if let job = game.actingCoordinatorJobs.first(where: { $0.interim == person.id }) {
                        Text(job.coverage(in: game))
                    } else {
                        SheetFact(label: "Job", value: person.role.rawValue)
                    }
                    SheetFact(label: "Record", value: person.winLoss)
                    SheetFact(label: "Playoffs", value: person.playoffLine)
                    if let mentor = person.mentor { SheetFact(label: "Came up under", value: mentor) }
                    DefensiveCallHistory(records: game.recordedDefense(for: person))
                }
            } else {
                Text("This appointment is unavailable.")
            }
        }
        .navigationTitle("Appointment").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let preview = store.career?.previewStaffHire(route) {
                VStack(spacing: 6) {
                    if let blocked = preview.blockedClub {
                        Text(verbatim: "Over the staff budget at \(blocked)").font(.footnote).foregroundStyle(Palette.alert)
                            .accessibilityIdentifier("staff-hire-blocked")
                    }
                    Button {
                        store.edit(done: "\(person.name) appointed") { try $0.fillStaffJob(route) }
                    } label: {
                        Text(verbatim: "Appoint \(person.name)")
                    }
                    .buttonStyle(StaffActionStyle())
                    .disabled(!preview.canHire)
                    .accessibilityIdentifier("staff-appoint")
                }
                .padding(.horizontal).padding(.vertical, 8)
                .background(.bar)
            }
        }
        .onChange(of: appointed) { _, installed in if installed { dismiss() } }
    }

    private func face(_ coach: StaffMember, tag: String, game: Career, club: Int) -> some View {
        VStack(spacing: 4) {
            CoachHeadshot(coach: coach, career: game, affiliation: game.clubs[club].name, height: 60)
            Text(verbatim: tag.uppercased()).font(.caption2.weight(.bold))
                .foregroundStyle(tag == "In" ? Palette.lime : Palette.mist)
            Text(verbatim: coach.name).font(.system(.subheadline, design: .serif).weight(.semibold))
                .foregroundStyle(Color.white).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
