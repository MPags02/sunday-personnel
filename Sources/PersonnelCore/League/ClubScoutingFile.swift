import Foundation

struct ClubScoutingFile: Codable, Equatable {
    var visits: [ScoutVisit] = []
    var pinned = false
    var role: String?
    var isEmpty: Bool { visits.isEmpty && !pinned && role == nil }
}

extension Prospect {
    /// Keep the existing working-board fields ready for the active club. Inactive files stay with the prospect through the draft.
    mutating func openScoutingFile(for destination: Int?, previous: Int?) {
        var files = otherClubFiles ?? [:]
        let knownAuthors = Set(visits.compactMap(\.observingClub))
        let owner = workingClub ?? previous ?? (knownAuthors.count == 1 ? knownAuthors.first : nil)
            ?? (selectionProjection != nil ? teamID : nil)
        var current = ClubScoutingFile(pinned: pinned, role: boardRole)
        var unknown = earlierUnverifiedFile ?? ClubScoutingFile()
        for visit in visits {
            if let author = visit.observingClub ?? owner {
                if author == owner { current.visits.append(visit) }
                else { files[author, default: ClubScoutingFile()].visits.append(visit) }
            } else { unknown.visits.append(visit) }
        }
        if let owner {
            if !current.isEmpty { files[owner] = current }
        } else {
            unknown.pinned = unknown.pinned || pinned
            if let boardRole { unknown.role = boardRole }
        }
        let visible = destination.flatMap { files.removeValue(forKey: $0) } ?? ClubScoutingFile()
        visits = visible.visits
        pinned = visible.pinned
        boardRole = visible.role
        workingClub = destination
        otherClubFiles = files.isEmpty ? nil : files
        earlierUnverifiedFile = unknown.isEmpty ? nil : unknown
    }

    func collegeCopy(for club: Int?, previous: Int?) -> Self {
        var copy = self
        copy.openScoutingFile(for: club, previous: previous)
        if teamID != club {
            copy.selectionProjection = nil
            copy.selectionRationale = nil
            copy.openQuestion = nil
        }
        copy.otherClubFiles = nil
        copy.earlierUnverifiedFile = nil
        if let filedSkillRatings {
            copy.filedSkillRatings = club.flatMap { id in filedSkillRatings[id].map { [id: $0] } } ?? [:]
        }
        return copy
    }

    func rivalDraftGrade(for role: PlayerRole, club: Int, scout: StaffMember?) -> Int {
        rivalDraftEstimate(for: role, club: club, scout: scout).midpoint
    }

    func rivalDraftEstimate(for role: PlayerRole, club: Int, scout: StaffMember?) -> ScoutingEstimate {
        let own = visits.isEmpty && otherClubFiles?[club] == nil ? self : collegeCopy(for: club, previous: nil)
        // As on a professional read, a director who specializes in the position reads it more sharply.
        let quality = (scout?.evaluation ?? 65) + (scout?.specialty == athlete.position ? 8 : 0)
        guard let assignment = own.assignment(for: role) else {
            if !own.visits.isEmpty { return own.scoutingEstimate(observer: club, role: role) }
            // With no visit, only the prospect's observed tendencies move the club's overall read.
            let read = roleRead(role, base: Double(Evaluation.grade(scoutedAthlete, observer: club, scoutQuality: quality)), measurements: [])
            return ScoutingEstimate(midpoint: max(25, min(99, Int(read.center.rounded()))), uncertainty: 12)
        }
        let testing = own.visits.filter { $0.method != .film }
        let measurements = testing.isEmpty ? [] : own.individualRatings(observer: club, using: testing)
        // Film a GM's office filed on this role keeps the read its board showed, built on the ordinary director's prior.
        let filed = own.visits.contains { $0.method == .film && $0.roleName == role.name }
        let prior = own.initialRoleReading(role, observer: club, measurements: measurements, scoutQuality: filed ? 65 : quality)
        let weight = (scout?.evaluation ?? 65) * 2 + (scout?.specialty == athlete.position ? 90 : 0) + (scout?.scoutingRegion == region ? 45 : 0)
        // A filed film visit replaces the current staff's read of the same assignment. Its workout and interview refine the prior.
        let film = own.visits.first { $0.method == .film && $0.roleName == role.name }?.filmReading
            ?? (assignment.reps > 0 ? assignment.reading(role: role, staff: weight, observer: club, playerID: id) : nil)
        let estimate = film?.combined(with: prior) ?? prior
        return ScoutingEstimate(midpoint: min(99, max(25, Int(estimate.center.rounded()))),
                                uncertainty: max(2, Int(ceil(1.5 * sqrt(estimate.variance)))))
    }
}

extension Career {
    /// Earlier saves stored an appointment year but no date for pins and board roles.
    /// A switch during the class year leaves those notes unattributed unless the visit itself names its club.
    func previousScoutingClub(for classYear: Int) -> Int? {
        var previous: Int?, current: Int?
        for event in staffOffice?.jobs ?? [] {
            guard let separator = event.firstIndex(of: " "), let date = Int(event[..<separator]), date <= classYear,
                  let club = clubs.first(where: { event == "\(date) · Hired by \($0.name)." }) else { continue }
            if date < classYear { previous = club.id }
            current = club.id
        }
        if let previous, let current, previous != current { return nil }
        return current ?? userClub
    }

    mutating func changeScoutingOffice(to destination: Int?, previous: Int?) {
        guard var office = draft else { return }
        let former = office.activeScoutingClub ?? previous
        for index in office.board.indices { office.board[index].openScoutingFile(for: destination, previous: former) }
        for index in office.selected.indices { office.selected[index].openScoutingFile(for: destination, previous: former) }
        office.activeScoutingClub = destination
        office.filesBelongToClubs = true
        draft = office
    }

    mutating func restoreScoutingOffice() {
        guard let office = draft, office.filesBelongToClubs != true else { return }
        changeScoutingOffice(to: userClub, previous: previousScoutingClub(for: office.year))
    }
}
