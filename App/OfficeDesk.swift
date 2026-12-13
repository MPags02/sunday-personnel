import SwiftUI

// The pieces of the office desk (#481): the club card, the next opponent, to-do rows and the pinned bar.
// They share the live game view's look (#479): the club green card, lime kicker, serif club names,
// player portraits and rating chips.

/// The tone for a loss, an injury or a missed target, readable on the club green and on a card.

/// A rounded card on the grouped background.
struct DeskCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// A small caps heading above a group of desk rows.
struct DeskHeading: View {
    let title: String
    var urgent = false

    var body: some View {
        Text(verbatim: title.uppercased())
            .font(.caption2.weight(.bold))
            .foregroundStyle(urgent ? Color.primary : Color.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One labelled figure on the club card. `good` colors the value: lime when true, the alert tone when false.
struct DeskFigure: Identifiable {
    let label, value: String
    var good: Bool? = nil
    var id: String { label }
}

/// The regular season at a glance: one cell a week, with the result of each game played.
struct SeasonStrip: View {
    enum Mark: Equatable { case win, loss, tie, now, bye, ahead }
    let marks: [Mark]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
                ZStack {
                    shape.fill(fill(mark))
                    if mark == .now { shape.strokeBorder(Color.white, lineWidth: 1.5) }
                    Text(verbatim: text(mark, week: index + 1))
                        .scaledSystemFont(10, weight: .bold).monospacedDigit()
                        .foregroundStyle(ink(mark))
                }
                .frame(maxWidth: .infinity).frame(height: 20)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Season so far")
        .accessibilityValue(Text(verbatim: spoken))
    }

    private var spoken: String {
        let wins = marks.filter { $0 == .win }.count, losses = marks.filter { $0 == .loss }.count
        let ties = marks.filter { $0 == .tie }.count
        let record = ties == 0 ? "\(wins) wins, \(losses) losses" : "\(wins) wins, \(losses) losses, \(ties) ties"
        guard let now = marks.firstIndex(of: .now) else { return record }
        return "\(record), now week \(now + 1) of \(marks.count)"
    }

    private func text(_ mark: Mark, week: Int) -> String {
        switch mark {
        case .win: "W"
        case .loss: "L"
        case .tie: "T"
        case .now: String(week)
        case .bye: "B"
        case .ahead: ""
        }
    }

    private func fill(_ mark: Mark) -> Color {
        switch mark {
        case .win: Palette.lime
        case .loss: Palette.alertOnGreen
        case .tie: Color.white.opacity(0.7)
        case .now: Color.clear
        case .bye, .ahead: Color.white.opacity(0.12)
        }
    }

    private func ink(_ mark: Mark) -> Color {
        switch mark {
        case .win: Palette.clubGreen
        case .loss, .tie: Color.black
        case .now: Color.white
        case .bye, .ahead: Color.white.opacity(0.75)
        }
    }
}

/// The offseason's steps in order, with the current one marked.
struct PhaseTrack: View {
    let steps: [String]
    let current: Int

    var body: some View {
        HStack(alignment: .top, spacing: 3) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(index < current ? Palette.lime : (index == current ? Color.white : Color.white.opacity(0.15)))
                        .frame(height: 6)
                    Text(verbatim: step).scaledSystemFont(10, weight: .bold)
                        .foregroundStyle(index == current ? Color.white : Color.white.opacity(0.75))
                        .lineLimit(2).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Offseason step")
        .accessibilityValue(Text(verbatim: steps.indices.contains(current) ? "\(steps[current]), \(current + 1) of \(steps.count)" : ""))
    }
}

/// The club card at the top of the office: who you are, where you stand, and the season or offseason track.
struct OfficeHero<Track: View>: View {
    let club: Int
    let kicker, name, record, standing: String
    let figures: [DeskFigure]
    @ViewBuilder var track: () -> Track

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: kicker).font(.caption.monospaced().bold()).foregroundStyle(Palette.lime)
            HStack(spacing: 10) {
                ClubCrest(club: club).frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: name).font(.system(.title3, design: .serif).bold())
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if !standing.isEmpty {
                        Text(verbatim: standing).font(.caption).monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.78))
                    }
                }
                Spacer(minLength: 4)
                if !record.isEmpty {
                    Text(verbatim: record).font(.system(.title, design: .serif).bold()).monospacedDigit()
                        .accessibilityLabel(Text(verbatim: "Record \(record)"))
                }
            }
            track()
            Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1)
            HStack(alignment: .top, spacing: 8) {
                ForEach(figures) { figure in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: figure.label.uppercased()).font(.caption2.weight(.bold))
                            .foregroundStyle(Color.white.opacity(0.78))
                        Text(verbatim: figure.value).font(.subheadline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(figure.good == nil ? Color.white : (figure.good == true ? Palette.lime : Palette.alertOnGreen))
                            .lineLimit(2).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.clubGreen, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// A player on a desk card: his portrait, name and the club's overall for him.
struct DeskPerson {
    let portrait: PlayerPortrait
    let name, position, range: String
    /// Whose file the name opens (#500).
    var file: PlayerFileTarget? = nil
}

/// One figure for both clubs, with a bar each side so the larger one is plain at a glance.
struct DeskComparison: View {
    struct Row: Identifiable {
        let label, oursText, theirsText: String
        let ours, theirs: Double
        var id: String { label }
    }
    let row: Row

    var body: some View {
        let top = max(row.ours, row.theirs, 0.0001)
        VStack(spacing: 2) {
            HStack {
                Text(verbatim: row.oursText).font(.footnote.weight(.bold)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: row.label).font(.caption2).foregroundStyle(Color.secondary).lineLimit(1)
                    .layoutPriority(1)
                Text(verbatim: row.theirsText).font(.footnote.weight(.bold)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            HStack(spacing: 3) {
                bar(row.ours / top, alignment: .trailing, color: Color.accentColor)
                bar(row.theirs / top, alignment: .leading, color: Color.secondary)
            }
            .frame(height: 5)
        }
        .foregroundStyle(Color.primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: row.label))
        .accessibilityValue(Text(verbatim: "Yours \(row.oursText), theirs \(row.theirsText)"))
    }

    private func bar(_ share: Double, alignment: Alignment, color: Color) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: alignment) {
                Capsule().fill(Color(uiColor: .tertiarySystemFill))
                Capsule().fill(color).frame(width: geometry.size.width * CGFloat(min(1, max(0, share))))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        }
    }
}

/// The next opponent: who, where, how the two clubs compare, and the player the staff rates highest.
struct DeskMatchup: View {
    let kicker: String
    let opponent: Int
    let name, line: String
    let rows: [DeskComparison.Row]
    let best: DeskPerson?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: kicker.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
            HStack(spacing: 10) {
                ClubCrest(club: opponent).frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: name).font(.system(.headline, design: .serif)).foregroundStyle(Color.primary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if !line.isEmpty {
                        Text(verbatim: line).font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                    }
                }
                Spacer(minLength: 4)
                DeskPill(title: "Scout")
            }
            ForEach(rows) { DeskComparison(row: $0) }
            if let best {
                Divider()
                HStack(spacing: 8) {
                    PlayerPortraitView(portrait: best.portrait).frame(width: 30, height: 33)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("THEIR BEST").font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                        Text(verbatim: "\(best.position) \(best.name)").font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.8)
                            .opensPlayerFile(best.file)
                    }
                    Spacer(minLength: 4)
                    RatingChip(range: best.range)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .contentShape(Rectangle())
    }
}

/// The action a desk row offers, drawn as a button. The whole row takes the tap.
struct DeskPill: View {
    let title: String
    var prominent = false

    var body: some View {
        Text(verbatim: title).font(.footnote.weight(.bold)).lineLimit(1)
            .foregroundStyle(prominent ? Palette.prominentLabel : Color.primary)
            .padding(.horizontal, 12).frame(minHeight: 34)
            .background(prominent ? Palette.primaryFill : Color(uiColor: .tertiarySystemFill),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// One thing on the desk: a player's portrait or a symbol, what it is, one figure line and the action.
struct DeskRow: View {
    var portrait: PlayerPortrait? = nil
    var symbol = "circle"
    let title: String
    var range: String? = nil
    var detail: String? = nil
    var action: String? = nil
    var urgent = false
    /// What VoiceOver and the UI tests read for the row. The title when nil.
    var spoken: String? = nil
    /// Whose file the title opens, where the row names a player and its action is something else (#500).
    var file: PlayerFileTarget? = nil

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let portrait {
                    PlayerPortraitView(portrait: portrait).frame(width: 36, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(Color.accentColor)
                        .frame(width: 36, height: 36)
                        .background(Color(uiColor: .tertiarySystemFill), in: Circle())
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                        .lineLimit(3).multilineTextAlignment(.leading).opensPlayerFile(file)
                    if let range { RatingChip(range: range) }
                }
                if let detail, !detail.isEmpty {
                    Text(verbatim: detail).font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 4)
            if let action { DeskPill(title: action, prominent: urgent) }
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

/// A button on the bar pinned above the tabs. The prominent one moves the calendar.
struct DeskBarLabel: View {
    let title: String
    var prominent = true
    var width: CGFloat? = nil

    var body: some View {
        Text(verbatim: title).font(prominent ? .headline : .subheadline.weight(.semibold))
            .lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center)
            .foregroundStyle(prominent ? Palette.prominentLabel : Color.primary)
            .padding(.horizontal, 8)
            .frame(maxWidth: width == nil ? .infinity : nil, minHeight: 48)
            .frame(width: width)
            .background(prominent ? Palette.primaryFill : Color(uiColor: .tertiarySystemFill),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// A line of information on the desk that opens nothing (#520): plain text with no symbol, pill or arrow, so
/// only rows that go somewhere look like links.
struct DeskNote: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).font(.subheadline).foregroundStyle(Color.primary)
            if let detail, !detail.isEmpty {
                Text(verbatim: detail).font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A finished game on the news tab: both clubs, both scores, the winner in bold.
struct DeskScore: View {
    let away, home: Int
    let awayName, homeName: String
    let awayPoints, homePoints: Int

    var body: some View {
        VStack(spacing: 4) {
            line(club: away, name: awayName, points: awayPoints, won: awayPoints > homePoints)
            line(club: home, name: homeName, points: homePoints, won: homePoints > awayPoints)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(awayName) \(awayPoints), \(homeName) \(homePoints)"))
    }

    private func line(club: Int, name: String, points: Int, won: Bool) -> some View {
        HStack(spacing: 8) {
            ClubCrest(club: club).frame(width: 22, height: 22)
            Text(verbatim: name).font(.subheadline.weight(won ? .bold : .regular)).foregroundStyle(Color.primary)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Text(verbatim: String(points)).font(.subheadline.weight(won ? .bold : .regular)).monospacedDigit()
                .foregroundStyle(won ? Color.primary : Color.secondary)
        }
    }
}
