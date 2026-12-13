import Foundation

/// The head coach's game management (#489), whoever calls the plays. His Evaluation is his judgment of a
/// situation: how reliably he reads fourth downs and tries. His Adaptability keeps the sideline on the play clock.
/// An unknown or average coach manages as before.
extension StaffPlan {
    /// Coach grades run from 46 to 93, so the middle coach sits at 0.695.
    static let ordinaryGameManagement = 0.695

    /// How far this head coach stands from an ordinary game manager, from about -0.235 to +0.235.
    var managementEdge: Double {
        min(0.25, max(-0.25, (gameManagement ?? Self.ordinaryGameManagement) - Self.ordinaryGameManagement))
    }

    /// How far this head coach's judgment of a situation stands from an ordinary coach's, by his Evaluation.
    var judgmentEdge: Double {
        min(0.25, max(-0.25, (situationalJudgment ?? Self.ordinaryGameManagement) - Self.ordinaryGameManagement))
    }

    /// A sure judge acts on what the situation says; an unsure one drifts toward a coin flip.
    /// It scales the odds of a decision without drawing, so the game's random sequence is unchanged.
    var decisionSharpness: Double { 1 + judgmentEdge * 2 }

    /// The chance of taking an option the staff leans toward by `chance`, after this coach's certainty.
    func decided(_ chance: Double) -> Double {
        let bounded = min(0.999, max(0.001, chance))
        let odds = pow(bounded / (1 - bounded), decisionSharpness)
        return odds / (1 + odds)
    }

    /// The chance that the offense burns a timeout before an ordinary snap to beat the play clock or fix a
    /// substitution. NFL clubs used 0.98 timeouts a game outside the last two minutes of the first half and the
    /// last five of the second in 2022-24, lost challenges included, across about 55 snaps (#582). A good manager
    /// wastes about half as many as an ordinary one and a poor one half again as many, the spread of #489.
    var wastedTimeoutChance: Double { 0.027 - managementEdge * 0.052 }

    /// How readily the coach follows the numbers on a long fourth down. Positive lowers the bar to go.
    var fourthDownJudgment: Double { judgmentEdge * 1.2 }
}
