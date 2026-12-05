import Foundation

/// The league editor (#279). Editing is an explicit mode, separate from normal play: it shows and changes true ratings and the
/// hidden ceiling for any player, so the first edit marks the career as edited for good. Studies and fixtures never use an
/// edited career. Edits draw no random numbers.
public struct EditorEntry: Codable, Equatable, Identifiable {
    public var id: Int
    public let year: Int
    public let period: String
    public let summary: String
}

public struct EditorLog: Codable, Equatable {
    public internal(set) var entries: [EditorEntry] = []
    /// The most recent edits kept in the save. The career stays marked as edited after older entries roll off.
    static let kept = 200
    public internal(set) var total = 0
}

public enum EditorError: String, Error, LocalizedError {
    case notFound = "The editor could not find that record."
    case name = "Enter a name of 1 to 40 characters."
    case age = "Enter an age from 20 to 45."
    case staffRating = "Staff ratings run from 30 to 99."
    public var errorDescription: String? { rawValue }
}

/// A player's editable record, with true ratings and the hidden ceiling.
public struct PlayerEdit: Equatable {
    public var name: String
    public var age: Int
    public var skills: Skills
    public var ceiling: Skills

    public static let ratingRange = 20.0...99.0
    public static let ageRange = 20...45
}

/// A staff member's editable record.
public struct StaffEdit: Equatable {
    public var name: String
    public var teaching, adaptation, evaluation: Int
    public var attack: Attack
    public var defense: Coverage
    public var specialty: Position

    public static let ratingRange = 30...99
}

public struct EditorPlayerRow: Identifiable, Equatable {
    public var id: Int { athlete.id }
    public let athlete: Athlete
    /// Where the player is now: a club, free agency, a reserve list or the draft class.
    public let place: String
}

extension Skills {
    static let editorKeys: [WritableKeyPath<Skills, Double>] = [\.power, \.speed, \.technique, \.awareness, \.hands, \.stamina]

    func clamped(to range: ClosedRange<Double>, keeping original: Skills) -> Skills {
        var result = self
        for key in Self.editorKeys where self[keyPath: key] != original[keyPath: key] {
            result[keyPath: key] = min(range.upperBound, max(range.lowerBound, self[keyPath: key].rounded()))
        }
        return result
    }
}

extension Career {
    public var isEdited: Bool { (editorLog?.total ?? 0) > 0 }
    /// Studies, fixtures and balance checks use only standard, unedited careers.
    public var isStudyEligible: Bool { !isEdited && !isCustomLeague }

    /// Every player the editor can reach, with where he is now. Retired players and archived records stay as they were.
    public func editorPlayers() -> [EditorPlayerRow] {
        var rows: [EditorPlayerRow] = []
        for club in clubs { rows += club.players.map { EditorPlayerRow(athlete: $0, place: club.name) } }
        if let reserves = market?.reserves {
            for (club, players) in reserves.practice.sorted(by: { $0.key < $1.key }) {
                rows += players.map { EditorPlayerRow(athlete: $0, place: "\(clubs[club].name) practice squad") }
            }
            for (club, players) in reserves.injured.sorted(by: { $0.key < $1.key }) {
                rows += players.map { EditorPlayerRow(athlete: $0, place: "\(clubs[club].name) injured reserve") }
            }
            rows += reserves.waivers.map { EditorPlayerRow(athlete: $0.athlete, place: "Waivers") }
        }
        rows += (market?.freeAgents ?? []).map { EditorPlayerRow(athlete: $0, place: "Free agent") }
        rows += (draft?.board ?? []).filter { $0.teamID == nil }.map { EditorPlayerRow(athlete: $0.athlete, place: "\($0.school) prospect") }
        var seen = Set<Int>()
        return rows.filter { seen.insert($0.id).inserted }
    }

    public func playerEdit(for id: Int) -> PlayerEdit? {
        guard let player = editorPlayers().first(where: { $0.id == id })?.athlete else { return nil }
        return PlayerEdit(name: player.name, age: player.age, skills: player.skills, ceiling: hiddenCeiling(of: player))
    }

    public func staffEdit(for id: Int) -> StaffEdit? {
        guard let member = staffMember(id) else { return nil }
        return StaffEdit(name: member.name, teaching: member.teaching, adaptation: member.adaptation, evaluation: member.evaluation,
                         attack: member.attack, defense: member.defense, specialty: member.specialty)
    }

    /// Apply a player edit. Ratings stay on the 20 to 99 scale and the ceiling never sits below a current rating.
    public mutating func applyPlayerEdit(_ id: Int, _ edit: PlayerEdit) throws {
        let name = try Self.editorName(edit.name)
        guard PlayerEdit.ageRange.contains(edit.age) else { throw EditorError.age }
        guard let before = editorPlayers().first(where: { $0.id == id })?.athlete else { throw EditorError.notFound }
        // Only changed ratings snap to whole numbers on the scale, so an untouched rating keeps its exact value.
        let oldCeiling = hiddenCeiling(of: before)
        let skills = edit.skills.clamped(to: PlayerEdit.ratingRange, keeping: before.skills)
        var ceiling = edit.ceiling.clamped(to: PlayerEdit.ratingRange, keeping: oldCeiling)
        for key in Skills.editorKeys { ceiling[keyPath: key] = max(ceiling[keyPath: key], skills[keyPath: key]) }
        var changes: [String] = []
        if name != before.name { changes.append("renamed \(before.name)") }
        if edit.age != before.age { changes.append("age \(before.age) to \(edit.age)") }
        if skills != before.skills { changes.append("ratings") }
        if ceiling != oldCeiling { changes.append("ceiling") }
        guard !changes.isEmpty else { return }
        updatePlayer(id) { player in
            player.name = name
            player.age = edit.age
            player.skills = skills
            player.ceiling = ceiling
        }
        fileEdit("\(name), \(before.position.rawValue): " + changes.joined(separator: ", "))
    }

    public mutating func applyStaffEdit(_ id: Int, _ edit: StaffEdit) throws {
        let name = try Self.editorName(edit.name)
        guard [edit.teaching, edit.adaptation, edit.evaluation].allSatisfy(StaffEdit.ratingRange.contains) else { throw EditorError.staffRating }
        guard var office = staffOffice, let before = staffMember(id) else { throw EditorError.notFound }
        guard let current = staffEdit(for: id), current != StaffEdit(name: name, teaching: edit.teaching, adaptation: edit.adaptation,
                                                                     evaluation: edit.evaluation, attack: edit.attack,
                                                                     defense: edit.defense, specialty: edit.specialty) else { return }
        func apply(_ member: inout StaffMember) {
            member.name = name
            member.teaching = edit.teaching
            member.adaptation = edit.adaptation
            member.evaluation = edit.evaluation
            member.attack = edit.attack
            member.defense = edit.defense
            member.specialty = edit.specialty
        }
        for club in office.staffs.indices {
            for index in office.staffs[club].indices where office.staffs[club][index].id == id { apply(&office.staffs[club][index]) }
        }
        for index in office.candidates.indices where office.candidates[index].id == id { apply(&office.candidates[index]) }
        staffOffice = office
        // A head coach's name also stands on his club's owner record.
        for club in office.staffs.indices where office.staffs[club].contains(where: { $0.id == id && $0.role == .head }) {
            offices[club].coach = name
        }
        fileEdit("\(name), \(before.role.rawValue): staff record")
    }

    public mutating func renameClub(_ id: Int, to newName: String) throws {
        guard clubs.indices.contains(id) else { throw EditorError.notFound }
        let name = try Self.editorName(newName)
        let before = clubs[id].name
        guard name != before else { return }
        clubs[id].name = name
        fileEdit("\(before) renamed \(name)")
    }

    /// Every staff member the editor can reach: club staffs, then the candidate pool.
    public func editorStaff() -> [(member: StaffMember, place: String)] {
        guard let office = staffOffice else { return [] }
        var rows: [(member: StaffMember, place: String)] = []
        for (club, staff) in office.staffs.enumerated() { rows += staff.map { ($0, clubs[club].name) } }
        rows += office.candidates.map { ($0, "Available") }
        return rows
    }

    private func staffMember(_ id: Int) -> StaffMember? {
        editorStaff().first { $0.member.id == id }?.member
    }

    static func editorName(_ text: String) throws -> String {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...40).contains(name.count) else { throw EditorError.name }
        return name
    }

    private mutating func updatePlayer(_ id: Int, _ change: (inout Athlete) -> Void) {
        for club in clubs.indices {
            for index in clubs[club].players.indices where clubs[club].players[index].id == id { change(&clubs[club].players[index]) }
        }
        if var m = market {
            for index in m.freeAgents.indices where m.freeAgents[index].id == id { change(&m.freeAgents[index]) }
            if var reserves = m.reserves {
                for club in reserves.practice.keys {
                    for index in reserves.practice[club]!.indices where reserves.practice[club]![index].id == id { change(&reserves.practice[club]![index]) }
                }
                for club in reserves.injured.keys {
                    for index in reserves.injured[club]!.indices where reserves.injured[club]![index].id == id { change(&reserves.injured[club]![index]) }
                }
                for index in reserves.waivers.indices where reserves.waivers[index].id == id { change(&reserves.waivers[index].athlete) }
                m.reserves = reserves
            }
            market = m
        }
        if var office = draft {
            for index in office.board.indices where office.board[index].id == id { change(&office.board[index].athlete) }
            draft = office
        }
    }

    private mutating func fileEdit(_ summary: String) {
        var log = editorLog ?? EditorLog()
        log.total += 1
        log.entries.append(EditorEntry(id: log.total, year: personnelYear, period: calendarPeriod, summary: summary))
        if log.entries.count > EditorLog.kept { log.entries.removeFirst(log.entries.count - EditorLog.kept) }
        editorLog = log
    }
}

/// One editable rating, named the way the scouting report names it at the player's position.
public struct EditorSkillField: Identifiable {
    public let id: Int
    public let label: String
    public let key: WritableKeyPath<Skills, Double>
}

extension PlayerEdit {
    /// The position's scouted ratings first, then the ratings it uses least, so all six can be edited.
    public static func fields(at position: Position) -> [EditorSkillField] {
        let named = PersonnelSkill.report(at: position)
        let generic: [(PersonnelSkill, String)] = [(.power, "Power"), (.speed, "Speed"), (.technique, "Technique"),
                                                   (.awareness, "Awareness"), (.hands, "Hands"), (.stamina, "Stamina")]
        let listed = Set(named.map(\.0.rawValue))
        return (named + generic.filter { !listed.contains($0.0.rawValue) }).map {
            EditorSkillField(id: $0.0.rawValue, label: $0.1, key: $0.0.key)
        }
    }

    /// The true overall these ratings give at the position.
    public func overall(at position: Position) -> Int { Int(skills.grade(at: position).rounded()) }
}
