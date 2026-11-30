/// Time available to complete a throwing motion after a rusher threatens the pocket.
enum PocketRelease {
    static func contact(lane: RushLane, free: Bool, quarterback: Athlete, defender: Athlete?, seed: UInt64) -> Double {
        var motion = RandomSource(seed: seed ^ 0x8cb2d407fe64)
        let speed = defender?.skills.speed ?? 70
        let closingSpeed = max(2.3, (free ? 6.2 : 4.4) + (speed - 70) * 0.030
                               - (quarterback.skills.speed - 65) * 0.018 + (motion.unit() - 0.5) * 2.4)
        // An edge coming around a tackle has farther to travel than a defender already facing the passer.
        let distance = (free ? 1.20 : lane == .interior ? 1.50 : 1.85) + (motion.unit() - 0.5) * 0.45
        return distance / closingSpeed
    }

    static func delivery(quarterback: Athlete, changeTarget: Bool, recognitionMargin: Double, seed: UInt64) -> Double {
        var movement = RandomSource(seed: seed ^ 0x376f8e84a621)
        let arm = 0.245 - (quarterback.skills.technique - 70) * 0.0015 + (movement.unit() - 0.5) * 0.13
        // A passer who already recognized the breakdown can start setting his feet before the threat arrives.
        let headStart = min(0.14, max(0, recognitionMargin) * 0.22)
        let redirect = changeTarget ? 0.14 - (quarterback.skills.awareness - 65) * 0.002 + (movement.unit() - 0.5) * 0.15 : 0
        return max(0.05, arm + redirect - headStart)
    }
}
