import Foundation

public extension Career {
    /// What last week's results settled in a club's playoff race: a clinched bye, division or berth, or
    /// elimination (#514). Nil when the week changed nothing, before any game, and once the regular season
    /// is over. It is read from the schedule alone, so nothing is saved and no random draw is made.
    func playoffNews(for club: Int) -> String? {
        guard !seasonEnded, (2...18).contains(week), clubs.indices.contains(club) else { return nil }
        let last = week - 1
        guard schedule.contains(where: { $0.week == last && $0.played }) else { return nil }
        let now = PlayoffPicture(schedule: schedule, conference: club / 16).guaranteed(club)
        guard let now else { return nil }
        let earlier = schedule.map { game -> Fixture in
            guard game.week == last else { return game }
            var open = game
            open.homeScore = nil
            open.awayScore = nil
            return open
        }
        guard PlayoffPicture(schedule: earlier, conference: club / 16).guaranteed(club) != now else { return nil }
        return now.rawValue
    }

    /// The club's playoff game last week, as a line for the calendar: the result and what follows. Nil when
    /// the club did not play in the round before this week.
    func playoffRoundNews(for club: Int) -> String? {
        guard (20...23).contains(week), clubs.indices.contains(club),
              let last = schedule.first(where: { $0.week == week - 1 && $0.includes(club) && $0.played }),
              let home = last.homeScore, let away = last.awayScore else { return nil }
        let field = PlayoffPicture(schedule: schedule, conference: club / 16)
        // A loss or the title is already worded by the picture.
        guard last.winner == club, week <= 22 else { return field.status(for: club, entering: week) { clubs[$0].name } }
        let won = "Won the \(Career.weekName(last.week).lowercased()) \(max(home, away))–\(min(home, away))"
        guard let next = schedule.first(where: { $0.week == week && $0.includes(club) }) else { return won }
        let rival = clubs[next.home == club ? next.away : next.home].name
        let round = Career.weekName(week).lowercased()
        return won + " · " + (week == 22 ? "Plays \(rival)" : (next.home == club ? "Hosts \(rival)" : "At \(rival)")) + " in the \(round)"
    }
}
