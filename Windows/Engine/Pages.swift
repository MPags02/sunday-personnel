import Foundation

func money(_ thousands: Int) -> String {
    String(format: "$%.2fM", Double(thousands) / 1000)
}

private extension FranchiseTagQuote {
    var summary: String { "Franchise tag · \(terms)\n\(budget)" }
}

func offerText(_ d: Deal) -> String {
    if d.partialSeasonPay != nil { return d.marketSummary }
    return "\(d.years) yr · \(money(d.originalAnnual))/yr · \(money(d.guaranteed)) guaranteed · \(d.shape.rawValue)"
}

private let rooms = ["Office", "Roster", "Scouting", "Free agents", "Staff", "Trade calls", "Reserves", "Film", "Standings"]

func desktopPage(_ g: Career, _ room: String) -> Page {
    guard let id = g.userClub, let m = g.market else {
        if let m = g.market, room.hasPrefix("Interview/"), let candidate = Int(room.dropFirst(10)), g.openings.contains(candidate) {
            let team = g.clubs[candidate], job = g.offices[candidate]
            var interview = rivalPage(g, team, m, observer: candidate)
            interview.screen = room
            interview.subtitle = "\(g.ownershipReport(for: candidate).target) · \(job.patience)-season evaluation horizon"
            interview.actions = [Choice("job", "Accept \(team.name) job", option: String(candidate)), Choice("navigate", "Back to job offers", option: "Office")]
            var brief = [job.reason, interviewFinances(g, team: team, market: m)]
            brief += g.interviewBrief(for: candidate).map { "\($0.headline)\n\($0.detail)" }
            if let review = g.ownershipReport(for: candidate).priorReview { brief.append(review) }
            interview.rows.insert(Entry(key: "offer", cells: ["Owner's offer", "Interview", ""], detail: brief.joined(separator: "\n\n")), at: 0)
            interview.context = "\(g.personnelYear)   /   GM vacancies"
            interview.careerID = g.id.uuidString
            interview.year = g.year
            return interview
        }
        // An interview roster's game and playoff logs stay open before a job; every link inside them returns to the interview.
        if let origin = room.components(separatedBy: "/from/").dropFirst().first, origin.hasPrefix("Interview/"),
           room.hasPrefix("Player games/") || room.hasPrefix("Player playoffs/") {
            var log = room.hasPrefix("Player games/") ? playerGamesPage(g, room: room) : playerPlayoffsPage(g, room: room)
            log.context = "\(g.personnelYear)   /   GM vacancies"
            log.careerID = g.id.uuidString
            log.year = g.year
            return log
        }
        var p = Page(screen: "Office", title: "Job openings", subtitle: g.vacancyOwnerDecision ?? "Review the owner's mandate before accepting a job.",
                     columns: ["Club", "Last year", "Mandate", "Review", "Cap room"])
        p.rows = g.openings.map { id in
            let job = g.offices[id], team = g.clubs[id]
            let room = g.market.map { money($0.capRoom(for: team)) } ?? "Unknown"
            return Entry(key: String(id), cells: [team.name, g.lastSeasonRecord(for: id), job.condition, "\(job.patience) yr", room],
                         detail: "Head coach: \(job.coach)\nOffense: \(team.plan.offense.rawValue)   ·   Defense: \(team.plan.defense.rawValue)",
                         actions: [Choice("navigate", "Inspect the job", option: "Interview/\(id)"), Choice("job", "Accept job")], clubID: id)
        }
        p.context = "\(g.personnelYear)   /   GM vacancies"
        p.careerID = g.id.uuidString
        p.year = g.year
        return p
    }
    let t = g.clubs[id]
    if g.staffOffice?.retired == true { return archivedCareerPage(g, room: room, team: t, market: m) }
    var p: Page
    let rivalID = room.hasPrefix("Club/") ? Int(room.dropFirst(5)) : nil
    switch room {
    case "Calendar" where m.phase == .season: p = calendarPage(g)
    case "Matchup" where m.phase == .season:
        if let fixture = g.matchup(for: id) { p = matchupPage(g, club: t, fixture: fixture) }
        else { p = officePage(g, t, m) }
    case "GM career": p = gmCareerPage(g)
    case "League feed": p = leagueFeedPage(g)
    case "Roster": p = playerPage(g, t, m, market: false)
    case "New starter injuries":
        p = Page(screen: room, title: room, subtitle: "From \(Career.weekName(g.week - 1))", columns: ["Starter", "Position", "Recovery"])
        p.actions = [Choice("navigate", "Back to office", option: "Office")]
        p.rows = (g.weeklyStarterInjuries(for: id)?.players ?? []).map { player in
            Entry(key: String(player.id), cells: [g.nameWithOverall(player, observer: id), player.position.rawValue, WeeklyStarterInjuries.absence(player)],
                  detail: WeeklyStarterInjuries.absence(player), actions: [Choice("focus", "Open player file", option: "Roster")])
        }
    case let room where room.hasPrefix("Return depth/"):
        let duty = ReturnDuty(rawValue: String(room.dropFirst("Return depth/".count))) ?? .kickoff
        p = returnDepthPage(g, t, duty)
    case "Expiring contracts" where m.phase == .retention: p = retentionPage(g, t, m)
    case "Fifth-year options": p = fifthYearOptionsPage(g)
    case "Free agents":
        p = playerPage(g, t, m, market: true)
        if m.lastBiddingRound != nil { p.actions.append(Choice("navigate", "Last bidding round", option: "Bidding results")) }
    case "Bidding results" where m.lastBiddingRound != nil:
        p = biddingResultsPage(g, t, m.lastBiddingRound!)
    case "Pending offers": p = pendingOffersPage(g, t, m)
    case "Offer answers": p = offerAnswersPage(g, t)
    case "Cutdown" where m.phase == .camp: p = cutdownPage(g, t)
    case "Camp report" where m.phase == .camp: p = campReportPage(g, t)
    case "Development update": p = developmentUpdatePage(g, t)
    case "Cutdown changes" where m.phase == .camp:
        p = Page(screen: room, title: "Changes to the proposed 53", subtitle: "", columns: ["Player", "Pos", "Revised plan"])
        p.actions = [Choice("navigate", "Back to opening roster", option: "Cutdown")]
        do {
            let plan = try g.campProjection(for: t.id)
            p.rows = plan.protectionChanges.map { change in
                Entry(key: change.id, cells: [g.nameWithOverall(change.athlete, observer: t.id), change.athlete.position.rawValue, change.decision.rawValue], detail: change.summary)
            }
        } catch { p.subtitle = error.localizedDescription }
    case "Scouting", "Undrafted rookies":
        p = m.phase == .camp ? undraftedPage(g, t, m) : draftPage(g, t, m)
    case "Draft pick offer":
        guard let bid = g.currentClockBid else { return desktopPage(g, "Scouting") }
        p = Page(screen: room, title: "Offer from " + g.clubs[bid.buyer].name,
                 subtitle: "Give pick #\(bid.slot) · Receive " + g.draftBidReturn(bid)
                    + (g.draftBidWait(bid).map { "\n" + $0 } ?? ""), columns: [])
        p.actions = [Choice("acceptDraftClockBid", "Accept trade", option: bid.key),
                     Choice("declineDraftClockBid", "Keep our pick", option: bid.key),
                     Choice("navigate", "Build a different trade", option: "Draft trade"),
                     Choice("navigate", "Back to draft board", option: "Scouting")]
    case "Draft trade":
        guard m.phase == .draft, let board = g.draft, let pick = board.onClock, pick.owner == t.id else {
            return desktopPage(g, "Scouting")
        }
        p = Page(screen: room, title: "Trade this pick", subtitle: "Offering " + g.pickLabel(pick),
                 columns: ["Trade partner", "Next pick"])
        p.rows = board.tradePartners(for: t.id, among: g.clubs).map { partner in
            Entry(key: String(partner.id), cells: [partner.club.name, partner.nextPickLabel],
                  detail: g.offices[partner.id].mandate,
                  actions: [Choice("tradeCurrentPick", "Build offer", option: String(pick.id))], clubID: partner.id)
        }
        p.actions = [Choice("navigate", "Back to draft board", option: "Scouting")]
    case "Draft tracker", "All draft picks", "Trade-back selections": p = draftTracker(g, t, room: room)
    case "Staff": p = staffPage(g, t, m)
    case "Head coach interviews": p = availableHeadCoachPage(g)
    case "Former coordinators": p = returningCoordinatorPage(g, screen: room)
    case let route where route.hasPrefix("Return to staff/"): p = returningCoordinatorPage(g, screen: route)
    case let route where route.hasPrefix("Coordinator opening/"): p = coordinatorOpeningPage(g, screen: route)
    case "Trade calls": p = tradePage(g, t)
    case "Trade finder": p = tradeFinderPage(g, t)
    case let route where route.hasPrefix("Shop/"): p = shopOffersPage(g, t, screen: route)
    case "Waiver wire report": p = weeklyWaiverPage(g, t)
    case let route where route.hasPrefix("Waiver/") || route.hasPrefix("Waiver report/"):
        p = waiverClaimPage(g, t, m, room: route)
    case let route where route.hasPrefix("IR return/"):
        p = injuryReturnPage(g, club: t, route: route)
    case "Reserves":
        p = Page(screen: room, title: "Reserve lists",
                 subtitle: g.openingPracticeRecruitment ? "Rivals fill practice squads before the opener." : "Practice squad · Injured reserve · Waivers", columns: ["Player", "List", "Position"])
        let injuries = (m.reserves?.injured[t.id] ?? []).sorted { $0.weeksOut < $1.weeksOut }
        for (label, group) in [("Injured reserve", injuries), ("Practice squad", m.reserves?.practice[t.id] ?? [])] {
            for a in group {
                let fullReturn = label == "Injured reserve" && a.weeksOut == 0 && t.players.count >= (m.phase == .season ? 53 : 90)
                let slot = label == "Injured reserve" && a.weeksOut == 0 && !fullReturn
                    ? g.injuryReturn(for: a.id, club: t.id)?.openSlot : nil
                let activate = fullReturn ? Choice("navigate", "Choose a roster spot", option: "IR return/\(a.id)")
                                          : Choice("activate", slot.map { "Activate at \($0)" } ?? "Activate player")
                var detail = a.weeksOut > 0 ? "Projected to miss \(a.weeksOut) more week(s)." : (fullReturn ? "Medically cleared · Active roster full" : "Available for activation.")
                var actions = a.weeksOut > 0 ? [] : [activate]
                if label == "Practice squad" {
                    let full = t.players.count >= (m.phase == .season ? 53 : 90)
                    let status = a.weeksOut > 0 ? " · Out \(a.weeksOut) wk" : (full ? " · Active roster full" : "")
                    detail = g.practicePromotionLabel(a.id) + status
                    if let practice = g.proScoutingReport(for: a, observer: t.id).privatePractice {
                        detail += "\n" + practice
                    }
                    actions = a.weeksOut > 0 ? [] : (full ? [Choice("navigate", "Open roster", option: "Roster")] : [Choice("activate", "Promote to active roster")])
                    actions.append(Choice("releasePractice", "Release from practice squad", confirm: "Release \(a.name) from the practice squad?"))
                }
                let grade = g.displayedProGrade(a, observer: t.id)
                p.rows.append(Entry(key: String(a.id), cells: [g.nameWithOverall(a, observer: t.id),label,a.position.rawValue], detail: detail, actions: actions,
                                    card: PlayerCardFace(a, career: g.id, affiliation: t.name, edition: "\(g.personnelYear) reserve list",
                                        grade: grade.grade, gradeLabel: grade.label, context: label, contextLabel: "Status"),
                                    careerNotes: g.medicalHistory(for: a.id), reports: PlayerReports(g, player: a, observer: t.id)))
            }
        }
        for waiver in m.reserves?.waivers ?? [] {
            let grade = g.displayedProGrade(waiver.athlete, observer: t.id, onMarket: true)
            let claimed = waiver.claims.contains(t.id)
            p.rows.append(Entry(key: String(waiver.id), cells: [g.nameWithOverall(waiver.athlete, observer: t.id), "Waivers", waiver.athlete.position.rawValue],
                                detail: "\(g.clubs[waiver.formerClub].name) released this player.\n\n\(offerText(waiver.contract))" + (claimed ? "\n\nYour claim is on file." : ""),
                                actions: waiver.formerClub == t.id ? [] : [Choice("navigate", claimed ? "Review filed claim" : "Review claim", option: "Waiver/\(waiver.id)")],
                                card: PlayerCardFace(waiver.athlete, career: g.id, affiliation: g.clubs[waiver.formerClub].name, edition: "\(g.personnelYear) waiver wire",
                                    grade: grade.grade, gradeLabel: grade.label, context: "On waivers", contextLabel: "Status"),
                                careerNotes: g.medicalHistory(for: waiver.id), reports: PlayerReports(g, player: waiver.athlete, observer: t.id)))
        }
    case "Scoring plays":
        guard let f = g.latestGame, let summary = f.scoringSummary else { return desktopPage(g, "Film") }
        p = scoringSummaryPage(g, summary: summary, home: f.homeID, away: f.awayID, homeScore: f.homePoints,
                               awayScore: f.awayPoints, film: f.events, back: "Film", room: room)
    case "Film":
        p = Page(screen: room, title: "Game film", subtitle: "Select a snap from your latest game to read the play.", columns: ["Quarter", "Club", "Result", "Yards"])
        if g.filmArchive?.isEmpty == false { p.actions.append(Choice("navigate", "Film archive", option: "Archive")) }
        if let f = g.latestGame {
            if f.scoringSummary != nil { p.actions.insert(Choice("navigate", "Scoring plays", option: "Scoring plays"), at: 0) }
            p.actions.append(Choice("navigate", "Box score", option: "Box/\(f.homeID == id ? f.homeID : f.awayID)"))
            p.identity = ClubIdentity.all[f.homeID]
            p.visiting = ClubIdentity.all[f.awayID]
            p.subtitle = "\(g.clubs[f.awayID].name) \(f.awayPoints)   at   \(g.clubs[f.homeID].name) \(f.homePoints)"
            let name = g.filmNameLookup()
            p.rows = f.events.map { gameFilmRow($0, in: g, name: name) }
        } else { p.subtitle = "Game film appears after your club plays its first game." }
    case let route where route == "Leaders" || route.hasPrefix("Leaders/"): p = leagueLeaderPage(g, room: route)
    case let route where route.hasPrefix("Player playoffs/"): p = playerPlayoffsPage(g, room: route)
    case let route where route.hasPrefix("Player games/"): p = playerGamesPage(g, room: route)
    case let route where route == "Playoff picture" || route.hasPrefix("Playoff picture/"):
        p = playoffPicturePage(g, room: route, user: id)
    case "Standings":
        p = Page(screen: room, title: "League standings", subtitle: "Regular-season record across the league.", columns: ["Club", "Record", "Points for", "Points against"])
        p.actions = [Choice("navigate", "Playoff picture", option: "Playoff picture"), Choice("navigate", "Season schedule", option: "Schedule"), Choice("navigate", "League leaders", option: "Leaders"), Choice("navigate", "League history", option: "History")]
        p.rows = Standings.ranked(Standings.table(g.schedule)).map { s in
            Entry(key: String(s.id), cells: [g.clubs[s.id].name, s.label, String(s.pointsFor), String(s.pointsAgainst)],
                  detail: "\(g.offices[s.id].mandate) · Head coach \(g.offices[s.id].coach)\n\n\(g.clubs[s.id].plan.offense.rawValue) / \(g.clubs[s.id].plan.defense.rawValue)",
                  actions: [Choice("navigate", "Open club report", option: "Club/\(s.id)")], clubID: s.id)
        }
    default:
        if room == "Archive" || room.hasPrefix("Archive/") { p = filmArchivePage(g, room: room) }
        else if room.hasPrefix("Box/"), let game = g.latestGame { p = boxScorePage(g, game: game, room: room) }
        else if room == "History" || room.hasPrefix("History/") { p = leagueHistoryPage(g, room: room) }
        else if room == "Schedule" || room.hasPrefix("Schedule/") { p = schedulePage(g, room: room, user: id) }
        else if let rivalID, g.clubs.indices.contains(rivalID) { p = rivalPage(g, g.clubs[rivalID], m, observer: id) }
        else { p = officePage(g, t, m) }
    }
    if ["Office", "Free agents"].contains(p.screen), m.offers.contains(where: { $0.clubID == id }) {
        p.actions.append(Choice("navigate", "Manage pending offers", option: "Pending offers"))
    }
    // Offers settle as the week is played. The latest answers are one step from the office and the market (#468).
    if p.screen == "Office", !g.latestOfferAnswers.isEmpty {
        p.actions.append(Choice("navigate", "Offer answers · \(offerAnswerTally(g.latestOfferAnswers))", option: "Offer answers"))
    } else if p.screen == "Free agents", !g.offerAnswers.isEmpty {
        p.actions.append(Choice("navigate", "Offer answers", option: "Offer answers"))
    }
    if p.screen == "Standings" { p.actions.append(Choice("navigate", "GM career", option: "GM career")) }
    if (p.screen == "Film" || p.screen.hasPrefix("Box/")), let game = g.latestGame {
        p.context = "\(t.name)   /   \(game.periodLabel)"
    } else {
        p.context = "\(t.name)   /   \(g.personnelYear)   /   \(g.calendarPeriod)   /   \(money(m.capRoom(for: t))) cap room"
    }
    p.navigation = m.phase == .camp ? rooms + ["Cutdown"] : rooms
    p.careerID = g.id.uuidString
    p.year = g.year
    p.phase = m.phase.rawValue
    if p.screen == "Office" { p.identity = ClubIdentity.all[t.id] }
    return p
}

private func gmCareerPage(_ career: Career) -> Page {
    let retired = career.staffOffice?.retired == true
    let history = career.gmHistory
    var page = Page(screen: "GM career", title: retired ? "Career archive" : "GM career",
                    subtitle: retired ? "\(career.history.count) completed league \(career.history.count == 1 ? "season" : "seasons")" : "Front-office appointments",
                    columns: ["Club", "Tenure", "Regular season", "Championships"])
    page.rows = history.tenures.map { tenure in
        Entry(key: String(tenure.id), cells: [career.clubs[tenure.club].name, tenure.years, tenure.regularSeason, tenure.championships ?? ""],
              detail: tenure.events.joined(separator: "\n"))
    }
    for (index, note) in history.otherEvents.enumerated() {
        page.rows.append(Entry(key: "event-\(index)", cells: [note, "", "", ""], detail: note))
    }
    if !retired {
        page.actions = [Choice("navigate", "League history", option: "History"), Choice("navigate", "Film archive", option: "Archive")]
        page.actions.append(Choice("retire", "Retire as GM", confirm: "Finish this GM’s career? You can revisit seasons and film after retirement."))
    }
    return page
}

private func archivedCareerPage(_ career: Career, room: String, team: GameClub, market: LeagueMarket) -> Page {
    let permitted = ["GM career", "History", "Archive", "Club", "Leaders", "Player games", "Player playoffs"]
    var page: Page
    switch room.split(separator: "/").first {
    case "Player playoffs": page = playerPlayoffsPage(career, room: room)
    case "Player games": page = playerGamesPage(career, room: room)
    case "Leaders": page = leagueLeaderPage(career, room: room)
    case "History": page = leagueHistoryPage(career, room: room)
    case "Archive": page = filmArchivePage(career, room: room)
    case "Club" where room.hasPrefix("Club/"):
        if let id = Int(room.dropFirst(5)), career.clubs.indices.contains(id) {
            page = rivalPage(career, career.clubs[id], market, observer: team.id)
        } else { page = gmCareerPage(career) }
    default: page = gmCareerPage(career)
    }
    func historical(_ action: Choice) -> Choice? {
        guard let destination = action.option?.split(separator: "/").first,
              permitted.contains(String(destination)) else { return nil }
        if action.code == "navigate" { return action }
        guard action.code == "focus", let key = action.focusKey else { return nil }
        var link = Choice("navigate", action.title, option: action.option)
        link.focusKey = key
        return link
    }
    page.actions = page.actions.compactMap(historical)
    for i in page.rows.indices { page.rows[i].actions = page.rows[i].actions.compactMap(historical) }
    page.navigation = ["GM career", "History", "Archive", "Leaders"]
    page.context = "\(team.name)   /   \(career.personnelYear)   /   Retired"
    page.careerID = career.id.uuidString
    page.year = career.year
    page.phase = "Retired"
    if page.screen == "GM career" { page.identity = ClubIdentity.all[team.id] }
    return page
}

private func interviewFinances(_ game: Career, team: GameClub, market: LeagueMarket) -> String {
    let room = money(market.capRoom(for: team))
    let rights = game.availablePicks(team.id).filter { $0.year == game.year + 1 }
    let firsts = rights.filter { $0.round == 1 }
    let capital: String
    if firsts.isEmpty {
        capital = rights.map(\.round).min().map { "The first selection currently owned is in round \($0)." } ?? "The club has traded away its entire next draft."
    } else {
        let sources = firsts.filter { $0.original != team.id }.map { game.clubs[$0.original].name }
        capital = sources.isEmpty ? "The club holds its own first-round pick." :
            "The club has \(firsts.count) first-round \(firsts.count == 1 ? "pick" : "picks"), including one from \(sources.joined(separator: " and "))."
    }
    return "\(room) cap room · \(rights.count) picks in the next draft. \(capital)"
}

private func rivalPage(_ g: Career, _ club: GameClub, _ m: LeagueMarket, observer: Int) -> Page {
    var page = Page(screen: "Club/\(club.id)", title: club.name, subtitle: g.offices[club.id].mandate,
                    columns: ["Club report", "Position / topic", "Status"])
    page.actions = [Choice("navigate", "Back to standings", option: "Standings")]
    page.identity = ClubIdentity.all[club.id]
    if g.tradeWindowOpen && club.id != observer {
        page.actions.insert(Choice("navigate", "Build trade", option: "Trade/\(club.id)"), at: 0)
    }
    let sections = g.clubReport(club.id)
    page.rows = sections.map { section in
        Entry(key: section.title, cells: [section.title, "Club", ""], detail: section.lines.joined(separator: "\n\n"))
    }
    let moves = g.rosterMoves(for: Set(club.players.map(\.id)))
    for pos in Position.allCases {
        for (i, p) in club.depth(at: pos).enumerated() {
            let grade = g.displayedProGrade(p, observer: observer)
            let deal = m.contracts[p.id]
            let face = PlayerCardFace(p, career: g.id, affiliation: club.name, edition: "\(g.personnelYear) club file",
                                      grade: grade.grade, gradeLabel: grade.label, context: deal.map { m.contractLabel(for: p.id, currentTerms: money($0.current)) } ?? "Unsigned", contextLabel: "Cap hit")
            let rank = "\(pos.rawValue)\(i + 1)", availability = p.weeksOut > 0 ? "Out \(p.weeksOut) wk" : "Available"
            let role = PlayerRole.preferred(at: pos, in: club.plan)
            let context: [String]
            if let fit = g.backfieldAssessment(for: p, observer: observer) {
                context = ["Staff view · \(fit)", "\(rank) · Coach assignment · \(role.name)", deal.map(offerText) ?? "Unsigned"]
            } else {
                context = ["\(rank) · \(role.name)", role.assignment, deal.map(offerText) ?? "Unsigned"]
            }
            let inherited = m.extensions[p.id].map { [$0.tradeExtensionLabel] } ?? []
            let detail = g.openingDepthFile(for: p, club: club.id, with: context + inherited).joined(separator: "\n\n")
            let seasons = g.careerYears(for: p.id).reversed().map { entry in
                g.careerYearLines(entry, at: p.position, observer: g.userClub).joined(separator: "\n")
            }
            let actions = g.tradeWindowOpen && club.id != observer && (deal?.years ?? 0) > 0
                ? [Choice("tradeTarget", "Build offer for player", option: String(club.id))] : []
            page.rows.append(Entry(key: String(p.id), cells: [g.nameWithOverall(p, observer: observer),rank,availability], detail: detail, actions: actions, card: face,
                                   careerNotes: g.awardHistory(for: p.id) + g.medicalHistory(for: p.id) + (moves[p.id] ?? []) + seasons,
                                   reports: PlayerReports(g, player: p, observer: g.userClub)))
        }
    }
    return page
}

private func officePage(_ g: Career, _ t: GameClub, _ m: LeagueMarket) -> Page {
    var p = Page(screen: "Office", title: m.phase == .season ? g.weekName : m.phase.rawValue,
                 subtitle: "", columns: ["Club briefing", "Report"])
    switch m.phase {
    case .season:
        p.subtitle = g.matchup(for: t.id).map { "This week  ·  \(g.clubs[$0.away].name) at \(g.clubs[$0.home].name)" } ?? "Your club has no game this week."
        p.actions = [Choice("week", "Advance one week"), Choice("navigate", "Advance several weeks", option: "Calendar"),
                     Choice("seasonEnd", "Sim to offseason", confirm: "Simulate the remaining season and playoffs with the current depth chart? Each week saves as it finishes.")]
        if let deadline = g.tradeDeadlineNotice, g.calendarEvents?.contains(where: { $0.subject == .deadline }) != true {
            p.actions.insert(Choice("navigate", deadline, option: "Trade calls"), at: 0)
        }
        if let update = g.developmentUpdate, update.club == t.id, update.year == g.year {
            p.actions.append(Choice("navigate", "Development update · after \(Career.weekName(update.week))", option: "Development update"))
        }
        if g.week >= 15 {
            let field = PlayoffPicture(schedule: g.schedule, conference: t.id / 16)
            let status = field.status(for: t.id, entering: g.week) { g.clubs[$0].name }
            if let game = g.matchup(for: t.id) {
                let home = game.home == t.id
                p.subtitle = "\(status) · \(home ? "Hosting" : "At") \(g.clubs[home ? game.away : game.home].name)"
            } else { p.subtitle = status }
            p.actions.append(Choice("navigate", "Playoff picture", option: "Playoff picture"))
        }
        let returns = g.clearedFromIR(for: t.id)
        if let first = returns.first {
            let title = returns.count == 1 ? "\(first.name) cleared · Review return" : "\(returns.count) cleared from IR"
            p.actions.insert(Choice("navigate", title, option: returns.count == 1 ? "IR return/\(first.id)" : "Reserves"), at: 0)
        }
        if let injuries = g.weeklyStarterInjuries(for: t.id) {
            var action = Choice("navigate", injuries.title, option: "New starter injuries")
            if injuries.players.count == 1, let player = injuries.players.first {
                action = Choice("focus", injuries.title, option: "Roster")
                action.focusKey = String(player.id)
            }
            p.actions.insert(action, at: 1)
        }
    case .review:
        p.subtitle = g.history.last.map { "\(g.clubs[$0.champion].name) won the championship." } ?? "The playoffs are complete."
        p.actions = [Choice("retention", "Open retention")]
    case .retention:
        let review = m.retentionReview(for: t)
        p.subtitle = review.deadline
        p.actions = [Choice("navigate", "Review expiring contracts", option: "Expiring contracts"),
                     Choice("freeAgency", "Open free agency", confirm: "\(review.deadline) Open the market?")]
    case .freeAgency:
        p.subtitle = "Bidding round \(m.round) · \(m.offers.filter { $0.clubID == t.id }.count) outstanding offer(s)."
        let advance = m.round <= 1 ? "Settle opening bids across the league and start the draft?" : "Resolve outstanding bids and move to the seven-round draft?"
        p.actions = [Choice("resolve", "Resolve bidding round"), Choice("draft", "Start draft", confirm: advance)]
    case .draft:
        p.subtitle = "Your club is on the clock. Open Scouting to select a player."
        p.actions = [Choice("navigate", "Open draft board", option: "Scouting")]
        // Free agents take offers during the draft; any left open settle with its last pick (#547).
        if !m.offers.isEmpty { p.actions.append(Choice("resolve", "Resolve draft offers")) }
    case .camp:
        p.subtitle = "\(t.players.count) active players · \(g.completedPreseasonGames) of 3 preseason games played."
        if let report = g.campReport, report.club == t.id, report.year == g.year + 1 {
            p.actions.append(Choice("navigate", "Camp report · \(report.movers(atLeast: 3).count) big changes", option: "Camp report"))
        }
        p.actions.append(Choice("navigate", "Undrafted rookies", option: "Undrafted rookies"))
        if let notice = g.draft?.tradedPinNotice(for: t.id) { p.actions.append(Choice("navigate", notice, option: "Trade-back selections")) }
        for player in t.players where g.isHoldingOut(player.id) {
            var holdout = Choice("focus", "\(player.name) is holding out", option: "Roster")
            holdout.focusKey = String(player.id)
            p.actions.append(holdout)
        }
        if g.remainingPreseasonGames > 0 {
            p.actions.append(Choice("preseason", "Play preseason game"))
            p.actions.append(Choice("restStarters", g.restPreseasonStarters == true
                ? "Starters sit out the preseason · play them"
                : "Starters play a quarter of game 1 and a half of game 2 · rest them"))
        }
        if !m.offers.isEmpty { p.actions.append(Choice("resolve", "Resolve camp offers")) }
        p.actions.append(Choice("navigate", "Review proposed 53", option: "Cutdown"))
        if let advance = g.campFastForward {
            p.actions.append(Choice(advance.reviewRoster ? "finishPreseason" : "next", advance.title))
        }
    }
    if [.freeAgency, .draft, .camp].contains(m.phase), m.lastBiddingRound?.year == g.year + 1 {
        p.actions.append(Choice("navigate", "Last bidding round", option: "Bidding results"))
    }
    if !g.fifthYearOptions.isEmpty {
        p.actions.append(Choice("navigate", "Review fifth-year options", option: "Fifth-year options"))
    }
    let office = g.offices[t.id]
    let owner = g.ownershipReport(for: t.id)
    let earned = (m.developmentalPayEarned?[t.id] ?? 0)
    var paid = earned > 0 ? "\nPaid to practice players and call-ups  ·  \(money(earned))" : ""
    if let regular = m.activePayroll?.total(for: t.id), regular > 0 { paid += "\nActive salary already charged  ·  \(money(regular))" }
    var budget = ["Fixed league cap  ·  \(money(m.cap))"]
    if let rollover = m.capRollover {
        budget += ["Carried from \(rollover.fromYear)  ·  \(money(rollover.amount(for: t.id)))",
                   "Adjusted cap  ·  \(money(m.adjustedCap(for: t.id)))"]
    }
    budget += ["Current cap room  ·  \(money(m.capRoom(for: t)))", "Active players  ·  \(t.players.count)",
               "Next year's commitments  ·  \(money(m.committed(t, year: 1)))"]
    var notes = [("Ownership", owner.target, owner.detail.joined(separator: "\n")),
                 ("Coaching staff", t.plan.offense.rawValue + " / " + t.plan.defense.rawValue, "Head coach  ·  \(g.staffMember(.head, club: t.id)?.name ?? office.coach)"),
                 ("Payroll", "\(money(m.committed(t))) committed", budget.joined(separator: "\n") + paid)]
    if m.phase == .season, let game = g.matchup(for: t.id) {
        let plan = g.weeklyPlan(for: t.id, against: game.home == t.id ? game.away : game.home)
        notes.append(("Matchup", "Coach's game plan", plan.protectionNote + "\n\n" + plan.coverageNote))
    }
    if let draft = g.draft {
        let picks = draft.selected.filter { $0.teamID == t.id }
        if !picks.isEmpty { notes.append(("Draft class", "\(picks.count) signed", picks.map { "#\($0.draftSlot ?? 0)  \($0.athlete.position.rawValue)  \(g.nameWithUnbrokenOverall($0.athlete, observer: t.id))" }.joined(separator: "\n"))) }
    }
    let briefingCount = notes.count
    notes += g.briefingWire.suffix(35).reversed().map { ("League wire", $0, $0) }
    p.rows = notes.enumerated().map { index, note in
        let actions = note.0 == "Matchup" ? [Choice("navigate", "Open matchup brief", option: "Matchup")] : []
        return Entry(key: String(index), cells: [note.0, note.1], detail: note.2, actions: actions)
    }
    if m.phase == .season {
        p.rows.insert(Entry(key: "waiver-report", cells: ["Optional this week", "Waiver wire report"],
                            detail: "Available players, recent claims and clearances.",
                            actions: [Choice("navigate", "Open report", option: "Waiver wire report")]), at: briefingCount)
        if let last = g.previousClubGame(t.id) {
            p.rows.insert(Entry(key: "last-game", cells: ["Last game · \(Career.weekName(last.week))", last.result(for: t.id, in: g)],
                                detail: last.result(for: t.id, in: g),
                                actions: [Choice("navigate", "Open game", option: "Archive/\(last.id)")]), at: 0)
        }
    }
    if m.phase == .retention {
        let openings = g.actingCoordinatorJobs.filter { $0.year == g.year }
        p.rows.insert(contentsOf: openings.map { job in
            coordinatorOpeningRow(job, game: g, cells: ["\(job.abbreviation) opening", job.departure(in: g)])
        }, at: 0)
    }
    if let events = g.officeCalendarEvents {
        p.rows = events.enumerated().map { index, event in
            let target: (String, String)
            switch event.subject {
            case .injury: target = ("Review depth chart", "Roster")
            case .trade, .deadline: target = ("Open trade calls", "Trade calls")
            case .scouting: target = ("Scout prospect", "Scouting")
            case .playoffs: target = ("View playoff games", "Schedule/19")
            }
            let summary = event.subject == .deadline ? g.tradeDeadlineNotice ?? event.detail : event.detail
            return Entry(key: event.playerID.map(String.init) ?? "calendar/\(index)", cells: ["Calendar stopped", summary],
                         detail: summary, actions: [Choice(event.playerID == nil ? "navigate" : "focus", target.0, option: target.1)])
        } + p.rows
    } else if let notice = g.calendarNotice {
        p.rows.insert(Entry(key: "calendar", cells: ["Calendar stopped", notice], detail: notice), at: 0)
    }
    p.actions.append(Choice("navigate", "League feed", option: "League feed"))
    return p
}

private func cutdownPage(_ g: Career, _ team: GameClub) -> Page {
    var page = Page(screen: "Cutdown", title: "Opening roster", subtitle: "", columns: ["Player", "Pos", "Staff decision", "Cap hit"])
    do {
        let projection = try g.campProjection(for: team.id)
        let cuts = projection.players.filter { $0.decision == .release }
        let additions = projection.players.filter { $0.decision == .sign }
        page.subtitle = "\(cuts.count) releases · \(additions.count) signings · \(money(projection.capRoom)) projected cap room"
        page.actions = [Choice("camp", "Approve proposed 53", confirm: "Approve \(cuts.count) releases and \(additions.count) signings for the opening roster?")]
        if let summary = projection.protectionSummary {
            page.subtitle = summary + "\n" + page.subtitle
            if projection.protectionChanges.count > 2 {
                page.actions.append(Choice("navigate", "Review roster changes", option: "Cutdown changes"))
            }
        }
        page.actions.append(Choice("navigate", "Return depth", option: "Return depth/KR"))
        let ordered = cuts + additions + projection.players.filter { $0.decision == .keep }
        page.rows = ordered.map { item in
            let p = item.athlete, status = item.protected ? "Protected" : item.decision.rawValue
            let grade = g.displayedProGrade(p, observer: team.id, onMarket: item.decision == .sign)
            let face = PlayerCardFace(p, career: g.id, affiliation: team.name, edition: "\(g.year + 1) training camp",
                                      grade: grade.grade, gradeLabel: grade.label,
                                      context: status, contextLabel: "Proposed 53")
            let actions = item.decision == .sign ? [] : [
                Choice(item.protected ? "unprotect" : "protect", item.protected ? "Let staff decide" : "Protect roster spot"),
                Choice("focus", "Player file", option: "Roster")
            ]
            // Current exhibition kicking leads, then last season's work, then the decision.
            let previousWork = item.previousWork.map { $0 + "\n" } ?? ""
            let football = p.position == .k
                ? "\(item.evidence)\n\n\(previousWork)\(item.role) · \(item.rosterNote)"
                : "\(previousWork)\(item.rosterNote)\n\n\(item.role) · \(item.evidence)"
            return Entry(key: String(p.id), cells: [g.nameWithOverall(p, observer: team.id),item.positionLabel,status,money(item.capHit)],
                         detail: "\(football)\n\nOpening-year cap hit · \(money(item.capHit))\nCap charge if released · \(money(item.releaseCharge))",
                         actions: actions, card: face)
        }
    } catch {
        page.subtitle = error.localizedDescription
        page.rows = team.players.filter { g.campProtected?.contains($0.id) == true }.map { p in
            Entry(key: String(p.id), cells: [g.nameWithOverall(p, observer: team.id),p.position.rawValue,"Protected",""], detail: "Release this protection to revise the projection.",
                  actions: [Choice("unprotect", "Let staff decide")])
        }
    }
    return page
}

/// The re-sign read on one line block: the outlook, its reasons and what the agent says would change it.
private func resignText(_ read: ResignRead) -> String {
    (["Re-sign read · " + read.outlook.rawValue] + read.reasons + [read.agentNote]).joined(separator: "\n")
}

private func retentionPage(_ career: Career, _ team: GameClub, _ market: LeagueMarket) -> Page {
    let review = market.retentionReview(for: team)
    var page = Page(screen: "Expiring contracts", title: "Expiring contracts",
                    subtitle: "\(review.deadline)   ·   Franchise tag: \(review.tagStatus)",
                    columns: ["Player", "Pos", "Last season", "Estimate / yr"])
    page.actions = [Choice("navigate", "Back to office", option: "Office")]
    for player in review.players {
        let value = career.evaluation(of: player, for: team.id, extensionMarket: market)
        let workload = market.lastSeason[player.id].map { "\($0.snaps) snaps" } ?? "No recorded snaps"
        var details = [value.job, value.evidence]
        if let read = career.resignRead(of: player, club: team.id) { details.insert(resignText(read), at: 0) }
        if let counter = career.agentCounter(for: player.id, extending: true) {
            details.insert("Agent counteroffer · \(offerText(counter.terms))", at: 0)
        }
        let tag = career.franchiseTagQuote(for: player)
        let grade = career.displayedProGrade(player, observer: team.id)
        let face = PlayerCardFace(player, career: career.id, affiliation: team.name, edition: "\(career.personnelYear) retention",
                                  grade: grade.grade, gradeLabel: grade.label,
                                  context: money(value.estimate), contextLabel: "Club estimate / yr")
        page.rows.append(Entry(key: String(player.id), cells: [career.nameWithOverall(player, observer: team.id), player.position.rawValue, workload, money(value.estimate)],
                               detail: details.joined(separator: "\n"), actions: [Choice("focus", "Review contract", option: "Roster")],
                               card: face, franchiseTag: tag?.summary))
    }
    return page
}

private func fifthYearOptionsPage(_ career: Career) -> Page {
    let options = career.fifthYearOptions
    let title = "Fifth-year options"
    var page = Page(screen: title, title: title,
                    subtitle: options.isEmpty ? "There are no pending options." : "Decide before starting the next regular season.",
                    columns: ["Player", "Pick", "Tier", "Option salary"])
    page.actions = [Choice("navigate", "Back to office", option: "Office")]
    page.rows = options.map { option in
        let room = option.roomAfter >= 0 ? money(option.roomAfter) : "Short " + money(-option.roomAfter)
        var lines = ["\(option.optionYear) option-year signing room · \(room)",
                     "Current fourth-year guarantee · \(money(option.fourthYearAlreadyGuaranteed))",
                     "Year four becomes fully guaranteed · \(money(option.fourthYearSalary))",
                     "Declining adds no guarantee. The deal ends after \(option.optionYear - 1) unless you extend it."]
        for season in option.seasons {
            let honor = season.proBowl.map { $0 ? "Pro Bowl" : "No Pro Bowl" } ?? "Pro Bowl uncharted"
            lines.append("\(season.year) · \(season.playingTime) · \(honor)")
        }
        var actions: [Choice] = []
        if option.canExercise {
            actions.append(Choice("exerciseFifthYearOption", "Exercise option",
                                  confirm: "Guarantee \(money(option.salary)) for \(option.optionYear)? Both remaining years become fully guaranteed."))
        }
        actions.append(Choice("declineFifthYearOption", "Decline option",
                              confirm: "Decline \(option.name)'s option? His current rookie year remains under contract."))
        return Entry(key: String(option.id), cells: [option.name, "#\(option.draftSlot)", option.tier.rawValue, money(option.salary)],
                     detail: lines.joined(separator: "\n"), actions: actions)
    }
    return page
}

struct AlignmentSection: Encodable {
    let title: String
    let rows: [String]
}

struct PlayerReports: Encodable {
    var development, draft, draftOverview, valuation, contractEvidence, seasonStats, outlook: [String]?
    var careerProtection, profileHeadline: String?
    var includesProfileHeadline: Bool?
    var receivingAlignment: [AlignmentSection]?
    var gameLog, playoffLog: String?

    init(_ g: Career, player: Athlete, observer: Int?) {
        profileHeadline = g.exhibitionWorkIfOnlyGameFilm(for: player)
        careerProtection = g.careerProtectionHeadline(for: player)
        if let viewer = observer ?? g.playerAffiliation(player.id).club, !g.playerAffiliation(player.id).retired {
            outlook = ["Potential · " + g.potentialRead(of: player, observer: viewer).text,
                       "Mentoring · \(g.mentoringRating(of: player, observer: viewer))"]
            if let development = g.developmentOutlook(of: player, observer: viewer) {
                outlook?.append("Development outlook · " + development.text)
            }
            if let rushing = g.quarterbackRushingRating(of: player, observer: viewer) {
                outlook?.append("Rushing · \(rushing.text)")
            }
            outlook?.append("Contract priorities · " + g.contractPriorities(of: player).summary)
            if let morale = g.morale(of: player) { outlook?.append("Morale · " + morale.summary) }
            if let holdout = g.holdoutStatus(of: player.id) { outlook?.append("Holdout · " + holdout.text) }
        }
        let alignment = g.receivingAlignmentFile(for: player.id)
        if !alignment.isEmpty { receivingAlignment = alignment.map { AlignmentSection(title: $0.title, rows: $0.rows) } }
        if g.hasPlayedPlayoffs { playoffLog = "Player playoffs/\(player.id)/career" }
        if profileHeadline == nil, let season = g.latestStatSeason(for: player.id) {
            gameLog = "Player games/\(player.id)/\(season.year)"
            let headline = season.line.headline(at: player.position)
            let splits = g.statClubSplits(for: player.id, year: season.year, at: player.position)
            let period = "\(season.year) regular season" + (splits.isEmpty ? "" : " · \(splits.count)-club total")
            seasonStats = [period + " · " + headline] + splits + season.line.supportingFacts(at: player.position)
            if player.position == .qb, season.line.film != nil, let routes = season.line.downfieldThrowEvidence {
                seasonStats?.append(routes)
            }
        }
        let pick = g.collegeFile(for: player.id)
        if let pick {
            draftOverview = g.draftReportHeadline(for: pick)
            var notes = [g.collegeEntry(for: pick)]
            notes += pick.originalScoutingNotes
            if let observer {
                notes += pick.originalSkillRatings(observer: observer).compactMap { rating in
                    rating.originalEstimate.map { "\(rating.label) · \($0) · \(rating.evidence)" }
                }
            }
            if let usage = g.rookieWorkload(for: pick) { notes.append(usage) }
            draft = notes
        }
        if let season = g.priorSeasons(player.id).last(where: { $0.development != nil }), let review = season.development {
            var notes = ["\(season.year) season review"]
            notes += review.summaryRows(for: season, at: player.position, observer: observer).map { "\($0.label) · \($0.value)" }
            if let filed = pick?.selectionProjection?.summary ?? pick?.filedBoardRole { notes.append(filed) }
            if let takeaway = pick?.selectionProjection?.takeaway { notes.append(takeaway) }
            development = notes
        }
    }
}

func careerFileNotes(_ g: Career, player a: Athlete, observer: Int?, moves: [String]) -> [String] {
    var history = g.awardHistory(for: a.id) + g.medicalHistory(for: a.id) + moves
    if let file = g.collegeFile(for: a.id) {
        if let slot = file.draftSlot, let club = file.teamID, g.clubs.indices.contains(club) {
            history.append("Drafted #\(slot) by \(g.clubs[club].name) out of \(file.school).")
        } else {
            history.append(g.collegeEntry(for: file))
        }
    }
    for entry in g.careerYears(for: a.id).reversed() {
        history.append(g.careerYearLines(entry, at: a.position, observer: observer).joined(separator: "\n"))
    }
    return history
}

private func cornerCoverage(_ line: PlayerLine, year: Int) -> String? {
    guard let film = line.film else { return nil }
    let duties = film.assignments
    var facts: [String] = []
    if let reads = film.coverageReads, var first = film.firstReadRosterWindow {
        if let sample = duties?.coverageReference, sample.reads > 1 {
            first += String(format: " · %.1f expected", sample.expected)
            if reads != sample.reads { first += " on \(sample.reads) comparable reads" }
        }
        facts.append(first)
        let targets = film.timesTargeted ?? 0
        facts.append(targets > 0 ? "First-read targets · \(film.catchesAllowed ?? 0)/\(targets) caught" : "First-read targets · None recorded")
    }
    if let second = duties?.secondCoverage, second.reads > 0 { facts.append(second.defending) }
    if let outlets = duties?.checkdowns, outlets.targets > 0 { facts.append(outlets.summary) }
    guard !facts.isEmpty else { return nil }
    var context: [String] = []
    if let duties, duties.manReads + duties.zoneReads > 0 {
        context.append("First-read assignments · \(duties.manReads) man · \(duties.zoneReads) zone")
    }
    if line.takeaways > 0 { context.append("\(line.takeaways) \(line.takeaways == 1 ? "takeaway" : "takeaways")") }
    if !context.isEmpty { facts.append(context.joined(separator: " · ")) }
    return "\(year) · " + facts.joined(separator: "\n")
}

private func returnDepthPage(_ career: Career, _ club: GameClub, _ duty: ReturnDuty) -> Page {
    let other: ReturnDuty = duty == .kickoff ? .punt : .kickoff
    var page = Page(screen: "Return depth/" + duty.rawValue, title: duty.title,
                    subtitle: "\(duty.rawValue)1 · " + career.returnDepthSelection(duty, for: club.id),
                    columns: ["Returner", "Depth", "Recorded returns"])
    page.actions = [Choice("navigate", other.title, option: "Return depth/" + other.rawValue),
                    Choice("navigate", "Back to roster", option: "Roster")]
    if club.returnerID(for: duty) != nil {
        page.actions.insert(Choice("clearReturner", "Let coach select", option: duty.rawValue), at: 0)
    }
    page.rows = career.returnDepthCandidates(duty, for: club.id).map { candidate in
        let player = candidate.player
        let canSelect = player.weeksOut == 0 && player.id != club.returnerID(for: duty)
        return Entry(key: String(player.id), cells: [career.nameWithOverall(player, observer: club.id), candidate.depth, candidate.evidence],
                     detail: (["\(candidate.depth) · \(candidate.evidence)"] + [candidate.otherReturnEvidence, candidate.workload].compactMap { $0 }).joined(separator: "\n"),
                     actions: canSelect ? [Choice("setReturner", "Set \(duty.rawValue)1", option: duty.rawValue)] : [])
    }
    return page
}

private func playerPage(_ g: Career, _ t: GameClub, _ m: LeagueMarket, market: Bool) -> Page {
    let practice = market ? g.practiceRecruitment(for: t.id) : (available: [], waiting: Set<Int>())
    let practiceIDs = Set(practice.available.map(\.id))
    let players = market ? g.freeAgentsByStaffGrade(for: t.id) :
        Position.allCases.flatMap { t.depth(at: $0) }
    var p = Page(screen: market ? "Free agents" : "Roster", title: market ? "Free agency" : "Depth chart & contracts",
                 subtitle: market ? "Compare the player's evidence and projected role before making an offer." : "Players appear in depth order within each position. Select a player to review film and contract terms.",
                 columns: ["Player", market ? "Pos" : "Depth", "OVR", market ? "Role" : "Age", market ? "Estimate / yr" : "Contract"])
    if market && m.takesOffers { p.actions = [Choice("resolve", "Resolve bidding round")] }
    if !market && m.phase == .retention { p.actions.append(Choice("navigate", "Review expiring contracts", option: "Expiring contracts")) }
    if !market { p.actions.append(Choice("navigate", "Return depth", option: "Return depth/KR")) }
    if !market, g.userClub == t.id {
        // Auto sort (#586): one action for the whole chart, which says what changes before it replaces a manual order.
        let preview = g.depthSortPreview(for: t.id)
        if !preview.changesNothing {
            let starters = g.depthSortLines(preview, club: t.id)
            let summary = "Healthy players go first, best overall on top, at every position. This replaces the order you set by hand. "
                + "\(preview.moved) \(preview.moved == 1 ? "player moves" : "players move")."
            p.actions.append(Choice("sortDepth", "Auto sort depth chart",
                                    confirm: ([summary] + starters).joined(separator: "\n")))
        }
    }
    let supply = market && m.phase == .freeAgency ? g.draft?.remainingSupply ?? [:] : [:]
    let cover = market ? nil : t.emergencyPlacekickDuty
    if let cover {
        p.subtitle = "Emergency kicker · \(g.nameWithUnbrokenOverall(cover.player, observer: g.userClub ?? t.id)) (\(cover.player.position.rawValue)) · \(cover.report)"
        var card = Choice("focus", "View emergency kicker", option: "Roster")
        card.focusKey = String(cover.player.id)
        p.actions.append(card)
    }
    let moves = g.rosterMoves(for: Set(players.map(\.id)))
    for a in players {
        let pos = a.position.rawValue, depth = t.depth(at: a.position)
        let rank = depth.firstIndex(where: { $0.id == a.id }) ?? 0
        let d = m.contracts[a.id]
        let canExtend = !market && g.canExtend(a.id)
        let v = market ? g.scoutedContractValue(of: a, for: t.id) :
            g.evaluation(of: a, for: t.id, extensionMarket: canExtend ? m : nil)
        let line = g.statistics[a.id] ?? m.lastSeason[a.id] ?? PlayerLine()
        var contract = d.map { m.contractLabel(for: a.id, currentTerms: "\($0.years) yr · \(money($0.originalAnnual))/yr") } ?? "Unsigned"
        if m.rights[a.id] == t.id { contract = "Expiring" }
        let role = PlayerRole.preferred(at: a.position, in: t.plan)
        let estimateLabel = canExtend ? "Club extension estimate" : "Club estimate"
        let assignment = "\(role.name)  ·  \(role.assignment)"
        let hasQuarterbackFilm = market && a.position == .qb && (line.attempts > 0 || (m.lastSeason[a.id]?.attempts ?? 0) > 0)
        var detail = hasQuarterbackFilm ? [v.evidence, assignment, v.fit] : [assignment, v.fit, v.evidence]
        let lineYear = g.statistics[a.id] == nil ? g.personnelYear - 1 : g.year
        let cornerFilm = !market && a.position == .cb ? cornerCoverage(line, year: lineYear) : nil
        if let cornerFilm { detail = [cornerFilm, assignment] }
        let defender = market ? nil : DefenderProfile(line, at: a.position)
        if let defender { detail = [defender.detail, assignment].compactMap { $0 } }
        if !market, let fit = g.backfieldAssessment(for: a, observer: t.id) {
            detail = ["Staff view · \(fit)", "Coach assignment · \(role.name)", v.evidence]
        }
        detail.append("\(estimateLabel)  ·  \(money(v.estimate)) per year")
        if [.wr, .te].contains(a.position) {
            let assignment = market ? "Projected assignment" : "Coach assignment"
            detail[0] = "Route preference · \(a.style.routePreference)\n\(assignment) · \(role.name)"
            if let depth = line.receivingDepthSummary { detail.insert("Catches/targets · \(depth)", at: 1) }
        }
        if let cover, cover.player.id == a.id {
            detail.insert("Emergency kicker · \(cover.report)", at: 0)
        } else if let kicking = a.placekickReport { detail.append("Placekicking · \(kicking)") }
        if market { detail.insert(agentView(a, value: v, in: g, observer: t.id), at: 1) }
        if !market {
            if let practice = g.proScoutingReport(for: a, observer: t.id).practiceWithLimitedFilm {
                detail.insert(practice, at: 0)
            }
            detail = g.openingDepthFile(for: a, club: t.id, with: detail)
            if let read = g.resignRead(of: a, club: t.id) { detail.append(resignText(read)) }
            if let holdout = g.holdoutStatus(of: a.id) { detail.insert("Holdout · " + holdout.text, at: 0) }
        }
        if let pool = supply[a.position] { detail.append("Draft alternatives · " + pool.summary) }
        if a.weeksOut > 0 { detail.append("Medical  ·  out \(a.weeksOut) \(a.weeksOut == 1 ? "week" : "weeks")") }
        if !market, let outlook = g.developmentOutlook(of: a, observer: t.id) { detail.append("Development outlook  ·  " + outlook.text) }
        if defender?.showsSpecialSnaps != true, let teams = line.specialTeamsFile(at: a.position, market: market) {
            detail.append(teams)
        }
        if let d, !market && d.years > 0 { detail.append("Current contract  ·  " + offerText(d)) }
        if cornerFilm == nil, defender == nil, var assignments = line.film?.assignments {
            if assignments.coverageReference?.reads == 1 { assignments.coverageReference = nil }
            detail += assignments.summary.filter { !v.evidence.contains($0) }
        }
        if let d = m.extensions[a.id], !market { detail.append("Agreed extension  ·  " + offerText(d)) }
        let bid = m.offers.first { $0.playerID == a.id && $0.clubID == t.id }
        if let bid {
            detail.append("Your offer  ·  " + offerText(bid.deal) + (bid.fallbackAtPosition == true ? "\nFallback at \(pos)." : ""))
            if let id = bid.releasing { detail.append(t.players.first(where: { $0.id == id }).map { "Release \($0.name) if signed." } ?? "Agreed release unavailable.") }
            if let report = bid.filedReport, !report.isEmpty { detail.append((["Report when filed"] + report).joined(separator: "\n")) }
        }
        if a.position == .qb {
            var reads = ["First-read preference · \(a.style.firstReadPreference)", "First read covered · \(a.style.coveredReadPreference)"]
            if line.attempts > 0 {
                reads.append("\(line.completions)/\(line.attempts) for \(line.passYards) yards · \(line.sacksTaken) sacks")
            } else if line.sacksTaken > 0 {
                reads.append("No pass attempts · \(line.sacksTaken) \(line.sacksTaken == 1 ? "sack" : "sacks") taken")
            }
            if let evidence = line.downfieldThrowEvidence { reads.append(evidence) }
            detail.append(reads.joined(separator: "\n"))
        } else if [.wr,.te,.rb].contains(a.position) {
            if let production = g.statistics[a.id]?.skillPositionHeadline(at: a.position) {
                detail.append("\(g.year) · \(production)")
            } else if let prior = m.lastSeason[a.id]?.skillPositionHeadline(at: a.position) {
                let year = m.phase.preparesNextSeason ? g.year : g.year - 1
                detail.append("\(year) · \(prior)")
            }
        } else if defender == nil, let f = line.film {
            if f.passBlocks > 0 { detail.append("\(f.pressuresAllowed) pressures allowed on \(f.passBlocks) charted blocks") }
            if let rushes = f.rushOpportunities, rushes > 0 { detail.append("\(line.pressures) pressures on \(rushes) rushes · \(line.defensiveSacks.formatted()) sacks") }
            if cornerFilm == nil, (f.coverageReads ?? 0) > 1, let firstReads = f.firstReadWindowSummary {
                detail.append("\(firstReads) · \(line.takeaways) \(line.takeaways == 1 ? "takeaway" : "takeaways")")
            }
        }
        var actions: [Choice] = []
        var franchiseTag: String?
        if market {
            if practice.waiting.contains(a.id) { detail.insert("Practice squad · Waiting for active offers", at: 1) }
            if [.season,.freeAgency,.camp].contains(m.phase) {
                var offer = bid.map(Choice.editOffer) ?? Choice.newOffer(v)
                if bid != nil { offer.fixedYears = g.initialRookieTerm(for: a, club: t.id) }
                if bid == nil { offer.releasing = g.agentCounter(for: a.id, extending: false)?.releasing }
                actions.append(offer)
            }
            if practiceIDs.contains(a.id) { actions.append(Choice("practice", "Practice squad · $\(g.practiceSigningCharge)K")) }
            if bid != nil { actions.append(Choice("withdraw", "Withdraw offer")) }
            if [.freeAgency, .camp].contains(m.phase), m.freeAgents.contains(where: { $0.id == a.id }) {
                let remaining = g.closerLooksRemaining(for: t.id)
                for option in g.closerLookOptions(for: a, observer: t.id) where option.answerable && remaining > 0 {
                    actions.append(Choice("closerLook", "Closer look · \(option.summary) · \(remaining) left", option: String(option.id)))
                }
            }
        } else {
            if m.phase == .season && a.weeksOut >= 2 { actions.append(Choice("ir", "Place on injured reserve")) }
            if rank > 0 { actions.append(Choice("raise", "Move up")) }
            if rank + 1 < depth.count { actions.append(Choice("lower", "Move down")) }
            if canExtend {
                actions.append(Choice("extend", "Offer extension", annual: v.estimate))
            }
            if let tag = g.franchiseTagQuote(for: a) {
                franchiseTag = tag.summary
                if tag.roomAfter >= 0 {
                    actions.append(Choice("tag", "Tag for \(money(tag.price))",
                        confirm: "\(a.name) · \(tag.terms)\n\(tag.budget)\n\(FranchiseTagQuote.extensionDeadline)"))
                }
            } else if m.phase == .retention && m.taggedPlayers?[t.id] == a.id {
                franchiseTag = "Franchise tag · \(FranchiseTagQuote.extensionDeadline)"
            }
            if g.tradeWindowOpen && (m.contracts[a.id]?.years ?? 0) > 0 { actions.append(Choice("navigate", "Shop player to the league", option: "Shop/player/\(a.id)")) }
            if [.season,.retention,.freeAgency,.camp].contains(m.phase), let impact = m.releaseImpact(a.id) {
                actions.append(Choice("release", "Release player", confirm: "Release \(a.name)?\n\(impact)"))
            }
        }
        if let c = g.agentCounter(for: a.id, extending: !market) {
            detail.append("Agent counter  ·  \(offerText(c.terms))\n\(c.reason)")
            actions.append(Choice("counter", "Use agent's terms"))
        }
        let grade = g.displayedProGrade(a, observer: t.id, onMarket: market)
        let face = PlayerCardFace(a, career: g.id, affiliation: market ? "Free agent" : t.name,
                                  edition: market ? "\(g.personnelYear) free agency" : "\(g.personnelYear) active roster",
                                  grade: grade.grade, gradeLabel: grade.label, context: market ? money(v.estimate) : contract,
                                  contextLabel: market ? "Club estimate / yr" : "Contract")
        let history = careerFileNotes(g, player: a, observer: t.id, moves: moves[a.id] ?? [])
        var reports = PlayerReports(g, player: a, observer: t.id)
        if cornerFilm != nil || defender != nil { reports.contractEvidence = [v.fit, v.evidence] }
        if let defender { reports.profileHeadline = "\(lineYear) regular season · " + defender.headline }
        if let read = g.receiverValuationRead(for: a, club: t.id, value: v) {
            reports.valuation = read.lines + ["Agent priority · " + v.agentFocus(for: a)]
        }
        if market {
            let scout = g.proScoutingReport(for: a, observer: t.id)
            if let outlook = g.specialistMarketOutlook(for: a) {
                reports.development = (reports.development ?? []) + ["2-year outlook · " + outlook]
            }
            let scouting = "\(v.roleIncludingReturns) · \(scout.film)"
            if let exhibition = scout.exhibitionWork, reports.profileHeadline == exhibition { reports.includesProfileHeadline = true }
            let assignments = g.proAssignmentFacts(for: a)
            // The same trait-level call as the iPhone free-agent card, beside the film it comes from.
            let traits = g.freeAgentTraitCall(for: a, observer: t.id).lines + g.closerLookLines(for: a, observer: t.id)
            let summary = ([scouting] + traits + assignments).joined(separator: "\n")
            if assignments.count > 1, let headline = reports.profileHeadline ?? reports.seasonStats?.first {
                // The profile has less space above the fold than the receiver valuation.
                let profile = (Array(assignments.dropFirst()) + [scouting] + traits + [assignments[0]]).joined(separator: "\n")
                detail.insert(headline, at: 0)
                detail.insert(profile, at: 0)
                reports.includesProfileHeadline = true
            } else { detail.insert(summary, at: 0) }
            reports.valuation?.insert(summary, at: 0)
        }
        p.rows.append(Entry(key: String(a.id), cells: [a.name, market ? pos : "\(pos)\(rank + 1)", grade.grade, market ? v.roleIncludingReturns : String(a.age), market ? money(v.estimate) : contract],
                            detail: detail.joined(separator: "\n\n"), actions: actions, card: face, careerNotes: history,
                            reports: reports, franchiseTag: franchiseTag))
    }
    return p
}

private func staffPage(_ g: Career, _ t: GameClub, _ m: LeagueMarket) -> Page {
    var p = Page(screen: "Staff", title: "Football staff", subtitle: "", columns: ["Name", "Job", "Employer", "Salary"])
    guard let office = g.staffOffice else { return p }
    p.subtitle = "\(money(office.staffs[t.id].reduce(0) { $0 + $1.salary })) in staff salaries  ·  \(money(office.budgets[t.id])) owner budget."
    p.actions = [Choice("navigate", "Available head coaches", option: "Head coach interviews")]
    let former = office.candidates.filter { office.returningRole(for: $0, at: t.id) != nil }
    if former.count == 1, let coach = former.first {
        p.actions.append(Choice("navigate", "Former coordinator", option: "Return to staff/\(coach.id)"))
    } else if former.count > 1 {
        p.actions.append(Choice("navigate", "Former coordinators (\(former.count))", option: "Former coordinators"))
    }
    func entry(_ person: StaffMember, employer: String, route: StaffHireRoute? = nil, action: Choice? = nil) -> Entry {
        let preview = route.flatMap { g.previewStaffHire($0) }
        var detail = [g.staffProfile(for: person, at: t.id), g.recordSummary(for: person)]
        if let preview {
            let title = preview.hire.role == person.role ? "If hired" : "If appointed head coach"
            detail += [title] + preview.summary
        }
        let teaching = person.role == .defense ? "" : "Teaching \(person.teaching) · "
        detail.append("\(teaching)Adaptation \(person.adaptation) · Evaluation \(person.evaluation)")
        let calls = g.recordedDefense(for: person)
        return Entry(key: String(person.id), cells: [person.name, person.role.rawValue, employer, money(person.salary)],
                     detail: detail.joined(separator: "\n"), actions: preview?.canHire == true ? action.map { [$0] } ?? [] : [],
                     additionalStats: calls.isEmpty ? nil : calls)
    }
    for job in g.actingCoordinatorJobs {
        p.rows.append(coordinatorOpeningRow(job, game: g, cells: ["Review \(job.abbreviation) opening", job.role.rawValue, "Your club", ""]))
    }
    let coordinators: [StaffRole] = [.offense, .defense, .special]
    for member in office.staffs[t.id] {
        let promote = Choice("headCoach", "Promote to head coach", option: String(t.id), confirm: "Promote \(member.name) to head coach?")
        let employer = g.actingCoordinatorJobs.contains { $0.interim == member.id } ? "Acting" : "Your club"
        p.rows.append(entry(member, employer: employer, route: coordinators.contains(member.role) ? .promotion(member.id, from: t.id) : nil, action: promote))
    }
    for member in office.candidates {
        var row = entry(member, employer: "Available", route: .available(member.id, as: member.role),
                        action: Choice("hire", "Hire for this job", option: member.role.rawValue, confirm: "Replace your \(member.role.rawValue.lowercased()) with \(member.name)?"))
        if coordinators.contains(member.role) {
            var interview = Choice("focus", "Head-coach interview", option: "Head coach interviews")
            interview.focusKey = String(member.id)
            row.actions.append(interview)
        }
        if let role = office.returningRole(for: member, at: t.id) {
            row.actions.append(Choice("navigate", "Review \(role.rawValue.lowercased()) job", option: "Return to staff/\(member.id)"))
        }
        p.rows.append(row)
    }
    if [.retention,.freeAgency,.draft,.camp].contains(m.phase) {
        for rival in g.clubs where rival.id != t.id {
            for member in office.staffs[rival.id] where coordinators.contains(member.role) {
                p.rows.append(entry(member, employer: rival.name, route: .promotion(member.id, from: rival.id),
                                    action: Choice("headCoach", "Hire as head coach", option: String(rival.id), confirm: "Appoint \(member.name) as head coach?")))
            }
        }
    }
    return p
}

private func availableHeadCoachPage(_ game: Career) -> Page {
    var page = Page(screen: "Head coach interviews", title: "Available head coaches", subtitle: "",
                    columns: ["Candidate", "Background", "Offense", "Head salary"])
    page.actions = [Choice("navigate", "Back to staff", option: "Staff")]
    guard let staff = game.staffOffice, let club = game.userClub else { return page }
    if let head = game.staffMember(.head, club: club) { page.subtitle = "Current head coach · " + head.name }
    for candidate in staff.candidates {
        guard let preview = game.previewStaffHire(.available(candidate.id, as: .head)) else { continue }
        let title = preview.caller.id == candidate.id ? "Calls plays" : "Delegates to OC"
        let action = Choice("hire", "Appoint head coach", option: StaffRole.head.rawValue,
                            confirm: "Appoint \(candidate.name) as head coach for \(money(preview.hire.salary))/yr?")
        page.rows.append(Entry(key: String(candidate.id), cells: [candidate.name, candidate.role.rawValue, title, money(preview.hire.salary)],
                               detail: (preview.summary + [game.recordSummary(for: candidate)]).joined(separator: "\n"),
                               actions: preview.canHire ? [action] : []))
    }
    return page
}

private func tradePage(_ g: Career, _ t: GameClub) -> Page {
    var p = Page(screen: "Trade calls", title: "Trade calls", subtitle: g.tradeWindowOpen ? "Review incoming calls and your club's remaining draft capital." : "The trade window is closed.", columns: ["Desk", "Source", "Package"])
    if let deadline = g.tradeDeadlineNotice { p.subtitle = deadline }
    for player in g.recentTradeArrivals {
        guard let depth = g.tradeDepth(for: player.id) else { continue }
        let move = depth.placement.map { Choice("placeTradeArrival", $0.action, option: $0.key) }
        p.rows.append(Entry(key: String(player.id), cells: ["Acquired", g.nameWithOverall(player, observer: t.id), depth.current],
                            detail: "\(g.nameWithUnbrokenOverall(player, observer: t.id)) · \(depth.current)",
                            actions: [move].compactMap { $0 } + [Choice("navigate", "Open depth chart", option: "Roster")], clubID: t.id))
    }
    if !p.rows.isEmpty, g.market?.phase == .draft {
        p.actions = [Choice("navigate", "Back to draft board", option: "Scouting")]
    }
    func selection(_ pick: PickRight) -> String {
        let round = "\(pick.year) round \(pick.round)"
        return round + (g.knownDraftSlot(pick).map { " · #\($0.slot)" } ?? "")
    }
    func assets(_ assets: TradeAssets, club: Int, slots: [Int: String] = [:]) -> String {
        let names = g.clubs[club].players.filter { assets.players.contains($0.id) }.map { player in
            g.nameWithOverall(player, observer: t.id) + (slots[player.id].map { " (enters at \($0))" } ?? "")
        }
        let picks = g.availablePicks(club).filter { assets.picks.contains($0.id) }.map(g.tradeOfferPickLabel)
        return (names + picks).joined(separator: ", ")
    }
    for call in g.availableTradeCalls {
        let offered = assets(call.offered, club: call.buyer, slots: g.tradeArrivalSlots(call, for: t.id))
        let wanted = assets(call.wanted, club: t.id)
        let opinion = g.tradeValues(call, for: call.buyer).map {
            "\(g.clubs[call.buyer].name) values its offer at \($0.offered.formatted()) and your side at \($0.wanted.formatted())."
        }
        let terms = [call.reason, "Receive  ·  \(offered)", "Send  ·  \(wanted)", opinion].compactMap { $0 }
        let detail = (terms + g.tradeImpact(call, for: t.id)).joined(separator: "\n\n")
        p.rows.append(Entry(key: String(call.id), cells: ["Incoming call", g.clubs[call.buyer].name, offered],
                            detail: detail,
                            actions: [Choice("acceptTrade","Accept trade",confirm:"Send \(wanted) for \(offered)?"), Choice("declineTrade","Decline call")], clubID: call.buyer))
    }
    for pick in g.availablePicks(t.id) {
        p.rows.append(Entry(key: "pick-\(pick.id)", cells: ["Draft pick", g.clubs[pick.original].name, selection(pick)],
                            detail: "\(t.name) owns this selection.",
                            actions: g.tradeWindowOpen ? [Choice("navigate", "Shop this pick to the league", option: "Shop/pick/\(pick.id)")] : [],
                            clubID: pick.original))
    }
    if g.tradeWindowOpen {
        p.actions.append(Choice("navigate", "Find a player", option: "Trade finder"))
        for partner in g.clubs where partner.id != t.id {
            p.rows.append(Entry(key: "club-\(partner.id)", cells: ["Trade partner",partner.name,partner.plan.offense.rawValue],
                                detail: g.offices[partner.id].mandate,
                                actions: [Choice("navigate", "Build trade", option: "Trade/\(partner.id)"),
                                          Choice("navigate", "Open club report", option: "Club/\(partner.id)")], clubID: partner.id))
        }
    }
    return p
}

struct RoleRead: Encodable {
    let name, assignment, confidence: String
    let inventory: String?
    let reps: Int?
    let low, high: Int
    let teamRole: Bool
}

struct ScoutCard: Encodable {
    let name, position, school, round, confidence, collegeNote, depthTitle, depthNote: String
    let production: String?
    let rank: Int?
    let age, snaps, low, high: Int
    let potential: String
    let pinned: Bool
    let boardRole: String?
    let roles: [RoleRead]
    let brief: ProspectScoutingBrief
    let ratings: [ScoutedRating]
    struct Visit: Encodable {
        let method: ScoutMethod
        let roleName: String?
        let source, finding, filedOn: String
        let timing: [FilmFact]?
        let contactEvidence: [String]?
    }
    let visits: [Visit]
}

private func draftTracker(_ game: Career, _ club: GameClub, room: String) -> Page {
    let all = room == "All draft picks"
    let afterTrade = room == "Trade-back selections"
    var page = Page(screen: room, title: afterTrade ? "Pinned players taken" : "Draft tracker", subtitle: "", columns: ["Player", "Pick", "Drafted by", "Our board"])
    page.actions = [Choice("navigate", all ? "Our board" : "All selections", option: all ? "Draft tracker" : "All draft picks"),
                    Choice("navigate", "Back to draft board", option: "Scouting")]
    guard let board = game.draft else { return page }
    if afterTrade { page.actions[0] = Choice("navigate", "Full draft tracker", option: "Draft tracker") }
    let picks = board.remainingPicks(for: club.id)
    page.subtitle = picks.isEmpty ? "Our picks are complete." : "Our remaining picks  ·  " + picks.map { "#\($0.slot)" }.joined(separator: ", ")
    let selections = afterTrade ? board.pinsTakenAfterTrade(for: club.id) : board.selected
    for prospect in selections.reversed() {
        let interest = prospect.draftInterest(for: club.id)
        guard all || interest != nil, let slot = prospect.draftSlot, let owner = prospect.teamID,
              game.clubs.indices.contains(owner) else { continue }
        let athlete = prospect.athlete
        let ratings = prospect.originalSkillRatings(observer: club.id).compactMap { rating in
            rating.originalEstimate.map { "\(rating.label) · \($0)" }
        }
        let detail = (["#\(slot) · \(game.clubs[owner].name)"] + prospect.originalScoutingNotes + ratings).joined(separator: "\n")
        page.rows.append(Entry(key: String(prospect.id), cells: [prospect.marketLine(observer: club.id).text, "#\(slot)",
            game.clubs[owner].name, interest ?? ""], detail: detail,
            card: PlayerCardFace(prospect: prospect, career: game, observer: club.id, draftYear: board.year)))
    }
    if page.rows.isEmpty {
        page.subtitle += all ? "\nNo selections yet." : "\nNo selections from our board yet."
    }
    return page
}

private func undraftedPage(_ game: Career, _ team: GameClub, _ market: LeagueMarket) -> Page {
    var page = Page(screen: "Undrafted rookies", title: "Undrafted rookies", subtitle: "",
                    columns: ["Player", "Pos", "Status", "School"])
    let pool = game.undraftedRookies
    page.subtitle = ["\(pool.filter(\.available).count) free agents · \(pool.count) undrafted", game.campRecruitingNotice]
        .compactMap { $0 }.joined(separator: " · ")
    page.actions = [Choice("navigate", "Draft tracker", option: "Draft tracker")]
    if !market.offers.isEmpty { page.actions.append(Choice("navigate", "Pending offers", option: "Pending offers")) }
    let moves = game.rosterMoves(for: Set(pool.map(\.id)))
    page.rows = pool.map { rookie in
        let prospect = rookie.prospect, player = rookie.player
        let actions: [Choice]
        if rookie.available {
            let bid = market.offers.first { $0.playerID == rookie.id && $0.clubID == team.id }
            let value = game.evaluation(of: player, for: team.id)
            var offer = bid.map(Choice.editOffer) ?? Choice.newOffer(value)
            if bid != nil { offer.fixedYears = game.initialRookieTerm(for: player, club: team.id) }
            if bid == nil { offer.releasing = game.agentCounter(for: player.id, extending: false)?.releasing }
            actions = [offer, Choice("focus", "Open free-agent file", option: "Free agents")]
        } else if rookie.reserveList == "On waivers", rookie.club != team.id { actions = [Choice("navigate", "Review waiver", option: "Waiver/\(rookie.id)")] }
        else if rookie.club == team.id {
            actions = [Choice("focus", "Open player file", option: rookie.reserveList == nil ? "Roster" : "Reserves")]
        } else if let club = rookie.club, rookie.reserveList == nil {
            actions = [Choice("focus", "Open club player file", option: "Club/\(club)")]
        } else { actions = [] }
        let grade = game.displayedProGrade(player, observer: team.id, onMarket: rookie.available)
        let face = PlayerCardFace(player, career: game.id, affiliation: rookie.status, edition: "\(game.personnelYear) undrafted class",
                                  grade: grade.grade, gradeLabel: grade.label,
                                  context: prospect.school, contextLabel: "College")
        let notes = [prospect.pinned ? "Pinned on our board" : nil, prospect.boardRole]
        return Entry(key: String(rookie.id), cells: [game.nameWithOverall(player, observer: team.id), player.position.rawValue, rookie.status, prospect.school],
                     detail: notes.compactMap { $0 }.joined(separator: "\n"), actions: actions, card: face,
                     careerNotes: game.medicalHistory(for: rookie.id) + (moves[rookie.id] ?? []),
                     reports: PlayerReports(game, player: player, observer: team.id))
    }
    return page
}

private func draftPage(_ g: Career, _ t: GameClub, _ m: LeagueMarket) -> Page {
    let office = g.draft
    var p = Page(screen: "Scouting", title: m.phase == .draft ? "Draft board" : "Scouting board",
                 subtitle: "\(office?.visitsLabel ?? "0 scouting visits") available.", columns: ["Rank", "Prospect", "Pos", "Board role grade", "Projection"])
    guard let board = office else { return p }
    if let notice = board.tradedPinNotice(for: t.id) { p.actions.append(Choice("navigate", notice, option: "Trade-back selections")) }
    if !board.order.isEmpty { p.actions.append(Choice("navigate", "Draft tracker", option: "Draft tracker")) }
    let picks = board.remainingPicks(for: t.id)
    let current = picks.first.flatMap { m.phase == .draft && $0.slot == board.cursor + 1 ? $0 : nil }
    if let current {
        if let bid = g.currentClockBid {
            p.actions.append(Choice("navigate", "Offer from \(g.clubs[bid.buyer].name): " + g.draftBidReturn(bid), option: "Draft pick offer"))
        } else {
            p.actions.append(Choice("navigate", "Trade this pick", option: "Draft trade"))
        }
        let next = picks.dropFirst().first.map { "Next club pick #\($0.slot)" } ?? "Final club pick"
        p.subtitle = "On the clock  ·  Round \(current.round), pick \(current.slot) overall  ·  \(next)  ·  \(board.visitsLabel) left.\n" + current.terms
            + (g.latestDraftTradeNote(for: t.id).map { "\n" + $0 } ?? "")
    }
    let pool = board.board.filter { $0.teamID == nil }.sorted { a,b in
        if a.pinned != b.pinned { return a.pinned }
        return (a.publicRank ?? a.id) < (b.publicRank ?? b.id)
    }
    let supply = board.remainingSupply
    let depthNotes = Dictionary(uniqueKeysWithValues: Position.allCases.map { pos in
        (pos, ProspectPositionDepth(position: pos, club: t, market: m, supply: supply[pos] ?? DraftSupply()))
    })
    for prospect in pool {
        let a = prospect.athlete, estimate = prospect.scoutingEstimate(observer: t.id)
        var actions = [Choice("pin", prospect.pinned ? "Unpin prospect" : "Pin prospect")]
        if let current {
            let role = prospect.evaluationRole(in: t.plan)
            let grade = prospect.scoutingEstimate(observer: t.id, role: role)
            actions.insert(Choice("pick", "Draft player", confirm: "Select \(a.name) at #\(current.slot)?\n\(current.terms)\n\(role.name) · \(grade.low)–\(grade.high)"), at: 0)
        }
        let preferred = PlayerRole.preferred(at: a.position, in: t.plan)
        let roles = PlayerRole.options(at: a.position).map { role in
            let fit = prospect.scoutingEstimate(observer: t.id, role: role)
            let tape = prospect.assignment(for: role)
            return RoleRead(name: role.name, assignment: role.assignment, confidence: fit.confidence, inventory: tape?.inventory, reps: tape?.reps,
                            low: fit.low, high: fit.high, teamRole: role.name == preferred.name)
        }
        if board.remainingVisits > 0 {
            for visit in prospect.scoutingAssignments {
                var choice: Choice
                if let role = visit.roleName {
                    choice = Choice("film", "Study \(role.lowercased()) film", option: role)
                } else {
                    choice = Choice(visit.method == .workout ? "workout" : "interview", visit.method.rawValue)
                }
                choice.coverage = visit.coverage
                actions.append(choice)
            }
        }
        let visits = prospect.visits.map { visit in
            ScoutCard.Visit(method: visit.method, roleName: visit.roleName, source: visit.source,
                            finding: visit.displayFinding, filedOn: visit.dateLabel, timing: visit.runTiming?.reads, contactEvidence: visit.contactEvidence)
        }
        let card = ScoutCard(name: a.name, position: a.position.rawValue, school: prospect.school, round: prospect.projectedRound,
                             confidence: estimate.confidence, collegeNote: prospect.collegeNote,
                             depthTitle: depthNotes[a.position]!.title, depthNote: depthNotes[a.position]!.details,
                             production: prospect.collegeProduction,
                             rank: prospect.publicRank, age: a.age, snaps: prospect.collegeSnaps, low: estimate.low, high: estimate.high,
                             potential: g.potentialRead(of: prospect, observer: t.id).text,
                             pinned: prospect.pinned, boardRole: prospect.boardRole, roles: roles,
                             brief: prospect.scoutingBrief(for: prospect.evaluationRole(in: t.plan), observer: t.id),
                             ratings: prospect.displayedSkillRatings(observer: t.id), visits: visits)
        let boardGrade = prospect.scoutingEstimate(observer: t.id, role: prospect.evaluationRole(in: t.plan))
        p.rows.append(Entry(key: String(a.id), cells: [prospect.publicRank.map(String.init) ?? "NR", a.name, a.position.rawValue,
                                                       "\(boardGrade.low)–\(boardGrade.high)", prospect.projectedRound],
                            detail: prospect.collegeNote, actions: actions, scouting: card,
                            card: PlayerCardFace(prospect: prospect, career: g, observer: t.id, draftYear: board.year)))
    }
    return p
}

private func waiverClaimPage(_ game: Career, _ club: GameClub, _ ledger: LeagueMarket, room: String) -> Page {
    var page = Page(screen: room, title: "Waiver claim", subtitle: "This waiver has settled.")
    let fromReport = room.hasPrefix("Waiver report/")
    page.actions = [Choice("navigate", fromReport ? "Back to report" : "Back to reserve lists", option: fromReport ? "Waiver wire report" : "Reserves")]
    guard let id = room.split(separator: "/").last.flatMap({ Int($0) }),
          let w = ledger.reserves?.waivers.first(where: { $0.id == id }), w.formerClub != club.id else { return page }
    let filed = w.claims.contains(club.id)
    let saved = w.releasing(for: club.id)
    let options = game.releaseOptions(for: w.athlete, club: club.id)
    let priority = (game.waiverPriority.firstIndex(of: club.id) ?? 0) + 1
    page.title = "Claim \(game.nameWithOverall(w.athlete, observer: club.id))"
    page.subtitle = "Priority \(priority) of \(game.clubs.count)   ·   \(money(w.remainingGuarantee)) inherited guarantee"
    page.columns = ["Release if awarded", "Guaranteed", "Depth after"]
    if filed {
        let name = saved.flatMap { id in club.players.first { $0.id == id } }.map { game.nameWithOverall($0, observer: club.id) }
        page.subtitle += "   ·   " + (name.map { "Filed · Release \($0) on award" } ?? (saved == nil ? "Filed · Open spot" : "Filed · Release unavailable"))
        page.actions.append(Choice("withdrawClaim", "Withdraw claim"))
    }
    var moves: [ReleaseOption?] = [nil] + options.map(Optional.some)
    if filed, let saved, let index = moves.firstIndex(where: { $0?.id == saved }) {
        let selected = moves.remove(at: index)
        moves.insert(selected, at: 0)
    }
    for move in moves {
        let room = try? game.waiverRoom(w, for: club.id, releasing: move?.id)
        let label = move?.label ?? "Use an open spot"
        var lines = (0..<max(w.salaries.count, room?.count ?? 0)).map { i in
            let extensionYear = i >= w.contract.years && i < w.salaries.count ? " · Extension" : ""
            let salary = w.salaries.indices.contains(i) ? w.salaries[i] : 0
            return "\(game.personnelYear + i)\(extensionYear)   \(money(salary))" + (room.map { "   ·   \(money($0[i])) cap room" } ?? "")
        }
        if ledger.phase.preparesNextSeason { lines.append("Cap room includes reserves for open jobs and draft picks.") }
        if room == nil { lines.append("Choose a corresponding release to make room.") }
        else if room?.contains(where: { $0 < 0 }) == true { lines.append("Insufficient room for the award.") }
        else { lines.append("Release takes effect only on award. Claims settle in wire order.") }
        let action = Choice("claim", filed ? "Update claim" : "File claim", option: move.map { String($0.id) } ?? "open")
        page.rows.append(Entry(key: move.map { String($0.id) } ?? "open",
            cells: [label, money(move?.charges.reduce(0, +) ?? 0), move.map { "\($0.healthyAfter) \($0.player.position.rawValue)" } ?? "None"],
            detail: lines.joined(separator: "\n"), actions: room?.allSatisfy { $0 >= 0 } == true ? [action] : []))
    }
    return page
}

private func weeklyWaiverPage(_ game: Career, _ club: GameClub) -> Page {
    let report = game.weeklyWaiverReport
    var page = Page(screen: "Waiver wire report", title: "Waiver wire report",
                    subtitle: "\(report.available.count) available   ·   \(report.claimed.count) claimed   ·   \(report.cleared.count) cleared",
                    columns: ["Player", "Status", "Club", "Period"])
    page.actions = [Choice("navigate", "Back to office", option: "Office")]
    for w in report.available {
        let filed = w.claims.contains(club.id)
        let actions = w.formerClub == club.id ? [] : [Choice("navigate", filed ? "Review filed claim" : "Review claim", option: "Waiver report/\(w.id)")]
        page.rows.append(Entry(key: "wire-\(w.id)", cells: [game.marketLine(for: w.athlete, observer: club.id).text, filed ? "Claim filed" : "Available",
            game.clubs[w.formerClub].name, "This week"], detail: "Current salary · \(money(w.contract.current))", actions: actions))
    }
    let people = game.currentPersonnel()
    for (status, rows) in [("Claimed", report.claimed), ("Cleared waivers", report.cleared)] {
        for row in rows {
            let player = row.playerID.flatMap { people[$0]?.player }
            let name = player.map { game.marketLine(for: $0, observer: club.id).text } ?? row.name
            page.rows.append(Entry(key: "result-\(row.id)", cells: [name, status, row.clubs, row.period],
                                   detail: [status, row.clubs, row.period].filter { !$0.isEmpty }.joined(separator: " · ")))
        }
    }
    return page
}

/// Training camp results (#267). Own players show true overall; other clubs' stories show the staff read.
func campReportPage(_ g: Career, _ t: GameClub) -> Page {
    var p = Page(screen: "Camp report", title: "Camp report", subtitle: "The camp report appears when training camp opens after the draft.",
                 columns: ["Player", "Pos", "OVR", "Change", "Reason"])
    p.actions = [Choice("navigate", "Back to office", option: "Office"), Choice("navigate", "Review proposed 53", option: "Cutdown")]
    guard let report = g.campReport, report.club == t.id else { return p }
    p.subtitle = "\(report.movers(atLeast: 3).count) of \(report.players.count) players moved 3 or more points in camp."
    func row(_ change: CampChange, staffRead: Bool) -> Entry {
        let delta = change.change > 0 ? "+\(change.change)" : "\(change.change)"
        let source = staffRead ? "Staff read" : "Our camp"
        return Entry(key: "\(staffRead ? "league" : "own")-\(change.playerID)",
                     cells: [change.name, change.position.rawValue, "\(change.after)", delta, change.reason],
                     detail: "\(source) · \(change.before) to \(change.after)\n\(change.reason)")
    }
    p.rows = report.players.filter { $0.change != 0 }.map { row($0, staffRead: false) }
        + report.aroundTheLeague.map { row($0, staffRead: true) }
    return p
}

/// In-season development (#268): own players' changes in true overall at the latest checkpoint.
func developmentUpdatePage(_ g: Career, _ t: GameClub) -> Page {
    var p = Page(screen: "Development update", title: "Development update",
                 subtitle: "Development updates arrive after Weeks 4, 8, 12 and 16.", columns: ["Player", "Pos", "OVR", "Change", "Reason"])
    p.actions = [Choice("navigate", "Back to office", option: "Office")]
    guard let update = g.developmentUpdate, update.club == t.id else { return p }
    p.subtitle = "After \(Career.weekName(update.week)) · small changes from snaps, coaching and mentors"
    p.rows = update.players.map { change in
        let delta = change.change > 0 ? "+\(change.change)" : "\(change.change)"
        return Entry(key: String(change.playerID), cells: [change.name, change.position.rawValue, "\(change.after)", delta, change.reason],
                     detail: "\(change.before) to \(change.after)\n\(change.reason)")
    }
    return p
}
