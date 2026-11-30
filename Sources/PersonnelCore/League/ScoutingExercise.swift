import Foundation

/// One filed exercise. Its takeaway and grade use the same observed ranges as the player's card.
enum ScoutingExercise {
    static func finding(method: ScoutMethod, position: Position,
                        ratings: [ScoutedRating]) -> (finding: String, signal: Double)? {
        func reading(_ skill: PersonnelSkill) -> (range: ClosedRange<Int>, label: String)? {
            guard let rating = ratings.first(where: { $0.id == skill.rawValue }),
                  let low = rating.low, let high = rating.high else { return nil }
            return (low...high, rating.label)
        }
        func midpoint(_ range: ClosedRange<Int>) -> Double {
            Double(range.lowerBound + range.upperBound) / 2
        }
        if method == .interview {
            guard let awareness = reading(.awareness)?.range else { return nil }
            let answer: ScoutInterviewResponse
            if awareness.lowerBound >= 71 { answer = .recognized }
            else if awareness.upperBound < 71 { answer = .prompted }
            else { answer = .unresolved }
            return (answer.rawValue, midpoint(awareness))
        }
        guard method == .workout, let power = reading(.power) else { return nil }
        let strength = power.range
        if [.qb, .k, .p].contains(position) {
            let result: String
            switch position {
            case .qb:
                if strength.lowerBound >= 72 { result = "Showed the arm to reach the far sideline." }
                else if strength.upperBound < 72 { result = "Arm strength may limit throws to the far sideline." }
                else { result = "His range to the far sideline is still unclear." }
            case .k:
                if strength.lowerBound >= 72 { result = "Showed the leg for long field goals." }
                else if strength.upperBound < 72 { result = "Leg strength may limit longer field goals." }
                else { result = "Range on long field goals is still unclear." }
            default:
                if strength.lowerBound >= 72 { result = "Showed the leg to drive punts deep." }
                else if strength.upperBound < 72 { result = "Leg strength may limit the distance on his punts." }
                else { result = "Distance on his punts is still unclear." }
            }
            return (result, midpoint(strength))
        }
        guard let speed = reading(.speed) else { return nil }
        let movement = speed.range
        let result: String
        if movement.lowerBound > strength.upperBound {
            result = speed.label + " stood out more than strength."
        } else if strength.lowerBound > movement.upperBound {
            result = power.label + " stood out more than speed."
        } else if movement.lowerBound > 66 && strength.lowerBound > 66 {
            result = "Showed both speed and strength."
        } else if movement.upperBound < 66 && strength.upperBound < 66 {
            result = "Speed and strength were both concerns."
        } else if movement.lowerBound > 66 {
            result = speed.label + " stood out."
        } else if strength.lowerBound > 66 {
            result = power.label + " stood out."
        } else if movement.upperBound < 66 {
            result = speed.label + " was a concern."
        } else if strength.upperBound < 66 {
            result = power.label + " was a concern."
        } else {
            result = "Speed and strength are still uncertain."
        }
        return (result, max(midpoint(movement), midpoint(strength)))
    }
}
