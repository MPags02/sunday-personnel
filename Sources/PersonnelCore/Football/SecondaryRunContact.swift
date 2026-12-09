import Foundation

struct RunSupportTrack {
    let widthAtLine, widening, runnerSpeed, timeAtLine: Double

    init(fit: RunFitArrival, runner: Athlete, pressed: Bool, seed: UInt64) {
        self.init(track: fit.track, width: fit.trackWidth, runner: runner, pressed: pressed, seed: seed)
    }

    init(track: RunFitArrival.Track, width: Double, runner: Athlete, pressed: Bool, seed: UInt64) {
        var timing = RandomSource(seed: seed ^ 0xca1b735c4d5674c9)
        widthAtLine = width
        widening = track == .outside ? 0.045 : 0.019
        runnerSpeed = max(3.8, 5.05 + (runner.skills.speed - 67) * 0.049 + timing.unit() * 0.62)
        timeAtLine = 1.98 + abs(widthAtLine) * 0.055 + (pressed ? 0.19 : 0) + timing.unit() * 0.44
    }

    var slope: Double { widthAtLine * widening }

    func width(at depth: Double) -> Double { widthAtLine * (1 + widening * depth) }
    func time(at depth: Double) -> Double { timeAtLine + hypot(depth, width(at: depth) - widthAtLine) / runnerSpeed }
    /// Seconds from the snap until the runner is at `depth`. Behind the line he was still on his way to it.
    func clock(at depth: Double) -> Double { depth >= 0 ? time(at: depth) : max(0, timeAtLine + depth / runnerSpeed) }
}

struct SupportRunContact {
    let player: Athlete
    let depth, approachSide, runnerSpeed: Double
}

extension RunFitArrival {
    /// Compare a support defender and the ball at the same place before the box fitter's contact.
    func secondaryContact(in group: Formation, before fittedDepth: Double, shell: Coverage,
                          safetyDown: Bool, pressed: Bool, seed: UInt64, goalLine: Int? = nil) -> SupportRunContact? {
        // The line battle owns initial penetration. This race starts beyond it and ends at the goal.
        let start = 0.5
        let end = min(fittedDepth, goalLine.map(Double.init) ?? .infinity)
        guard end > start else { return nil }
        let path = RunSupportTrack(fit: self, runner: group.back, pressed: pressed, seed: seed)
        // The heavy formation has no third receiver stalk assignment on this run.
        let firstSlot = group.personnel.nickel && !group.personnel.twoTightEnds ? 6 : 7
        var winner: (contact: SupportRunContact, time: Double)?
        for slot in firstSlot...10 {
            if safetyDown && slot == 9 { continue }
            let support = RunSupportApproach(group: group, slot: slot, shell: shell,
                                            singleHigh: safetyDown, seed: seed, goalLine: goalLine)
            if support.player.id == defender.id { continue }
            var depth = start
            while depth < end {
                if let winner, depth > winner.contact.depth { break }
                let width = path.width(at: depth)
                let runnerTime = path.time(at: depth)
                let defenderTime = support.reach(width: width, depth: depth)
                if defenderTime + 0.05 <= runnerTime {
                    if let prior = winner, depth == prior.contact.depth && defenderTime >= prior.time { break }
                    let side = support.width - width - path.slope * (support.depth - depth)
                    winner = (SupportRunContact(player: support.player, depth: depth, approachSide: side,
                                                runnerSpeed: path.runnerSpeed), defenderTime)
                    break
                }
                depth += 0.25
            }
        }
        return winner?.contact
    }

    /// A successful block erases a contact a full yard ahead of the actual hit. A corner
    /// who can still get there can supply a beaten engagement, including at the actual hit.
    func receiverBlocks(in group: Formation, before firstContact: Double, through lastYard: Double,
                        shell: Coverage, safetyDown: Bool, pressed: Bool, seed: UInt64, goalLine: Int? = nil)
        -> (sealed: RunRead.ReceiverBlock?, shed: RunRead.ReceiverBlock?) {
        guard lastYard >= 0.5 else { return (nil, nil) }
        let path = RunSupportTrack(fit: self, runner: group.back, pressed: pressed, seed: seed)
        typealias Arrival = (depth: Double, time: Double, block: RunRead.ReceiverBlock)
        var sealed: Arrival?, shed: Arrival?
        for slot in 6...8 {
            let receiver = group.offense[slot == 6 ? 9 : slot], corner = group.defense[slot]
            guard receiver.position == .wr, corner.position == .cb else { continue }
            let support = RunSupportApproach(group: group, slot: slot, shell: shell,
                                            singleHigh: safetyDown, seed: seed, goalLine: goalLine)
            var depth = 0.5
            let block = RunRead.ReceiverBlock(receiverID: receiver.id, cornerID: corner.id)
            while depth <= lastYard {
                let width = path.width(at: depth), runner = path.time(at: depth)
                let free = support.reach(width: width, depth: depth, unblocked: true)
                if free + 0.05 <= runner {
                    let covered = support.reach(width: width, depth: depth)
                    if covered + 0.05 <= runner {
                        if shed.map({ (depth, covered) < ($0.depth, $0.time) }) ?? true {
                            shed = (depth, covered, block)
                        }
                    } else if depth + 1 <= firstContact, sealed.map({ (depth, free) < ($0.depth, $0.time) }) ?? true {
                        sealed = (depth, free, block)
                    }
                }
                depth += 0.25
            }
        }
        return (sealed?.block, shed?.block)
    }
}

struct RunSupportApproach {
    let player: Athlete
    let width, depth, readTime, downfieldSpeed, topSpeed, acceleration: Double
    private let unblockedRead: Double?

    init(group: Formation, slot: Int, shell: Coverage, singleHigh: Bool, seed: UInt64,
         alignmentKey: Int? = nil, goalLine: Int? = nil) {
        player = group.defense[slot]
        let skill = player.skills
        var read = RandomSource(seed: seed ^ UInt64(alignmentKey ?? player.id) &* 0x7594abc465831373)
        let side = slot == 8 || slot == 10 ? 1.0 : -1.0
        // On the compressed front, support defenders start on the field side of the goal line.
        let alignmentDepth = goalLine.map(Double.init) ?? .infinity
        let alignment: Double
        if slot >= 9 {
            unblockedRead = nil
            width = side * (singleHigh ? read.unit() * 3 : 1.3 + read.unit() * 7.2)
            alignment = (shell == .quarters ? 7.8 : 9.2) + read.unit() * 6.4 + (singleHigh ? 1.6 : 0)
            readTime = 1.24 + read.unit() * 1.12 + (74 - skill.awareness) * 0.015 + (singleHigh ? 0.35 : 0)
            downfieldSpeed = (read.unit() - 0.42) * 2.7
            depth = min(alignment, alignmentDepth) + downfieldSpeed * min(1.65, readTime)
        } else {
            width = side * (slot == 6 ? 4.6 + read.unit() * 4 : 7.4 + read.unit() * 7.2)
            alignment = (shell == .press ? 0.8 : 2.2) + read.unit() * 5.5
            let receiver = group.offense[slot == 6 ? 9 : slot == 7 ? 7 : 8].skills
            let block = receiver.power * 0.45 + receiver.technique * 0.55
            let shed = skill.power * 0.42 + skill.technique * 0.58
            let stalk = max(0.1, 1 + (block - shed) * 0.028 + read.unit() - 0.5)
            let react = 1.15 + read.unit() * 0.60 + (73 - skill.awareness) * 0.011
            unblockedRead = max(1.1, react)
            readTime = max(1.1, react + stalk)
            downfieldSpeed = (read.unit() - 0.35) * 2.2
            depth = min(alignment, alignmentDepth) + downfieldSpeed * min(1.6, readTime)
        }
        topSpeed = max(4, 5.5 + (skill.speed - 68) * 0.053)
        acceleration = max(2.6, 4.2 + (skill.speed - 68) * 0.038)
    }

    /// How close a support player gets before he can make the tackle.
    static let reach = 0.65

    /// Keep only the component of the defender's coverage movement toward this contact point.
    func reach(width targetWidth: Double, depth targetDepth: Double, unblocked: Bool = false) -> Double {
        let read = unblocked ? unblockedRead ?? readTime : readTime
        let origin = unblocked ? depth + downfieldSpeed * (min(1.6, read) - min(1.6, readTime)) : depth
        let centers = hypot(width - targetWidth, origin - targetDepth)
        let separation = max(0, centers - Self.reach)
        guard separation > 0 else { return read + 0.15 }
        return time(toClose: separation, initial: downfieldSpeed * (targetDepth - origin) / centers, read: read)
    }

    /// His speed toward a point when he reads the run, the component of his coverage movement toward it.
    func initialSpeed(width targetWidth: Double, depth targetDepth: Double) -> Double {
        let centers = hypot(width - targetWidth, depth - targetDepth)
        return centers > 0 ? downfieldSpeed * (targetDepth - depth) / centers : 0
    }

    /// Seconds from the snap until he has closed `separation` yards toward a point, starting at `initial` speed.
    func time(toClose separation: Double, initial: Double, read: Double? = nil) -> Double {
        let handsReady = (read ?? readTime) + 0.15
        guard separation > 0 else { return handsReady }
        let accelerating = (topSpeed - initial) / acceleration
        let toSpeed = (initial + topSpeed) * 0.5 * accelerating
        if separation < toSpeed {
            return handsReady + (sqrt(initial * initial + 2 * acceleration * separation) - initial) / acceleration
        }
        return handsReady + accelerating + (separation - toSpeed) / topSpeed
    }

    /// Yards he has closed toward a point `time` seconds after the snap, starting at `initial` speed.
    func closed(after time: Double, initial: Double) -> Double {
        let t = time - (readTime + 0.15)
        guard t > 0 else { return 0 }
        let accelerating = (topSpeed - initial) / acceleration
        if t < accelerating { return initial * t + 0.5 * acceleration * t * t }
        return (initial + topSpeed) * 0.5 * accelerating + topSpeed * (t - accelerating)
    }
}
