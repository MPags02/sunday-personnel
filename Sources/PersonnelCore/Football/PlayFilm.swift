import Foundation

public struct FilmFact: Identifiable, Equatable, Encodable {
    public let label, value: String
    public var id: String { label }
    public var line: String { "\(label): \(value)" }
}

public struct PlayFilm {
    public var result: String
    public var credits: [FilmFact] = []
    public var chart: [FilmFact] = []
}

public extension Career {
    /// Share one name lookup across a game, including players who have since moved or retired.
    func filmNameLookup() -> (Int) -> String {
        let names = currentPersonnelIndex { player, _ in player.name }
        let history = historyArchive
        return { id in names[id] ?? history.name(for: id) ?? "Player #\(id)" }
    }
}

public extension PlayEvent {
    private var runSupportJoinedContact: Bool {
        guard let id = runSupportID else { return false }
        return firstRunContact?.defenderID == id || tackle?.assistID == id
    }

    private func tackleHelp(_ name: (Int) -> String) -> String {
        guard let tackle, let helper = tackle.assistID else { return "" }
        return (tackle.equal ? " · shared with " : " · assisted by ") + name(helper)
    }

    var pickupOpponentID: Int? {
        guard let pass, pass.pickup != nil else { return nil }
        if let id = pass.pickup?.opponentID { return id }
        // The chip goes to the near edge, who trails when the far edge got home first (#20).
        if pass.farEdgeLed == true { return pass.oppositeEdge?.rusherID }
        // An inside chip goes to the first defensive tackle, who trails when the second got home first (#430).
        if pass.pickup?.lane == .interior, pass.secondInteriorLed == true, pass.rushLane == .interior { return pass.oppositeInterior?.rusherID }
        return pass.rushLane == .interior ? pass.otherRush?.rusherID : rusherID
    }

    var targetDefender: Int? {
        guard let pass, pass.target != nil, let targetID else { return nil }
        if pass.target == .outlet { return pass.outletCoverage?.defenderID }
        if let read = pass.secondRead, read.targeted, read.receiverID == targetID { return read.defenderID }
        return targetID == firstReadID ? coverID : nil
    }

    var filmClock: String { String(format: "%@ %d:%02d", quarter > 4 ? "OT\(quarter - 4)" : "Q\(quarter)", seconds / 60, seconds % 60) }

    private func yardLine(_ spot: Int) -> String {
        spot == 50 ? "Midfield" : (spot < 50 ? "Own \(spot)" : "Opponent \(100 - spot)")
    }

    var downAndSpot: String {
        let distance = spot + toGo >= 100 ? "Goal" : String(toGo)
        return "\(down) & \(distance) · \(yardLine(spot))"
    }

    var filmSituation: String { showsOffensiveDown ? "\(filmClock) · \(downAndSpot)" : filmClock }

    func film(name: (Int) -> String, focus: BoxStat? = nil, staffReview: String? = nil, clubName: ((Int) -> String)? = nil,
              returnDistanceInColumn: Bool = false, finalChance: Bool = false) -> PlayFilm {
        var film = PlayFilm(result: "")
        func player(_ label: String, _ id: Int?) -> FilmFact? { id.map { FilmFact(label: label, value: name($0)) } }
        let distance = "\(abs(yards)) \(abs(yards) == 1 ? "yard" : "yards")"
        if spike == true {
            film.result = "Spike · clock stopped"
            film.credits = [player("Quarterback", passerID)].compactMap { $0 }
        } else if let pass {
            switch pass.result {
            case .caught: film.result = yards < 0 ? "Complete · loss of \(distance)" : "Complete · \(distance)"
            case .incomplete: film.result = pass.drop == true ? "Dropped pass" : pass.lineDeflection != nil ? "Batted at the line" :
                (pass.breakupByID == nil ? "Incomplete" : "Pass broken up")
            case .sacked: film.result = "Sack · loss of \(distance)"
            case .scrambled:
                let play = pass.ranFromCleanPocket == true ? "Clean-pocket scramble" : "QB scramble"
                film.result = "\(play) · \(distance)" + (pass.scrambleSlide == true ? " · slide" : "")
            case .intercepted: film.result = "Interception"
            case .thrownAway: film.result = "Throwaway"
            }
            if let id = pass.interceptionAttemptID {
                let result = pass.result == .intercepted ? "secured" : "knocked away"
                film.chart.append(FilmFact(label: "Interception chance", value: "\(name(id)) · \(result)"))
            }
            if let response = pressureResponse {
                film.chart.append(FilmFact(label: "Protection adjustment", value: response.rawValue))
            }
            if let screen = pass.screen { film.result += " · " + screen.rawValue.lowercased() }
            if let block = pass.screenBlock {
                let result = block.sealed ? "sealed the edge" : "edge held"
                film.chart.append(FilmFact(label: "Screen block", value: "\(name(block.blockerID)) vs. \(name(block.defenderID)) · \(result)"))
                if let recovery = pass.screenRecovery, tackle?.playerID == recovery.rusherID {
                    let center = recovery.centerID.map { " · past \(name($0))" } ?? ""
                    film.chart.append(FilmFact(label: "Read the screen", value: "\(name(recovery.rusherID)) followed \(name(block.blockerID))\(center)"))
                }
            }
            if pass.target == .downfield {
                // An underthrown deep ball is still a deep target, even after the receiver came back for it.
                film.result += (pass.targetAirYards ?? 0) + (pass.cameBackYards ?? 0) >= 20 ? " · deep target" : " · downfield route"
            } else if pass.target == .outlet { film.result += " · checkdown" }
            if let beaten = player("Missed tackle", pass.catchPursuit?.beatenDefenderID) { film.chart.append(beaten) }
            if let stop = player(completionBoundary?.forcedBy == nil ? "Pursuit tackle" : "Pushed out by",
                                 pass.catchPursuit?.supportTacklerID) { film.chart.append(stop) }
            let receivingTD = points >= 6 && kind == .completion
            let pickSix = points >= 6 && kind == .interception && contactFumble == nil
            if receivingTD {
                film.credits += [player("Scorer", targetID), player("Passer", passerID)].compactMap { $0 }
            } else if pickSix {
                film.credits += [player("Interception", returnerID ?? defenderID)].compactMap { $0 }
                film.chart += [player("Intended target", targetID)].compactMap { $0 }
            } else if let fact = player("Target", targetID) { film.credits.append(fact) }
            else if let fact = player("Quarterback", passerID) { film.credits.append(fact) }
            if pass.result == .sacked, let finisher = defenderID {
                if let partner = pass.sackFinish?.sharedID {
                    film.credits.append(FilmFact(label: "Shared sack", value: "\(name(finisher)) and \(name(partner))"))
                } else if finisher != chartedPressureRusherID, let fact = player("Sack", finisher) { film.credits.append(fact) }
            }
            if let fact = player("Pressure", chartedPressureRusherID) { film.credits.append(fact) }
            let joined = additionalPressureParticipants
            if !joined.isEmpty {
                film.chart.append(FilmFact(label: "Also pressured", value: joined.map { name($0.rusherID) }.joined(separator: ", ")))
            }
            if let blitz = pass.blitz {
                film.chart.append(FilmFact(label: "Blitz", value: "\(name(blitz.rusherID)) · \(blitz.lane.rawValue)"))
                film.chart.append(FilmFact(label: "Blitz protection", value: blitz.blockerID.map(name) ?? "Free rusher"))
                if let id = blitz.rotationID { film.chart.append(FilmFact(label: "Rotated into coverage", value: name(id))) }
            }
            switch sackResponsibility {
            case .blocker(let id): film.credits.append(FilmFact(label: "Sack allowed", value: name(id)))
            case .extendedPlay: film.credits.append(FilmFact(label: "Sack charge", value: "Extended play after first read"))
            case .unassigned: film.chart.append(FilmFact(label: "Sack charge", value: "No assigned blocker"))
            case .uncharted: film.chart.append(FilmFact(label: "Sack charge", value: "Uncharted"))
            case nil: break
            }
            let intervention = kind == .interception ? defenderID : pass.breakupByID
            if let help = pass.bracket, help.declinedOutlet || help.receiverID == firstReadID || help.receiverID == targetID {
                film.chart.append(FilmFact(label: "Safety help", value: "\(name(help.safetyID)) on \(name(help.receiverID))"))
            }
            if !pickSix, let fact = player(kind == .interception ? "Interception" : "Breakup", intervention) { film.credits.append(fact) }
            if let fact = player("In coverage", targetDefender) {
                if intervention == targetDefender { film.chart.append(fact) } else { film.credits.append(fact) }
            }
            if let atBall = pass.catchPointDefenderID, atBall != intervention, atBall != targetDefender,
               let fact = player("Closest defender", atBall) { film.chart.append(fact) }
            if let contact = pass.breakupContact { film.chart.append(FilmFact(label: "Contact", value: contact.rawValue)) }
            if let tip = pass.lineDeflection, kind == .interception {
                film.chart.append(FilmFact(label: "Tipped at the line", value: name(tip.batterID)))
            }
            if let air = pass.targetAirYards, targetID != nil {
                let goal = 100 - spot
                let endZone = air > goal ? " · \(air - goal) yd into end zone" : ""
                let bound = air == goal && pass.chartedEndZoneDepth != true ? "At least " : ""
                film.chart.append(FilmFact(label: "Target depth", value: "\(bound)\(air) air yd" + endZone))
                if let back = pass.cameBackYards {
                    film.chart.append(FilmFact(label: "Underthrown", value: "Receiver came back \(back) yd"))
                }
                let afterCatch = yards - min(air, goal)
                if kind == .completion, afterCatch > 0 || pass.catchLeverage != nil {
                    let leverage = pass.catchLeverage.map { " · " + $0.rawValue } ?? ""
                    film.chart.append(FilmFact(label: "After catch", value: "\(afterCatch) yd" + leverage))
                }
            }
            if pass.secondRead?.targeted == true || pass.target == .outlet {
                film.chart.append(FilmFact(label: "First-read route", value: pass.lookedDeep ? "Downfield" : "Underneath"))
            }
            if let safety = player("Deep safety", pass.deepSafetyID) {
                if focus == .deepSafety && pass.deepSafetyID != targetDefender { film.credits.append(safety) }
                else { film.chart.append(safety) }
            }
            if let assist = pass.interiorSupport {
                film.chart.append(FilmFact(label: "Line help", value: "\(name(assist.helperID)) with \(name(assist.blockerID)) vs. \(name(assist.rusherID))"))
            }
            if let pickup = pass.pickup {
                let result = pickup.boughtRelease ? "bought time" : (pickup.madeContact ? "contact" : "missed")
                let opponent = pickupOpponentID.map { " vs. \(name($0))" } ?? ""
                let fact = FilmFact(label: "Pickup", value: "\(name(pickup.playerID))\(opponent) · \(result)")
                if focus == .pickups { film.credits.append(fact) } else { film.chart.append(fact) }
            }
            let firstRead = firstReadID.map { id in
                let breakPoint = pass.firstBreakAtMarker.map { "Break at " + String($0) + " yd" }
                let assignment = pass.backReadAlignment?.rawValue ?? pass.firstVerticalPattern?.rawValue ?? breakPoint
                return FilmFact(label: "First read", value: name(id) + (assignment.map { " · " + $0 } ?? ""))
            }
            film.chart += [player("Quarterback", targetID == nil || receivingTD ? nil : passerID), firstRead,
                           player("Blocker", sackAllowedBy == nil && blockerID != pass.blitz?.blockerID ? blockerID : nil)].compactMap { $0 }
            if let read = pass.secondRead {
                let status = read.open.map { $0 ? "Open" : "Covered" } ?? "Rush arrived first"
                let assignment = read.verticalPattern.map { " · " + $0.rawValue } ?? ""
                let route = FilmFact(label: "Second read", value: "\(name(read.receiverID))\(assignment) · \(status)")
                if focus == .progressions && !read.targeted { film.credits.append(route) } else { film.chart.append(route) }
                if read.open != nil && !read.targeted { film.chart.append(FilmFact(label: "Second defender", value: name(read.defenderID))) }
            }
            film.chart.append(FilmFact(label: "QB decision", value: String(format: "%.2f s", pass.decisionTime)))
            film.chart.append(FilmFact(label: pass.secondRead == nil ? "Route ready" : "First route ready", value: String(format: "%.2f s", pass.routeTime)))
            if let stunt = pass.stunt {
                film.chart.append(FilmFact(label: "Stunt", value: "\(stunt.kind.rawValue) · \(name(stunt.looperID)) looped · "
                                           + (stunt.pickedUp ? "picked up" : "not picked up")))
            }
            if pass.chartedPressure, let lane = pass.chartedRushLane { film.chart.append(FilmFact(label: "Rush lane", value: lane.rawValue)) }
            if pass.chartedPressure { film.chart.append(FilmFact(label: "Pressure arrival", value: String(format: "%.2f s", pass.chartedPressureTime))) }
            if let lane = pass.scrambleLane {
                let detail = pass.cleanPocketRunDepth.map { lane.rawValue + String(format: " · from %.1f yd deep", $0) } ?? lane.rawValue
                film.chart.append(FilmFact(label: "Escape lane", value: detail))
            }
            if let arrival = pass.scrambleArrival {
                let order = arrival.underneathYards.map { $0 == arrival.yards ? " · with the underneath defender" :
                    " · before the underneath defender" } ?? ""
                film.chart.append(FilmFact(label: "Safety arrival",
                                           value: "\(name(arrival.safetyID)) · \(arrival.yards) yd past the line\(order)"))
            }
            if let fact = player("Pursuit tackle", pass.scrambleTacklerID) { film.chart.append(fact) }
        } else if let kick = onside {
            let restart = safetyKick == nil ? "Onside kick" : "Onside safety kick"
            film.result = "\(restart) · \(kick.distance) yards"
            film.credits = [FilmFact(label: "Recovery", value: name(kick.recovererID)), FilmFact(label: "Kicker", value: name(kick.kickerID))]
            let ball = kick.recoveringClub == kick.kickingClub ? 100 - spot : spot
            film.chart = [FilmFact(label: "Next series", value: yardLine(ball)),
                          FilmFact(label: "Deficit at kick", value: "\(kick.deficit)"),
                          FilmFact(label: "Timeouts", value: "\(kick.timeouts)")]
            if safetyKick != nil { film.chart.append(FilmFact(label: "Kicked from", value: "Own 20")) }
        } else {
            switch kind {
            case .run, .kneel, .fumble:
                let title: String
                if receiverMotion?.handoff == true { title = kind == .fumble ? "Jet handoff · fumble" : "Jet handoff" }
                else if sneak != nil { title = kind == .fumble ? "QB sneak · fumble" : "QB sneak" }
                else if let readOption {
                    title = (readOption.kept ? "Option keep" : "Option handoff") + (kind == .fumble ? " · fumble" : "")
                } else { title = kind == .run ? "Run" : (kind == .kneel ? "Kneel" : "Fumble") }
                film.result = "\(title) · \(yards < 0 ? "loss of " : "")\(distance)"
                film.credits = [player("Runner", carrierID), player("Recovered by", kind == .fumble ? defenderID : nil)].compactMap { $0 }
                if let motion = receiverMotion {
                    if motion.handoff, let blocker = motion.blockerID, let force = motion.forceID, let sealed = motion.sealed {
                        film.chart.append(FilmFact(label: "Perimeter block",
                            value: "\(name(blocker)) vs \(name(force)) · " + (sealed ? "sealed" : "force stayed outside")))
                        if let tackle = motion.tackleID, let pinned = motion.edgeSealed {
                            film.chart.append(FilmFact(label: "Edge block",
                                value: "\(name(tackle)) vs \(name(motion.edgeID)) · " + (pinned ? "sealed inside" : "edge stayed free")))
                        }
                        if let stop = motion.finisherID, stop != motion.firstContact?.defenderID,
                           tackle?.playerID == stop { film.credits.append(FilmFact(label: "Tackle", value: name(stop) + tackleHelp(name))) }
                    } else if !motion.handoff {
                        film.chart.append(FilmFact(label: "Jet fake", value: "\(name(motion.receiverID)) · "
                            + name(motion.edgeID) + (motion.edgeFollowed ? " widened" : " held the edge")))
                    }
                }
                if let read = readOption {
                    film.credits.append(FilmFact(label: "Read defender", value: "\(name(read.edgeID)) · \(read.edge.rawValue)"))
                    let readResult = read.correct ? "Correct" : "Wrong read"
                    film.chart.append(FilmFact(label: "QB read", value: "\(name(read.quarterbackID)) · \(readResult)" + (read.late ? " · late" : "")))
                    if let scrape = player("Scrape exchange", read.scrapeID) { film.chart.append(scrape) }
                    if read.slid { film.chart.append(FilmFact(label: "Finish", value: "Slid before contact")) }
                }
                if let front = shortYardage, let track = front.track {
                    var alignment = front.pinched ? "Pinched inside" : "Balanced"
                    if front.goalLine { alignment += front.yardsToGoal <= 3 ? " · goal line" : " · compressed field" }
                    if front.adjusted { alignment += front.pinched ? " · adjusted to inside gains" : " · adjusted to outside gains" }
                    film.chart.append(FilmFact(label: "Defensive front", value: alignment))
                    if let blocker = front.blockerID, let defender = front.defenderID {
                        let blocking = sneak.map { "\(name(blocker)) + \(name($0.guardID))" } ?? name(blocker)
                        film.chart.append(FilmFact(label: "\(track.rawValue) block", value: "\(blocking) vs \(name(defender))"))
                    }
                }
                if let read = runRead {
                    let block = handoffConcept.map { $0.rawValue + " · " + read.lane.label } ?? read.lane.label
                    film.chart.append(FilmFact(label: "Blocking", value: block))
                    film.chart.append(FilmFact(label: "Runner's read", value: read.decision))
                    if let block = read.receiverBlock {
                        let outcome = read.firstContact?.defenderID == block.cornerID ? "corner shed to reach runner" : "delayed pursuit"
                        film.chart.append(FilmFact(label: "Perimeter block", value:
                            "\(name(block.receiverID)) vs \(name(block.cornerID)) · \(outcome)"))
                    }
                    if let climb = read.climbingBlock {
                        let result = climb.blockerSealed ? "sealed the gap" : "beat the climb"
                        let winner = climb.blockerSealed ? climb.blockerID : climb.linebackerID
                        let opponent = climb.blockerSealed ? climb.linebackerID : climb.blockerID
                        film.chart.append(FilmFact(label: "Climbing block", value: "\(name(winner)) \(result) vs \(name(opponent))"))
                    }
                    if let control = read.backsideBlock {
                        let move = control.approach == .shoot ? "shot the gap" : "stayed square"
                        let winner = control.guardSealed ? "guard won leverage" : "tackle held leverage"
                        film.chart.append(FilmFact(label: "Backside block", value:
                            "\(name(control.tackleID)) \(move) vs \(name(control.guardID)) · \(winner)"))
                    }
                }
                if let contact = firstRunContact {
                    let result: String
                    if carriedTackleAcrossGoal { result = "through contact for TD" }
                    else if contact.escaped { result = "tackle broken" }
                    else if runRead?.openStop?.forcedOut == true && runRead?.openStop?.defenderID == contact.defenderID { result = "forced out" }
                    else if ranOutOfBounds == true { result = "contact before exit" }
                    else if kind == .fumble { result = "contact before fumble" }
                    else if points > 0 { result = "contact before score" }
                    else if readOption?.slid == true { result = "contact before slide" }
                    else if let tackle, let helper = tackle.assistID { result = (tackle.equal ? "shared with " : "assisted by ") + name(helper) }
                    else { result = "tackle made" }
                    let gain = contact.yardsFromLine.map { " · \(yards - $0) yd after" } ?? ""
                    let block = contact.block.map { " vs \(name($0.blockerID))" } ?? ""
                    let cut = runRead?.openStop?.redirectedBy == contact.defenderID ? "forced the cut · " : ""
                    let value = "\(name(contact.defenderID))\(block) · \(cut)\(result)\(gain)"
                    if focus == .runSupport && runSupportJoinedContact {
                        film.credits.append(FilmFact(label: "Run support", value: value))
                    } else {
                        film.chart.append(FilmFact(label: "First contact", value: value))
                    }
                }
                if let stop = runRead?.openStop {
                    if stop.recoveredToTackle == true {
                        film.chart.append(FilmFact(label: "Recovered to tackle", value: name(stop.defenderID)))
                    }
                    if let id = stop.redirectedBy, id != firstRunContact?.defenderID {
                        let cut = FilmFact(label: "Forced cut", value: name(id))
                        if focus == .runSupport && runSupportID == id { film.credits.append(cut) } else { film.chart.append(cut) }
                    }
                    if firstRunContact?.defenderID != stop.defenderID || firstRunContact?.escaped == true {
                        film.credits.append(FilmFact(label: stop.forcedOut ? "Forced out" : "Tackle",
                                                     value: name(stop.defenderID) + tackleHelp(name)))
                    }
                } else if kind == .run, let tackle, tackle.playerID != firstRunContact?.defenderID || firstRunContact?.escaped == true,
                          receiverMotion?.finisherID != tackle.playerID {
                    // A runner who broke the first tackle, or got into the open, was finished by someone else.
                    film.credits.append(FilmFact(label: "Tackle", value: name(tackle.playerID) + tackleHelp(name)))
                }
                if !runSupportJoinedContact, let support = runSupportID,
                   support != runRead?.openStop?.redirectedBy, support != runRead?.openStop?.defenderID,
                   let fact = player("Run support", support) {
                    if focus == .runSupport { film.credits.append(fact) } else { film.chart.append(fact) }
                }
            case .punt, .kickoff:
                let kick = kind == .punt ? "Punt" : (safetyKick == nil ? "Kickoff" : "Safety kick")
                if kind == .punt {
                    if let target = puntChart?.targetFromGoal {
                        film.chart.append(FilmFact(label: "Punt target", value: "Receiving team’s \(target)-yard line"))
                    }
                    if let fact = player("Punter", carrierID) { film.chart.append(fact) }
                }
                if let block = puntBlock {
                    film.result = block.crossedLine ? "Blocked punt · crossed the line" : "Blocked punt"
                } else if safetyKick?.shortOfZone == true { film.result = "Safety kick · short of landing zone" }
                else if let muff = puntChart?.muff { film.result = muff.lost ? "Muffed punt · kicking team recovered" : "Muffed punt · receiving team retained" }
                else if puntChart?.placement?.outOfBounds == true { film.result = "Punt · out of bounds" }
                else if let gain = returnYards { film.result = "\(kick) · \(gain)-yard return" }
                else if (kind == .punt && spot + yards >= 100) || detail.localizedCaseInsensitiveContains("touchback") { film.result = "\(kick) · touchback" }
                else if let bounce = puntChart?.bounce { film.result = bounce.downedBy == nil ? "Punt · rolled dead" : "Punt · downed" }
                else if puntFairCatch != nil || detail.localizedCaseInsensitiveContains("fair catch") { film.result = "\(kick) · fair catch" }
                else { film.result = kick }
                film.credits = [player("Returner", returnerID), player("Punt coverage", puntStopID ?? puntChart?.returnTacklerID)].compactMap { $0 }
                if let block = puntBlock {
                    film.credits += [player("Blocked by", block.blockerID)].compactMap { $0 }
                    if let beaten = player("Protector beaten", block.protectorID) { film.chart.append(beaten) }
                    film.chart.append(FilmFact(label: "Punt rush", value: "\(block.rushers) rushers"))
                    if !block.crossedLine {
                        film.chart.append(FilmFact(label: "Loose ball", value: block.looseSpot <= 0 ? "End zone" : yardLine(block.looseSpot)))
                        let side = block.recoveringClubID == offenseID ? "Recovered by kicking team" : "Recovered by"
                        if let recovered = player(side, block.recovererID) { film.credits.append(recovered) }
                        if block.returnYards > 0 { film.chart.append(FilmFact(label: "Return", value: "\(block.returnYards) yd")) }
                    }
                }
                if let chase = puntChart?.pursuit, let fact = player("Beat first gunner", chase.beatenGunnerID) {
                    film.chart.append(fact)
                }
                if let chase = puntChart?.pursuit, chase.recoveredToTackle == true,
                   let fact = player("Recovered to tackle", chase.tacklerID) {
                    film.chart.append(fact)
                }
                if let chart = kickoffPlacement {
                    switch chart.finish {
                    case .deepTouchback: film.result = "Kickoff · touchback at 35"
                    case .bouncedTouchback: film.result = "Kickoff · bounced into end zone · touchback at 20"
                    case .shortOfZone: film.result = "Kickoff · short of landing zone · ball at 40"
                    case .sideline: film.result = "Kickoff · out of bounds · ball at 40"
                    case .returned:
                        if points < 6, let start = chart.fieldedAt, let yards = returnYards {
                            let mark = kickReturnFoul?.enforcedSpot ?? start + yards
                            film.credits.insert(FilmFact(label: "Receiving start", value: yardLine(mark)), at: 0)
                        }
                    }
                    if let fact = player("Kicker", chart.kickerID) { film.credits.append(fact) }
                    let call: String
                    switch chart.call {
                    case .landingZone: call = "Target the landing zone"
                    case .deep: call = "Kick deep"
                    case .squib: call = "Squib kick"
                    }
                    film.chart.append(FilmFact(label: "Kick call", value: call))
                }
                if let restart = safetyKick {
                    if let specialist = player("Kicker", restart.kickerID) { film.credits.append(specialist) }
                    if let distance = restart.distance {
                        let unpenalized = restart.shortOfZone == true ? max(50, spot) : returnerID == nil ? 35 : spot + yards
                        let mark = kickReturnFoul?.enforcedSpot ?? unpenalized
                        film.chart.append(FilmFact(label: "Kick", value: "\(distance) yards from own 20"))
                        if points < 6 {
                            film.chart.append(FilmFact(label: "Receiving spot", value: yardLine(mark)))
                        }
                    }
                }
                if let muff = puntChart?.muff {
                    film.credits = [player("Muffed by", returnerID), player("Recovered by", muff.recovererID)].compactMap { $0 }
                    let touch = yardLine(muff.firstTouch) + (muff.fairSignal ? " · signaled fair catch" : "")
                    film.chart.append(FilmFact(label: "First touch", value: touch))
                    if muff.finish == .sideline { film.chart.append(FilmFact(label: "Loose ball", value: "Out of bounds")) }
                    if muff.advance > 0 { film.chart.append(FilmFact(label: "After recovery", value: "\(muff.advance) return yards")) }
                }
                if let release = puntChart?.release {
                    for (side, matchup) in [("Left gunner", release.left), ("Right gunner", release.right)] {
                        let blockers = [matchup.blockerID, matchup.helperID].compactMap { $0 }.map(name)
                        let outcome = matchup.beatJam ? "clean release" : "held up"
                        film.chart.append(FilmFact(label: side, value: "\(name(matchup.gunnerID)) vs \(blockers.joined(separator: " + ")) · \(outcome)"))
                    }
                }
                if let position = puntFieldPosition {
                    let chart = puntChart
                    let receiver = chart.flatMap { clubName?($0.receivingClub) }
                    let lost = chart?.muff?.lost == true
                    let next = lost ? clubName?(offenseID) : receiver
                    let receivingSpot = [next, yardLine(lost ? 100 - position.receivingSpot : position.receivingSpot)].compactMap { $0 }.joined(separator: " · ")
                    let label = lost ? (chart?.ending == nil ? "Kicking team's ball" : "Recovery spot") :
                        (chart != nil && chart?.ending == nil ? "Receiving start" : "Receiving spot")
                    let field = points >= 6 ? FilmFact(label: "Net punt", value: "\(position.netYards) yd") :
                        FilmFact(label: label, value: "\(receivingSpot) · \(position.netYards) yd net")
                    if points >= 6 { film.chart.append(field) } else { film.credits.insert(field, at: 0) }
                    if let ending = chart?.ending { film.result += " · " + ending.rawValue }
                    if let chart {
                        let kicking = clubName?(offenseID) ?? "Kicking team"
                        let receiving = receiver ?? "Receiving team"
                        film.chart.append(FilmFact(label: "Score at kick", value: "\(kicking) \(chart.kickingScore) · \(receiving) \(chart.receivingScore)"))
                    }
                    if let placement = chart?.placement, placement.outOfBounds {
                        film.chart.append(FilmFact(label: "Punt plan", value: placement.aim.rawValue))
                        if let fact = player("Returner avoided", placement.avoidedReturnerID) { film.chart.append(fact) }
                    }
                    if let bounce = chart?.bounce {
                        film.chart.append(FilmFact(label: "First bounce", value: yardLine(bounce.landingSpot)))
                        if let fact = player("Downed by", bounce.downedBy) { film.credits.append(fact) }
                    }
                    if let catchers = puntFairCatch {
                        film.credits.append(FilmFact(label: "Fair catch", value: name(catchers.receiverID)))
                        film.credits.append(FilmFact(label: "Closing gunner", value: name(catchers.gunnerID)))
                    } else if detail.localizedCaseInsensitiveContains("fair catch") {
                        film.chart.append(FilmFact(label: "Original call", value: detail.components(separatedBy: ". ").first ?? detail))
                    }
                }
            case .fieldGoal, .missedKick:
                let outcome = kind == .fieldGoal ? "Field goal" : fieldGoalBlock == nil ? "Missed field goal" : "Blocked field goal"
                film.result = "\(outcome) · \(117 - spot) yards"
                film.credits = [player("Kicker", carrierID)].compactMap { $0 }
                if let block = fieldGoalBlock {
                    film.credits += [player("Blocked by", block.blockerID)].compactMap { $0 }
                    if let beaten = player("Protector beaten", block.protectorID) { film.chart.append(beaten) }
                    film.chart.append(FilmFact(label: "Rush lane", value: block.lane.rawValue))
                    if block.crossedLine {
                        film.chart.append(FilmFact(label: "Ball", value: "Fell past the line · \(yardLine(block.looseSpot))"))
                    } else {
                        film.chart.append(FilmFact(label: "Loose ball", value: yardLine(block.looseSpot)))
                        let side = block.recoveringClubID == offenseID ? "Recovered by kicking team" : "Recovered by"
                        if let recovered = player(side, block.recovererID) { film.credits.append(recovered) }
                        if block.returnYards > 0 { film.chart.append(FilmFact(label: "Return", value: "\(block.returnYards) yd")) }
                    }
                }
            default:
                // Older penalty and play records keep their official call in the first sentence.
                film.result = detail.components(separatedBy: ". ").first?.trimmingCharacters(in: CharacterSet(charactersIn: ".")) ?? kind.rawValue
                if film.result.isEmpty { film.result = kind.rawValue.capitalized }
            }
        }
        if let flag = kickSnapFoul {
            let distance = abs(flag.enforcedSpot - flag.previousSpot)
            film.chart.append(FilmFact(label: "Kick penalty", value: "\(flag.kind.call) · \(name(flag.offenderID)) · \(distance) yd"))
        }
        if let flag = kickReturnFoul {
            film.chart.append(FilmFact(label: "Penalty", value: "\(flag.kind.call) · \(name(flag.offenderID))"))
        }
        if let call = offensiveHolding {
            let declined = kind != .offensivePenalty
            if let block = call.block {
                let matchup = "\(block.duty) · \(name(block.blockerID)) vs. \(name(block.defenderID))"
                film.chart.append(FilmFact(label: declined ? "Penalty declined" : "Holding block",
                                          value: declined ? "Holding · " + matchup : matchup))
            } else if declined {
                film.chart.append(FilmFact(label: "Penalty declined", value: "Offensive holding"))
            }
        } else if let blocker = declinedHoldingOn {
            film.chart.append(FilmFact(label: "Penalty declined", value: "Offensive holding · \(name(blocker))"))
        }
        if let foul = offensivePassFoul {
            let offender = "\(foul.kind.call) · \(name(foul.offenderID))"
            let opponent = foul.opponentID.map { " vs. \(name($0))" } ?? ""
            film.chart.append(FilmFact(label: foul.declined ? "Penalty declined" : "Penalty", value: offender + opponent))
        }
        if let foul = personalFoul {
            film.chart.append(FilmFact(label: "Flag", value: "\(foul.kind.rawValue) · \(name(foul.playerID)) · \(foul.yards) yards"))
        }
        if let foul = defensiveFoul {
            film.chart.append(FilmFact(label: foul.declined ? "Penalty declined" : "Flag",
                                      value: "\(foul.kind.rawValue) · \(name(foul.playerID))"))
        }
        if points >= 6 {
            film.result += " · touchdown"
            if let call = tryCall, let purpose = call.purpose {
                let choice = call.goForTwo ? "Go for two" : "Kick"
                film.chart.append(FilmFact(label: "Coach’s try call", value: choice + " · " + purpose))
            }
            if let emergency = tryCall?.emergencyKickerID {
                film.chart.append(FilmFact(label: "Emergency kicker", value: name(emergency)))
            }
            if let scored = defensiveTryReturn {
                film.result += " · defensive two-point return"
                film.credits.append(FilmFact(label: "Defensive two-point return", value: name(scored.returnerID)))
            }
            if let blocked = player("Blocked extra point", tryBlockerID) { film.chart.append(blocked) }
            if let attempt = scrimmageTry, let chart = attempt.passWindow {
                let throwInfo = [chart.route?.rawValue, chart.airYards.map { "\($0) air yd" }, chart.result.rawValue].compactMap { $0 }
                film.chart.append(FilmFact(label: "Try pass", value: throwInfo.joined(separator: " · ")))
                if let target = player(chart.nextRead ? "Try outlet" : "Try target", attempt.finisherID) { film.chart.append(target) }
                if let defender = player("Try coverage", chart.defenderID), chart.result != .intercepted { film.chart.append(defender) }
                if let rusher = player("Try pressure", chart.rusherID) { film.chart.append(rusher) }
            }
            if let interception = player("Try intercepted by", scrimmageTry?.interceptedBy) { film.chart.append(interception) }
            if points == 7 { film.chart.append(FilmFact(label: "Extra point", value: "Good")) }
            else if points == 8 && scrimmageTry?.passWindow == nil { film.chart.append(FilmFact(label: "Two-point try", value: "Good")) }
            else if detail.contains("extra point missed") { film.chart.append(FilmFact(label: "Extra point", value: "Missed")) }
            else if detail.contains("Two-point try failed") && scrimmageTry?.passWindow == nil { film.chart.append(FilmFact(label: "Two-point try", value: "Failed")) }
        }
        else if points == 2 && kind != .fieldGoal { film.result += " · safety" }
        if ranOutOfBounds == true && runRead?.openStop?.forcedOut != true && (kind != .run || firstRunContact?.escaped != false) {
            film.chart.append(FilmFact(label: "Finish", value: "Out of bounds"))
        }
        if let tackle, tackleEligible {
            if kind == .interception { film.chart.append(FilmFact(label: "Return tackle", value: name(tackle.playerID))) }
            // Run contact, pursuit stops, sacks and punt coverage already name their finisher.
            if kind == .completion, tackle.equal, let partner = tackle.assistID {
                film.chart.append(FilmFact(label: "Shared tackle", value: "\(name(tackle.playerID)) and \(name(partner))"))
            } else {
                if kind == .completion && tackle.playerID != pass?.catchPursuit?.supportTacklerID
                    || kind == .scramble && tackle.playerID != pass?.scrambleTacklerID {
                    let label = completionBoundary?.forcedBy == tackle.playerID ? "Pushed out by" : "Tackle"
                    film.chart.append(FilmFact(label: label, value: name(tackle.playerID)))
                }
                if let assist = tackle.assistID, kind != .run, assist != pass?.sackFinish?.sharedID {
                    film.chart.append(FilmFact(label: "Tackle assist", value: name(assist)))
                }
            }
        }
        if let attack {
            let underCenter = personnel?.underCenter
            let call = runRead == nil ? nil : handoffConcept
            if call?.rawValue == attack.rawValue {
                if let underCenter {
                    film.chart.append(FilmFact(label: "Alignment", value: underCenter ? "Under center" : "Shotgun"))
                }
            } else {
                let snap = underCenter.map { $0 ? " · under center" : " · shotgun" } ?? ""
                film.chart.append(FilmFact(label: call == nil ? "Offense" : "Offensive scheme", value: attack.rawValue + snap))
            }
        }
        if let coverage { film.chart.append(FilmFact(label: "Coverage", value: coverage.rawValue)) }
        if let emergency = personnel?.emergencyPlayers {
            var changes: [String] = []
            for onOffense in [true, false] {
                guard let slots = assignments(onOffense: onOffense) else { continue }
                for (position, id) in slots where emergency.contains(id) { changes.append("\(name(id)) at \(position.rawValue)") }
            }
            if !changes.isEmpty { film.chart.append(FilmFact(label: "Emergency cover", value: changes.joined(separator: ", "))) }
        }
        if let change = quarterbackChange {
            film.chart.append(FilmFact(label: change.starterReturning ? "Starter returns" : "QB relief",
                value: "\(name(change.incomingID)) for \(name(change.outgoingID))"))
        }
        if let staffReview { film.chart.append(FilmFact(label: "Staff review", value: staffReview)) }
        if let clock = twoMinuteWarningClock {
            film.chart.append(FilmFact(label: "Two-minute warning", value: String(format: "%d:%02d", clock / 60, clock % 60)))
        }
        if let clock = timeoutClock, timeoutTeam == offenseID {
            // Only the closing seconds of a half or an overtime bring a timeout to set up a kick (#489).
            let reason = clock <= 40 ? "Field goal setup" : "Play clock running out"
            film.chart.append(FilmFact(label: "Offensive timeout", value: String(format: "%d:%02d · ", clock / 60, clock % 60) + reason))
        } else if let team = timeoutTeam {
            let offensive = team == offenseID
            let club = clubName?(team) ?? (offensive ? "Offense" : "Defense")
            let at = receivingTimeoutAt.map { String(format: " · %d:%02d", $0 / 60, $0 % 60) } ?? ""
            film.credits.append(FilmFact(label: "Timeout", value: club + at))
        }
        if let loose = contactFumble {
            film.result += loose.lost ? " · fumble lost" : " · fumble retained"
            if let fact = player("Forced fumble", loose.forcedBy) { film.credits.append(fact) }
            if let fact = player("Recovered by", loose.recoveredBy) { film.credits.append(fact) }
            if let travel = loose.travel, travel != 0 {
                film.chart.append(FilmFact(label: "Loose ball", value: "\(abs(travel)) \(abs(travel) == 1 ? "yard" : "yards") \(travel > 0 ? "forward" : "back")"))
            }
            if loose.outOfBounds == true { film.chart.append(FilmFact(label: "Loose ball", value: "Out of bounds")) }
            if let yards = loose.advance, yards > 0 {
                film.chart.append(FilmFact(label: loose.lost ? "Fumble return" : "Fumble advance", value: "\(yards) yards"))
            }
        }
        if let injury = player("Injured", injuredID) { film.credits.append(injury) }
        if kind != .kickoff, down == 4, !firstDown, detail.contains("Turnover on downs") { film.result += " · turnover on downs" }
        if let personnel, defensiveUnit.count == 11, spike != true,
           [.run, .fumble, .sack, .scramble, .completion, .incompletion, .interception].contains(kind) {
            if personnel.dimeBack != nil { film.chart.append(FilmFact(label: "Dime back", value: name(defensiveUnit[5]))) }
            if let side = personnel.insideEdge {
                film.chart.append(FilmFact(label: "Inside end", value: name(defensiveUnit[side.inside])))
            }
            if let side = personnel.outsideTackle {
                film.chart.append(FilmFact(label: "Outside tackle", value: name(defensiveUnit[side.outside])))
            }
        }
        if let pick = interceptionRun {
            if pick.finish == .touchback { film.result += " · touchback" }
            if pick.finish == .momentum { film.result += " · momentum to end zone" }
            func mark(_ own: Int) -> String { own < 0 ? "\(-own) yd deep" : own == 0 ? "Goal line" : yardLine(own) }
            film.chart.append(FilmFact(label: "Intercepted at", value: mark(pick.fieldedAt)))
            if pick.recoveredToTackle == true, let fact = player("Recovered to tackle", pick.pursuerID) {
                film.chart.append(fact)
            }
            let start = pick.returnFrom ?? pick.fieldedAt
            if start != pick.fieldedAt { film.chart.append(FilmFact(label: "Momentum ended", value: mark(start))) }
            if pick.finish == .touchback || pick.finish == .momentum {
                film.credits.append(FilmFact(label: "Ball awarded", value: yardLine(pick.finish == .momentum ? pick.fieldedAt : 20)))
            } else if let returnYards {
                let end = pick.finish == .touchdown ? "Touchdown" : yardLine(start + returnYards)
                film.credits.append(FilmFact(label: "Return", value: "\(mark(start)) → \(end)"))
            }
        }
        if kind == .interception, let returnYards, !returnDistanceInColumn { film.result += " · \(returnYards)-yard return" }
        if finalChance { film.result = "Final chance · " + film.result }
        return film
    }
}
