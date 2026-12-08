import SwiftUI

/// The club's last game on the Office desk (#500): the score by quarter, the game's leaders with their lines,
/// and the box score one tap away. A leader's name opens his file.
struct LastGameCard: View {
    let career: Career
    let club: Int
    let entry: FilmEntry
    @State private var loaded: (request: GameSheetRequest, sheet: GameSheet)?
    @ScaledMetric(relativeTo: .caption) private var quarterWidth: CGFloat = 20
    @ScaledMetric(relativeTo: .headline) private var totalWidth: CGFloat = 34

    /// The game with every snap while it is still the one the club just played, or its archived film.
    private var source: GameSource {
        if let game = career.latestGame, game.homeID == entry.home, game.awayID == entry.away,
           game.homePoints == entry.homePoints, game.awayPoints == entry.awayPoints {
            return .live(game)
        }
        return .film(entry)
    }

    var body: some View {
        let source = self.source
        let request = GameSheetRequest(career: career, source: source)
        let sheet = loaded.flatMap { $0.request == request ? $0.sheet : nil }
        let labels = sheet?.quarterLabels ?? []
        let result = entry.result(for: club, in: career)
        NavigationLink {
            GameDayRoom(source: source, career: career, opening: .box)
        } label: {
            DeskCard {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(verbatim: "LAST GAME · \(Career.weekName(entry.week).uppercased())")
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        ForEach(labels, id: \.self) { label in
                            Text(verbatim: label).frame(width: quarterWidth)
                        }
                        Text(verbatim: "F").frame(width: totalWidth, alignment: .trailing)
                    }
                    .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                    line(club: entry.away, points: entry.awayPoints, won: entry.awayPoints > entry.homePoints,
                         quarters: sheet?.quarterPoints(for: entry.away) ?? [])
                    line(club: entry.home, points: entry.homePoints, won: entry.homePoints > entry.awayPoints,
                         quarters: sheet?.quarterPoints(for: entry.home) ?? [])
                    if let sheet {
                        let stars = sheet.topPerformers
                        if !stars.isEmpty {
                            Divider()
                            ForEach(stars) { player in
                                PersonRow(person: sheet.person(player.id, in: career), portrait: 30, file: .player(player.id))
                            }
                        }
                    }
                    Divider()
                    HStack(spacing: 8) {
                        Text(verbatim: result).font(.subheadline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 4)
                        DeskPill(title: "Box score")
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Last game · \(Career.weekName(entry.week))"))
        .accessibilityValue(Text(verbatim: result))
        .accessibilityHint("Opens the box score")
        .accessibilityIdentifier("office-last-game")
        .task(id: request) {
            guard loaded?.request != request,
                  let sheet = await GameSheetReader.shared.sheet(for: source, in: career),
                  !Task.isCancelled else { return }
            loaded = (request, sheet)
        }
    }

    private func line(club: Int, points: Int, won: Bool, quarters: [Int]) -> some View {
        HStack(spacing: 6) {
            ClubCrest(club: club).frame(width: 22, height: 22)
            Text(verbatim: career.clubs[club].name).font(.subheadline.weight(won ? .bold : .regular))
                .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            ForEach(Array(quarters.enumerated()), id: \.offset) { _, value in
                Text(verbatim: String(value)).font(.footnote).monospacedDigit()
                    .foregroundStyle(Color.secondary).frame(width: quarterWidth)
            }
            Text(verbatim: String(points)).font(.system(.headline, design: .serif).weight(won ? .bold : .regular))
                .monospacedDigit().foregroundStyle(Color.primary).frame(width: totalWidth, alignment: .trailing)
        }
    }
}
