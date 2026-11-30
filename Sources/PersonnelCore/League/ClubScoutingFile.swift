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
        return copy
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
