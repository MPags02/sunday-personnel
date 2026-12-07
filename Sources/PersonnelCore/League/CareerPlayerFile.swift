extension Career {
    /// The current review can already be archived. Club splits describe the same snaps.
    public func careerProtectionHeadline(for player: Athlete) -> String? {
        guard [.ot, .og, .c].contains(player.position) else { return nil }
        var film = FilmCounts(), chart = SackProtection()
        var lacksFilm = false
        func include(_ line: PlayerLine) {
            guard let work = line.film else {
                if line.positionSnaps(at: player.position) > 0 { lacksFilm = true }
                return
            }
            film.passBlocks += work.passBlocks
            if let sample = work.sackProtection { chart.add(sample) }
        }
        let history = priorSeasons(player.id)
        for season in history { include(season.line) }
        if let latest = latestStatSeason(for: player.id), history.last?.year != latest.year { include(latest.line) }

        guard film.passBlocks > 0 else { return lacksFilm ? "Career regular season · Sacks allowed uncharted" : nil }
        film.sackProtection = chart
        var total = PlayerLine()
        total.film = film
        return total.protectionHeadline.map {
            "Career regular season · " + $0 + (lacksFilm ? " · Some snaps lack blocking film" : "")
        }
    }

    /// Stored retirements include players who never qualified for a leaderboard.
    public var retirementDirectory: [RetiredPlayer] {
        (retirees ?? []).sorted {
            if $0.year != $1.year { return $0.year > $1.year }
            if $0.athlete.name != $1.athlete.name { return $0.athlete.name < $1.athlete.name }
            return $0.id < $1.id
        }
    }

    public func retirementClub(_ player: RetiredPlayer) -> String {
        clubs.indices.contains(player.clubID) ? clubs[player.clubID].name : "Club unrecorded"
    }
}

extension PlayerLine {
    var movementBlockingEvidence: String? {
        if let sample = film?.assignments?.movementBlockingSample { return sample }
        guard snaps > 0 else { return nil }
        if let specialSnaps, specialSnaps == snaps { return "No offensive snaps" }
        return film?.assignments == nil ? "Run-blocking assignments uncharted" : "No run-blocking assignments recorded"
    }

    var firstRunContactResult: String? {
        guard let contact = runContacts, contact.contacts > 0 else { return nil }
        return "\(contact.stops)/\(contact.contacts) first-contact stops against the run"
    }

    var linebackerContactEvidence: String? {
        if let result = firstRunContactResult { return result }
        guard snaps > 0 else { return nil }
        guard specialSnaps != nil else { return "No first contacts recorded against the run" }
        let defense = positionSnaps(at: .lb)
        guard defense > 0 else { return "No defensive snaps" }
        return "No first contacts recorded against the run · \(defense) defensive \(defense == 1 ? "snap" : "snaps")"
    }
}

public extension Prospect {
    /// The coach's review cites the same evidence when he trained at this filed role.
    func professionalRoleSample(in season: PlayerSeason) -> String? {
        if let role = selectionProjection?.role ?? boardRole, role == season.development?.role,
           (role == PlayerRole.runFit.name || role == "Movement blocker") { return nil }
        return professionalRoleSample(in: season.line)
    }

    /// Cite the work actually charted for the role. Exposure alone is not an individual win.
    func professionalRoleSample(in line: PlayerLine) -> String? {
        guard let role = selectionProjection?.role ?? boardRole else { return nil }
        let duties = line.film?.assignments
        let sample: String
        switch (athlete.position, role) {
        case (.te, "Receiving tight end"):
            let film = line.film
            let second = duties?.secondRoutes
            let reads = (film?.firstReads ?? 0) + (second?.reads ?? 0)
            let openings = (film?.wonWindow ?? 0) + (second?.openings ?? 0)
            let windows = reads > 0 ? "Open in time on \(openings)/\(reads) charted \(reads == 1 ? "read" : "reads")" : nil
            if reads == 0, line.targets == 0, line.snaps > 0, line.specialSnaps == line.snaps { return "No offensive snaps" }
            guard let work = line.film?.outletTargets else {
                if let windows { return windows + (line.targets > 0 ? " · Outlet targets uncharted" : " · No targets") }
                return line.targets > 0 ? "Outlet targets uncharted · \(line.catches)/\(line.targets) caught on all routes" : "No receiving targets"
            }
            let uncharted = max(0, line.targets - work.chartedTargets)
            let outlet = work.outlets > 0 ? "\(work.catches)/\(work.outlets) outlet passes caught" : "No outlet targets"
            let targetSample = outlet + (uncharted > 0 ? " in \(work.chartedTargets) charted targets · \(uncharted) other targets uncharted" : "")
            return [windows, targetSample].compactMap { $0 }.joined(separator: " · ")
        case (.te, "In-line blocker"):
            guard let work = duties?.pickups else { return nil }
            return "\(work.contacts)/\(work.sets) pass-protection pickups made"
        case (.rb, PlayerRole.backfieldProtection.name):
            if let work = duties?.pickups, work.sets > 0 {
                sample = "Contact on \(work.contacts)/\(work.sets) assigned pickups"
            } else if line.snaps > 0, line.specialSnaps == line.snaps {
                sample = "No offensive snaps"
            } else {
                sample = "No pass-protection pickups recorded"
            }
        case (.rb, "Zone runner"), (.rb, "Power runner"):
            guard let duties, duties.blocks == 0, duties.runsFaced == 0,
                  duties.carries > 0, duties.wideZone <= duties.carries else {
                if line.rushes > 0 {
                    return "\(role) · \(line.rushes) \(line.rushes == 1 ? "carry" : "carries") · Run scheme uncharted"
                }
                guard line.snaps > 0 else { return nil }
                if let special = line.specialSnaps, (0...line.snaps).contains(special) {
                    if special == line.snaps { return "\(role) · No offensive snaps" }
                    let offense = line.positionSnaps(at: .rb)
                    return "\(role) · No carries on \(offense) offensive \(offense == 1 ? "snap" : "snaps")"
                }
                return "\(role) · No carries"
            }
            let zone = role == "Zone runner"
            let count = zone ? duties.wideZone : duties.carries - duties.wideZone
            let uncharted = max(0, line.rushes - duties.carries)
            let attempts = duties.carries == 1 ? "charted carry" : "charted carries"
            let known = "\(count)/\(duties.carries) \(attempts) \(zone ? "in wide zone" : "outside wide zone")"
            sample = uncharted > 0 ? "\(known) · \(uncharted) other \(uncharted == 1 ? "carry" : "carries") uncharted" : known
        case (.wr, "Field stretcher"), (.wr, "Possession receiver"):
            guard line.targets > 0 else {
                if line.snaps == 0 { return nil }
                if let special = line.specialSnaps {
                    if special == line.snaps { return "No offensive snaps · \(special) on special teams" }
                    let offense = line.snaps - special
                    return "No receiving targets on \(offense) offensive \(offense == 1 ? "snap" : "snaps")"
                }
                return "No receiving targets · \(line.snaps) total \(line.snaps == 1 ? "snap" : "snaps")"
            }
            guard let depth = line.film?.receivingDepth, depth.targets > 0 else {
                return "Target depth uncharted · \(line.targets) \(line.targets == 1 ? "target" : "targets")"
            }
            let deep = role == "Field stretcher"
            let count = deep ? depth.deepTargets : depth.targets - depth.deepTargets
            let catches = deep ? depth.deepCatches : depth.catches - depth.deepCatches
            let distance = deep ? "20+ air yards" : "Under 20 air yards"
            let outcome = count == 0 ? "No targets" : "\(catches) \(catches == 1 ? "catch" : "catches") on \(count) \(count == 1 ? "target" : "targets")"
            let missing = max(0, line.targets - depth.targets)
            let scope = missing > 0 ? "\(depth.targets) charted, \(missing) uncharted" : "\(depth.targets) total"
            sample = "\(distance) · \(outcome) (\(scope))"
        case (.edge, "Run defender"), (.dt, "Run defender"):
            if let result = line.firstRunContactResult {
                sample = result
            } else if line.snaps > 0, line.specialSnaps == line.snaps {
                sample = "No defensive snaps"
            } else if let runs = duties?.runsFaced, runs > 0 {
                sample = "\(runs) \(runs == 1 ? "run" : "runs") faced · No individual first contact recorded"
            } else {
                guard line.snaps > 0 else { return nil }
                sample = "Individual run contacts uncharted"
            }
        case (.edge, "Pass rusher"), (.dt, "Pass rusher"):
            if let reference = line.film?.rushingReference, reference.sets > 0 {
                let joined = line.film?.rushPressureSample
                let allPressures = joined?.rushes == reference.sets
                    && line.film?.rushOpportunities == reference.sets
                    && reference.pressures + (joined?.joined ?? 0) == line.pressures
                let count = allPressures ? line.pressures : reference.pressures
                let label = allPressures ? "pressure" : "first pressure"
                sample = "\(count) \(label)\(count == 1 ? "" : "s") on \(reference.sets) charted \(reference.sets == 1 ? "rush" : "rushes")"
            } else if let rushes = line.film?.rushOpportunities, rushes > 0 {
                sample = "\(rushes) charted \(rushes == 1 ? "rush" : "rushes") · Outcomes by matchup uncharted"
            } else if line.pressures > 0 {
                sample = "\(line.pressures) \(line.pressures == 1 ? "pressure" : "pressures") · Rush outcomes by matchup uncharted"
            } else if line.snaps > 0, line.specialSnaps == line.snaps {
                sample = "No defensive snaps"
            } else {
                guard line.snaps > 0 else { return nil }
                sample = "Individual rush outcomes uncharted"
            }
        case (.lb, "Run-fit linebacker"):
            guard let contact = line.linebackerContactEvidence else { return nil }
            sample = contact
        case (.cb, "Man coverage"), (.s, "Man coverage"), (.lb, "Man coverage"),
             (.cb, "Zone coverage"), (.s, "Zone coverage"), (.lb, "Zone coverage"):
            let man = role == "Man coverage"
            if let duties, duties.manReads + duties.zoneReads > 0 {
                let total = duties.manReads + duties.zoneReads
                let count = man ? duties.manReads : duties.zoneReads
                let name = man ? "man" : "zone"
                if let windows = man ? duties.manWindows : duties.zoneWindows {
                    sample = windows.report(role: name, totalAssignments: count)
                } else {
                    sample = "\(count)/\(total) charted first reads in \(name)"
                }
            } else if line.snaps > 0, line.specialSnaps == line.snaps {
                sample = "No defensive snaps"
            } else {
                guard line.snaps > 0 else { return nil }
                sample = "No first-read coverage charted"
            }
        case (.ot, "Movement blocker"), (.og, "Movement blocker"), (.c, "Movement blocker"):
            guard let movement = line.movementBlockingEvidence else { return nil }
            sample = movement
        case (.ot, "Pass protector"), (.og, "Pass protector"), (.c, "Pass protector"):
            guard let protection = line.rookieProtectionEvidence else { return nil }
            sample = protection
        default: return nil
        }
        return "\(role) · \(sample)"
    }
}

public extension Career {
    func rookieRoleCheck(for prospect: Prospect) -> String? {
        guard let rookieYear = prospect.collegeClassYear ?? prospect.selectionProjection?.year else { return nil }
        let completed = filedSeasons(for: prospect.id)?.first { $0.year == rookieYear }
        guard completed != nil || (year == rookieYear && week > 1) else { return nil }
        let line = completed?.line ?? statistics[prospect.id] ?? PlayerLine()
        let date = completed != nil || week >= firstPlayoffWeek ? "\(rookieYear) regular season" : "Rookie season through Week \(week - 1)"
        var fact = line.snaps == 0 ? "No regular-season snaps" : prospect.professionalRoleSample(in: line) ?? line.headline(at: prospect.athlete.position)
        if let role = prospect.selectionProjection?.role ?? prospect.boardRole, fact.hasPrefix(role + " · ") {
            fact = String(fact.dropFirst(role.count + 3))
        }
        return date + " · " + fact
    }

    func draftReportHeadline(for prospect: Prospect) -> [String] {
        var lines: [String] = []
        if let call = prospect.selectionProjection {
            if let takeaway = call.takeaway {
                lines = ["\(call.year) draft · \(call.role)", takeaway]
            } else { lines = [call.summary] }
        } else if let filed = prospect.filedBoardRole { lines.append(filed) }
        else { lines.append(collegeEntry(for: prospect)) }
        if let film = rookieRoleCheck(for: prospect) { lines.append(film) }
        if let question = prospect.openQuestion { lines.append("Question from draft night · " + question) }
        return lines
    }
}
