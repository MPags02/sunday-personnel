import Foundation

func coachingHistoryPage(_ career: Career, room: String) -> Page {
    let appointments = career.staffOffice?.appointments ?? []
    let years = Set(appointments.map(\.year)).sorted(by: >)
    let requestedYear = room.split(separator: "/").last.flatMap { Int($0) }
    let year = requestedYear.flatMap { years.contains($0) ? $0 : nil } ?? years.first
    let moves = appointments.filter { $0.year == year }
    // A historic appointment stores its season file. Spring reviews belong to the
    // season just completed; older records cannot distinguish an exact hiring date.
    var page = Page(screen: room, title: "Coaching history",
                    subtitle: year.map { "\($0) season file · \(moves.count) \(moves.count == 1 ? "appointment" : "appointments")" } ?? "No recorded appointments",
                    columns: ["Coach", "Job", "Club"])
    page.actions = [Choice("navigate", "League history", option: "History")]
    guard let year, let index = years.firstIndex(of: year) else { return page }
    if index > 0 {
        let newer = years[index - 1]
        page.actions.append(Choice("navigate", "\(newer) moves", option: "History/Coaches/\(newer)"))
    }
    if index + 1 < years.count {
        let earlier = years[index + 1]
        page.actions.append(Choice("navigate", "\(earlier) moves", option: "History/Coaches/\(earlier)"))
    }
    page.rows = moves.enumerated().reversed().compactMap { offset, job in
        guard career.clubs.indices.contains(job.club) else { return nil }
        let team = career.clubs[job.club].name
        var details = ["\(job.jobTitle) · \(team)"]
        if let source = job.previousClub, career.clubs.indices.contains(source) {
            details.append(source == job.club ? "Promoted within the club" : "Joined from \(career.clubs[source].name)")
        }
        if let mentor = job.mentor { details.append("Previously on \(mentor)’s staff") }
        return Entry(key: "\(year)-\(offset)", cells: [job.name, job.jobTitle, team],
                     detail: details.joined(separator: "\n"), clubID: job.club)
    }
    return page
}
