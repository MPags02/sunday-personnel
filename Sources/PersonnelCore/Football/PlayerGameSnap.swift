/// A touchdown and the ensuing try can each credit the same player with a snap.
public struct PlayerGameSnap: Identifiable {
    public let play: PlayEvent
    public let extraPoint: ExtraPoint?
    public var id: String { extraPoint == nil ? String(play.id) : "\(play.id)-pat" }

    public struct ExtraPoint {
        public let kickingClub: Int
        public let result, role: String
    }
}

public extension GameRecord {
    func snaps(for player: Int) -> [PlayerGameSnap] {
        var snaps: [PlayerGameSnap] = []
        for play in events {
            if play.offensiveUnit.contains(player) || play.defensiveUnit.contains(player) {
                snaps.append(PlayerGameSnap(play: play, extraPoint: nil))
            }
            guard play.extraPointKickerID != nil, let kickingClub = play.scoringTeam,
                  let unit = play.extraPointPersonnel else { continue }
            let role: String
            if let slot = unit.kicking.firstIndex(of: player) {
                switch slot {
                case 0: role = "Kicker"
                case 1: role = "Holder"
                case 2: role = "Long snapper"
                default: role = "Kick protection"
                }
            } else if unit.rushing.contains(player) {
                role = "Kick rush"
            } else {
                continue
            }
            let extraPoint = PlayerGameSnap.ExtraPoint(kickingClub: kickingClub,
                result: play.points == 7 ? "Extra point good" : "Extra point missed", role: role)
            snaps.append(PlayerGameSnap(play: play, extraPoint: extraPoint))
        }
        return snaps
    }
}
