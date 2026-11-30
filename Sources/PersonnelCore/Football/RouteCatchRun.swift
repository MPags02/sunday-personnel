enum RouteCatchRun {
    struct Result {
        let yards: Int
        let pursuit: CatchPursuit?
    }

    static func resolve(receiver: Athlete, defender: Athlete, support: RouteSupport?, air: Int, vertical: Bool,
                        open: Bool, releaseLead: Double, yardsToGoal: Int, shell: Coverage, seed: UInt64) -> Result {
        let remaining = yardsToGoal - air
        var run = RandomSource(seed: seed ^ 0xaf29cac698d810c1)
        var angle = RandomSource(seed: seed ^ 0x7d30f5a10ede151f)
        let lead = open ? min(1, max(0, releaseLead)) : 0
        let runningPast = vertical && air >= 20
        let cushion = open ? (runningPast ? 5.0 : 6.3) + 2.3 * lead : 2.0
        let closingSpeed = receiver.skills.speed - defender.skills.speed
        var firstContact = max(0, Int(run.unit() * max(1, cushion + closingSpeed * 0.05)))
        let runner = receiver.skills.speed * 0.35 + receiver.skills.power * 0.35 + receiver.skills.technique * 0.30
        let tackler = defender.skills.technique * 0.50 + defender.skills.awareness * 0.25 + defender.skills.power * 0.25

        // A defender in phase can meet the receiver as he secures an intermediate pass.
        let inPhase = open ? max(0, 1 - lead * 1.55) : 1
        let readsBall = (defender.skills.awareness + defender.skills.technique - 136) * 0.002
        if (9..<20).contains(air) && angle.unit() < max(0, (0.40 + readsBall) * inPhase) { firstContact = 0 }
        let safety = support?.defender
        let across = support?.acrossField == true
        var goalLineStop: Int?
        if let safety, yardsToGoal <= 16, remaining <= 7 {
            // The high safety can set his feet in front of the scoring line. Someone
            // crossing from the far side has less time to square up.
            let reads = (shell == .quarters ? 0.86 : 0.64) + (safety.skills.awareness - 69) * 0.008 - (across ? 0.30 : 0)
            if angle.unit() < reads {
                let meetingPoint = max(0, remaining - 1 - Int(angle.unit() * 2))
                let finish = safety.skills.awareness * 0.40 + safety.skills.technique * 0.40 + safety.skills.power * 0.20
                if angle.unit() > chance(0.20 + (runner - finish) * 0.006 + lead * 0.09) { goalLineStop = meetingPoint }
            }
        }
        func finish(at distance: Int, beatFirst: Bool, stoppedBySupport: Bool = false) -> Result {
            let stop = min(distance, goalLineStop ?? Int.max)
            let beaten = beatFirst && firstContact < min(stop, remaining) ? defender.id : nil
            let helpStopped = stop < remaining && (stop < distance || stoppedBySupport)
            let helper = helpStopped ? safety?.id : nil
            let evidence = beaten == nil && helper == nil ? nil : CatchPursuit(beatenDefenderID: beaten, supportTacklerID: helper)
            return Result(yards: min(stop, remaining), pursuit: evidence)
        }
        let miss = (open ? 0.115 : 0.058) + (runningPast ? 0.091 : 0) + lead * 0.092 + (runner - tackler) * 0.0035
        guard run.unit() < max(0.015, min(0.55, miss)) else { return finish(at: firstContact, beatFirst: false) }

        let readsAngle = safety.map { ($0.skills.awareness + $0.skills.speed - 140) * 0.055 } ?? 0
        let stride = (runningPast ? 4.0 : 0) + lead * 3
        let trailing = across || (vertical && open && (air >= 25 || shell != .quarters && air >= 18))
        var nextAngle = (safety == nil ? 5.0 : trailing ? 6.0 : 2.0) + run.unit() * (9 + stride) - readsAngle
        var headStart = 0.0
        if !runningPast, open, safety != nil {
            let safetyDepth = min(Double(yardsToGoal), shell == .quarters ? 14 : 12)
            let space = max(0, safetyDepth - Double(air + firstContact))
            let clearStep = min(1, max(0, (lead - 0.12) * 2.2))
            nextAngle += clearStep * (space * 0.50 + (across ? 3.0 : 0.7))
            headStart = clearStep * (across ? 0.22 : shell == .quarters ? 0.12 : 0.16)
        }
        let recovered = firstContact + max(1, Int(nextAngle))
        let pursuitSpeed = safety?.skills.speed ?? defender.skills.speed
        let escape = (safety == nil ? 0.21 : trailing ? 0.22 : 0.12) + (runningPast ? 0.11 : 0)
            + (receiver.skills.speed - pursuitSpeed) * 0.004 + headStart
        guard run.unit() < max(0.02, min(0.60, escape)) else {
            return finish(at: recovered, beatFirst: true, stoppedBySupport: safety != nil)
        }
        let distance = run.unit()
        return finish(at: recovered + 5 + Int(distance * distance * (26 + receiver.skills.speed * 0.39)), beatFirst: true)
    }
}
