import Foundation

/// A catch that ended at the sideline. Only the defender who made the contact can force the exit.
struct CompletionBoundary: Codable, Equatable {
    let catchDistanceTenths: Int
    let forcedBy: Int?

    static func resolve(run: CatchRun, speed: Double, pattern: VerticalPattern?, leverage: CatchLeverage?,
                        tackler: Int?, clockPressure: Double, seed: UInt64) -> Self? {
        var path = RandomSource(seed: seed ^ 0x408727ecf41194e7)
        let width = abs(run.catchPoint.width)
        // The ball is between the NFL hashes. Width is measured from the snap in this play's coordinates.
        let sideline = 26.67 + (path.unit() - 0.5) * 6.17
        let distance = max(0, sideline - width)

        // A corner already heads toward the edge, while a post turns back across the field.
        let routeTurn = pattern == .corner ? 0.28 : pattern == .post ? -0.30 : 0
        let wide = chance((width - 5) / 18)
        let takesOutside = chance(0.23 + 0.55 * wide + routeTurn + clockPressure)
        guard distance == 0 || path.unit() < takesOutside else { return nil }

        // The existing receiving run supplies the stop's downfield gain and the time to get there.
        // An approaching defender can carry the runner sideways at that stop.
        let travel = speed * run.afterCatch
        let forward = Double(max(0, run.yardsAfterCatch))
        let turn = path.unit()
        let routeStride = chance((run.catchPoint.depth + 2) / 10)
        let lateralRoom = sqrt(max(0, travel * travel - forward * forward))
        let straightRun = (0.45 + 0.55 * turn) * lateralRoom
        // Cutting outside on a route adds sideways travel for the same upfield gain. A quick catch in the
        // backfield has less outward momentum than a receiver who has already run into his break.
        let lateralShare = min(0.94, 0.68 + 0.22 * turn + 0.13 * routeTurn + 0.12 * clockPressure)
        let diagonalRun = travel * lateralShare / sqrt(1 - lateralShare * lateralShare)
        // A diagonal run still has to cover the recorded forward gain in the available time.
        let lane = min(lateralRoom, straightRun + (diagonalRun - straightRun) * routeStride)
        let contact = tackler == nil ? 0 : leverage == .trailing ? 1.1 : 2.1
        guard distance <= lane + contact else { return nil }
        return Self(catchDistanceTenths: Int((distance * 10).rounded()), forcedBy: tackler)
    }
}
