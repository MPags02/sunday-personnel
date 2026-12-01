/// The two units last practiced together. A staffing transaction can change a plan
/// several times before the roster takes the field again.
struct PracticedSchemes: Codable, Equatable {
    let offense: Attack
    let defense: Coverage
    let offensiveFamiliarity, defensiveFamiliarity: Double?

    init(_ plan: StaffPlan) {
        offense = plan.offense
        defense = plan.defense
        offensiveFamiliarity = plan.offensiveFamiliarity
        defensiveFamiliarity = plan.defensiveFamiliarity
    }
}

struct SchemeInstallation {
    struct Unit {
        let familiarity: Double?
        let label: String

        init<S: Equatable>(_ proposed: S, current: S, familiarity: Double?, practiced: S?, previous: Double?) {
            if proposed == current {
                self.familiarity = familiarity
                label = "same scheme"
            } else if proposed == practiced {
                self.familiarity = previous
                label = "returning scheme"
            } else {
                self.familiarity = StaffPlan.newSchemeFamiliarity
                label = "new scheme"
            }
        }

        var summary: String { "\(label), \(Int(((familiarity ?? 1) * 100).rounded()))% familiar" }
    }

    let offense, defense: Unit

    init(from plan: StaffPlan, offense: Attack, defense: Coverage, lastPractice: PracticedSchemes?) {
        self.offense = Unit(offense, current: plan.offense, familiarity: plan.offensiveFamiliarity,
                            practiced: lastPractice?.offense, previous: lastPractice?.offensiveFamiliarity)
        self.defense = Unit(defense, current: plan.defense, familiarity: plan.defensiveFamiliarity,
                            practiced: lastPractice?.defense, previous: lastPractice?.defensiveFamiliarity)
    }
}
