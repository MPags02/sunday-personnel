import Foundation

/// Longitudinal pocket landmarks, in yards behind the line of scrimmage.
public struct SackSpot: Codable, Equatable {
    public let setDepth, depthAtPressure, finishDepth: Double

    var yards: Int { -Int(finishDepth.rounded()) }

    func playYards(from field: Int) -> Int {
        // Preserve the physical loss for the normal live-foul and safety paths.
        // The field judge caps the statistical loss at the goal line.
        guard field > 0, finishDepth < Double(field) else { return yards }
        // The ball is still in the field. The one-yard line is the closest
        // positive spot represented on this field's whole-yard grid.
        return max(1 - field, yards)
    }
}

struct PocketMovement {
    let setDepth, depthAtPressure, velocity: Double

    init(setDepth: Double, pressureTime: Double, quarterback: Athlete, escape: QuarterbackEscape,
         sawPressure: Bool, seed: UInt64) {
        self.setDepth = setDepth
        var step = RandomSource(seed: seed ^ 0xa8372c97671fdb45)
        // A drop can settle into a hitch toward the line or continue drifting backward.
        let balance = step.unit() * 2 - 1
        let room = max(0, min(1, escape.room / escape.crossing))
        let front = escape.lane == .interior ? -room : 0.5 + room * 0.5
        let reaction = sawPressure ? front * 0.5 : front * 0.18
        let direction = max(-1, min(1, balance + reaction))
        let stride = max(3, min(6, 4.6 + (quarterback.skills.speed - 70) * 0.035))
        velocity = direction * abs(direction) * stride
        // The set landmark is where he intended to throw. A closing rush can interrupt the drop.
        let setting = min(0, pressureTime - 2) * 2.1
        let timeMoving = max(0, pressureTime - (1.28 + step.unit() * 0.44))
        depthAtPressure = max(0, setDepth + setting + velocity * timeMoving)
    }

    /// The rusher closes the remaining gap against a moving passer. An interior rusher
    /// closes faster when the passer climbs, while an upfield edge can cut off a retreat.
    func closingTime(_ ordinary: Double, lane: RushLane) -> Double {
        let towardRusher = lane == .interior ? -0.92 : 0.30
        let gap = 1.5
        return gap / max(1.55, gap / ordinary + velocity * towardRusher)
    }

    func spot(pressure: Double, contact: Double, secured: Double) -> SackSpot {
        // A carrier still moving forward can fight through first contact. Being driven back
        // after control does not cost additional yards of forward progress.
        let untilContact = max(0, contact - pressure)
        let forwardAfterContact = min(0, velocity) * max(0, secured - contact) * 0.5
        let finish = max(0, depthAtPressure + velocity * untilContact + forwardAfterContact)
        return SackSpot(setDepth: setDepth, depthAtPressure: depthAtPressure, finishDepth: finish)
    }
}
