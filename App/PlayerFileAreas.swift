import SwiftUI

/// The areas of a player file (#453). Ratings open first, and each other area is one tap away.
enum PlayerFileArea: String, CaseIterable, Identifiable {
    case ratings = "Ratings", stats = "Stats", development = "Development", contract = "Contract"
    var id: String { rawValue }
}

/// The player file's area chips. They share one row in equal widths (#486). When the text is too large for
/// one row, they form two rows of two.
struct PlayerFileAreaStrip: View {
    let areas: [PlayerFileArea]
    @Binding var selection: PlayerFileArea

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) { ForEach(areas) { chip($0, fills: false) } }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 2), spacing: 6) {
                ForEach(areas) { chip($0, fills: true) }
            }
        }
        .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 2, trailing: 0))
        .listRowBackground(Color.clear)
    }

    private func chip(_ area: PlayerFileArea, fills: Bool) -> some View {
        let selected = area == selection
        return Button { selection = area } label: {
            Text(area.rawValue).font(.subheadline.weight(.semibold)).lineLimit(1)
                .fixedSize(horizontal: !fills, vertical: false)
                .minimumScaleFactor(fills ? 0.7 : 1)
                .padding(.horizontal, fills ? 12 : 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
                .background(selected ? Color.primary : Color(uiColor: .tertiarySystemFill),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        // Borderless lets each chip take its own tap inside one list row.
        .buttonStyle(.borderless)
        .accessibilityIdentifier("player-area-\(area.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A small table of figures: a heading row, then one row per item with the first column as its name.
/// At accessibility text sizes each item stacks as labeled lines, so no figure is squeezed or cut.
struct FigureTable: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let columns: [String]
    let rows: [[String]]

    private func spoken(_ row: [String]) -> String {
        ([row[0]] + zip(columns, row).dropFirst().map { "\($0) \($1)" }).joined(separator: ", ")
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(rows.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: rows[index][0]).font(.subheadline.weight(.semibold))
                        ForEach(1..<columns.count, id: \.self) { column in
                            Text(verbatim: "\(columns[column]) \(rows[index][column])").monospacedDigit()
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: spoken(rows[index])))
                }
            }
        } else {
            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    ForEach(columns.indices, id: \.self) { column in
                        Text(verbatim: columns[column]).font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
                            .frame(maxWidth: column == 0 ? .infinity : nil, alignment: column == 0 ? .leading : .trailing)
                    }
                }
                .accessibilityHidden(true)
                Divider()
                ForEach(rows.indices, id: \.self) { index in
                    GridRow {
                        ForEach(columns.indices, id: \.self) { column in
                            Text(verbatim: rows[index][column]).monospacedDigit()
                                .frame(maxWidth: column == 0 ? .infinity : nil, alignment: column == 0 ? .leading : .trailing)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: spoken(rows[index])))
                }
            }
            .padding(.vertical, 2)
        }
    }
}

/// A signed player's money, plainly: what is left to pay, how much of it is guaranteed, and each year.
struct ContractTermsRows: View {
    let career: Career
    let playerID: Int

    var body: some View {
        let lines = career.contractYearLines(for: playerID)
        if !lines.isEmpty {
            FileTiles(tiles: [
                FileTile(label: "Salary left", value: money(lines.reduce(0) { $0 + $1.salary }),
                         identifier: "contract-salary-remaining"),
                FileTile(label: "Guaranteed", value: money(lines.reduce(0) { $0 + $1.guaranteed }),
                         identifier: "contract-guaranteed-remaining"),
                FileTile(label: "Years left", value: String(lines.count), identifier: "contract-years-left"),
            ])
            if let market = career.market, market.remainingBonus(for: playerID) > 0 {
                LabeledContent("Restructure bonus cap charge", value: money(market.scheduledBonus(for: playerID)))
                    .accessibilityIdentifier("contract-bonus-current")
            }
            FigureTable(columns: ["Year", "Salary", "Guaranteed"], rows: lines.map {
                [String($0.year) + ($0.fromExtension ? " (extension)" : ""), money($0.salary), money($0.guaranteed)]
            })
            .accessibilityIdentifier("contract-years")
        }
    }
}

/// The release row for one of the GM's own players: the button, or the reason it is closed.
struct ReleaseRow: View {
    let career: Career
    let playerID: Int
    @Binding var releasing: Bool

    var body: some View {
        if let reason = career.releaseBlock(for: playerID) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Release unavailable")
                Text(reason).font(.caption).foregroundStyle(Color.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("release-unavailable")
        } else {
            Button("Release player", role: .destructive) { releasing = true }
                .accessibilityIdentifier("release-player")
        }
    }
}

/// Confirms a release after showing what it costs: the salary and guarantee he holds, the dead cap this year
/// and later, the cap savings, and the cap room before and after (#453).
struct ReleaseSheet: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let playerID: Int

    var body: some View {
        NavigationStack {
            List {
                if let career = store.career, let club = career.userClub,
                   let player = career.clubs[club].players.first(where: { $0.id == playerID }),
                   let quote = career.releaseQuote(for: playerID) {
                    Section {
                        MarketLineText(line: career.marketLine(for: player, observer: club))
                        FileTiles(tiles: [
                            FileTile(label: "Salary this season", value: money(quote.salary), identifier: "release-salary"),
                            FileTile(label: "Guaranteed owed", value: money(quote.guaranteed), identifier: "release-guaranteed"),
                        ])
                    }
                    Section("If you release him") {
                        FigureTable(columns: ["Year", "Dead cap", "Cap savings"], rows: quote.years.map {
                            [String($0.year), money($0.deadCap), money($0.savings)]
                        })
                        .accessibilityIdentifier("release-cap-years")
                        SheetFact(label: "Cap room now", value: money(quote.capRoomNow))
                        SheetFact(label: "Cap room after release", value: money(quote.capRoomAfter), strong: true,
                                  alert: quote.capRoomAfter < 0)
                            .accessibilityIdentifier("release-room-after")
                        if quote.waivers {
                            SheetNote(tag: "Waivers", tone: .info,
                                      text: "He goes on waivers first. If another club claims him, it takes over his contract and the dead cap comes off your books.")
                        }
                    }
                    Section {
                        Button("Release \(player.name)", role: .destructive) {
                            store.edit(done: "\(player.name) released") { try $0.release(playerID) }
                            dismiss()
                        }
                        .disabled(store.busy)
                        .accessibilityIdentifier("confirm-release")
                    }
                } else {
                    Text(store.career?.releaseBlock(for: playerID) ?? "This player is no longer on your roster.")
                }
            }
            .navigationTitle("Release player").playerFiles()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Keep player") { dismiss() }.accessibilityIdentifier("keep-player")
                }
            }
        }
    }
}

/// Whether a player's filed overall rose, held or fell over his last completed season.
enum RatingTrend: String {
    case progressing = "Progressing", stagnant = "Stagnant", declining = "Declining"

    /// The last two season-end overalls on file, oldest first.
    init?(grades: [Int]) {
        guard grades.count >= 2 else { return nil }
        let change = grades[grades.count - 1] - grades[grades.count - 2]
        self = change >= 2 ? .progressing : change <= -2 ? .declining : .stagnant
    }
}
