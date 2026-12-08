import SwiftUI

/// Whose file a name opens (#500).
enum PlayerFileTarget: Hashable {
    /// A player the screen already holds.
    case athlete(Athlete)
    /// A player known by his id: his card while he is on file as a current or retired player, or his career
    /// sheet when only his record is.
    case player(Int)
    /// A college prospect on a club's draft board.
    case prospect(club: Int, id: Int)

    var playerID: Int {
        switch self {
        case .athlete(let athlete): athlete.id
        case .player(let id), .prospect(_, let id): id
        }
    }

    private var kind: Int {
        switch self {
        case .athlete: 0
        case .player: 1
        case .prospect: 2
        }
    }

    static func == (a: PlayerFileTarget, b: PlayerFileTarget) -> Bool { a.kind == b.kind && a.playerID == b.playerID }

    func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        hasher.combine(playerID)
    }
}

/// The screen a player's name opens.
struct PlayerFileRoom: View {
    @EnvironmentObject private var store: FrontOffice
    let target: PlayerFileTarget

    var body: some View {
        switch target {
        case .athlete(let athlete):
            AthleteCard(athlete: athlete, line: store.career?.statistics[athlete.id])
        case .player(let id):
            if let game = store.career {
                HonoreeFileRoom(game: game, player: id)
            } else {
                ContentUnavailableView("Player file unavailable", systemImage: "person.crop.rectangle")
            }
        case .prospect(let club, let id):
            ProspectCard(club: club, prospectID: id)
        }
    }
}

private struct OpenPlayerFileKey: EnvironmentKey {
    static let defaultValue: ((PlayerFileTarget) -> Void)? = nil
}

extension EnvironmentValues {
    /// Opens a player's file on the screen that is showing. Nil where no screen can push one.
    var openPlayerFile: ((PlayerFileTarget) -> Void)? {
        get { self[OpenPlayerFileKey.self] }
        set { self[OpenPlayerFileKey.self] = newValue }
    }
}

/// Lets every player name on a screen open his file. The screen owns the push, so it never starts inside a
/// lazy list row, and a name inside a row that opens something else keeps its own tap.
private struct PlayerFiles: ViewModifier {
    @State private var opened: PlayerFileTarget?

    func body(content: Content) -> some View {
        content
            .environment(\.openPlayerFile) { opened = $0 }
            .navigationDestination(item: $opened) { PlayerFileRoom(target: $0) }
    }
}

extension View {
    /// Put on the root of each screen that names players (#500).
    func playerFiles() -> some View { modifier(PlayerFiles()) }

    /// Turns a name into a link to the player's file when the screen knows whose it is.
    @ViewBuilder func opensPlayerFile(_ target: PlayerFileTarget?) -> some View {
        if let target { PlayerFileLink(target: target) { self } } else { self }
    }
}

/// A player's name as a link to his file (#500). Inside a row that opens some other screen the name keeps its
/// own tap: the name opens the file and the rest of the row does what it did before.
struct PlayerFileLink<Label: View>: View {
    @Environment(\.openPlayerFile) private var open
    let target: PlayerFileTarget
    @ViewBuilder let label: () -> Label

    var body: some View {
        if let open {
            Button { open(target) } label: {
                // The tap reaches a little above and below the text without moving anything around it.
                label().padding(.vertical, 8).contentShape(Rectangle()).padding(.vertical, -8)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("player-name-\(target.playerID)")
            .accessibilityHint("Opens the player file")
        } else {
            label()
        }
    }
}
