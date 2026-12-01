import Foundation

/// A receiver crossed the formation before the exchange. A decoy never gains a rushing attempt.
public struct ReceiverMotion: Equatable, Codable {
    public let receiverID, edgeID: Int
    public let handoff, edgeFollowed: Bool
    public var blockerID, forceID: Int?
    public var sealed: Bool?
    public var tackleID: Int?
    public var edgeSealed: Bool?
    public var firstContact: RunRead.Contact?
    public var finisherID: Int?
    public var leftField: Bool?
}

extension Athlete {
    var sweepFit: Double {
        skills.speed * 0.49 + skills.awareness * 0.23 + skills.power * 0.16 + skills.hands * 0.12
    }
}

struct JetSweep {
    let receiver, lead, force, edge, tackle, support, backside: Athlete
    let insideFit, farSafety: Athlete
    let handoff, follows, left: Bool

    /// Align a real receiver off the line on the back's run side. His motion threatens the other edge.
    static func call(in group: Formation, plan: StaffPlan, down: Int, toGo: Int, wear: [Int: Double],
                     random: inout RandomSource) -> JetSweep? {
        guard group.passer.position == .qb, down < 4 || toGo > 1 else { return nil }
        let left = group.tackle.id == group.offense[6].id
        let candidates = [group.offense[left ? 8 : 7], group.offense[10]].filter { $0.position == .wr }
        guard let best = candidates.map(\.sweepFit).max() else { return nil }
        let practice = plan.receiverMotionPreference ?? 0.5
        let attack: Double
        switch plan.offense {
        case .zone: attack = 1.38
        case .quick: attack = 1.14
        case .spread: attack = 0.97
        case .protected: attack = 0.70
        }
        let personnel = exp(min(1.15, max(-1.1, (best - 73) * 0.073)))
        let motion = min(0.19, 0.047 * attack * (0.27 + 2.25 * practice * practice) * personnel)
        guard random.unit() < motion else { return nil }
        let weights = candidates.map {
            exp(($0.sweepFit - best) * 0.15) * (group.offense[10].id == $0.id ? 1.22 : 1)
                / (1 + wear[$0.id, default: 0])
        }
        let ticket = random.unit() * weights.reduce(0,+)
        let receiver = ticket < weights[0] ? candidates[0] : candidates[candidates.count - 1]
        let edge = group.defense[left ? 3 : 0]
        let gives = random.unit() < 0.32
        let follows = random.unit() < min(0.72,max(0.16,0.53 + (edge.style.vertical - 0.5) * 0.38
            - (edge.skills.awareness - 67) * 0.008))
        let lead = group.offense[left ? 7 : 8]
        let force = group.defense[left ? 7 : 8]
        return JetSweep(receiver: receiver, lead: lead, force: force, edge: edge,
                        tackle: group.offense[left ? 2 : 6], support: group.defense[left ? 9 : 10],
                        backside: group.defense[left ? 8 : 7],
                        insideFit: group.defense[left ? 5 : (group.personnel.nickel ? 4 : 6)],
                        farSafety: group.defense[left ? 10 : 9], handoff: gives, follows: follows, left: left)
    }

    var chart: ReceiverMotion {
        ReceiverMotion(receiverID: receiver.id, edgeID: edge.id, handoff: handoff, edgeFollowed: follows)
    }

    private struct Pursuer {
        let player: Athlete
        let width, depth, ready, lateralSpeed, verticalSpeed: Double

        func reaches(_ width: Double, _ depth: Double, at time: Double) -> Bool {
            guard time >= ready else { return false }
            let lateral = width - self.width, vertical = depth - self.depth
            let distance = hypot(lateral, vertical)
            guard distance > 0.72 else { return true }
            let initial = (lateral * lateralSpeed + vertical * verticalSpeed) / distance
            let top = max(5.7, 7.3 + (player.skills.speed - 69) * 0.056)
            let acceleration = max(2.8, 4.4 + (player.skills.speed - 69) * 0.037)
            let elapsed = time - ready
            let building = min(elapsed, (top - initial) / acceleration)
            let travel = initial * building + 0.5 * acceleration * building * building + top * (elapsed - building)
            return distance <= 0.72 + travel
        }
    }

    /// Race the ball and the actual front, force and pursuit players to the same landmarks.
    func carry(underCenter: Bool, safetyDown: Bool, shell: Coverage, yardsToGoal: Int,
               random: inout RandomSource) -> (yards: Int, chart: ReceiverMotion) {
        var film = chart
        let exchange = (underCenter ? 0.42 : 0.67) + random.unit() * 0.48
        let mesh = (underCenter ? 2.30 : 3.55) + random.unit() * 1.10
        let corner = 7.4 + random.unit() * 4.1
        let turnDepth = -0.55 + random.unit() * 2.7
        let diagonally = hypot(corner, turnDepth + mesh)
        let crossSpeed = max(4, 5.80 + (receiver.skills.speed - 69) * 0.046 + random.unit() * 1.45)
        let toTurn = diagonally / crossSpeed
        let upfield = max(4.6, 6.65 + (receiver.skills.speed - 69) * 0.060 + random.unit() * 1.4)
        let drift = 0.12 + random.unit() * 0.38
        let sideline = 23.6 + random.unit() * 6.1

        let reach = tackle.skills.technique * 0.55 + tackle.skills.speed * 0.45
        let shed = edge.skills.technique * 0.57 + edge.skills.power * 0.43
        // The tackle attempts to get his helmet across the end's outside shoulder.
        // A defender who takes his first step at the back must redirect before widening.
        let outsideShoulder = 0.45 + random.unit() * 0.7
        let tackleTime = 0.13 + (1.05 + outsideShoulder) / (2.55 + reach * 0.016)
            + random.unit() * 0.23
        let edgeTime = 0.10 + outsideShoulder / (2.50 + shed * 0.017)
            + (follows ? 0.09 : 0.37) + random.unit() * 0.53
        let pinned = tackleTime < edgeTime
        film.tackleID = tackle.id
        film.edgeSealed = pinned
        let edgeDelay = max(0.26, 0.53 + random.unit() * 1.37 + (reach - shed) * 0.016
                            + (follows ? -0.25 : 0.32))
        let forceWidth = 7.1 + random.unit() * 4.0
        let forceDepth = (shell == .press ? 0.5 : 2.4) + random.unit() * 3.9
        let contact = lead.skills.technique * 0.42 + lead.skills.power * 0.40 + lead.skills.awareness * 0.18
        let escape = force.skills.technique * 0.45 + force.skills.power * 0.32 + force.skills.awareness * 0.23
        let seal = random.unit() < min(0.84, max(0.18, 0.59 + (contact - escape) * 0.014))
        film.blockerID = lead.id
        film.forceID = force.id
        film.sealed = seal
        let rolled = safetyDown && left
        let safDepth = min(Double(yardsToGoal) + 1, (rolled ? 5.2 : 9.0) + random.unit() * 6)
        let near = Pursuer(player: edge, width: pinned ? 3.35 : 4.5, depth: follows ? -0.45 : 0.7,
                           ready: edgeDelay + (pinned ? 1.20 : 0),
                           lateralSpeed: pinned ? -0.6 : (follows ? 2.1 : 0.25), verticalSpeed: -0.5)
        let contain = Pursuer(player: force, width: forceWidth, depth: forceDepth,
                              ready: seal ? 1.68 + random.unit() * 1.6 : 0.42 + random.unit() * 0.7,
                              lateralSpeed: seal ? -0.3 : 0.6, verticalSpeed: seal ? 0.2 : -0.55)
        let deep = Pursuer(player: support, width: 4.8 + random.unit() * 5, depth: safDepth,
                           ready: 1.00 + random.unit() * 0.95 + (74 - support.skills.awareness) * 0.011,
                           lateralSpeed: 0.5, verticalSpeed: rolled ? -0.9 : 1.2)
        let chase = Pursuer(player: backside, width: -3.5 - random.unit() * 3.5, depth: 1.5 + random.unit() * 3,
                            ready: shell == .press ? 0.52 : 1.30,
                            lateralSpeed: shell == .press ? 2.4 : 0.5, verticalSpeed: 0.2)
        let scrape = Pursuer(player: insideFit, width: 2.1 + random.unit() * 1.9,
                             depth: 3.8 + random.unit() * 0.8,
                             ready: 1.05 + random.unit() * 1.10 + (73 - insideFit.skills.awareness) * 0.011,
                             lateralSpeed: 0.7, verticalSpeed: -0.5)
        let farDepth = min(Double(yardsToGoal) + 1, (safetyDown && !left ? 5.8 : 11.2) + random.unit() * 4.6)
        let cross = Pursuer(player: farSafety, width: -3.5 - random.unit() * 3.5,
                            depth: farDepth, ready: 1.2 + random.unit() * 0.95,
                            lateralSpeed: 0.6, verticalSpeed: safetyDown && !left ? -0.8 : 0.9)
        let pursuit = [near, contain, scrape, deep, chase, cross]
        var tried = Set<Int>()
        var time = 0.10
        while true {
            let width, depth: Double
            if time < toTurn {
                width = corner * time / toTurn
                depth = -mesh + (turnDepth + mesh) * time / toTurn
            } else {
                let past = (time - toTurn) * upfield
                depth = turnDepth + past
                width = corner + past * drift
            }
            if depth >= Double(yardsToGoal) { return (yardsToGoal, film) }
            if width >= sideline {
                film.leftField = true
                return (min(yardsToGoal - 1, Int(depth.rounded())), film)
            }
            for opponent in pursuit where !tried.contains(opponent.player.id) && opponent.reaches(width, depth, at: exchange + time) {
                let tackler = opponent.player
                tried.insert(tackler.id)
                let difference = receiver.skills.power * 0.42 + receiver.skills.speed * 0.38 + receiver.skills.awareness * 0.20
                    - tackler.skills.technique * 0.52 - tackler.skills.power * 0.27 - tackler.skills.speed * 0.21
                let beaten = random.unit() < min(0.38, max(0.05, 0.18 + difference * 0.006))
                if film.firstContact == nil {
                    let mark = Int(depth.rounded())
                    film.firstContact = RunRead.Contact(defenderID: tackler.id, escaped: beaten,
                                                        yardsFromLine: mark >= yardsToGoal - 100 ? mark : nil)
                }
                if !beaten {
                    let forward = time < toTurn ? crossSpeed * (turnDepth + mesh) / diagonally : upfield
                    let travel = max(0, 0.26 + forward * (0.13 + 0.40 * random.unit()) + difference * 0.019)
                    let mark = min(yardsToGoal, Int((depth + travel).rounded()))
                    if mark < yardsToGoal { film.finisherID = tackler.id }
                    return (mark, film)
                }
            }
            time += 0.10
        }
    }
}
