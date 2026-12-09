import SwiftUI

// The pieces of the redesigned player file (#486): the club green card that opens it, figure tiles, the
// season's games as bars, the overall history against the potential read, contract priority meters, morale
// bars and the pinned action bar. They share the look of the live game view (#479) and the office desk (#481).

/// "1st", "2nd", "3rd", "11th".
func rankOrdinal(_ rank: Int) -> String {
    let tens = rank % 100, ones = rank % 10
    let suffix = (11...13).contains(tens) ? "th" : ones == 1 ? "st" : ones == 2 ? "nd" : ones == 3 ? "rd" : "th"
    return "\(rank)\(suffix)"
}

/// A rating as a file shows it: one number, or the low and high ends of a staff read.
struct RatingSpan {
    let low, high: Int
    var middle: Int { (low + high) / 2 }
    var known: Bool { low == high }

    /// Reads "81" or "63–67". Nil for anything else, such as a grade that is still loading.
    init?(_ text: String) {
        let parts = text.split(separator: "–").map { Int($0) }
        guard !parts.isEmpty, parts.count <= 2, let first = parts[0], let last = parts[parts.count - 1] else { return nil }
        low = min(first, last)
        high = max(first, last)
    }
}

/// The overall on the club green card. A known rating is a lime chip. A staff read is a range inside a dashed
/// outline, so an estimate never looks like a known rating.
private struct HeroChip: View {
    let range: String

    var body: some View {
        let known = Int(range) != nil
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Text(verbatim: range.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))
            .font(.system(.title3, design: .serif).bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(known ? Palette.clubGreen : Color.white)
            .padding(.horizontal, 9).padding(.vertical, 2)
            .background {
                if known { shape.fill(Palette.lime) }
                else { shape.strokeBorder(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
            }
    }
}

/// The potential read on the 25 to 99 scale, with a tick where the player is now.
private struct PotentialBar: View {
    let low, high, now: Int

    private func fraction(_ rating: Int) -> CGFloat { CGFloat(min(99, max(25, rating)) - 25) / 74 }

    var body: some View {
        GeometryReader { space in
            let width = space.size.width
            let start = width * fraction(low), end = width * fraction(high)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.3))
                Capsule().fill(Palette.lime.opacity(0.7)).frame(width: max(6, end - start)).offset(x: start)
                RoundedRectangle(cornerRadius: 1.5).fill(Color.white).frame(width: 3, height: 12)
                    .offset(x: min(width - 3, max(0, width * fraction(now) - 1.5)))
            }
            .frame(height: 12)
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

/// The card that opens a player file: his face and name, the club's overall with its change since the last
/// season-end grade, the potential read with a bar, his pay, and short status tags.
struct PlayerFileHero: View {
    let portrait: PlayerPortrait
    let name, detail: String
    let gradeLabel, grade: String
    let change: Int?
    let potential: PotentialRead?
    let moneyLabel, money, moneyDetail: String
    let tags: [String]

    private var spoken: String {
        var parts = [name, detail, "\(gradeLabel) \(grade)"]
        if let change, change != 0 { parts.append("\(change > 0 ? "up" : "down") \(abs(change)) since last season") }
        if let potential { parts.append("Potential \(potential.text)") }
        parts.append("\(moneyLabel) \(money) \(moneyDetail)")
        return (parts + tags).joined(separator: ", ")
    }

    private func column<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: label.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color.white.opacity(0.78))
                .lineLimit(1).minimumScaleFactor(0.7)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PlayerPortraitView(portrait: portrait).frame(width: 54, height: 60)
                    .background(Color.white.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name).font(.system(.title2, design: .serif).bold()).lineLimit(2).minimumScaleFactor(0.75)
                        .multilineTextAlignment(.leading)
                    Text(verbatim: detail).font(.caption).foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            HStack(alignment: .top, spacing: 10) {
                column(gradeLabel) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        HeroChip(range: grade)
                        if let change, change != 0 {
                            Text(verbatim: change > 0 ? "+\(change)" : String(change))
                                .font(.footnote.weight(.bold)).monospacedDigit()
                                .foregroundStyle(change > 0 ? Palette.lime : Palette.alertOnGreen)
                        }
                    }
                }
                if let potential {
                    column("Potential") {
                        Text(verbatim: potential.text).font(.system(.title3, design: .serif).bold()).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                        if !potential.peaked, let now = RatingSpan(grade) {
                            PotentialBar(low: potential.low, high: potential.high, now: now.middle)
                        }
                    }
                }
                column(moneyLabel) {
                    Text(verbatim: money).font(.system(.title3, design: .serif).bold()).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if !moneyDetail.isEmpty {
                        Text(verbatim: moneyDetail).font(.caption2).foregroundStyle(Color.white.opacity(0.78))
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(tags, id: \.self) { tag in
                            Text(verbatim: tag).font(.caption.weight(.semibold)).lineLimit(1)
                                .padding(.horizontal, 9).padding(.vertical, 4)
                                .background(Color.black.opacity(0.28), in: Capsule())
                        }
                    }
                }
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.clubGreen, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }
}

/// One labelled figure in a row of tiles, with an optional line under it such as a league rank.
struct FileTile: Identifiable {
    let label, value: String
    var note = ""
    /// The identifier VoiceOver and the UI tests find the tile by. The label when nil.
    var identifier: String? = nil
    var id: String { label }
}

/// A row of figures side by side. At accessibility text sizes they stack as labelled lines.
struct FileTiles: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let tiles: [FileTile]

    private func spoken(_ tile: FileTile) -> String {
        tile.note.isEmpty ? "\(tile.label), \(tile.value)" : "\(tile.label), \(tile.value), \(tile.note)"
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(tiles) { tile in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: tile.label).font(.caption).foregroundStyle(Color.secondary)
                        Text(verbatim: tile.note.isEmpty ? tile.value : "\(tile.value) · \(tile.note)").monospacedDigit()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: spoken(tile)))
                    .accessibilityIdentifier(tile.identifier ?? "file-tile-\(tile.label)")
                }
            }
        } else {
            HStack(alignment: .top, spacing: 8) {
                ForEach(tiles) { tile in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: tile.label.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(verbatim: tile.value).font(.system(.title3, design: .serif).bold()).monospacedDigit()
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                        if !tile.note.isEmpty {
                            Text(verbatim: tile.note).font(.caption2).foregroundStyle(Color.secondary)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: spoken(tile)))
                    .accessibilityIdentifier(tile.identifier ?? "file-tile-\(tile.label)")
                }
            }
            .padding(.vertical, 2)
        }
    }
}

/// A season's games as bars, one a week. Tapping a bar shows that game's opponent, result and line under the
/// chart. A week with no game on file is an empty outline.
struct PlayerGameBars: View {
    let chart: PlayerGameChart
    let clubName: (Int) -> String
    @State private var chosen: Int?

    private func title(_ game: PlayerGameFigure) -> String {
        "Week \(game.week) \(game.home ? "vs" : "at") \(clubName(game.opponent))"
    }

    var body: some View {
        let games = Dictionary(chart.games.map { ($0.week, $0) }, uniquingKeysWith: { first, _ in first })
        let top = max(chart.games.map(\.value).max() ?? 0, 1)
        let shown = chosen.flatMap { games[$0] } ?? chart.games.last
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "\(chart.measure) by game".uppercased()).font(.caption2.weight(.bold))
                .foregroundStyle(Color.secondary)
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(1...18, id: \.self) { week in
                    bar(week: week, game: games[week], top: top, selected: games[week] != nil && shown?.week == week)
                }
            }
            if let shown {
                Divider()
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: title(shown)).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 8)
                    Text(verbatim: shown.result).font(.subheadline.weight(.bold)).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("player-game-chosen")
                HStack(alignment: .top, spacing: 8) {
                    ForEach(chart.labels.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: chart.labels[index].uppercased()).font(.caption2.weight(.bold))
                                .foregroundStyle(Color.secondary)
                            Text(verbatim: shown.cells.indices.contains(index) ? shown.cells[index] : StatColumn.unrecorded)
                                .font(.headline).monospacedDigit()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func bar(week: Int, game: PlayerGameFigure?, top: Double, selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        let height: CGFloat = game.map { 6 + 48 * CGFloat(min(1, max(0, $0.value / top))) } ?? 6
        return Button {
            if game != nil { chosen = week }
        } label: {
            VStack(spacing: 3) {
                Spacer(minLength: 0)
                Group {
                    if game == nil { shape.strokeBorder(Color(uiColor: .quaternaryLabel), lineWidth: 1) }
                    else { shape.fill(selected ? Color.accentColor : Color(uiColor: .tertiaryLabel)) }
                }
                .frame(height: height)
                Text(verbatim: String(week)).scaledSystemFont(9, weight: selected ? .bold : .regular).monospacedDigit()
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
            }
            .frame(maxWidth: .infinity).frame(height: 74)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(game == nil)
        .accessibilityLabel(Text(verbatim: game.map { "\(title($0)), \(chart.measure) \($0.cells.joined(separator: " "))" } ?? "Week \(week), no game on file"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("player-game-bar-\(week)")
    }
}

/// A player's season-end overalls as a line, with the club's potential read as a band behind it.
struct OverallHistoryChart: View {
    let grades: [(year: Int, overall: Int)]
    let band: ClosedRange<Int>?

    private var spoken: String {
        let filed = grades.map { "\($0.year) \($0.overall)" }.joined(separator: ", ")
        return band.map { "\(filed). Potential \($0.lowerBound) to \($0.upperBound)" } ?? filed
    }

    var body: some View {
        GeometryReader { space in plot(in: space.size) }
            .frame(height: 138)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Season-end overall")
            .accessibilityValue(Text(verbatim: spoken))
    }

    private func plot(in size: CGSize) -> some View {
        let values = grades.map(\.overall) + (band.map { [$0.lowerBound, $0.upperBound] } ?? [])
        let floor = Double((values.min() ?? 60) - 4), ceiling = Double((values.max() ?? 90) + 5)
        let height = size.height - 20, width = size.width
        let step: CGFloat = grades.count > 1 ? (width - 44) / CGFloat(grades.count - 1) : 0
        let xs: [CGFloat] = grades.indices.map { grades.count > 1 ? 22 + CGFloat($0) * step : width / 2 }
        let ys: [CGFloat] = grades.map { height - CGFloat((Double($0.overall) - floor) / (ceiling - floor)) * height }
        let bandTop = band.map { height - CGFloat((Double($0.upperBound) - floor) / (ceiling - floor)) * height } ?? 0
        let bandBottom = band.map { height - CGFloat((Double($0.lowerBound) - floor) / (ceiling - floor)) * height } ?? 0
        var line = Path()
        for index in grades.indices {
            let point = CGPoint(x: xs[index], y: ys[index])
            if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
        }
        return ZStack(alignment: .topLeading) {
            if band != nil {
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.accentColor.opacity(0.18))
                    .frame(width: width, height: max(3, bandBottom - bandTop))
                    .position(x: width / 2, y: (bandTop + bandBottom) / 2)
            }
            line.stroke(Color.primary, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            ForEach(grades.indices, id: \.self) { index in
                Circle().fill(index == grades.count - 1 ? Color.accentColor : Color.primary)
                    .frame(width: 9, height: 9)
                    .position(x: xs[index], y: ys[index])
                Text(verbatim: String(grades[index].overall)).font(.caption.weight(.bold)).monospacedDigit()
                    .foregroundStyle(Color.primary)
                    .position(x: xs[index], y: max(8, ys[index] - 14))
                Text(verbatim: String(grades[index].year)).font(.caption2).monospacedDigit()
                    .foregroundStyle(Color.secondary)
                    .position(x: xs[index], y: size.height - 7)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// One development driver as a row: what it is, the fact, and which way it pushes his growth.
struct DevelopmentDriverRow: View {
    let driver: DevelopmentDriver

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: driver.label)
            Spacer(minLength: 8)
            Text(verbatim: driver.fact).font(.subheadline).foregroundStyle(Color.secondary)
                .multilineTextAlignment(.trailing)
            Image(systemName: symbol).font(.footnote.weight(.bold)).foregroundStyle(tone).frame(width: 18)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(driver.label), \(driver.fact), \(driver.effect.rawValue)"))
        .accessibilityIdentifier("player-driver-\(driver.label)")
    }

    private var symbol: String {
        switch driver.effect {
        case .helps: "arrow.up"
        case .hurts: "arrow.down"
        case .steady: "equal"
        case .none: "minus"
        }
    }

    private var tone: Color {
        switch driver.effect {
        case .helps: Color.accentColor
        case .hurts: Palette.alert
        case .steady, .none: Color.secondary
        }
    }
}

/// What a player wants from a deal, as five small meters side by side.
struct PlayerFilePriorities: View {
    let priorities: ContractPriorities

    var body: some View {
        let levels = priorities.levels
        VStack(alignment: .leading, spacing: 8) {
            Text("WHAT HE WANTS IN A DEAL").font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
            HStack(alignment: .top, spacing: 6) {
                ForEach(levels.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 2) {
                            ForEach(0..<PriorityLevel.allCases.count, id: \.self) { pip in
                                Capsule().fill(pip <= levels[index].level.rawValue ? Color.accentColor
                                               : Color(uiColor: .tertiarySystemFill))
                                    .frame(height: 5)
                            }
                        }
                        Text(verbatim: levels[index].name).font(.caption.weight(.semibold)).foregroundStyle(Color.primary)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(verbatim: levels[index].level.label).font(.caption2).foregroundStyle(Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Contract priorities")
        .accessibilityValue(Text(verbatim: priorities.summary))
    }
}

/// A player's morale and its three drivers, each as a bar that runs left of center when it weighs on him.
struct MoraleBars: View {
    let morale: PlayerMorale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("MORALE").font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                Spacer(minLength: 8)
                Text(verbatim: morale.level.label).font(.subheadline.weight(.bold))
            }
            row("Playing time", morale.role)
            row("Team results", morale.winning)
            row("Pay", morale.pay)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Morale")
        .accessibilityValue(Text(verbatim: morale.summary))
    }

    private func row(_ label: String, _ value: Double) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: label).font(.subheadline).scaledColumn(100, .leading)
                .lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { space in
                let width = space.size.width, share = CGFloat(min(1, max(-1, value)))
                let length = max(3, abs(share) * width / 2)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(uiColor: .tertiarySystemFill))
                    Capsule().fill(share >= 0 ? Color.accentColor : Palette.alert)
                        .frame(width: length).offset(x: share >= 0 ? width / 2 : width / 2 - length)
                    Rectangle().fill(Color.secondary).frame(width: 1).offset(x: width / 2)
                }
            }
            .frame(height: 8)
            Text(verbatim: value <= -0.15 ? "Unhappy" : value >= 0.05 ? "Happy" : "Fine")
                .font(.footnote.weight(.semibold)).foregroundStyle(Color.secondary)
                .frame(width: 66, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// One player in a position room row.
struct RoomMember: Identifiable {
    let id: Int
    let name, range: String
    let isSubject: Bool
    /// Whose file the name opens (#500). Nil for the player whose file this is.
    var file: PlayerFileTarget? = nil
}

/// Where a player ranks among the GM's players at his position: each one's chip and last name, best first.
struct PositionRoomRow: View {
    let members: [RoomMember]

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(members) { member in
                VStack(spacing: 4) {
                    RatingChip(range: member.range)
                    Text(verbatim: member.name.split(separator: " ").last.map(String.init) ?? member.name)
                        .font(.caption2.weight(member.isSubject ? .bold : .regular))
                        .foregroundStyle(member.isSubject ? Color.primary : Color.secondary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(member.isSubject ? Color(uiColor: .tertiarySystemFill) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(member.name), \(member.range)"))
                .accessibilityAddTraits(member.isSubject ? .isSelected : [])
                .opensPlayerFile(member.file)
            }
        }
        .padding(.vertical, 2)
    }
}

/// A button on the bar pinned under a player file.
struct FileBarLabel: View {
    enum Kind { case primary, plain, danger }
    let title: String
    var kind = Kind.primary

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Text(verbatim: title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(kind == .primary ? Palette.prominentLabel : kind == .danger ? Palette.alert : Color.primary)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background {
                switch kind {
                case .primary: shape.fill(Palette.primaryFill)
                case .plain: shape.fill(Color(uiColor: .tertiarySystemFill))
                case .danger: shape.strokeBorder(Palette.alert, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
    }
}
