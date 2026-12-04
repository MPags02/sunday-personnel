/// Fresh legs on the defensive front (#297). A defensive end or tackle spends himself on every snap, and once
/// his in-game wear passes the point a lineman carries for two straight snaps, he plays with less power, burst
/// and hand use until he catches his breath. Wear is the game's own snap load (`FootballGame.updateWear`), so a
/// rotated reserve comes in fresh and a starter left out on a long drive fades. Awareness, hands and stamina do not
/// fade: a tired lineman still reads the play, he just cannot win it as often.
enum FrontFatigue {
    /// Wear a lineman carries before it costs him anything: about two straight snaps for an average engine.
    static let onset = 0.30
    /// Rating points of power and burst lost per unit of wear past onset. At the 0.85 rotation point that is 8 points.
    static let physicalLoss = 14.5
    /// Hand use fades half as fast as the legs under it.
    static let techniqueLoss = 7.25

    static func applies(to position: Position) -> Bool { position == .edge || position == .dt }

    /// The lineman as he plays this snap. Everyone else, and a fresh lineman, plays as he is.
    static func worn(_ player: Athlete, wear: Double) -> Athlete {
        guard applies(to: player.position), wear > onset else { return player }
        var tired = player
        tired.skills = worn(player.skills, wear: wear)
        return tired
    }

    /// A lineman's skills, as rated or as read, after this snap's wear. A staff that reads him exactly reads him
    /// tired exactly, so an exact read plays the same game as no read.
    static func worn(_ skills: Skills, wear: Double) -> Skills {
        let excess = wear - onset
        guard excess > 0 else { return skills }
        var tired = skills
        tired.power = max(1, skills.power - physicalLoss * excess)
        tired.speed = max(1, skills.speed - physicalLoss * excess)
        tired.technique = max(1, skills.technique - techniqueLoss * excess)
        return tired
    }
}
