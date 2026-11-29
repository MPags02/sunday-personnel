import Foundation

func playoffPicturePage(_ career: Career, room: String, user: Int) -> Page {
    let selected = Int(room.split(separator: "/").dropFirst().first ?? "")
    let conference = selected.flatMap { (0..<2).contains($0) ? $0 : nil } ?? user / 16
    let field = PlayoffPicture(schedule: career.schedule, conference: conference)
    let other = conference == 0 ? "Federation" : "Continental"
    let name = { career.clubs[$0].name }
    var page = Page(screen: "Playoff picture/\(conference)", title: field.title,
                    subtitle: "\(field.conferenceName) · Four division winners and three wild cards",
                    columns: ["Club", "Record", "Playoff position"])
    page.actions = [Choice("navigate", other, option: "Playoff picture/\(1 - conference)"),
                    Choice("navigate", "Season schedule", option: "Schedule"), Choice("navigate", "Standings", option: "Standings")]
    guard field.hasResults else {
        page.subtitle = "\(field.conferenceName) · The race opens after the first regular-season results."
        return page
    }
    if let cut = field.cutLine(name: name) { page.subtitle = "\(field.conferenceName) · \(cut)" }
    page.rows = field.order.map { id in
        let status = field.status(for: id, entering: career.week, name: name)
        var detail = [status]
        if let tie = field.tieNote(for: id, name: name) { detail.append(tie) }
        return Entry(key: String(id), cells: [name(id), field.record(for: id), status],
                     detail: detail.joined(separator: "\n"), actions: [Choice("navigate", "Open club report", option: "Club/\(id)")], clubID: id)
    }
    return page
}
