import Foundation

public enum VerticalPattern: String, Codable, Equatable {
    case go = "Go"
    case fade = "Fade"
    case post = "Post"
    case corner = "Corner"
}

public enum PassBoundaryMiss: String, Codable {
    case sideline = "Beyond the sideline"
    case endLine = "Beyond the end line"
}

struct VerticalLandmark {
    let pattern: VerticalPattern
    let depth: Int
    let window: Double
    var widthFromCenter: Double?

    func missedBoundary(geometry: ThrowGeometry, goal: Int, passer: Athlete, receiver: Athlete,
                        open: Bool, pressured: Bool, placement: Double, seed: UInt64) -> PassBoundaryMiss? {
        guard let widthFromCenter else { return nil }
        // Use the same placement draw as the ordinary throw. A well-placed pass has little scatter.
        let spread = geometry.length * max(0.025, 0.050 - (passer.skills.technique - 70) * 0.00023)
        let radius = spread * sqrt(-2 * log(max(0.000001, 1 - placement))) * (pressured ? 1.24 : 1)
        var direction = RandomSource(seed: seed ^ 0xf3707c9d4fe2bb71)
        let angle = direction.unit() * 2 * Double.pi
        let outsideShoulder = !open && (pattern == .fade || pattern == .corner)
            ? 0.35 + (1 - passer.style.risk) * 0.90 : 0
        // A receiver can extend over the chalk as long as both feet can still land inbounds.
        let reach = max(0.30, min(0.78, 0.49 + (receiver.skills.hands - 65) * 0.004))
        if widthFromCenter + outsideShoulder + radius * cos(angle) > 80.0 / 3.0 + reach { return .sideline }
        if Double(depth - goal) + radius * sin(angle) > 10 + reach { return .endLine }
        return nil
    }
}

/// The coordinator calls the vertical stem before learning who wins the block or coverage.
struct VerticalPlayCall {
    let down: Int
    let distance: Int
    let primary, secondary: ReceiverAlignment?
    let redZone: RedZoneRoutes?

    init?(down: Int, distance: Int, goal: Int, expedited: Bool, screen: Bool,
          primary: ReceiverAlignment?, secondary: ReceiverAlignment?, shell: Coverage = .disguise, safetyDown: Bool = false) {
        guard goal > 0, !expedited, !screen, primary != nil || secondary != nil else { return nil }
        redZone = goal <= 21 ? RedZoneRoutes(goal: goal, shell: shell, safetyDown: safetyDown) : nil
        self.down = down
        self.distance = distance
        self.primary = primary
        self.secondary = secondary
    }

    func offersPrimaryShot(_ matchup: PassMatchup, seed: UInt64) -> Bool {
        guard let primary else { return false }
        if let redZone { return redZone.offersPrimary(matchup, split: primary, down: down, distance: distance, seed: seed) }
        let quarterback = matchup.quarterback, receiver = matchup.receiver
        let scheme: Double
        switch matchup.attack {
        case .quick: scheme = 0.039
        case .zone: scheme = 0.080
        case .spread: scheme = 0.137
        case .protected: scheme = 0.146
        }
        let split = primary == .outside ? 1.25 : (primary == .slot ? 1.05 : 0.56)
        let receiverFit = 0.50 + receiver.style.vertical * 0.72 + (receiver.skills.speed - 60) * 0.007
        let passerFit = 0.55 + quarterback.style.vertical * 0.66 + (quarterback.skills.power - 55) * 0.005
        let shell = matchup.shell == .quarters ? 0.80 : 1.04
        let protection = matchup.holdsOutlet == true ? 1.16 : 0.92
        let situation = down >= 3 && distance <= 4 ? 0.47 : (distance >= 7 ? 1.10 : 0.85)
        var draw = RandomSource(seed: seed ^ 0x47d0951c372a9e67)
        return draw.unit() < scheme * split * receiverFit * passerFit * shell * protection * situation
    }

    func landmark(for receiver: Athlete, at alignment: ReceiverAlignment?, goal: Int, seed: UInt64) -> VerticalLandmark? {
        guard let alignment else { return nil }
        if let redZone { return redZone.landmark(for: receiver, at: alignment, seed: seed) }
        var draw = RandomSource(seed: seed ^ 0xd8d900b833761839)
        let kind = draw.unit()
        let pattern: VerticalPattern
        switch alignment {
        case .outside: pattern = kind < 0.68 ? .go : (kind < 0.88 ? .post : .corner)
        case .slot: pattern = kind < 0.35 ? .go : (kind < 0.73 ? .post : .corner)
        case .attached: pattern = kind < 0.24 ? .go : (kind < 0.67 ? .post : .corner)
        }

        let band = draw.unit(), along = draw.unit()
        let distance: Double, base: Double, perYard: Double
        switch pattern {
        case .go, .fade:
            distance = band < 0.19 ? 12 + 8 * along : (band < 0.62 ? 20 + 10 * along : 30 + 17 * along)
            (base, perYard) = (1.86, 0.035)
        case .post:
            distance = band < 0.40 ? 11 + 9 * along : (band < 0.70 ? 20 + 10 * along : 30 + 15 * along)
            (base, perYard) = (1.90, 0.043)
        case .corner:
            distance = band < 0.29 ? 13 + 7 * along : (band < 0.81 ? 20 + 10 * along : 30 + 12 * along)
            (base, perYard) = (2.16, 0.041)
        }
        let depth = ReceivingPlay.inboundsTarget(Int(distance.rounded()), goal: goal, seed: seed)
        let technique = (receiver.skills.technique - 70) * 0.005
        let stride = (receiver.skills.speed - 70) * Double(depth) * 0.00022
        let time = base + Double(depth) * perYard + (draw.unit() - 0.5) * 0.72 - technique - stride
        return VerticalLandmark(pattern: pattern, depth: depth, window: max(1.35, time))
    }
}
