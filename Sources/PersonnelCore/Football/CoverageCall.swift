import Foundation

/// The defensive coordinator decides how many rush and what the coverage plays behind them as two
/// calls (#66). A fifth rusher can come behind a zone pressure, and four can rush while the
/// backs play man. The staff's scheme sets how often each pairing comes.
enum CoverageCall {
    /// The share of calls with this many rushers that play man behind them, by the staff's scheme.
    /// A man staff still drops into zone pressures; a zone staff still plays man with four on some snaps.
    static func manShare(scheme: Coverage, fiveRushers: Bool) -> Double {
        switch scheme {
        case .press: return fiveRushers ? 0.72 : 0.45
        case .disguise: return fiveRushers ? 0.38 : 0.20
        case .quarters: return fiveRushers ? 0.30 : 0.15
        }
    }

    /// The coverage behind the rush. A four-man zone call is the staff's own zone; a Pressure man staff
    /// rolls to its disguised zone. A five-man zone pressure rotates from a two-high look into three deep
    /// and three under, so it plays as Disguised zone, and the blitz assignment fills the vacated duty.
    static func shell(scheme: Coverage, fiveRushers: Bool, draw: Double) -> Coverage {
        if draw < manShare(scheme: scheme, fiveRushers: fiveRushers) { return .press }
        if fiveRushers || scheme == .press { return .disguise }
        return scheme
    }
}
