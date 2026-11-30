import Foundation

extension PlayerLine {
    /// Net yards relative to the alternative available in the same offense. A scramble
    /// completes a dropback; a designed keep competes with the coach's handoff.
    func quarterbackProduction(over alternative: Double, running: QuarterbackRunContext?) -> Double? {
        let scramble = rushUsage?.runs[.scramble]
        let dropbacks = attempts + sacksTaken + (scramble?.carries ?? 0)
        guard dropbacks > 0 else { return nil }
        let net = Double(passYards + (scramble?.yards ?? 0) - 6 * sacksTaken - 40 * interceptions)
        let keeps = rushUsage.flatMap { running?.designedKeepCredit($0, dropbacks: dropbacks) } ?? 0
        return net / Double(dropbacks) - alternative + keeps
    }
}

/// A buyer's alternatives on a called run. Scrambles stay on the dropback ledger.
public struct QuarterbackRunContext {
    let handoffs: Int
    let observedHandoffYards: Double
    let backupRunYards: Double
    let handoffConversionRate: Double
    let optionCallsPerDropback: Double

    init?(passer: Athlete, club: GameClub, film: (Int) -> PlayerLine) {
        let backs = club.depth(at: .rb).filter { $0.weeksOut == 0 }.prefix(2)
        guard let back = backs.first else { return nil }
        var sample = RushProduction()
        for player in backs {
            let runs = film(player.id).rushUsage?.runs
            for type in [RushingType.handoff, .optionGive] {
                if let handoff = runs?[type] { sample.add(handoff) }
            }
        }
        guard sample.carries > 0 else { return nil }
        handoffs = sample.carries
        observedHandoffYards = Double(sample.yards) / Double(sample.carries)
        handoffConversionRate = Double(sample.firstDowns) / Double(sample.carries)
        // The existing back valuation uses four yards as neutral. A handful of handoffs
        // carries less weight than an established local rushing workload.
        backupRunYards = (Double(sample.yards) + 24 * 4) / Double(sample.carries + 24)
        let pass = club.plan.offense.passRate
        let option = ReadOption.callShare(quarterback: passer, back: back, plan: club.plan)
        optionCallsPerDropback = (1 - pass) / pass * option
    }

    func designedKeepCredit(_ usage: RushUsage, dropbacks: Int) -> Double {
        guard let kept = usage.runs[.optionKeep], kept.carries > 0,
              usage.reads >= kept.carries, dropbacks > 0 else { return 0 }
        // A coach can use only the keeps that his actual package calls. Past evidence places
        // an upper bound on how much of a QB's workload gets priced as a designed carry.
        let keepShare = Double(kept.carries) / Double(usage.reads)
        let carriesPerDropback = min(Double(kept.carries) / Double(dropbacks), optionCallsPerDropback * keepShare)
        let surplus = Double(kept.yards) / Double(kept.carries) - backupRunYards
        // Game books count a rushing touchdown as a conversion. Short gains that keep the
        // chains moving as often as these handoffs provide no evidence for a discount.
        if surplus < 0, Double(kept.firstDowns) / Double(kept.carries) >= handoffConversionRate { return 0 }
        return surplus * carriesPerDropback
    }
}
