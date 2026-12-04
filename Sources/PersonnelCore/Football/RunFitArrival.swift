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
         landmarkWidth: Double? = nil, blocks: [RunBlock]? = nil, draw: inout RandomSource) {
        self.track = track
        let side = Self.playSide(group)
        let width = Self.landmark(track, unit: draw.unit())
        let landmark = (landmarkWidth ?? width) * side
        trackWidth = landmark
        let depth = 1.0 + min(1, max(0, space)) * 3.0
        var earliest = Double.infinity, winner = group.defense[4]
        var chosenWidth = 0.0, chosenDepth = 0.0
        func fit(_ player: Athlete, width: Double, depth start: Double) {
            guard player.id != scraping else { return }
            let ground = hypot(width - landmark, start - depth)
            let reaction = 0.22 + (75 - player.skills.awareness) * 0.006 + draw.unit() * 0.22
            let arrival = reaction + ground / (3.6 + player.skills.speed * 0.034)
                + Self.engagement(of: player, blocks: blocks, offense: group.offense)
            if arrival < earliest {
                earliest = arrival
                winner = player
                chosenWidth = width
                chosenDepth = start
            }
        }
        for fitter in Self.fitters(in: group, safetyDown: safetyDown) + Self.forceFitters(in: group, charted: blocks != nil) {
            fit(group.defense[fitter.slot], width: fitter.width, depth: fitter.depth)
        }
        defender = winner
        linebackerAssignment = !safetyDown || winner.id != group.defense[9].id
        fitWidth = chosenWidth
        fitDepth = chosenDepth
    }

    /// Seconds a second-level defender loses getting off the blocker the call sends to him. The call's climbing, pulling
    /// and double-team climbers work up to linebackers; whoever the call leaves alone fits the run first more often.
    /// A strong, technical linebacker sheds sooner. Without charted blocks (older callers) nobody is delayed.
    static func engagement(of player: Athlete, blocks: [RunBlock]?, offense: [Athlete]) -> Double {
        guard let block = blocks?.first(where: { block in
            block.climbsTo == player.id || (block.defenderID == player.id && [.climb, .pull].contains(block.kind))
        }), let blocker = offense.first(where: { $0.id == block.blockerID }) else { return 0 }
        let hold = blocker.skills.power * 0.5 + blocker.skills.technique * 0.5
        let shed = player.skills.power * 0.5 + player.skills.technique * 0.5
        return min(0.75, max(0.10, 0.40 + (hold - shed) * 0.008))
    }

    /// The nickel defender over the slot sets the edge on a run his way, as the base front's outside linebacker does.
    /// He is not a box fitter for the blocking call, which leaves him to the receivers. Only live runs with a charted
    /// call include him, so a run timed before blocks were charted keeps its original fit.
    static func forceFitters(in group: Formation, charted: Bool) -> [(slot: Int, width: Double, depth: Double)] {
        guard charted, group.personnel.nickel, group.defense.indices.contains(6) else { return [] }
        return [(6, 5.4, 4.9)]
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
