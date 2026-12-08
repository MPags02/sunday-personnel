import SwiftUI

/// Shared pieces of the League almanac (#487): column labels, bars, tiles and the player row its tables use.

/// A small capital label over a column or a figure.
struct AlmanacLabel: View {
    let text: String
    var body: some View {
        Text(verbatim: text.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color.secondary).lineLimit(1)
    }
}

/// A thin bar for a share of a whole, with an optional mark for a threshold.
struct AlmanacBar: View {
    let fraction: Double
    var tint: Color = Color("PitchAccent")
    var mark: Double? = nil

    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(uiColor: .tertiarySystemFill))
                Capsule().fill(tint).frame(width: max(0, min(1, fraction)) * box.size.width)
                if let mark {
                    Rectangle().fill(Color.primary).frame(width: 2)
                        .offset(x: max(0, min(1, mark)) * box.size.width - 1)
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// One figure with its label, for a row of key numbers.
struct AlmanacTile: View {
    let label, value: String
    var detail: String? = nil
    var tint: Color = Color.primary

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            AlmanacLabel(text: label)
            Text(verbatim: value).font(.system(.title3, design: .serif).bold()).monospacedDigit().foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.7)
            if let detail {
                Text(verbatim: detail).font(.caption2).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A table row for a player: an optional leading label (rank or position), his face, name and one line of detail,
/// then his overall as the GM's club knows it and the row's own figures.
struct AlmanacPlayerRow<Trailing: View>: View {
    let game: Career
    let player: Int
    let club: Int?
    let lead: String?
    let name: String
    let detail: String
    let chip: (text: String, read: Bool)?
    let trailing: Trailing

    init(game: Career, player: Int, club: Int?, lead: String? = nil, name: String, detail: String,
         chip: (text: String, read: Bool)? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.game = game
        self.player = player
        self.club = club
        self.lead = lead
        self.name = name
        self.detail = detail
        self.chip = chip
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 8) {
            if let lead {
                Text(verbatim: lead).font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(Color.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 30, alignment: .leading)
            }
            PlayerFace(career: game, player: player, club: club).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary).lineLimit(1)
                    .minimumScaleFactor(0.8)
                if !detail.isEmpty {
                    Text(verbatim: detail).font(.caption).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 4)
            if let chip { RatingChip(text: chip.text, read: chip.read) }
            trailing
        }
    }
}

/// Sets a screen's title only when the screen stands alone; inside the almanac the almanac keeps its own.
struct AlmanacTitle: ViewModifier {
    let title: String?

    @ViewBuilder func body(content: Content) -> some View {
        if let title { content.navigationTitle(title) } else { content }
    }
}

func almanacOrdinal(_ number: Int) -> String {
    let suffix: String
    switch (number % 100, number % 10) {
    case (11...13, _): suffix = "th"
    case (_, 1): suffix = "st"
    case (_, 2): suffix = "nd"
    case (_, 3): suffix = "rd"
    default: suffix = "th"
    }
    return "\(number)\(suffix)"
}

/// A club's nickname, the last word of its name, for narrow columns. "Magnolia Forge" reads "Forge".
func almanacShortClub(_ game: Career, _ club: Int) -> String {
    guard game.clubs.indices.contains(club) else { return club < 0 ? "Several clubs" : "Unrecorded" }
    return game.clubs[club].name.split(separator: " ").last.map(String.init) ?? game.clubs[club].name
}

/// What the GM's club knows about the players a table names: who is still active, where, and their overall.
struct AlmanacPeople {
    /// The overall the GM's club shows for each active player: exact for its own, a read for everyone else.
    let chips: [Int: String]
    /// The players whose chip is a staff read, not a rating the club knows.
    let reads: Set<Int>
    /// Each active player's club, or -1 for one without a club.
    let clubs: [Int: Int]

    static let none = AlmanacPeople(chips: [:], reads: [], clubs: [:])

    /// A player's chip with whether it is a read, for `RatingChip` and `AlmanacPlayerRow`.
    func chip(_ player: Int) -> (text: String, read: Bool)? {
        chips[player].map { (text: $0, read: reads.contains(player)) }
    }
}

extension LeagueHistoryReader {
    func almanacPeople(in game: Career, players: [Int]) -> AlmanacPeople {
        guard !Task.isCancelled, !players.isEmpty else { return .none }
        let people = game.currentPersonnel()
        var chips: [Int: String] = [:], clubs: [Int: Int] = [:]
        var reads = Set<Int>()
        for id in Set(players) {
            guard let entry = people[id] else { continue }
            clubs[id] = entry.club
            if let observer = game.userClub {
                let line = game.marketLine(for: entry.player, observer: observer)
                chips[id] = line.range
                if line.read { reads.insert(id) }
            }
        }
        return AlmanacPeople(chips: chips, reads: reads, clubs: clubs)
    }

    func activePlayers(in game: Career) -> Set<Int>? {
        guard !Task.isCancelled else { return nil }
        return Set(game.currentPersonnel().keys)
    }
}
