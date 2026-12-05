import Foundation

/// The same exchange and initial approach feed the line battle and the runner's first fit.
struct HandoffApproach {
    let time, depth, stride, width, meshWidth, crossfield: Double

    init(in group: Formation, zone: Bool, optionGive: Bool, underCenter: Bool?, tired: Double,
         random: inout RandomSource) {
        let gun = optionGive || underCenter == false
        let knownAlignment = gun || underCenter == true
        let meshTime = gun ? 1.19 : (knownAlignment ? 1.34 : 1.27)
        time = meshTime + (random.unit() - 0.5) * 0.43
        depth = (gun ? 4.55 : (knownAlignment ? 5.45 : 5.05)) + (random.unit() - 0.5) * 1.75
        stride = max(2, (gun ? 3.85 : 4.75) + (group.back.skills.speed - 65) * 0.021
                     + (random.unit() - 0.5) * 1.65 - tired * 0.4)
        width = optionGive ? 0.9 + random.unit() * 1.4
            : zone ? 1.3 + random.unit() * 3.8 : 0.7 + random.unit() * 2.25
        let path = random.unit()
        crossfield = width + path * (zone ? 5.8 : 4.1)
        meshWidth = (gun ? 1.2 : (knownAlignment ? 3.7 : 3.0)) - path * (gun ? 2.7 : 3.6)
    }

    func upfield(pressed: Bool) -> Double {
        (stride - (pressed ? 0.46 : 0)) * depth / hypot(depth, crossfield)
    }
}

/// The front can disrupt a handoff only when a defender clears his blocker and
/// reaches the runner's track before the runner gets beyond the line.
struct RunFrontContact {
    private static let edgeLandmark = 4.6

    /// The space between the interior shade and the edge reflects the two blocks the back can run behind.
    static func creaseAdvantage(in group: Formation, approach: HandoffApproach, combination: Combination, zone: Bool) -> Double {
        let inside = blockAdvantage(on: combination.anchor, against: combination.tackle, edge: false, zone: zone)
        let outside = blockAdvantage(on: group.tackle, against: group.edge, edge: true, zone: zone)
        let edgeShare = min(1, max(0, (approach.width - combination.shade) / (edgeLandmark - combination.shade)))
        return inside + (outside - inside) * edgeShare
    }

    private static func blockAdvantage(on blocker: Athlete, against defender: Athlete, edge: Bool, zone: Bool) -> Double {
        let line = blocker.skills, front = defender.skills
        let anchor = edge && zone ? line.speed * 0.36 + line.technique * 0.64
            : line.power * 0.50 + line.technique * 0.50
        let rush = edge ? front.speed * 0.39 + front.technique * 0.40 + front.power * 0.21
            : front.power * 0.46 + front.technique * 0.42 + front.speed * 0.12
        return anchor - rush
    }

    /// The center and playside guard work the interior shade. One stays on the tackle and the other releases.
    struct Combination {
        let shade: Double
        let anchor, climber, tackle: Athlete
        let climbWidth: Double

        init(in group: Formation, random: inout RandomSource) {
            let left = group.tackle.id == group.offense[2].id
            shade = 0.7 + random.unit() * 2.0
            let guardPlayer = group.offense[left ? 3 : 5]
            anchor = shade < 1.25 ? group.offense[4] : guardPlayer
            climber = shade < 1.25 ? guardPlayer : group.offense[4]
            tackle = group.defense[left ? 2 : 1]
            climbWidth = shade < 1.25 ? 2.1 : 0
        }
    }

    private struct Block {
        let blocker, defender: Athlete
        let arrival, gap: Double
    }

    let blocker, defender: Athlete
    let exchangeTime, contactTime, depth: Double
    let acrossAtExchange: Bool
    private let gap, upfieldSpeed, cutAngle: Double

    init?(in group: Formation, zone: Bool, optionGive: Bool, underCenter: Bool?, read: RunRead, earlyRead: RunRead? = nil,
          tired: Double, random: inout RandomSource) {
        let approach = HandoffApproach(in: group, zone: zone, optionGive: optionGive, underCenter: underCenter,
                                      tired: tired, random: &random)
        self.init(in: group, zone: zone, optionGive: optionGive, approach: approach, read: read,
                  earlyRead: earlyRead, random: &random)
    }

    init?(in group: Formation, zone: Bool, optionGive: Bool, approach: HandoffApproach, read: RunRead,
          earlyRead: RunRead?, combination: Combination? = nil,
          onFirstThreat: (Athlete, Athlete) -> Void = { _, _ in }, random: inout RandomSource) {
        exchangeTime = approach.time
        let exchangeDepth = approach.depth, width = approach.width
        let interior = combination ?? Combination(in: group, random: &random)
        var blockRead = RandomSource(seed: random.state ^ 0xb630f2a18d9749cd)

        func duel(_ blocker: Athlete, _ defender: Athlete, landmark: Double, edge: Bool, reaction: Double) -> Block {
            let line = blocker.skills, front = defender.skills
            let advantage = Self.blockAdvantage(on: blocker, against: defender, edge: edge, zone: zone)
            let distance = abs(landmark - width)
            let shed = 0.84 + advantage * 0.008 + reaction * 1.83
            let recovery = edge ? 0 : Self.falseStepTravel(trackOffset: width - landmark,
                recognition: front.awareness, blockerTechnique: line.technique,
                read: blockRead.unit(), step: blockRead.unit())
            let arrival = shed + (distance + recovery) / (3.7 + front.speed * 0.019)
            return Block(blocker: blocker, defender: defender, arrival: arrival, gap: distance)
        }

        let inside = duel(interior.anchor, interior.tackle,
                          landmark: interior.shade, edge: false, reaction: random.unit())
        let outside = duel(group.tackle, group.edge, landmark: Self.edgeLandmark, edge: true, reaction: random.unit())
        let first = !optionGive && outside.arrival < inside.arrival ? outside : inside
        onFirstThreat(first.blocker, first.defender)
        blocker = first.blocker
        defender = first.defender
        gap = first.gap
        let downhill = 2.45 + defender.skills.speed * 0.022
        // The runner moves from the exchange toward the line. The defender
        // starts half a yard across it after clearing his blocker and closing laterally.
        let frontAtExchange = 0.5 - max(0, exchangeTime - first.arrival) * downhill
        acrossAtExchange = frontAtExchange < -0.5 && gap <= 3
        // A defender in the backfield at the exchange has to follow the carrier
        // across his face. He cannot keep his full downhill speed while turning.
        let lateral = abs(width - approach.meshWidth)
        let turn = Self.turnAtExchange(downhill: downhill, lateralDistance: lateral)
        cutAngle = acrossAtExchange ? turn.angle : 0
        let contactSpeed = acrossAtExchange ? turn.downhill : downhill
        let runnerRead = acrossAtExchange ? (earlyRead ?? read) : read
        upfieldSpeed = approach.upfield(pressed: runnerRead.pressed)
        let pursuitStart = max(exchangeTime, first.arrival)
        let backDepth = -exchangeDepth + (pursuitStart - exchangeTime) * upfieldSpeed
        let defenderDepth = 0.5 - (pursuitStart - first.arrival) * downhill
        guard backDepth < defenderDepth else { return nil }
        let closingTime = (defenderDepth - backDepth) / (contactSpeed + upfieldSpeed)
        contactTime = pursuitStart + closingTime
        depth = defenderDepth - closingTime * contactSpeed
    }

    /// Work back to the assigned gap if the tackle steps toward the wrong shoulder.
    /// A runner already inside his reach needs no lateral read. A wider track can
    /// cost one wrong step and one step to recover, even after the block is shed.
    static func falseStepTravel(trackOffset: Double, recognition: Double, blockerTechnique: Double,
                                read: Double, step: Double) -> Double {
        let stepLength = 0.13 + 0.42 * step * step
        let wrongStep = min(stepLength, max(0, abs(trackOffset) - 0.5) * 0.40)
        let readChance = min(0.95, max(0.30, 0.71 + (recognition - blockerTechnique) * 0.007))
        return read < readChance ? 0 : 2 * wrongStep
    }

    /// Effective forward speed falls as more of the defender's travel is across the field.
    static func turnAtExchange(downhill: Double, lateralDistance: Double) -> (angle: Double, downhill: Double) {
        let angle = min(1, abs(lateralDistance) / 4.5)
        return (angle, max(0.12, downhill * 0.60 * (1 - angle)))
    }

    /// The same safety pursuit applies once the runner reaches an already-open lane.
    static func openField(back: Athlete, safety: Athlete, stride: Double) -> (yards: Double, outran: Bool) {
        let speed = back.skills.speed
        let breakaway = min(0.23, max(0.06, 0.16 + (speed - safety.skills.speed) * 0.0025))
        if stride > 1 - breakaway {
            return (35 + (stride - 1 + breakaway) / breakaway * (35 + speed * 0.25), true)
        }
        return (8 + stride / (1 - breakaway) * (9 + speed * 0.16), false)
    }

    func finish(back: Athlete, tired: Double, wrap: Double, random: inout RandomSource) -> (yards: Double, escaped: Bool) {
        let angle = min(1, max(0, 0.20 + gap * 0.11 + cutAngle * 0.32 + (random.unit() - 0.5) * 0.58))
        let power = back.skills.power - (defender.skills.power + defender.skills.technique) * 0.5
        let travel = max(0, 0.80 + angle * 3.5 + (wrap - 0.5) * 2.9 + (upfieldSpeed - 3.6) * 0.32
                         + power * 0.024 - tired)
        let escape = 0.035 + angle * 0.31 + (back.skills.speed - defender.skills.speed) * 0.0016
        let escaped = random.unit() < min(0.43, max(0.018, escape))
        let secondLevel = escaped ? 1.5 + random.unit() * (3.3 + max(0, back.skills.speed - 60) * 0.055) : 0
        return (depth + travel + secondLevel, escaped)
    }
}
