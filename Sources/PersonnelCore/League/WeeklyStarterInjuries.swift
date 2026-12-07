import Foundation

public struct WeeklyStarterInjuries {
    public let players: [Athlete]
    /// The club's own overall for each player, shown beside his name.
    public var overalls: [Int: String] = [:]
    /// The medical staff's report for each player (#353), when one was saved.
    public var labels: [Int: String] = [:]

    public func absence(_ player: Athlete) -> String { labels[player.id] ?? Self.absence(player) }

    public static func absence(_ player: Athlete) -> String {
        "Out \(player.weeksOut) \(player.weeksOut == 1 ? "week" : "weeks")"
    }

    public var title: String {
        if players.count == 1, let player = players.first {
            let overall = overalls[player.id].map { " · \($0)" } ?? ""
            return "\(player.position.rawValue) \(player.name)\(overall) · \(absence(player))"
        }
        return "\(players.count) starters injured"
    }
}

public extension Career {
    func weeklyStarterInjuries(for club: Int) -> WeeklyStarterInjuries? {
        guard market?.phase == .season, week > 1, clubs.indices.contains(club) else { return nil }
        let recordedStops = Set((calendarEvents ?? []).filter { $0.subject == .injury }.compactMap(\.playerID))
        let players = clubs[club].players.filter { player in
            guard player.weeksOut > 0 else { return false }
            let injury = medicalArchive.live?[player.id]?.last { record in
                record.club == club && record.year == year && !record.preseason && record.week == week - 1
            }
            // The original game report remembers who was starting before the injury.
            // Older calendars can also explicitly identify a starter they stopped for.
            return injury?.followUp?.otherStarters != nil || (userClub == club && recordedStops.contains(player.id))
        }
        guard !players.isEmpty else { return nil }
        var labels: [Int: String] = [:]
        for player in players { if let status = injuryStatus(of: player), status.kind != nil { labels[player.id] = status.label } }
        return WeeklyStarterInjuries(players: players, overalls: Dictionary(uniqueKeysWithValues: players.map {
            ($0.id, marketLine(for: $0, observer: club).overall)
        }), labels: labels)
    }

    /// Named starter injuries get one live roster link, including after a calendar stop.
    var officeCalendarEvents: [CalendarEvent]? {
        guard market?.phase == .season else { return calendarEvents }
        return calendarEvents?.filter { $0.subject != .injury || $0.playerID == nil }
    }
}
