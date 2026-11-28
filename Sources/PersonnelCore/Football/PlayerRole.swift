import Foundation

/// Two jobs at the same position can call for different skills. The scout supplies
/// the observed baseline and uncertainty; this projection never exposes a true overall.
public struct PlayerRole {
    public let name, assignment: String
    private let primary, supporting: KeyPath<Skills, Double>
    private let preference: KeyPath<Tendencies, Double>?
    private let direction: Double

    private init(_ name: String, _ assignment: String, _ primary: KeyPath<Skills, Double>,
                 _ supporting: KeyPath<Skills, Double>, _ preference: KeyPath<Tendencies, Double>? = nil, _ direction: Double = 1) {
        self.name = name
        self.assignment = assignment
        self.primary = primary
        self.supporting = supporting
        self.preference = preference
        self.direction = direction
    }

    public func estimate(_ player: Athlete, baseline: Int) -> Int {
        let skills = player.skills
        let execution = skills[keyPath: primary] * 0.60 + skills[keyPath: supporting] * 0.40
        let preferenceFit = preference.map { (player.style[keyPath: $0] - 0.5) * 9 * direction } ?? 0
        let fit = (execution - skills.grade(at: player.position)) * 0.70 + preferenceFit
        return max(25, min(99, baseline + Int(fit.rounded())))
    }

    public static func preferred(at position: Position, in plan: StaffPlan) -> Self {
        let primary: Bool
        switch position {
        case .qb,.wr: primary = [.spread,.protected].contains(plan.offense)
        case .te: primary = (plan.extraProtection ?? 0.2) >= 0.45
        case .rb: primary = plan.offense == .zone
        case .ot,.og,.c: primary = plan.offense != .zone
        case .edge,.dt: primary = (plan.blitzRate ?? 0.25) >= 0.30
        case .cb,.s,.lb: primary = plan.defense == .press
        case .k: primary = plan.aggression >= 0.5
        case .p: primary = plan.directionalPunts != true
        }
        return options(at: position)[primary ? 0 : 1]
    }

    public static func options(at position: Position) -> [Self] {
        switch position {
        case .qb:
            return [Self("Vertical passer", "Hold for the downfield break and drive the ball outside.", \.power, \.technique, \.vertical),
                    Self("Timing passer", "Identify the rush and deliver to the first open window.", \.awareness, \.technique, \.vertical, -1)]
        case .wr:
            return [Self("Field stretcher", "Win the release and threaten the safety with speed.", \.speed, \.technique),
                    Self("Possession receiver", "Read leverage and finish catches underneath.", \.hands, \.awareness)]
        case .te:
            return [Self("In-line blocker", "Chip the edge and help hold the pocket.", \.power, \.technique),
                    Self("Receiving tight end", "Separate from linebackers and give the QB an outlet.", \.hands, \.speed)]
        case .rb:
            return [Self("Zone runner", "Press the edge, read pursuit and wait for the cutback.", \.awareness, \.speed, \.patience),
                    Self("Power runner", "Hit the first crease and sustain contact behind the guards.", \.power, \.technique, \.patience, -1)]
        case .ot,.og,.c:
            return [Self("Pass protector", "Recognize pressure and keep the rusher outside the pocket.", \.technique, \.awareness),
                    Self("Movement blocker", "Reach the defender and seal a running lane before pursuit arrives.", \.speed, \.power)]
        case .edge,.dt:
            return [Self("Pass rusher", "Win a one-on-one and shorten the quarterback's clock.", \.technique, \.speed),
                    Self("Run defender", "Hold the gap and keep the linebackers clean.", \.power, \.awareness)]
        case .lb,.s,.cb:
            return [Self("Man coverage", "Match the release and stay with an isolated receiver.", \.speed, \.technique),
                    Self("Zone coverage", "Read the quarterback and pass routes between defenders.", \.awareness, \.technique)]
        case .k:
            return [Self("Long-range kicker", "Reach the uprights from distance.", \.power, \.technique),
                    Self("Placement kicker", "Repeat the short and intermediate kick reliably.", \.technique, \.awareness)]
        case .p:
            return [Self("Distance punter", "Flip field position when the club is pinned deep.", \.power, \.technique),
                    Self("Directional punter", "Place the ball near a sideline to contain the return.", \.technique, \.awareness)]
        }
    }
}
