import Foundation

/// Routes built for the space between the line of scrimmage and the back boundary.
struct RedZoneRoutes {
    let goal: Int
    let shell: Coverage
    let safetyDown: Bool

    func offersPrimary(_ matchup: PassMatchup, split: ReceiverAlignment, down: Int, distance: Int, seed: UInt64) -> Bool {
        let receiver = matchup.receiver
        let scheme: Double
        switch matchup.attack {
        case .quick: scheme = 0.23
        case .zone: scheme = 0.24
        case .spread: scheme = 0.38
        case .protected: scheme = 0.33
        }
        let outside = split == .outside
        let matchupGrade = receiver.skills.hands * 0.36 + receiver.skills.technique * 0.45
            + (outside ? receiver.skills.speed : receiver.skills.power) * 0.19
        let receiverFit = 0.82 + (matchupGrade - 65) * 0.008 + receiver.style.vertical * 0.27
        let passerFit = 0.80 + matchup.quarterback.style.vertical * 0.35
        let available = outside && shell == .press ? 1.20 : (safetyDown && !outside ? 1.13 : 1.0)
        // On third-and-short outside goal-to-go, the nearer sticks are also an attractive read.
        let situation = down >= 3 && distance <= 3 && distance < goal ? 0.77 : 1.0
        var choice = RandomSource(seed: seed ^ 0x47d0951c372a9e67)
        let option = receiver.position == .rb ? 0.57 : 1.0
        return choice.unit() < scheme * receiverFit * passerFit * available * situation * option
    }

    func landmark(for receiver: Athlete, at split: ReceiverAlignment, seed: UInt64) -> VerticalLandmark {
        var call = RandomSource(seed: seed ^ 0x40fa8a622f727b19)
        let outside = split == .outside
        // The fade releases directly to the boundary; the post needs room to break across the middle.
        let fade = (outside ? 0.65 : (split == .attached ? 0.26 : 0.36)) * (shell == .press ? 1.16 : 0.93)
        let interior = safetyDown ? 1.20 : (shell == .quarters ? 0.81 : 1.0)
        let post = (outside ? 0.27 : (split == .attached ? 0.28 : 0.47)) * interior * min(1, Double(goal) / 8)
        let corner = outside ? 0.18 : (split == .attached ? 0.57 : 0.34)
        let kind = call.unit() * (fade + post + corner)
        let pattern: VerticalPattern
        if kind < fade {
            // An inside receiver can stay on the seam rather than bend out to the boundary.
            var stem = RandomSource(seed: seed ^ 0xc36ff18e742955f1)
            pattern = !outside && stem.unit() < (split == .attached ? 0.48 : 0.34) ? .go : .fade
        } else { pattern = kind < fade + post ? .post : .corner }

        let boundary = Double(goal)
        let angle = call.unit(), stride = call.unit()
        let desired: Double, timing: Double
        switch pattern {
        case .fade, .go:
            // An early back-shoulder throw can meet the receiver before he reaches the pylon.
            desired = min(boundary + 1 + 7.6 * angle, 10.0 + 20 * stride)
            timing = 1.68 + 0.033 * desired
        case .post:
            desired = min(boundary + 2 + 6.8 * angle, 10.5 + 19 * stride)
            timing = 1.88 + 0.043 * desired
        case .corner:
            desired = min(boundary + 2.2 + 6.5 * angle, 13.0 + 19 * stride)
            timing = 1.93 + 0.043 * desired
        }
        let width: Double
        var route = RandomSource(seed: seed ^ 0xb25d6818d5cf1749)
        let landmark = route.unit()
        switch pattern {
        case .fade:
            // The receiver holds the outside lane, leaving room to catch the ball over his shoulder.
            width = 80.0 / 3.0 - (0.45 + 8.6 * landmark * landmark)
        case .go:
            width = (split == .attached ? 6.5 : 9.0) + (landmark - 0.5) * 11
        case .post:
            let splitWidth = outside ? 16.5 : (split == .slot ? 13.0 : 10.5)
            width = abs(splitWidth - (3.5 + 10 * landmark))
        case .corner:
            let room = (split == .attached ? 2.8 : 1.7) + 12.7 * pow(landmark, 1.55)
            width = 80.0 / 3.0 - room
        }
        let depth = Int(desired.rounded())
        let feet = (receiver.skills.technique - 70) * 0.004
        let pace = (receiver.skills.speed - 70) * Double(depth) * 0.00029
        let startingWidth = outside ? 15.5 : (split == .slot ? 10.0 : 5.5)
        let breakTravel = hypot(desired, width - startingWidth) - desired
        let release = timing + breakTravel * 0.040 + (call.unit() - 0.5) * 0.70 - feet - pace
        return VerticalLandmark(pattern: pattern, depth: depth, window: max(1.15, release), widthFromCenter: width)
    }
}
