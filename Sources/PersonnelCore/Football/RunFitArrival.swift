import Foundation

/// Lateral landmarks are yards from the center, from the offense's perspective.
/// A base front has a middle linebacker and two shoulders. Nickel replaces the
/// third linebacker with the slot corner and widens the remaining pair.
struct RunFitArrival {
    enum Track: String, Codable { case inside = "Inside", outside = "Outside", cutback = "Cutback" }
    let track: Track
    let defender: Athlete
    let linebackerAssignment: Bool
    let trackWidth: Double
    let fitWidth, fitDepth: Double
    /// The second-level defender a lead back stayed on, so the next fitter met the runner instead (#420).
    var leadHeld: Int?

    static func runnerTrack(in group: Formation, zone: Bool, read: RunRead, front: ShortYardageFront?,
                            optionGive: Bool, draw: Double, backside: BacksideRunBlock.Decision? = nil,
                            chasedMotion: Bool = false) -> Track {
        if let assigned = front?.track { return assigned == .outside ? .outside : .inside }
        if optionGive { return .inside }
        let left = group.tackle.id == group.offense[2].id
        if zone, read.pressed, read.lane == .developing {
            let guardSkills = group.offense[left ? 5 : 3].skills, tackle = group.defense[left ? 1 : 2].skills
            let cutoff = (guardSkills.technique + guardSkills.speed - tackle.power - tackle.technique) / 2
            let edgeHold = group.edge.skills.power - group.tackle.skills.technique
            // When the backside edge follows jet motion, the gap inside him opens for the pressing back.
            let widenedEdge = chasedMotion ? 0.12 : 0
            if draw < chance(0.40 + cutoff * 0.008 + edgeHold * 0.006 + (backside?.cutbackChange ?? 0) + widenedEdge) {
                return .cutback
            }
        }
        if zone, read.lane == .open {
            let contain = (group.edge.skills.speed + group.edge.skills.power) / 2
            if draw < chance(0.52 + (group.back.skills.speed - contain) * 0.008) { return .outside }
        }
        return .inside
    }

    init(in group: Formation, track: Track, space: Double, safetyDown: Bool, scraping: Int?,
         landmarkWidth: Double? = nil, lead: RunBlock? = nil, draw: inout RandomSource) {
        self.track = track
        let side = Self.playSide(group)
        let width = Self.landmark(track, unit: draw.unit())
        let landmark = (landmarkWidth ?? width) * side
        trackWidth = landmark
        let depth = 1.0 + min(1, max(0, space)) * 3.0
        var arrivals: [(player: Athlete, time: Double, width: Double, depth: Double)] = []
        func fit(_ player: Athlete, width: Double, depth start: Double) {
            guard player.id != scraping else { return }
            let ground = hypot(width - landmark, start - depth)
            let reaction = 0.22 + (75 - player.skills.awareness) * 0.006 + draw.unit() * 0.22
            arrivals.append((player, reaction + ground / (3.6 + player.skills.speed * 0.034), width, start))
        }
        for fitter in Self.fitters(in: group, safetyDown: safetyDown) {
            fit(group.defense[fitter.slot], width: fitter.width, depth: fitter.depth)
        }
        // The first defender to arrive wins the fit, as before, unless the lead back is on him and holds him; then the
        // next one meets the runner. The duel has its own stream, so no other draw moves.
        var order = arrivals.enumerated().sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }.map(\.element)
        if track != .cutback, let lead, order.count > 1, order[0].player.id == lead.defenderID,
           let back = group.offense.first(where: { $0.id == lead.blockerID }) {
            var duel = RandomSource(seed: draw.state ^ 0x2545f4914f6cdd1d)
            let shed = order[0].player.skills.power * 0.40 + order[0].player.skills.technique * 0.35
                + order[0].player.skills.awareness * 0.25
            if duel.unit() < chance(0.55 + (back.leadBlock - shed) * 0.025) {
                leadHeld = order[0].player.id
                order.removeFirst()
            }
        }
        let winner = order.first?.player ?? group.defense[4]
        let chosenWidth = order.first?.width ?? 0, chosenDepth = order.first?.depth ?? 0
        defender = winner
        linebackerAssignment = !safetyDown || winner.id != group.defense[9].id
        fitWidth = chosenWidth
        fitDepth = chosenDepth
    }

    /// -1 when the run goes to the left tackle's side.
    static func playSide(_ group: Formation) -> Double { group.tackle.id == group.offense[2].id ? -1.0 : 1.0 }

    /// The runner's landmark across the line for a track, before it is turned to the play side.
    static func landmark(_ track: Track, unit: Double) -> Double {
        switch track {
        case .inside: return 0.9 + unit * 1.8
        case .outside: return 4.6 + unit * 2.4
        case .cutback: return -(1.0 + unit * 2.2)
        }
    }

    /// The box defenders who fit the run, where they align at the snap: the defense slot, yards across
    /// and yards off the ball.
    static func fitters(in group: Formation, safetyDown: Bool) -> [(slot: Int, width: Double, depth: Double)] {
        var fitters: [(slot: Int, width: Double, depth: Double)]
        if group.personnel.nickel {
            // The inside receiver brings the extra DB wider and deeper before he can join the run.
            fitters = [(4, 1.9, 4.1), group.personnel.dimeBack != nil ? (5, -4.4, 5.2) : (5, -2.2, 4.3)]
        } else {
            fitters = [(4, 0.6, 3.8), (5, -3.5, 4.3), (6, 4.6, 4.4)]
        }
        if safetyDown { fitters.append((9, -5.4, 4.8)) }
        return fitters
    }
}
