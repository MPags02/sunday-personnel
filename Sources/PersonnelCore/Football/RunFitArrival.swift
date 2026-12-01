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
         landmarkWidth: Double? = nil, draw: inout RandomSource) {
        self.track = track
        let side = group.tackle.id == group.offense[2].id ? -1.0 : 1.0
        let width: Double
        switch track {
        case .inside: width = 0.9 + draw.unit() * 1.8
        case .outside: width = 4.6 + draw.unit() * 2.4
        case .cutback: width = -(1.0 + draw.unit() * 2.2)
        }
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
            if arrival < earliest {
                earliest = arrival
                winner = player
                chosenWidth = width
                chosenDepth = start
            }
        }
        if group.personnel.nickel {
            fit(group.defense[4], width: 1.9, depth: 4.1)
            if group.personnel.dimeBack != nil {
                // The inside receiver brings the extra DB wider and deeper before he can join the run.
                fit(group.defense[5], width: -4.4, depth: 5.2)
            } else {
                fit(group.defense[5], width: -2.2, depth: 4.3)
            }
        } else {
            fit(group.defense[4], width: 0.6, depth: 3.8)
            fit(group.defense[5], width: -3.5, depth: 4.3)
            fit(group.defense[6], width: 4.6, depth: 4.4)
        }
        if safetyDown { fit(group.defense[9], width: -5.4, depth: 4.8) }
        defender = winner
        linebackerAssignment = !safetyDown || winner.id != group.defense[9].id
        fitWidth = chosenWidth
        fitDepth = chosenDepth
    }
}
