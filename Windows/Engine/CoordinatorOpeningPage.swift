import Foundation

func returningCoordinatorPage(_ game: Career, screen: String) -> Page {
    var page = Page(screen: screen, title: "Coordinator return", subtitle: "",
                    columns: ["Coach", "Returning job", "Salary"])
    page.actions = [Choice("navigate", "Back to staff", option: "Staff")]
    guard let club = game.userClub, let office = game.staffOffice,
          let id = screen.split(separator: "/").last.flatMap({ Int($0) }),
          let person = office.candidates.first(where: { $0.id == id }),
          let role = office.returningRole(for: person, at: club),
          let incumbent = office.staffs[club].first(where: { $0.role == role }),
          let preview = game.previewStaffHire(.available(id, as: role)) else {
        page.subtitle = "This appointment is unavailable."
        return page
    }
    page.title = person.name
    page.subtitle = "Previously held this job at \(game.clubs[club].name) · Replaces \(incumbent.name)"
    let action = Choice("hire", "Hire as \(role.rawValue.lowercased())", option: role.rawValue,
                        confirm: "Replace \(incumbent.name) with \(person.name) as \(role.rawValue.lowercased())?")
    page.rows = [Entry(key: String(id), cells: [person.name, role.rawValue, money(preview.hire.salary)],
                       detail: preview.summary.joined(separator: "\n"), actions: preview.canHire ? [action] : [])]
    return page
}

func coordinatorOpeningRow(_ job: ActingCoordinator, game: Career, cells: [String]) -> Entry {
    Entry(key: "Opening/\(job.interim)", cells: cells,
          detail: job.departure(in: game) + "\n" + job.coverage(in: game),
          actions: [Choice("navigate", "Review coordinator job", option: "Coordinator opening/\(job.interim)")])
}

func coordinatorOpeningPage(_ game: Career, screen: String) -> Page {
    var page = Page(screen: screen, title: "Coordinator opening", subtitle: "",
                    columns: ["Candidate", "Status", "Permanent salary"])
    page.actions = [Choice("navigate", "Back to staff", option: "Staff")]
    guard let id = screen.split(separator: "/").last.flatMap({ Int($0) }),
          let job = game.actingCoordinatorJobs.first(where: { $0.interim == id }),
          let office = game.staffOffice,
          let acting = office.staffs[job.club].first(where: { $0.id == id }) else {
        page.subtitle = "This job has been filled."
        return page
    }
    page.title = job.role.rawValue
    page.subtitle = job.departure(in: game)
    let candidates = [acting] + office.coordinatorCandidates(for: job.role, at: job.club)
    for person in candidates {
        let current = person.id == id
        let route: StaffHireRoute = current ? .confirmActing(id, as: job.role) : .available(person.id, as: job.role)
        guard let preview = game.previewStaffHire(route) else { continue }
        let detail = [job.coverage(in: game), "If appointed"] + preview.summary
        let action = Choice("chooseCoordinator", "Appoint permanently", option: String(id),
                            confirm: "Appoint \(person.name) as permanent \(job.role.rawValue.lowercased())?")
        page.rows.append(Entry(key: String(person.id),
                               cells: [person.name, current ? "Acting" : (person.role == job.role ? "Available" : "Former coordinator here"),
                                       money(preview.hire.salary)],
                               detail: detail.joined(separator: "\n"), actions: preview.canHire ? [action] : []))
    }
    return page
}
