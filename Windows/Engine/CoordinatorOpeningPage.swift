import Foundation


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
    let candidates = [acting] + office.candidates.filter { $0.role == job.role }
    for person in candidates {
        let current = person.id == id
        let route: StaffHireRoute = current ? .confirmActing(id, as: job.role) : .available(person.id, as: job.role)
        guard let preview = game.previewStaffHire(route) else { continue }
        let detail = [job.coverage(in: game), "If appointed"] + preview.summary
        let action = Choice("chooseCoordinator", "Appoint permanently", option: String(id),
                            confirm: "Appoint \(person.name) as permanent \(job.role.rawValue.lowercased())?")
        page.rows.append(Entry(key: String(person.id),
                               cells: [person.name, current ? "Acting" : "Available", money(person.salary)],
                               detail: detail.joined(separator: "\n"), actions: preview.canHire ? [action] : []))
    }
    return page
}
