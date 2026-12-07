import Foundation

/// Contact can knock the ball loose after the carrier secures it. The catch, sack or
/// scramble keeps its own yards and credits.
public struct ContactFumble: Codable, Equatable {
    public let carrierID: Int
    public let forcedBy: Int?
    /// Nil when the ball left the field before anyone secured it.
    public let recoveredBy: Int?
    public let lost: Bool
    /// Yards the loose ball moved toward the offense's goal before it was secured or left the field.
    /// Nil on earlier plays, where it was secured at the contact.
    public var travel: Int? = nil
    public var outOfBounds: Bool? = nil
    /// Yards the recoverer ran toward the goal his team attacks after securing the ball.
    public var advance: Int? = nil

    static func resolve(_ event: PlayEvent, group: Formation, facts: PassContactFacts = PassContactFacts(), fumblerOnly: Bool = false,
                        seed: UInt64, rate clubRate: Double = 1) -> Self? {
        // Reaching either goal line ends the play first. A declined hold was judged on the original result.
        guard event.points == 0, event.offensiveHolding == nil, event.pass?.scrambleSlide != true,
              (1..<100).contains(event.spot + event.yards) else { return nil }
        let carrierID: Int?, firstID: Int?, risk: Double
        var helperID: Int?, helperWork = 1.0
        switch event.kind {
        case .completion:
            (carrierID, firstID, risk) = (event.targetID, event.tackle?.playerID, 0.011)
            helperID = event.tackle?.assistID
        case .sack:
            let finish = event.pass?.sackFinish
            (carrierID, firstID, risk) = (event.passerID, finish?.firstID ?? event.defenderID, 0.12)
            helperID = finish?.tackleAssistID ?? finish?.sharedID
            // A second rusher without a share of the sack did less of the work at contact.
            if finish?.sharedID == nil { helperWork = 0.5 }
        case .scramble:
            // The pursuing safety and the defender at the first cut are recorded separately.
            (carrierID, firstID, risk) = (event.carrierID, event.pass?.scrambleTacklerID ?? event.tackle?.playerID, 0.015)
        default: return nil
        }
        guard let carrier = group.offense.first(where: { $0.id == carrierID }),
              let first = group.defense.first(where: { $0.id == firstID }) else { return nil }
        let helper = group.defense.first { $0.id == helperID && $0.id != first.id }
        var draw = RandomSource(seed: seed ^ 0x6f2c1b4c3a9d8570)
        let leverage = (first.skills.technique - carrier.skills.hands) * 0.012
        // The offense's head coach scales the club's chance on the same draw (#489).
        guard draw.unit() < risk * min(1.65, max(0.55, 1 + leverage)) * clubRate else { return nil }
        var forcer = first
        if let helper {
            let share = helper.skills.technique * helperWork
            if draw.unit() * (first.skills.technique + share) < share { forcer = helper }
        }
        // The fumble and forcer draws come first, so they don't depend on how the ball is recovered.
        let draws = LooseBall.Draws(key: draw.next())
        let near = LooseBall.contenders(event, group: group, carrier: carrier, tacklers: [first, helper].compactMap { $0 },
                                        forcer: forcer, facts: facts, draws: draws)
        // The carrier's running speed at the contact. A passer being sacked is not running.
        let contact = LooseBall.contact(event, facts: facts)
        var heading = (depth: 0.0, width: 0.0)
        if event.kind == .completion { heading.depth = 1 }
        if event.kind == .scramble, let run = facts.scramble {
            let path = hypot(run.takeoffDepth + Double(event.yards), run.laneWidth)
            heading = ((run.takeoffDepth + Double(event.yards)) / path, run.laneWidth / path)
        }
        let speed = RushApproach.topSpeed(carrier)
        // A catch places the coverage downfield of the ball, so the offense's recoverer can run with it too.
        // A sack or a scramble does not.
        return settle(carrier: carrier, forcer: forcer, contenders: near, contact: contact,
                      momentum: (heading.depth * speed, heading.width * speed), spot: event.spot, draws: draws,
                      offenseAdvances: event.kind == .completion, fumblerOnly: fumblerOnly)
    }

    /// Where play goes on, with yard lines measured from the offense's goal line. A ball that goes forward
    /// out of bounds comes back to the fumble; one out of the end zone the offense attacks is a touchback
    /// and one out of its own end zone a safety. On fourth down and after the two-minute warning only the
    /// fumbler can advance it, so a teammate's recovery ahead of the fumble comes back to it. Nil on
    /// earlier plays, which ended at the contact.
    enum Restart: Equatable { case offense(Int), defense(Int), touchback, offenseTouchdown, defenseTouchdown, safety }

    func restart(fumbledAt: Int, fourthDownOrLate: Bool) -> Restart? {
        guard let travel else { return nil }
        let ended = fumbledAt + travel, advance = self.advance ?? 0
        if outOfBounds == true {
            return ended >= 100 ? .touchback : ended <= 0 ? .safety : .offense(min(ended, fumbledAt))
        }
        if lost {
            if ended >= 100 { return .touchback }
            return ended - advance <= 0 ? .defenseTouchdown : .defense(ended - advance)
        }
        let line = fourthDownOrLate && recoveredBy != carrierID ? min(ended, fumbledAt) : ended + advance
        return line >= 100 ? .offenseTouchdown : line <= 0 ? .safety : .offense(line)
    }

    /// The engine's own chance that a designed carrier loses the ball has already come up. The carry keeps its
    /// yards and credits. A carry that reached an end zone, went out of bounds or ended in a slide had no
    /// loose ball. The recorded tackler forced it; with no tackler the runner lost it on his own.
    static func resolveCarry(_ event: PlayEvent, group: Formation, carrier: Athlete, run: RunContactFacts? = nil,
                             fumblerOnly: Bool = false, seed: UInt64) -> Self? {
        guard (1..<100).contains(event.spot + event.yards), event.readOption?.slid != true,
              event.runRead?.openStop?.forcedOut != true, event.receiverMotion?.leftField != true else { return nil }
        let contact = event.firstRunContact
        let firstID = event.receiverMotion?.finisherID ?? event.runRead?.openStop?.defenderID
            ?? contact.flatMap { $0.escaped ? nil : $0.defenderID }
        let first = group.defense.first { $0.id == firstID }
        let helper = event.tackle.flatMap { tackle in
            tackle.playerID == firstID ? group.defense.first { $0.id == tackle.assistID } : nil
        }
        var draw = RandomSource(seed: seed ^ 0x51f0c3a87e2d9b46)
        let draws = LooseBall.Draws(key: draw.next())
        let near = LooseBall.contenders(event, group: group, carrier: carrier, tacklers: [first, helper].compactMap { $0 },
                                        forcer: first ?? carrier, facts: PassContactFacts(), run: run, draws: draws)
        let speed = RushApproach.topSpeed(carrier)
        return settle(carrier: carrier, forcer: first, contenders: near, contact: LooseBall.contact(event, facts: PassContactFacts(), run: run),
                      momentum: (speed, 0), spot: event.spot, draws: draws, offenseAdvances: run != nil, fumblerOnly: fumblerOnly)
    }

    /// Run the loose ball out to its finish and chart it. Widths are from the snap, which is drawn between the
    /// hashes unless the play knows how far the frame's zero is from the middle of the field.
    static func settle(carrier: Athlete, forcer: Athlete?, contenders: [LooseBall.Contender], contact: FieldPoint,
                       momentum: (depth: Double, width: Double), spot: Int, draws: LooseBall.Draws, snapOffset: Double? = nil,
                       offenseAdvances: Bool = false, fumblerOnly: Bool = false,
                       assuming a: LooseBall.Assumptions = LooseBall.Assumptions()) -> Self? {
        let field = LooseBall.Field(spot: spot, snapOffset: snapOffset ?? (draws.unit(.snap) - 0.5) * 6.17)
        let ball = LooseBall.ball(from: contact, momentum: momentum, draws: draws, assuming: a)
        let race = LooseBall.race(contenders, ball: ball, field: field, draws: draws, assuming: a)
        // A yard line between the goal lines stays between them when it is rounded.
        func yards(_ point: FieldPoint) -> Int {
            let line = Int((Double(spot) + point.depth).rounded())
            if point.depth < field.goal && point.depth > field.ownGoal { return min(99, max(1, line)) - spot }
            return point.depth >= field.goal ? max(100, line) - spot : min(0, line) - spot
        }
        let fumbled = yards(contact)
        switch race.finish {
        case let .outOfBounds(out):
            // Out of the end zone the offense attacks, the defense takes a touchback.
            return Self(carrierID: carrier.id, forcedBy: forcer?.id, recoveredBy: nil, lost: out.depth >= field.goal,
                        travel: yards(out) - fumbled, outOfBounds: true)
        case let .recovered(at, time):
            guard let winner = race.winner else { return nil }
            // A defender runs with it. So does the offense's recoverer where the play places the defenders
            // downfield of the ball, except that on fourth down and after the two-minute warning only the
            // fumbler can advance it.
            let runs = winner.defense || (offenseAdvances && (!fumblerOnly || winner.player.id == carrier.id))
            let returns = runs && at.depth < field.goal && at.depth > field.ownGoal
            let run = returns ? LooseBall.runBack(winner, from: at, at: time, among: contenders, field: field, draws: draws, assuming: a)
                              : (yards: 0, touchdown: false)
            // Yards to the goal line he runs toward from where he secured it.
            let room = winner.defense ? spot + yards(at) : 100 - spot - yards(at)
            let gained = run.touchdown ? room : min(room - 1, Int(run.yards.rounded()))
            return Self(carrierID: carrier.id, forcedBy: forcer?.id, recoveredBy: winner.player.id, lost: winner.defense,
                        travel: yards(at) - fumbled, advance: returns ? gained : nil)
        }
    }
}

public struct ContactFumbleLine: Codable, Equatable {
    public var fumbles = 0, lost = 0, forced = 0, ownRecoveries = 0, opponentRecoveries = 0
    /// Yards gained running with recovered fumbles, and touchdowns scored on them. Older lines omit them.
    public var recoveryYards: Int?, recoveryTouchdowns: Int?

    mutating func add(_ other: Self) {
        fumbles += other.fumbles
        lost += other.lost
        forced += other.forced
        ownRecoveries += other.ownRecoveries
        opponentRecoveries += other.opponentRecoveries
        if let yards = other.recoveryYards { recoveryYards = (recoveryYards ?? 0) + yards }
        if let scores = other.recoveryTouchdowns { recoveryTouchdowns = (recoveryTouchdowns ?? 0) + scores }
    }

    var facts: [String] {
        var facts: [String] = []
        if fumbles > 0 { facts.append("\(fumbles) \(fumbles == 1 ? "fumble" : "fumbles") · \(lost) lost") }
        if forced > 0 { facts.append("\(forced) forced \(forced == 1 ? "fumble" : "fumbles")") }
        // Recoveries of the opponent's fumbles are already part of takeaways.
        if ownRecoveries > 0 { facts.append("\(ownRecoveries) own \(ownRecoveries == 1 ? "fumble" : "fumbles") recovered") }
        if let yards = recoveryYards, yards > 0 { facts.append("\(yards) fumble return \(yards == 1 ? "yard" : "yards")") }
        if let scores = recoveryTouchdowns, scores > 0 { facts.append("\(scores) fumble \(scores == 1 ? "touchdown" : "touchdowns")") }
        return facts
    }
}

extension GameRecord {
    mutating func record(_ fumble: ContactFumble, scored: Bool = false) {
        func update(_ id: Int, _ change: (inout ContactFumbleLine) -> Void) {
            var line = players[id]?.contactFumbles ?? ContactFumbleLine()
            change(&line)
            players[id, default: PlayerLine()].contactFumbles = line
        }
        update(fumble.carrierID) {
            $0.fumbles += 1
            if fumble.lost { $0.lost += 1 }
        }
        if let forcer = fumble.forcedBy { update(forcer) { $0.forced += 1 } }
        guard let recoverer = fumble.recoveredBy else { return }
        update(recoverer) {
            if fumble.lost { $0.opponentRecoveries += 1 } else { $0.ownRecoveries += 1 }
            if let yards = fumble.advance, yards > 0 { $0.recoveryYards = ($0.recoveryYards ?? 0) + yards }
            if scored { $0.recoveryTouchdowns = ($0.recoveryTouchdowns ?? 0) + 1 }
        }
        if fumble.lost { players[recoverer, default: PlayerLine()].takeaways += 1 }
    }
}
