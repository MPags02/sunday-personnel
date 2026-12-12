import Foundation

/// One club's closer look at one skill of a free agent before a guarantee (#193). The evidence narrows only that
/// skill's read, and with it the role projection built from the read. The overall scout range keeps its film width.
public struct CloserLook: Codable, Equatable {
    public let club, playerID, year: Int
    let skill: Int
    public let label: String
    /// Evidence added to this skill's read, in the same snap units as the overall read.
    public let evidence: Int
    public let source: String
}

/// What a closer look costs (#193, cost option 1a): a per-offseason budget for each club's pro staff, answered
/// at once. A better scouting director adds one look. `roundsToAnswer` is the seam for a delayed answer.
public enum CloserLookCost {
    static let roundsToAnswer = 0
    static func budget(scoutQuality: Int) -> Int { scoutQuality >= 75 ? 4 : 3 }
}

/// One skill a closer look could study, and what it would add.
public struct CloserLookOption: Identifiable, Equatable {
    public var id: Int { skill }
    let skill: Int
    public let label: String
    public let source: String
    public let evidence: Int
    public var answerable: Bool { evidence > 0 }
    public var summary: String { "\(label) · \(source)" }
}

extension PersonnelSkill {
    /// The most a closer look adds: a full private workout or interview, or a full study of a skill's tape.
    static let closerLookCap = 160
}

public extension Career {
    /// The offseason that closer looks are counted in.
    internal var closerLookYear: Int { personnelYear }

    internal func closerLooks(by club: Int, on player: Int? = nil) -> [CloserLook] {
        (market?.closerLooks ?? []).filter { $0.club == club && $0.year == closerLookYear && (player == nil || $0.playerID == player) }
    }

    func closerLooksRemaining(for club: Int) -> Int {
        let director = staffMember(.scouting, club: club)?.evaluation ?? 65
        return max(0, CloserLookCost.budget(scoutQuality: director) - closerLooks(by: club).count)
    }

    /// What a closer look at each of the player's report skills can still add for this club. A private workout
    /// measures speed, strength, hands and stamina; an interview measures recognition. The rest can only come from
    /// a deeper study of the tape already filed, which can never exceed what that tape contains.
    func closerLookOptions(for player: Athlete, observer: Int) -> [CloserLookOption] {
        let filed = Set(closerLooks(by: observer, on: player.id).map(\.skill))
        let lines = [statistics[player.id], market?.lastSeason[player.id]].compactMap { $0 }
        return PersonnelSkill.report(at: player.position).map { skill, label in
            if filed.contains(skill.rawValue) {
                return CloserLookOption(skill: skill.rawValue, label: label, source: "Already studied this offseason", evidence: 0)
            }
            let film = lines.map { skill.filmSample(at: player.position, in: $0).count }.reduce(0, +)
            let unit = skill.filmSample(at: player.position, in: PlayerLine()).unit
            let workout = Int((Double(PersonnelSkill.closerLookCap) * skill.workoutWeight).rounded())
            let interview = skill == .awareness ? PersonnelSkill.closerLookCap : 0
            let tape = min(PersonnelSkill.closerLookCap, film)
            if interview >= max(workout, tape), interview > 0 {
                return CloserLookOption(skill: skill.rawValue, label: label, source: "Interview", evidence: interview)
            }
            if workout >= tape, workout > 0 {
                return CloserLookOption(skill: skill.rawValue, label: label, source: "Private workout", evidence: workout)
            }
            if tape > 0 {
                return CloserLookOption(skill: skill.rawValue, label: label, source: "Film study of \(film) \(unit)", evidence: tape)
            }
            return CloserLookOption(skill: skill.rawValue, label: label, source: "Nothing on tape or in a workout can settle it", evidence: 0)
        }
    }

    /// The narrower margin each closer look gives one skill of this club's read.
    internal func closerLookMargins(for player: Athlete, observer: Int, report: ProScoutingReport) -> [PersonnelSkill: Double] {
        closerLookMargins(for: player, observer: observer, margin: report.skillMargin, evidence: report.skillEvidence)
    }

    internal func closerLookMargins(for player: Athlete, observer: Int, margin: Double, evidence: Int) -> [PersonnelSkill: Double] {
        guard margin > 0 else { return [:] }
        var margins: [PersonnelSkill: Double] = [:]
        for look in closerLooks(by: observer, on: player.id) {
            guard let skill = PersonnelSkill(rawValue: look.skill) else { continue }
            let before = 220 + Double(evidence)
            margins[skill] = margin * before / (before + Double(look.evidence))
        }
        return margins
    }

    /// The club's report lines from its closer looks, with its narrowed read of each studied skill.
    func closerLookLines(for player: Athlete, observer: Int) -> [String] {
        let looks = closerLooks(by: observer, on: player.id)
        guard !looks.isEmpty else { return [] }
        let read = staffSkills(of: player, for: observer)
        let report = proScoutingReport(for: player, observer: observer)
        let margins = closerLookMargins(for: player, observer: observer, report: report)
        return looks.compactMap { look in
            guard let skill = PersonnelSkill(rawValue: look.skill) else { return nil }
            let value = Int(read[keyPath: skill.key].rounded())
            let spread = Int((margins[skill] ?? 0).rounded(.up))
            let band = spread > 0 ? "\(max(25, value - spread))–\(min(99, value + spread))" : "\(value)"
            return "Closer look · \(look.label) · \(look.source) · staff read \(band)"
        }
    }

    /// Spend one of the GM club's closer looks on a free agent's skill. The answer is filed at once.
    @discardableResult
    mutating func requestCloserLook(playerID: Int, skill: Int) throws -> CloserLook {
        guard let club = userClub else { throw DealError.notEligible }
        return try fileCloserLook(club: club, playerID: playerID, skill: skill)
    }

    internal mutating func fileCloserLook(club: Int, playerID: Int, skill: Int) throws -> CloserLook {
        guard var m = market, [.freeAgency, .camp].contains(m.phase) else { throw DealError.wrongPhase }
        guard let player = m.freeAgents.first(where: { $0.id == playerID }) else { throw DealError.notEligible }
        guard closerLooksRemaining(for: club) > 0 else { throw DealError.noCloserLooks }
        guard let option = closerLookOptions(for: player, observer: club).first(where: { $0.skill == skill }),
              option.answerable else { throw DealError.notEligible }
        let look = CloserLook(club: club, playerID: playerID, year: closerLookYear, skill: skill, label: option.label,
                              evidence: option.evidence, source: option.source)
        // Looks from an earlier offseason no longer narrow a read, so the save keeps only this one's.
        m.closerLooks = (m.closerLooks ?? []).filter { $0.year == closerLookYear } + [look]
        market = m
        return look
    }

    /// Rival clubs spend the same budget, before bidding, on the free agents they plan to guarantee most (#193).
    /// Each studies its biggest open question it can answer, or else the answerable skill with the most to add.
    /// The choice reads only the club's own report and plan; it draws no random numbers.
    internal mutating func spendRivalCloserLooks(_ plan: RivalMarketPlan, user: Int?) -> Bool {
        var spent = false
        let byClub = Dictionary(grouping: plan.searches.filter { $0.club != user }, by: \.club)
        for club in byClub.keys.sorted() {
            var best: [Int: Int] = [:]
            for search in byClub[club]! {
                for offer in search.candidates where offer.deal.guaranteed > 0 {
                    best[offer.playerID] = max(best[offer.playerID] ?? 0, offer.deal.guaranteed)
                }
            }
            let targets = best.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
            for playerID in targets {
                guard closerLooksRemaining(for: club) > 0 else { break }
                guard closerLooks(by: club, on: playerID).isEmpty,
                      let player = market?.freeAgents.first(where: { $0.id == playerID }) else { continue }
                let options = closerLookOptions(for: player, observer: club).filter(\.answerable)
                let question = freeAgentTraitCall(for: player, observer: club).question?.label
                guard let choice = options.first(where: { $0.label == question })
                        ?? options.max(by: { $0.evidence != $1.evidence ? $0.evidence < $1.evidence : $0.skill > $1.skill })
                else { continue }
                if (try? fileCloserLook(club: club, playerID: playerID, skill: choice.skill)) != nil { spent = true }
            }
        }
        return spent
    }
}
