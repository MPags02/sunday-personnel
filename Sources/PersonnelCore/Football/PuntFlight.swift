import Foundation

/// The staff can drive the ball in open space or aim a shorter punt ahead of its coverage.
struct PuntFlight {
    let drive: ClosedRange<Int>
    let placement: ClosedRange<Int>
    let placementChance: Double
    let targetFromGoal: Int
    private let toGoal: Int

    init(punter: Athlete, toGoal: Int, directional: Bool) {
        self.toGoal = toGoal
        // An open-field drive carries the punter's full distance whatever the staff prefers. A directional
        // kick gives up its distance where PuntPlacement finds it crossing the sideline, not on every punt.
        let fullFlight = 38.5 + punter.skills.power * 0.17
        let placementFlight = max(1, min(fullFlight - (directional ? 8.5 : 4.5), Double(toGoal) - 9.5))
        targetFromGoal = max(1, toGoal - Int(placementFlight.rounded()))
        let touch = punter.skills.technique - 70
        func spread(_ center: Double, by radius: Double) -> ClosedRange<Int> {
            max(1, Int((center - radius).rounded()))...max(1, Int((center + radius).rounded()))
        }
        drive = spread(fullFlight, by: 13 - touch * 0.07)
        placement = spread(placementFlight, by: 10.5 - touch * 0.065)
        let room = Double(toGoal) - fullFlight - (directional ? 7.5 : 6.5)
        placementChance = 1 / (1 + exp(room / 4.6))
    }

    var expectedFlight: Double {
        let full = Double(drive.lowerBound + drive.upperBound) / 2
        let placed = Double(placement.lowerBound + placement.upperBound) / 2
        return full + placementChance * (placed - full)
    }

    var expectedReceivingStart: Double {
        func start(_ flights: ClosedRange<Int>) -> Double {
            flights.reduce(0.0) { total, yards in
                total + Double(yards >= toGoal ? 20 : max(1, toGoal - yards + 3))
            } / Double(flights.count)
        }
        let full = start(drive)
        return full + placementChance * (start(placement) - full)
    }
}
