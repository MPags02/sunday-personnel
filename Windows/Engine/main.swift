import Foundation
import WinSDK

// The desktop client sends one command at a time. Commit to disk before acknowledging a move.
struct Request: Decodable {
    let action: String
    var screen: String?
    var key: String?
    var option: String?
    var annual: Int?
    var years: Int?
    var guaranteed: Int?
    var fallback: Bool?
    var releasing: Int?
    var rationale, openQuestion: String?
    var seed: UInt64?
    var playerID: Int { Int(key ?? "") ?? -1 }
    func deal() throws -> Deal {
        guard let annual, let years, let guaranteed, let shape = SalaryShape(rawValue: option ?? "") else { throw DealError.invalidTerms }
        return try Deal(annual: annual, years: years, guaranteed: guaranteed, shape: shape)
    }
}

struct Choice: Encodable {
    let code, title: String
    var coverage: [String]?
    var option: String?
    var focusKey: String?
    var confirm: String?
    var annual: Int?
    var years, guaranteed: Int?
    var fixedYears: Int?
    var structure: String?
    var fallback: Bool?
    var releasing: Int?
    init(_ code: String, _ title: String, option: String? = nil, confirm: String? = nil, annual: Int? = nil) {
        self.code = code
        self.title = title
        self.option = option
        self.confirm = confirm
        self.annual = annual
    }

    static func newOffer(_ value: Valuation) -> Choice {
        var choice = Choice("offer", "Make offer", annual: value.estimate)
        choice.years = value.undraftedOffer?.years
        choice.guaranteed = value.undraftedOffer?.guaranteed
        choice.fixedYears = value.undraftedOffer?.years
        return choice
    }

    static func editOffer(_ offer: MarketOffer) -> Choice {
        var choice = Choice("offer", "Edit offer", annual: offer.deal.originalAnnual)
        choice.years = offer.deal.years
        choice.guaranteed = offer.deal.guaranteed
        choice.structure = offer.deal.shape.rawValue
        choice.fallback = offer.fallbackAtPosition == true
        choice.releasing = offer.releasing
        return choice
    }
}

struct Entry: Encodable {
    let key: String
    let cells: [String]
    let detail: String
    var actions: [Choice] = []
    var scouting: ScoutCard?
    var card: PlayerCardFace?
    var careerNotes: [String]?
    var reports: PlayerReports?
    var clubID: Int?
    var snapChart: [String]?
    var additionalStats: [String]?
    var franchiseTag: String?
}

struct Page: Encodable {
    var screen: String
    var title: String
    var subtitle: String
    var columns: [String] = []
    var rows: [Entry] = []
    var actions: [Choice] = []
    var navigation: [String] = []
    var context = ""
    var notice: String?
    var careerID: String?
    var year: Int?
    var phase: String?
    var identity: ClubIdentity?
    var visiting: ClubIdentity?
    var comparisonCards: [PlayerCardFace]?
    var offerCheck: OfferCheck?
}

struct DesktopError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

let base = ProcessInfo.processInfo.environment["SUNDAY_PERSONNEL_SAVES"] ??
    URL(fileURLWithPath: ProcessInfo.processInfo.environment["LOCALAPPDATA"] ?? NSHomeDirectory())
    .appendingPathComponent("Sunday Personnel").appendingPathComponent("Careers").path
let disk = CareerDisk(directory: URL(fileURLWithPath: base, isDirectory: true))
var current: Career?
var pendingImport: CareerDisk.Import?
var tradeBuilder: DesktopTradeBuilder?

// Keep ownership with the writer even if Windows terminates the desktop during a fast-forward.
let lease: HANDLE? = {
    let session = disk.directory.appendingPathComponent(".session", isDirectory: true)
    do { try FileManager.default.createDirectory(at: session, withIntermediateDirectories: true) }
    catch { return nil }
    let path = (session.appendingPathComponent("engine.lock").path as NSString).fileSystemRepresentation
    let wide = Array(String(cString: path).utf16) + [0]
    let handle = wide.withUnsafeBufferPointer {
        CreateFileW($0.baseAddress, DWORD(GENERIC_WRITE), DWORD(FILE_SHARE_READ), nil,
                    DWORD(OPEN_ALWAYS), DWORD(FILE_ATTRIBUTE_NORMAL), nil)
    }
    return handle == INVALID_HANDLE_VALUE ? nil : handle
}()

func shelf() throws -> Page {
    var p = Page(screen: "Careers", title: "Sunday Personnel", subtitle: "Choose a career or take a new front-office job.", columns: ["Saved career"])
    p.actions = [Choice("new", "New career"), Choice("import", "Import career")]
    p.rows = try disk.ids().map { id in
        let label = (try? disk.label(for: id)) ?? "Unreadable career"
        let open = label.hasSuffix(" · Retired") ? "Open career archive" : "Resume career"
        return Entry(key: id.uuidString, cells: [label], detail: "",
                     actions: [Choice("load", open), Choice("export", "Export career")])
    }
    return p
}

func respond(_ r: Request) throws -> Page {
    guard lease != nil else { throw DesktopError("The career folder is busy or unavailable. Reopen the game after the other session finishes saving.") }
    if r.action != "installImport" { pendingImport = nil }
    if r.action == "shelf" { current = nil; tradeBuilder = nil; return try shelf() }
    if r.action == "export" {
        guard let id = UUID(uuidString: r.key ?? ""), let path = r.option else { throw DesktopError("Choose a career and a destination.") }
        let target = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        let library = disk.directory.standardizedFileURL.resolvingSymlinksInPath().pathComponents.map { $0.lowercased() }
        guard target.pathExtension.lowercased() == "career",
              !target.pathComponents.map({ $0.lowercased() }).starts(with: library) else {
            throw DesktopError("Choose a .career file outside the game's save folder.")
        }
        let saved = try disk.export(id)
        try saved.data.write(to: target, options: .atomic)
        var page = try shelf()
        if saved.fromBackup { page.notice = "Exported the previous save. \(saved.title)." }
        return page
    }
    if r.action == "import" {
        guard let path = r.option else { throw DesktopError("Choose a career file.") }
        let incoming = try disk.previewImport(Data(contentsOf: URL(fileURLWithPath: path)))
        pendingImport = incoming
        var page = Page(screen: "Import career", title: incoming.prompt,
                        subtitle: incoming.matchesLocal ? "This file matches your local save." : incoming.replacesLocal ? "The incoming file and local save belong to the same GM." : "Open this save on this PC.",
                        columns: ["Copy", "Club and checkpoint"])
        page.rows = [Entry(key: "incoming", cells: [incoming.matchesLocal ? "Saved career" : "Incoming", incoming.title], detail: "")]
        if incoming.replacesLocal, let existing = incoming.existingTitle {
            page.rows.append(Entry(key: "local", cells: ["On this PC", existing], detail: ""))
        }
        page.actions = [Choice("installImport", incoming.action), Choice("shelf", "Cancel")]
        return page
    }
    if r.action == "installImport" {
        guard let incoming = pendingImport else { throw DesktopError("Choose the career file again.") }
        let game = try disk.install(incoming, replacing: incoming.replacesLocal)
        pendingImport = nil
        current = game
        tradeBuilder = nil
        return desktopPage(game, "Office")
    }
    if r.action == "new" {
        let game = try Career.firstAppointment(seed: r.seed ?? UInt64.random(in: 0...UInt64.max))
        try disk.save(game)
        current = game
        return desktopPage(game, "Office")
    }
    var notice: String?
    if r.action == "load" {
        guard let id = UUID(uuidString: r.key ?? "") else { throw DesktopError("Choose a saved career.") }
        let opened = try disk.resume(id)
        current = opened.career
        notice = opened.notice
    }
    guard var game = current else { throw DesktopError("Open a career first.") }
    var destination = r.screen ?? "Office"
    if game.staffOffice?.retired == true {
        guard r.action == "view" || r.action == "load" else { throw DesktopError("This GM has retired. The career archive is read-only.") }
        var page = desktopPage(game, destination)
        page.notice = notice
        return page
    }
    let id = r.playerID
    if r.action == "projectPasser" {
        guard let club = game.userClub, let office = game.draft,
              let file = office.board.first(where: { $0.id == id && $0.athlete.position == .qb }) else {
            throw DesktopError("Choose a quarterback from the draft board.")
        }
        let room = game.passingEnvironment(for: club)
        var page = Page(screen: "Passing outlook", title: "\(file.athlete.name) in our offense",
                        subtitle: room.notes.joined(separator: "\n"))
        guard let first = room.projection(for: file) else { return page }
        var cards = [PlayerCardFace(prospect: file, career: game, observer: club, draftYear: office.year)]
        let second: PassingProjection?
        if let key = r.option {
            guard let rival = office.board.first(where: { String($0.id) == key && $0.athlete.position == .qb && $0.id != id }) else {
                throw DesktopError("Choose a second quarterback to compare.")
            }
            second = room.projection(for: rival)
            cards.append(PlayerCardFace(prospect: rival, career: game, observer: club, draftYear: office.year))
        } else {
            second = room.startingProjection()
            if let starter = game.clubs[club].depth(at: .qb).first(where: { $0.weeksOut == 0 }) {
                let grade = game.displayedProGrade(starter, observer: club)
                cards.append(PlayerCardFace(starter, career: game.id, affiliation: game.clubs[club].name,
                                            edition: "Starting quarterback", grade: grade.grade,
                                            gradeLabel: grade.label, context: "QB1", contextLabel: "Depth"))
            }
        }
        page.comparisonCards = cards
        let passers = [first, second].compactMap { $0 }
        page.columns = ["Measure"] + passers.map(\.name)
        page.rows = PassingProjection.measures.enumerated().map { index, measure in
            Entry(key: String(index), cells: [measure] + passers.map { $0.readings[index] }, detail: "")
        }
        page.subtitle = "\(room.callCount) practice calls against \(room.opponents.count) division opponents"
        if let second { page.subtitle += "\n" + first.comparison(with: second) }
        let notes = passers.map { "\($0.name) · \($0.scouting)" }
        page.context = (room.notes + notes + [PassingEnvironment.method]).joined(separator: "\n\n")
        return page
    }
    if r.action == "releaseOptions" {
        guard let club = game.userClub, let ledger = game.market, let player = ledger.freeAgents.first(where: { $0.id == id }) else { throw DealError.notEligible }
        let full = game.clubs[club].players.count >= (ledger.phase == .season ? 53 : 90)
        var page = Page(screen: "Roster spot", title: player.name, subtitle: full ? "Your roster is full. Choose who gives up his spot if the player signs." : "The player you choose stays on your roster until this offer wins.")
        let base = game.scoutedContractValue(of: player, for: club)
        let rosterNote = full ? page.subtitle + "\n\n" : ""
        page.rows = [Entry(key: "", cells: ["Keep current roster"], detail: rosterNote + agentView(player, value: base, in: game, observer: club))]
        let support: Set<Position> = base.receiving == nil ? [] : [.qb, .ot, .og, .c]
        for option in game.releaseOptions(for: player, club: club) {
            let changesJob = option.player.position == player.position || support.contains(option.player.position)
            let value = changesJob ? game.scoutedContractValue(of: player, for: club, releasing: option.id) : base
            page.rows.append(Entry(key: String(option.id), cells: [option.label], detail: option.summary + "\n\n" + agentView(player, value: value, in: game, observer: club)))
        }
        return page
    }
    if r.action == "previewTerms" {
        return try contractPreview(game, playerID: id, extending: destination == "Roster", deal: r.deal(), releasing: r.releasing)
    }
    if r.action == "tradeTarget" { destination = "Trade/" + (r.option ?? "") }
    if r.action == "tradeCurrentPick" { destination = "Trade/" + (r.key ?? "") }
    if r.action == "view", destination.hasPrefix("Draft trade pins/") {
        guard let buyer = game.userClub, let seller = Int(destination.dropFirst("Draft trade pins/".count)),
              let builder = tradeBuilder, builder.matches(game, buyer: buyer, seller: seller) else { return desktopPage(game, "Scouting") }
        return builder.pinnedProspects(in: game)
    }
    if r.action == "tradeOffer" {
        // An offer from the finder opens in the trade builder exactly as the club would sign it.
        guard let buyer = game.userClub, let seller = Int(r.key ?? ""), let request = DesktopShopRequest(destination, in: game),
              let offer = game.tradeOffers(for: request.assets, wanting: request.position).offers.first(where: { $0.club == seller })
        else { throw TradeError.refused }
        var builder = DesktopTradeBuilder(game: game, buyer: buyer, seller: seller)
        builder.proposal.offered = offer.proposal.offered
        builder.proposal.wanted = offer.proposal.wanted
        tradeBuilder = builder
        return builder.page(in: game)
    }
    if destination.hasPrefix("Trade/") {
        guard let buyer = game.userClub, let seller = Int(destination.dropFirst(6)), game.clubs.indices.contains(seller),
              buyer != seller, game.tradeWindowOpen else { throw TradeError.deadline }
        var builder = tradeBuilder.flatMap { $0.matches(game, buyer: buyer, seller: seller) ? $0 : nil }
            ?? DesktopTradeBuilder(game: game, buyer: buyer, seller: seller)
        switch r.action {
        case "view": break
        case "tradeCurrentPick":
            guard game.market?.phase == .draft, let pick = game.draft?.onClock,
                  pick.owner == buyer, String(pick.id) == r.option else { throw TradeError.ownership }
            builder = DesktopTradeBuilder(game: game, buyer: buyer, seller: seller)
            builder.fromDraftBoard = true
            try builder.choose("\(buyer)/pick/\(pick.id)", included: true, game: game)
        case "tradeTarget": try builder.choose("\(seller)/player/\(id)", included: true, game: game)
        case "addTradeAsset", "removeTradeAsset": try builder.choose(r.key ?? "", included: r.action == "addTradeAsset", game: game)
        case "tradeCounter":
            guard let counter = game.counteroffer(to: builder.proposal) else { throw TradeError.refused }
            builder.proposal = counter
        case "tradeAsk":
            let answer = game.tradeCounter(to: builder.proposal)
            guard let deal = answer.proposal else { throw DesktopError(answer.note) }
            builder.proposal.offered = deal.offered
            builder.proposal.wanted = deal.wanted
            tradeBuilder = builder
            var page = builder.page(in: game)
            page.notice = answer.note
            return page
        case "completeProposal":
            try game.submitTrade(builder.proposal)
            try disk.save(game)
            current = game
            tradeBuilder = nil
            if !game.recentTradeArrivals.isEmpty { return desktopPage(game, "Trade calls") }
            if builder.phase == .draft { return desktopPage(game, game.market?.phase == .camp ? "Office" : "Scouting") }
            return desktopPage(game, "Club/\(seller)")
        default: throw DesktopError("Unknown trade action.")
        }
        tradeBuilder = builder
        return builder.page(in: game)
    }
    if r.action != "view" { tradeBuilder = nil }
    switch r.action {
    case "retire":
        guard game.userClub != nil, game.staffOffice?.retired == false else { throw DesktopError("Take a GM job before retiring.") }
        game.retireGM()
        destination = "GM career"
    case "view", "load": break
    case "job":
        try game.acceptJob(r.option.flatMap(Int.init) ?? id)
        destination = "Office"
    case "week": try game.advanceWeek()
    case "advanceCalendar":
        guard !game.seasonEnded, let destinationWeek = Int(r.option ?? ""), (game.week + 1...23).contains(destinationWeek) else { throw CareerError.seasonFinished }
        try game.advance(to: destinationWeek) { completedWeek in
            try disk.save(completedWeek)
            current = completedWeek
        }
        destination = "Office"
    case "calendarPreference":
        var prefs = game.advancePreferences ?? AdvancePreferences()
        switch r.key {
        case "injury": prefs.starterInjury.toggle()
        case "trade": prefs.tradeCalls.toggle()
        case "scouting": prefs.scoutingUpdates.toggle()
        default: throw DesktopError("Choose a calendar preference.")
        }
        game.advancePreferences = prefs
    case "seasonEnd":
        // Each completed week survives an interrupted fast-forward.
        while !game.seasonEnded {
            try game.advanceWeek()
            try disk.save(game)
            current = game
        }
    case "retention": try game.openRetention()
    case "exerciseFifthYearOption", "declineFifthYearOption":
        try game.decideFifthYearOption(for: id, exercise: r.action == "exerciseFifthYearOption")
        destination = "Fifth-year options"
    case "freeAgency": try game.openFreeAgency()
    case "resolve":
        try game.resolveMarketRound()
        if destination == "Pending offers" {
            destination = game.market?.phase == .freeAgency ? "Bidding results" : game.latestOfferAnswers.isEmpty ? "Free agents" : "Offer answers"
        }
    case "placeSigning": try game.placeSigning(id, placementKey: r.option ?? "")
    case "placeTradeArrival": try game.placeTradeArrival(id, placementKey: r.option ?? "")
    case "draft": try game.beginDraft(); destination = "Scouting"
    case "acceptDraftClockBid":
        try game.acceptDraftClockBid(r.option ?? "")
        destination = game.market?.phase == .camp ? "Office" : "Scouting"
    case "declineDraftClockBid":
        try game.declineDraftClockBid(r.option ?? "")
        destination = "Scouting"
    case "pick":
        try game.chooseProspect(id, rationale: r.rationale, openQuestion: r.openQuestion)
        if game.market?.phase == .camp { destination = "Office" }
    case "pin": game.pinProspect(id)
    case "boardRole": try game.setBoardRole(r.option, for: id)
    case "film": try game.scout(id, method: .film, roleName: r.option)
    case "workout": try game.scout(id, method: .workout)
    case "interview": try game.scout(id, method: .interview)
    case "preseason": try game.playPreseason()
    case "restStarters": try game.setPreseasonRest(game.restPreseasonStarters != true)
    case "finishPreseason":
        try game.finishPreseason()
        destination = "Cutdown"
    case "protect", "unprotect": try game.setCampProtection(id, keep: r.action == "protect")
    case "camp":
        guard let club = game.userClub else { throw CareerError.chooseJob }
        try game.completeCampRoster(for: club)
        destination = "Office"
    case "next": try game.startNextSeason()
    case "setReturner", "clearReturner":
        guard let club = game.userClub, let duty = ReturnDuty(rawValue: r.option ?? "") else { throw DealError.notEligible }
        try game.setReturner(r.action == "clearReturner" ? nil : id, for: duty, club: club)
        destination = "Return depth/" + duty.rawValue
    case "raise", "lower":
        guard let club = game.userClub, let player = game.clubs[club].players.first(where: { $0.id == id }),
              let index = game.clubs[club].depth(at: player.position).firstIndex(where: { $0.id == id }) else { throw DealError.notEligible }
        game.moveOnDepthChart(id, to: index + (r.action == "raise" ? -1 : 1), for: club)
    case "sortDepth":
        guard let club = game.userClub else { throw CareerError.chooseJob }
        game.autoSortDepthChart(for: club)
    case "shopPlayer":
        try game.shop(id)
        destination = "Trade calls"
    case "release": try game.release(id)
    case "tag": try game.useTag(on: id)
    case "extend": try game.negotiateExtension(id, deal: r.deal())
    case "offer": try game.makeOffer(to: id, deal: r.deal(), fallback: r.fallback == true, releasing: r.releasing)
    case "prioritize": game.prioritizeOffer(to: id)
    case "withdraw": game.withdrawOffer(to: id)
    case "closerLook": try game.requestCloserLook(playerID: id, skill: r.option.flatMap(Int.init) ?? -1)
    case "practice": try game.signPracticePlayer(id)
    case "releasePractice": try game.releasePracticePlayer(id)
    case "ir": try game.placeOnIR(id)
    case "activate":
        try game.activateReserve(r.option.flatMap(Int.init) ?? id)
        if destination.hasPrefix("IR return/") { destination = "Reserves" }
    case "returnFromIR":
        guard let returning = r.option.flatMap(Int.init) else { throw DealError.notEligible }
        try game.activateReserve(returning, releasing: id)
        destination = "Roster"
    case "claim", "withdrawClaim":
        let fromReport = destination.hasPrefix("Waiver report/")
        let review = fromReport || destination.hasPrefix("Waiver/")
        let waiverID = review ? destination.split(separator: "/").last.flatMap { Int($0) } : nil
        if r.action == "claim" { try game.claim(waiverID ?? id, releasing: r.releasing ?? r.option.flatMap(Int.init)) }
        else { try game.withdrawClaim(waiverID ?? id) }
        destination = fromReport ? "Waiver wire report" : "Reserves"
    case "hire":
        guard let role = StaffRole(rawValue: r.option ?? "") else { throw StaffError.unavailable }
        try game.hire(id, for: role)
        if destination == "Head coach interviews" || destination == "Former coordinators" || destination.hasPrefix("Return to staff/") {
            destination = "Staff"
        }
    case "headCoach":
        guard let source = Int(r.option ?? ""), game.clubs.indices.contains(source) else { throw StaffError.unavailable }
        try game.appointHeadCoach(id, from: source)
    case "chooseCoordinator":
        guard let interim = r.option.flatMap(Int.init), destination == "Coordinator opening/\(interim)",
              let job = game.actingCoordinatorJobs.first(where: { $0.interim == interim }) else { throw StaffError.unavailable }
        let route: StaffHireRoute = id == interim ? .confirmActing(interim, as: job.role) : .available(id, as: job.role)
        try game.fillStaffJob(route)
        destination = "Staff"
    case "acceptTrade", "declineTrade":
        guard let call = game.tradeInbox?.first(where: { String($0.id) == r.key && $0.seller == game.userClub }) else { throw TradeError.ownership }
        if r.action == "acceptTrade" { try game.submitTrade(call) }
        else { game.tradeInbox?.removeAll { $0.id == call.id } }
    case "counter":
        let extending = destination == "Roster"
        guard let c = game.agentCounter(for: id, extending: extending) else { throw DealError.expired }
        if extending { try game.negotiateExtension(id, deal: c.terms) }
        else { try game.makeOffer(to: id, deal: c.terms, releasing: c.releasing) }
    default: throw DesktopError("Unknown desktop action.")
    }
    if !["view", "load", "seasonEnd", "advanceCalendar"].contains(r.action) {
        try disk.save(game)
        current = game
    }
    var page = desktopPage(game, destination)
    if r.action == "shopPlayer", let club = game.userClub, let player = game.clubs[club].players.first(where: { $0.id == id }) {
        let count = game.availableTradeCalls.filter { $0.wanted.players.contains(id) }.count
        let named = game.inlineNameWithOverall(player, observer: club)
        page.subtitle = count == 0 ? "No offers for \(named)." : "\(count) \(count == 1 ? "offer" : "offers") for \(named)."
    }
    page.notice = notice
    return page
}

while let line = readLine() {
    var reply: Data
    do {
        let request = try JSONDecoder().decode(Request.self, from: Data(line.utf8))
        reply = try JSONEncoder().encode(respond(request))
    } catch {
        reply = (try? JSONEncoder().encode(["error": error.localizedDescription])) ?? Data(#"{"error":"Could not complete the action."}"#.utf8)
    }
    reply.append(10)
    FileHandle.standardOutput.write(reply)
}
