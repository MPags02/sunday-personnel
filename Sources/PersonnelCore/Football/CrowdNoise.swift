import Foundation

/// A visiting offense in a loud stadium works on a silent count (#374). Its linemen watch the ball rather than hear
/// the cadence, so on a pass their set trails a rush that left on the snap. The crowd quiets once a late game is out
/// of reach. Run blocks fire forward at the snap and lose nothing, as NFL road run games show.
enum CrowdNoise {
    /// Seconds the visiting line's pass set trails the snap at full volume.
    static let silentCountDelay = 0.10

    /// The home crowd's volume on a visiting snap, from 0 to 1.
    static func volume(quarter: Int, homeLead: Int) -> Double {
        quarter >= 4 && abs(homeLead) >= 17 ? 0.5 : 1
    }

    static func snapDelay(quarter: Int, homeLead: Int) -> Double {
        silentCountDelay * volume(quarter: quarter, homeLead: homeLead)
    }
}
