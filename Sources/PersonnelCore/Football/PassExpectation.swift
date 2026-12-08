import Foundation

/// How sure a defense is that a pass is coming, from the down and distance alone. On first and ten an NFL offense
/// passes about half the time, so the defense has to honor the run: linebackers read their keys and step up, and
/// rushers play the run on the way to the passer. On third and medium it passes nine times in ten, so all eleven play
/// the pass: underneath defenders drop to the sticks and rushers pin their ears back. Neutral-situation NFL pass rates,
/// 2021-25 (#384).
enum PassExpectation {
    static func rate(down: Int, distance: Int) -> Double {
        let bucket = distance <= 1 ? 0 : distance == 2 ? 1 : distance <= 5 ? 2 : distance <= 9 ? 3 : distance == 10 ? 4 : 5
        let table: [[Double]] = [
            [0.43, 0.43, 0.43, 0.49, 0.49, 0.69],
            [0.28, 0.38, 0.47, 0.67, 0.63, 0.82],
            [0.24, 0.65, 0.89, 0.96, 0.97, 0.91],
            [0.22, 0.75, 0.91, 0.91, 0.91, 0.91],
        ]
        return table[min(4, max(1, down)) - 1][bucket]
    }

    /// How far the defense leans toward the pass compared with first and ten.
    static func lean(_ expectation: Double?) -> Double { (expectation ?? 0.5) - 0.5 }
}
