import Foundation

extension Career {
    /// A club's qualitative read on an active back. Each assignment has its own observed sample.
    public func backfieldAssessment(for back: Athlete, observer: Int) -> String? {
        guard back.position == .rb, clubs.indices.contains(observer) else { return nil }
        let scout = staffMember(.scouting, club: observer)
        let quality = (scout?.evaluation ?? 65) + (scout?.specialty == .rb ? 8 : 0)
        let current = statistics[back.id], previous = market?.lastSeason[back.id]
        // During retention the filed last season and the live statistics can be the same season.
        let carries = max(current?.rushes ?? 0, previous?.rushes ?? 0)
        let targets = max(current?.targets ?? 0, previous?.targets ?? 0)
        let pickups = max(current?.film?.assignments?.pickups?.sets ?? 0, previous?.film?.assignments?.pickups?.sets ?? 0)
        var eye = RandomSource(seed: UInt64(back.id) &* 313_373 &+ UInt64(observer + 1) &* 9_973 ^ 0xdfed49b7326345b7)
        func estimate(_ value: Double, reps: Int) -> Double {
            let margin = Evaluation.observationMargin(evidence: reps, scoutQuality: quality)
            return value + (eye.unit() * 2 - 1) * margin
        }
        let patience = estimate(back.style.patience * 100, reps: carries)
        let running = patience >= 63 ? "Waits for the cutback" : patience <= 37 ? "Hits the first crease" : "Varies his cuts"
        let hands = estimate(back.skills.hands, reps: targets)
        let protection = estimate(back.passProtectionHelp, reps: pickups)
        let job: String
        if max(hands, protection) < 60 { job = "early-down option" }
        else if hands >= protection + 5 { job = "checkdown option" }
        else if protection >= hands + 5 { job = "pass protection" }
        else { job = "can catch or protect" }
        return "\(running) · \(job)"
    }
}
