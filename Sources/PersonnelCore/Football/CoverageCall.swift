import Foundation

/// The defensive coordinator decides how many rush and what the coverage plays behind them as two
/// calls (#66). A fifth rusher can come behind a zone pressure, and four can rush while the
/// backs play man. The staff's scheme sets how often each pairing comes.
enum CoverageCall {
    /// The share of calls with this many rushers that play man behind them, by the staff's scheme.
    /// A man staff still drops into zone pressures; a zone staff still plays man with four on some snaps.
    static func manShare(scheme: Coverage, fiveRushers: Bool, lean: Double = 1) -> Double {
        let base: Double
        switch scheme {
        case .press: base = fiveRushers ? 0.72 : 0.45
        case .disguise: base = fiveRushers ? 0.38 : 0.20
        case .quarters: base = fiveRushers ? 0.30 : 0.15
        }
        return leaned(base, by: lean)
    }

    /// How much the down and distance tilt the coordinator's own calls, as odds against his first-and-ten call (#388).
    /// Short of the sticks on a money down he plays man to take away the quick throw at the marker; at 3rd and 6-9 he
    /// sends more because the throw has to wait for a longer route; on 3rd and long and 2nd and long he sits back and
    /// rallies to the catch. Shares from NFL 2023-24 charting (nflverse participation, dropbacks, 1st and 10 = 1).
    /// Fourth down plays as third down.
    static func situationLean(down: Int, distance: Int) -> (man: Double, blitz: Double) {
        switch down {
        case 2:
            if distance <= 3 { return (1.42, 1.33) }
            if distance <= 6 { return (1.25, 1.25) }
            if distance <= 10 { return (1.10, 0.78) }
            return (0.97, 0.42)
        case 3, 4:
            if distance <= 2 { return (2.56, 1.31) }
            if distance <= 5 { return (2.34, 0.74) }
            if distance <= 9 { return (2.18, 1.56) }
            return (0.83, 0.67)
        default:
            return (1, 1)
        }
    }

    /// A share moved by an odds ratio, so a lean keeps each staff's own tendency and stays inside 0...1.
    static func leaned(_ share: Double, by lean: Double) -> Double {
        guard lean != 1, share > 0, share < 1 else { return share }
        let odds = share / (1 - share) * lean
        return odds / (1 + odds)
    }

    /// The coverage behind the rush. A four-man zone call is the staff's own zone; a Pressure man staff
    /// rolls to its disguised zone. A five-man zone pressure rotates from a two-high look into three deep
    /// and three under, so it plays as Disguised zone, and the blitz assignment fills the vacated duty.
    static func shell(scheme: Coverage, fiveRushers: Bool, draw: Double, lean: Double = 1) -> Coverage {
        if draw < manShare(scheme: scheme, fiveRushers: fiveRushers, lean: lean) { return .press }
        if fiveRushers || scheme == .press { return .disguise }
        return scheme
    }
}
