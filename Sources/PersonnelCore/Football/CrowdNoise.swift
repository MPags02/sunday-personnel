import Foundation

/// A visiting offense in a loud stadium works on a silent count and without voice checks (#374).
/// - Its linemen watch the ball rather than hear the cadence, so on a pass their set trails a rush that left on the snap.
///   Run blocks fire forward at the snap and lose nothing, as NFL road run games show.
/// - The passer and his receivers cannot confirm a coverage adjustment at the line, so a route read the two see
///   differently leaves the receiver short of where the throw expects him. Aware pairs lose less.
/// The crowd quiets once a late game is out of reach.
enum CrowdNoise {
    /// Seconds the visiting line's pass set trails the snap at full volume.
    static let silentCountDelay = 0.03
    /// Separation chance a pair of 70-awareness readers lose at full volume.
    static let routeReadLoss = 0.12

    /// The home crowd's volume on a visiting snap, from 0 to 1.
    static func volume(quarter: Int, homeLead: Int) -> Double {
        quarter >= 4 && abs(homeLead) >= 17 ? 0.5 : 1
    }

    static func snapDelay(volume: Double) -> Double { silentCountDelay * volume }

    /// Separation chance lost on a route the passer and receiver must read alike.
    static func readLoss(volume: Double, passer: Athlete, receiver: Athlete) -> Double {
        let awareness = (passer.skills.awareness + receiver.skills.awareness) / 2
        return routeReadLoss * volume * max(0.4, min(1.6, 1 + (70 - awareness) * 0.03))
    }
}
