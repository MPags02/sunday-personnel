import Foundation

public enum BoxStat: String, CaseIterable {
    case points = "Points"
    case passing = "Gross passing yards"
    case rushing = "Rushing yards"
    case firstDowns = "First downs"
    case sacks = "Sacks taken"
    case turnovers = "Turnovers lost"
    case pressured = "Pressured dropbacks"
    case deep = "Deep attempts"
    case penalties = "Accepted penalties"

    /// A contributing play can be worth zero or negative yards. Keep it in the film list.
    public func contribution(_ play: PlayEvent, for club: Int) -> Int? {
        if self == .points { return play.scoringTeam == club && play.points > 0 ? play.points : nil }
        if self == .penalties {
            let offense = play.offenseID == club
            return (offense && play.kind == .offensivePenalty) || (!offense && play.kind == .defensivePenalty) ? 1 : nil
        }
        guard play.offenseID == club else { return nil }
        switch self {
        case .passing: return play.kind == .completion ? play.yards : nil
        case .rushing: return [.run,.scramble,.kneel,.fumble].contains(play.kind) && play.carrierID != nil ? play.yards : nil
        case .firstDowns: return play.firstDown || (play.scoringTeam == club && play.points >= 6 &&
            [.run,.scramble,.completion].contains(play.kind)) ? 1 : nil
        case .sacks: return play.kind == .sack ? 1 : nil
        case .turnovers: return [.interception,.fumble].contains(play.kind) ? 1 : nil
        case .pressured: return play.pass?.pressured == true ? 1 : nil
        case .deep: return play.pass?.target == .downfield ? 1 : nil
        case .points,.penalties: return nil
        }
    }
}
