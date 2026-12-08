import SwiftUI

// Shared pieces of the free agency screens (#480): the green figure card, a player's card on an offer, his
// contract priorities as meters, the term buttons, a slider with marks, the cap charge by year and the
// worth of an offer against his ask. Every figure is one the screens already showed as a row of text.

/// Key figures side by side on the club's green card.
struct DeskFigures: View {
    let items: [(label: String, value: String)]

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(items.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: items[index].label.uppercased()).font(.caption2.weight(.bold))
                        .foregroundStyle(Color.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(verbatim: items[index].value).font(.system(.title3, design: .serif).bold()).monospacedDigit()
                        .foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: items[index].label))
                .accessibilityValue(Text(verbatim: items[index].value))
            }
        }
        .padding(.vertical, 4)
    }
}

/// The player an offer is for: his portrait, name, position and age, the club's overall for him and the
/// figures the offer is judged against. The card is always the club's green, so its text is always light.
struct DealHeaderCard: View {
    let player: Athlete
    let career: Career
    let affiliation: String
    /// "81" for the GM's own player, "63–67" for the staff's read of anyone else.
    let range: String
    /// True when `range` is the staff's read, false for a rating the club knows.
    let read: Bool
    /// What the overall is, such as "Staff read".
    let title: String
    let figures: [(label: String, value: String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PlayerPortraitView(portrait: PlayerPortrait(career: career.id, player: player.id, affiliation: affiliation))
                    .frame(width: 50, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: player.name).font(.system(.title3, design: .serif).bold()).foregroundStyle(Color.white)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(verbatim: "\(player.position.rawValue) · Age \(player.age) · \(affiliation)").font(.footnote)
                        .foregroundStyle(Color.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                RatingChip(text: range, read: read)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(player.position.rawValue) · \(player.name) · \(range) OVR"))
            .accessibilityValue(Text(verbatim: "\(title), age \(player.age), \(affiliation)"))
            Divider().overlay(Color.white.opacity(0.25))
            DeskFigures(items: figures)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        // The chip and its outline take their dark-appearance colors on the green card.
        .environment(\.colorScheme, .dark)
    }
}

/// A player's five contract priorities as meters, one step for each level from Low to Very high.
struct PriorityMeters: View {
    let priorities: ContractPriorities

    var body: some View {
        let levels = priorities.levels
        HStack(alignment: .top, spacing: 8) {
            ForEach(levels.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: levels[index].name).font(.caption.weight(.semibold)).foregroundStyle(Color.primary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    HStack(spacing: 2) {
                        ForEach(PriorityLevel.allCases, id: \.rawValue) { step in
                            Capsule()
                                .fill(step <= levels[index].level ? Color.primary : Color(uiColor: .tertiarySystemFill))
                                .frame(height: 6)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Contract priorities"))
        .accessibilityValue(Text(verbatim: priorities.summary))
        .accessibilityIdentifier("contract-priority-meters")
    }
}

/// The length of a deal as seven buttons, one tap each.
struct YearPills: View {
    @Binding var years: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: years == 1 ? "Years · 1" : "Years · \(years)").font(.subheadline).foregroundStyle(Color.primary)
                .accessibilityHidden(true)
            HStack(spacing: 4) {
                ForEach(1...7, id: \.self) { count in
                    Button { years = count } label: {
                        Text(verbatim: String(count)).font(.headline).monospacedDigit()
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(count == years ? Color(uiColor: .systemBackground) : Color.primary)
                            .background(count == years ? Color.primary : Color(uiColor: .tertiarySystemFill),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text(verbatim: count == 1 ? "1 year" : "\(count) years"))
                    .accessibilityAddTraits(count == years ? .isSelected : [])
                    .accessibilityIdentifier("offer-years-\(count)")
                }
            }
        }
    }
}

/// A slider with named marks under its track, such as the staff's value.
struct MarkedSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let label: String
    var marks: [(title: String, at: Double)] = []

    var body: some View {
        let span = max(range.upperBound - range.lowerBound, 0.001)
        VStack(spacing: 0) {
            Slider(value: $value, in: range, step: step) { Text(verbatim: label) }
                .accessibilityIdentifier("offer-slider-\(label)")
            if !marks.isEmpty {
                GeometryReader { proxy in
                    ForEach(marks.indices, id: \.self) { index in
                        let share = (min(max(marks[index].at, range.lowerBound), range.upperBound) - range.lowerBound) / span
                        Text(verbatim: "▲ " + marks[index].title).font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.primary).fixedSize()
                            // Alternate rows keep two marks that sit close together apart.
                            .position(x: 14 + (proxy.size.width - 28) * CGFloat(share), y: 7 + CGFloat(index % 2) * 13)
                    }
                }
                .frame(height: marks.count > 1 ? 28 : 14)
                .accessibilityHidden(true)
            }
        }
    }
}

/// The cap charge of each season of a deal as bars, in millions. A season the club cannot afford is outlined.
struct CapChargeBars: View {
    let seasons: [ContractSeason]

    var body: some View {
        let top = max(seasons.map(\.salary).max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(seasons) { season in
                VStack(spacing: 3) {
                    Text(verbatim: String(format: "%.1f", Double(season.salary) / 1_000)).font(.caption2.weight(.semibold))
                        .monospacedDigit().foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.6)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(season.room < 0 ? Color(uiColor: .tertiarySystemFill) : Color.primary)
                        .overlay {
                            if season.room < 0 {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(Color.primary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            }
                        }
                        .frame(height: max(4, 52 * CGFloat(season.salary) / CGFloat(top)))
                    Text(verbatim: String(season.year)).font(.caption2).monospacedDigit()
                        .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 92, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Cap charge by year"))
        .accessibilityValue(Text(verbatim: seasons.map { "\($0.year) \(money($0.salary))" }.joined(separator: ", ")))
        .accessibilityIdentifier("contract-charge-bars")
    }
}

/// What an offer was worth to the player per year against what he asked for, as one bar with his ask marked.
struct WorthGauge: View {
    /// Thousands of dollars per year.
    let worth, ask: Int
    /// What the offer he signed elsewhere was worth to him.
    var rival: Int? = nil

    var body: some View {
        let top = Double(max(worth, ask, rival ?? 0, 1)) * 1.08
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(uiColor: .tertiarySystemFill))
                    Capsule().fill(Color.primary)
                        .frame(width: max(0, proxy.size.width * CGFloat(Double(max(worth, 0)) / top)))
                    Rectangle().fill(Color(uiColor: .systemBackground))
                        .frame(width: 4, height: 14)
                        .offset(x: proxy.size.width * CGFloat(Double(ask) / top) - 2)
                    Rectangle().fill(Color.primary)
                        .frame(width: 2, height: 22)
                        .offset(x: proxy.size.width * CGFloat(Double(ask) / top) - 1)
                }
            }
            .frame(height: 14)
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "Worth to him \(money(worth))")
                Spacer(minLength: 8)
                Text(verbatim: "His ask \(money(ask))")
            }
            .font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color.primary)
            if let rival {
                Text(verbatim: "The offer he took was worth \(money(rival))").font(.caption).monospacedDigit()
                    .foregroundStyle(Color.primary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Worth to him against his ask"))
        .accessibilityValue(Text(verbatim: "\(money(worth)) against \(money(ask))" + (rival.map { ", he took \(money($0))" } ?? "")))
        .accessibilityIdentifier("offer-answer-gauge")
    }
}
