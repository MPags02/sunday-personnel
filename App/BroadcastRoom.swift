import SwiftUI
import UIKit

/// Watching a played game snap by snap (#479): a scorebug, the field with the current drive, the last play
/// with the players' portraits and game lines, and the reports. Coaches called every play; this only reveals them.
struct BroadcastRoom: View {
    let game: GameRecord
    let career: Career
    @Environment(\.dismiss) private var dismiss
    @State private var cursor = 0
    @State private var report = Report.plays
    @State private var box: BoxScoreSelection
    @State private var boxScore: BroadcastBoxScore
    @State private var filmNames: ((Int) -> String)?
    @State private var cast: [Int: (player: Athlete, club: Int)] = [:]
    @State private var playing = false
    @State private var speed = 1

    private enum Report: String, CaseIterable {
        case plays = "Plays", team = "Team", leaders = "Leaders", box = "Box score"
    }

    private struct Playback: Equatable { let playing: Bool; let speed: Int }

    init(game: GameRecord, career: Career) {
        self.game = game
        self.career = career
        _box = State(initialValue: BoxScoreSelection(game: game, career: career))
        _boxScore = State(initialValue: BroadcastBoxScore(game: game))
    }

    private var visible: ArraySlice<PlayEvent> { game.events.prefix(cursor) }
    private var finished: Bool { cursor >= game.events.count }

    private func points(_ club: Int) -> Int {
        visible.reduce(0) { $0 + $1.points(for: club) }
    }

    private func advance(to count: Int) {
        let target = min(max(count, cursor), game.events.count)
        if filmNames == nil {
            filmNames = career.filmNameLookup()
            cast = career.currentPersonnel()
        }
        boxScore.reveal(through: target)
        cursor = target
        if target >= game.events.count { playing = false }
    }

    private func step(to count: Int) {
        withAnimation(.easeInOut(duration: 0.45)) { advance(to: count) }
    }

    /// The plays of the possession on the field, oldest first. A kickoff or a change of possession starts a new
    /// one. A finished drive stays drawn until the next snap is revealed, so a score sits over the drive that made it.
    private var drive: [PlayEvent] {
        guard let last = visible.last else { return [] }
        var plays: [PlayEvent] = []
        for play in visible.reversed() {
            guard play.offenseID == last.offenseID, play.kind != .kickoff else { break }
            plays.append(play)
        }
        return plays.reversed()
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Scorebug(away: career.clubs[game.awayID].name, home: career.clubs[game.homeID].name,
                             awayID: game.awayID, homeID: game.homeID,
                             awayPoints: points(game.awayID), homePoints: points(game.homeID),
                             possession: finished ? nil : possessionClub, clock: clockText, situation: situationText)
                        .listRowInsets(EdgeInsets()).listRowBackground(Palette.clubGreen)
                }
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        DriveField(awayID: game.awayID, homeID: game.homeID, bars: driveBars,
                                   ball: ballYard, gain: gainYard)
                            .frame(height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        DriveLegend(summary: driveSummary)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    if let play = visible.last {
                        LastPlayCard(play: play, people: featured(play).map(person))
                    }
                }
                if !visible.isEmpty {
                    Section {
                        Picker("Game report", selection: $report) {
                            ForEach(Report.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented).accessibilityIdentifier("broadcast-report")
                    }
                    switch report {
                    case .plays: playRows
                    case .team: TeamComparison(rows: teamRows, awayID: game.awayID, homeID: game.homeID)
                    case .leaders: leaderRows
                    case .box:
                        // The scoring summary names the winner, so it waits for the final whistle.
                        if finished { ScoringSummaryLink(career: career, game: game) }
                        BoxScoreRows(game: boxScore.record, career: career, selection: $box)
                    }
                }
            }
            .listSectionSpacing(.compact)
            .contentMargins(.top, 8, for: .scrollContent)
            // The week is already played, so a player's file would give the result away before the final whistle.
            .modifier(LivePlayerNames(open: finished))
            .navigationTitle("Broadcast").playerFiles()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Close") { dismiss() } }
            .safeAreaInset(edge: .bottom, spacing: 0) { if !finished { transport } }
            .task(id: Playback(playing: playing, speed: speed)) {
                guard playing else { return }
                while !Task.isCancelled && cursor < game.events.count {
                    try? await Task.sleep(for: .milliseconds(1400 / max(1, speed)))
                    if Task.isCancelled { return }
                    step(to: cursor + 1)
                }
            }
        }
        // A swipe down would end the watch with no way back in. Close stays.
        .interactiveDismissDisabled(!finished)
    }

    // MARK: Situation

    private var possessionClub: Int {
        let next = game.events[cursor]
        return next.onside?.kickingClub ?? next.offenseID
    }

    private var clockText: String {
        finished ? "Final" : game.events[cursor].filmClock
    }

    private var situationText: String {
        guard !finished else { return game.periodLabel }
        let next = game.events[cursor]
        if next.kind == .kickoff { return next.onside == nil ? "Kickoff" : "Onside kick" }
        return next.downAndSpot
    }

    /// The field runs from the away club's goal line (0) to the home club's (100).
    private func fieldYard(_ spot: Int, offense: Int) -> Double {
        let yard = Double(min(max(spot, 0), 100))
        return offense == game.awayID ? yard : 100 - yard
    }

    private var ballYard: Double {
        if !finished {
            let next = game.events[cursor]
            return fieldYard(next.spot, offense: next.offenseID)
        }
        guard let last = visible.last else { return 50 }
        return fieldYard(last.spot + (last.movesTheBall ? last.yards : 0), offense: last.offenseID)
    }

    private var gainYard: Double? {
        guard !finished else { return nil }
        let next = game.events[cursor]
        guard next.kind != .kickoff else { return nil }
        return fieldYard(next.spot + next.toGo, offense: next.offenseID)
    }

    private var driveBars: [DriveField.Bar] {
        drive.suffix(9).filter(\.movesTheBall).enumerated().map { index, play in
            DriveField.Bar(id: play.id, row: index,
                           from: fieldYard(play.spot, offense: play.offenseID),
                           to: fieldYard(play.spot + play.yards, offense: play.offenseID),
                           tone: play.yards < 0 ? .loss : (play.kind == .completion ? .pass : .run))
        }
    }

    private var driveSummary: String {
        let plays = drive.filter { ![.punt, .fieldGoal, .missedKick, .offensivePenalty, .defensivePenalty].contains($0.kind) }
        let yards = plays.filter(\.movesTheBall).reduce(0) { $0 + $1.yards }
        return "Drive · \(plays.count) \(plays.count == 1 ? "play" : "plays") · \(yards) yd"
    }

    // MARK: People

    private func featured(_ play: PlayEvent) -> [Int] {
        var ids: [Int?]
        switch play.kind {
        case .completion: ids = [play.targetID, play.passerID]
        case .incompletion: ids = [play.passerID, play.targetID]
        case .interception: ids = [play.returnerID ?? play.defenderID, play.passerID]
        case .sack: ids = [play.defenderID ?? play.rusherID, play.passerID]
        case .run, .scramble, .fumble, .kneel: ids = [play.carrierID ?? play.passerID, play.tackle?.playerID]
        case .kickoff, .punt: ids = [play.returnerID]
        case .fieldGoal, .missedKick, .offensivePenalty, .defensivePenalty: ids = []
        }
        var seen = Set<Int>()
        return ids.compactMap { $0 }.filter { seen.insert($0).inserted }
    }

    private func person(_ id: Int) -> BroadcastPerson {
        let known = cast[id]
        let club = known?.club ?? -1
        let away = club == game.awayID
        let observer = career.userClub
        return BroadcastPerson(
            id: id, career: career.id,
            name: known?.player.name ?? filmNames?(id) ?? "Player #\(id)",
            position: known?.player.position.rawValue,
            affiliation: career.clubs.indices.contains(club) ? career.clubs[club].name : "Free agent",
            away: away,
            range: known.flatMap { entry in observer.map { career.marketLine(for: entry.player, observer: $0).range } },
            line: boxScore.record.players[id]?.broadcastLine ?? "")
    }

    private var playRows: some View {
        Section {
            if let name = filmNames {
                ForEach(visible.suffix(20).reversed()) { event in
                    SnapRow(play: event, club: career.clubs[event.filmClubID].name,
                            film: event.film(name: name, clubName: { career.clubs[$0].name }),
                            face: featured(event).first.map(person))
                }
            }
        }
    }

    private var leaderRows: some View {
        ForEach([game.awayID, game.homeID], id: \.self) { club in
            Section(career.clubs[club].name) {
                let people = leaders(for: club)
                if people.isEmpty {
                    Text("No figures yet").foregroundStyle(.secondary)
                } else {
                    ForEach(people) { PersonRow(person: $0, portrait: 36, file: .player($0.id)) }
                }
            }
        }
    }

    private func leaders(for club: Int) -> [BroadcastPerson] {
        let lines = boxScore.record.players.filter { cast[$0.key]?.club == club }
        func top(_ value: (PlayerLine) -> Int, _ played: (PlayerLine) -> Bool) -> Int? {
            lines.filter { played($0.value) }
                .max { a, b in value(a.value) == value(b.value) ? a.key > b.key : value(a.value) < value(b.value) }?.key
        }
        var seen = Set<Int>()
        return [top(\.passYards) { $0.attempts > 0 }, top(\.rushYards) { $0.rushes > 0 },
                top(\.receivingYards) { $0.catches > 0 }]
            .compactMap { $0 }.filter { seen.insert($0).inserted }.map(person)
    }

    // MARK: Team figures

    private var teamRows: [TeamComparison.Row] {
        func total(_ stat: BoxStat, _ club: Int) -> Int {
            visible.reduce(0) { $0 + (stat.contribution($1, for: club) ?? 0) }
        }
        func row(_ title: String, _ value: (Int) -> Int) -> TeamComparison.Row {
            TeamComparison.Row(title: title, away: value(game.awayID), home: value(game.homeID))
        }
        // The same figures under the same names as the final report (#503). Total yards are net of sacks.
        let away = TeamDownFigures(Array(visible), club: game.awayID), home = TeamDownFigures(Array(visible), club: game.homeID)
        func stat(_ stat: BoxStat) -> TeamComparison.Row { row(teamTotalTitle(stat)) { total(stat, $0) } }
        return [
            TeamComparison.Row(title: "Total yards", away: away.totalYards, home: home.totalYards),
            stat(.passing), stat(.rushing), stat(.firstDowns),
            TeamComparison.Row(title: "Third downs", away: away.thirdMade, home: home.thirdMade,
                               awayText: away.thirdDowns, homeText: home.thirdDowns),
            stat(.sacks), stat(.turnovers), stat(.penalties)
        ]
    }

    // MARK: Transport

    private var transport: some View {
        HStack(spacing: 6) {
            Button { playing.toggle() } label: {
                Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                    .labelStyle(TransportLabel())
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(Palette.prominentLabel)
            }
            .accessibilityIdentifier("broadcast-play")
            transportButton("Snap", "forward.frame.fill", label: "Next snap") { step(to: cursor + 1) }
            transportButton("Drive", "forward.end.fill", label: "End of drive") {
                let offense = game.events[cursor].offenseID
                // The half's opening kickoff ends a drive too, even when the same club has the ball again.
                let end = game.events.indices.dropFirst(cursor + 1).first {
                    game.events[$0].offenseID != offense || game.events[$0].kind == .kickoff
                } ?? game.events.count
                step(to: end)
            }
            let highlight = game.events[cursor...].firstIndex { $0.isHighlight }
            transportButton("Big play", "star.fill", label: "Next highlight") {
                if let highlight { step(to: highlight + 1) }
            }
            .disabled(highlight == nil)
            .opacity(highlight == nil ? 0.4 : 1)
            transportButton("Final", "flag.checkered", label: "Final whistle") { step(to: game.events.count) }
            Button { speed = speed == 1 ? 2 : (speed == 2 ? 4 : 1) } label: {
                Text(verbatim: "\(speed)x").font(.subheadline.weight(.bold)).monospacedDigit()
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.secondary))
            }
            .accessibilityLabel("Playback speed").accessibilityValue("\(speed) times")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.bar)
    }

    private func transportButton(_ title: String, _ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            playing = false
            action()
        } label: {
            Label(title, systemImage: symbol)
                .labelStyle(TransportLabel())
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(Color.primary)
        }
        .accessibilityLabel(label)
    }
}

/// Player names open no file while the game is still being revealed (#501).
private struct LivePlayerNames: ViewModifier {
    @Environment(\.openPlayerFile) private var openFile
    let open: Bool

    func body(content: Content) -> some View {
        content.environment(\.openPlayerFile, open ? openFile : nil)
    }
}

private struct TransportLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 2) {
            configuration.icon.font(.subheadline)
            configuration.title.font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

// MARK: - Reading a play

extension PlayEvent {
    /// A snap whose yards move the line of scrimmage. Kicks and flags do not draw on the drive.
    var movesTheBall: Bool {
        [.run, .completion, .sack, .scramble, .kneel, .fumble].contains(kind)
    }

    var broadcastKind: String {
        switch kind {
        case .run: "RUN"
        case .completion, .incompletion, .interception: "PASS"
        case .sack: "SACK"
        case .scramble: "SCRAMBLE"
        case .fumble: "FUMBLE"
        case .kneel: "KNEEL"
        case .kickoff: onside == nil ? "KICKOFF" : "ONSIDE KICK"
        case .punt: "PUNT"
        case .fieldGoal, .missedKick: "FIELD GOAL"
        case .offensivePenalty, .defensivePenalty: "PENALTY"
        }
    }

    var broadcastYards: String {
        switch kind {
        case .incompletion: "INC"
        case .interception: "INT"
        case .fieldGoal: "GOOD"
        case .missedKick: "NO"
        case .kickoff: onside != nil ? "ONSIDE" : (returnYards.map { "\($0)" } ?? "TB")
        case .offensivePenalty, .defensivePenalty: "FLAG"
        case .punt: "\(yards)"
        default: yards > 0 ? "+\(yards)" : "\(yards)"
        }
    }

    var broadcastTag: (title: String, tint: Color)? {
        if points >= 6 { return ("TOUCHDOWN", Color(uiColor: .systemYellow)) }
        if kind == .fieldGoal { return ("3 POINTS", Color(uiColor: .systemYellow)) }
        if points == 2 { return ("SAFETY", Color(uiColor: .systemYellow)) }
        if turnoverLostBy != nil { return ("TURNOVER", Color(uiColor: .systemOrange)) }
        if firstDown { return ("1ST DOWN", Color(uiColor: .systemGreen)) }
        return nil
    }

    var broadcastTone: Color {
        if turnoverLostBy != nil || (movesTheBall && yards < 0) { return Color(uiColor: .systemOrange) }
        return .primary
    }
}

extension PlayerLine {
    /// The player's game so far, as figures.
    var broadcastLine: String {
        var parts: [String] = []
        if attempts > 0 {
            parts.append("\(completions)/\(attempts) · \(passYards) yd · \(passTD) TD · \(interceptions) INT")
        }
        if rushes > 0 { parts.append("\(rushes) car · \(rushYards) yd" + (rushTD > 0 ? " · \(rushTD) TD" : "")) }
        if catches > 0 || (targets > 0 && attempts == 0) {
            parts.append("\(catches) rec · \(receivingYards) yd" + (receivingTD > 0 ? " · \(receivingTD) TD" : ""))
        }
        if parts.isEmpty {
            if defensiveSacks > 0 { parts.append("\(defensiveSacks.formatted()) sack") }
            if let picks = interceptionsMade, picks > 0 { parts.append("\(picks) INT") }
            if let breakups = passBreakups, breakups > 0 { parts.append("\(breakups) PD") }
            if pressures > 0 { parts.append("\(pressures) pressure") }
        }
        return parts.prefix(2).joined(separator: " · ")
    }
}

// MARK: - Pieces

func clubColor(_ club: Int, away: Bool) -> Color {
    guard ClubIdentity.all.indices.contains(club) else { return Palette.clubGreen }
    let identity = ClubIdentity.all[club]
    let n = UInt32((away ? identity.away : identity.home).body, radix: 16) ?? 0x113D33
    return Color(red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255, blue: Double(n & 255) / 255)
}

struct BroadcastPerson: Identifiable {
    let id: Int
    let career: UUID
    let name: String
    let position: String?
    let affiliation: String
    let away: Bool
    /// The GM's club's overall: exact for his own players, the staff's range for the opponent's.
    let range: String?
    let line: String

    var portrait: PlayerPortrait { PlayerPortrait(career: career, player: id, affiliation: affiliation, away: away) }
}

struct PersonRow: View {
    let person: BroadcastPerson
    let portrait: CGFloat
    /// Whose file the name opens, where the row around it opens something else (#500).
    var file: PlayerFileTarget? = nil

    var body: some View {
        HStack(spacing: 10) {
            PlayerPortraitView(portrait: person.portrait).frame(width: portrait, height: portrait / 0.9)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: [person.position, person.name].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                    .lineLimit(1).minimumScaleFactor(0.8).opensPlayerFile(file)
                if !person.line.isEmpty {
                    Text(verbatim: person.line).font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
            if let range = person.range { RatingChip(range: range) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [person.position, person.name, person.range.map { "\($0) overall" },
                                            person.line.isEmpty ? nil : person.line].compactMap { $0 }.joined(separator: ", ")))
    }
}

private struct Scorebug: View {
    let away, home: String
    let awayID, homeID, awayPoints, homePoints: Int
    let possession: Int?
    let clock, situation: String

    var body: some View {
        VStack(spacing: 8) {
            line(away, club: awayID, points: awayPoints).accessibilityIdentifier("broadcast-away-score")
            line(home, club: homeID, points: homePoints).accessibilityIdentifier("broadcast-home-score")
            Divider().overlay(Color.white.opacity(0.25))
            HStack {
                Text(verbatim: clock).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(Palette.lime)
                Spacer()
                Text(verbatim: situation).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }

    private func line(_ name: String, club: Int, points: Int) -> some View {
        HStack(spacing: 10) {
            ClubCrest(club: club).frame(width: 30, height: 30)
            Text(verbatim: name).font(.system(.title3, design: .serif).bold()).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
            if possession == club {
                Image(systemName: "football.fill").font(.caption).foregroundStyle(Palette.lime).accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            Text(verbatim: String(points)).font(.system(.title, design: .serif).bold()).monospacedDigit()
                .foregroundStyle(.white).contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name + (possession == club ? ", has the ball" : "")))
        .accessibilityValue(Text(verbatim: String(points)))
    }
}

/// The field from the away goal line on the left to the home goal line on the right, with the ball, the line
/// to gain and one bar for each play of the drive.
private struct DriveField: View {
    enum Tone { case run, pass, loss
        var color: Color {
            switch self {
            case .run: Palette.fieldRun
            case .pass: Palette.fieldPass
            case .loss: Palette.fieldLoss
            }
        }
    }
    struct Bar: Identifiable { let id, row: Int; let from, to: Double; let tone: Tone }

    let awayID, homeID: Int
    let bars: [Bar]
    let ball: Double
    let gain: Double?

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width, height = geo.size.height
            let zone = width * 0.08, turf = width - zone * 2
            let x: (Double) -> CGFloat = { zone + turf * CGFloat(min(max($0, 0), 100)) / 100 }
            ZStack(alignment: .topLeading) {
                Palette.turf
                Rectangle().fill(clubColor(awayID, away: true)).frame(width: zone)
                Rectangle().fill(clubColor(homeID, away: false)).frame(width: zone).offset(x: width - zone)
                ForEach(1..<10, id: \.self) { ten in
                    Rectangle().fill(Color.white.opacity(0.28)).frame(width: 1).offset(x: x(Double(ten * 10)))
                    Text(verbatim: String(ten <= 5 ? ten * 10 : 100 - ten * 10))
                        .font(.system(size: 9, weight: .bold)).foregroundStyle(Color.white.opacity(0.8))
                        .position(x: x(Double(ten * 10)), y: height - 8)
                }
                ForEach(bars) { bar in
                    Capsule().fill(bar.tone.color)
                        .frame(width: max(4, abs(x(bar.to) - x(bar.from))), height: 6)
                        .offset(x: min(x(bar.from), x(bar.to)), y: 8 + CGFloat(bar.row) * 9)
                }
                if let gain {
                    Rectangle().fill(Palette.lineToGain).frame(width: 2).offset(x: x(gain) - 1)
                }
                Rectangle().fill(Color.white).frame(width: 2).offset(x: x(ball) - 1)
                Ellipse().fill(Palette.ball)
                    .overlay(Ellipse().strokeBorder(Color.white, lineWidth: 1.5))
                    .frame(width: 16, height: 10)
                    .position(x: x(ball), y: height - 24)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Field")
        .accessibilityValue(Text(verbatim: "\(bars.count) plays drawn on this drive"))
    }
}

private struct DriveLegend: View {
    let summary: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { text; Spacer(minLength: 8); keys }
            VStack(alignment: .leading, spacing: 4) { text; keys }
        }
        .font(.caption).foregroundStyle(Color.secondary)
    }

    private var text: some View { Text(verbatim: summary).monospacedDigit() }

    private var keys: some View {
        HStack(spacing: 10) {
            key("Run", .run); key("Pass", .pass); key("Loss", .loss)
        }.accessibilityHidden(true)
    }

    private func key(_ title: String, _ tone: DriveField.Tone) -> some View {
        HStack(spacing: 4) {
            Capsule().fill(tone.color).frame(width: 12, height: 6)
            Text(title)
        }
    }
}

private struct LastPlayCard: View {
    let play: PlayEvent
    let people: [BroadcastPerson]

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(spacing: 2) {
                Text(verbatim: play.broadcastKind).font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                Text(verbatim: play.broadcastYards).font(.system(.largeTitle, design: .serif).bold()).monospacedDigit()
                    .foregroundStyle(play.broadcastTone).lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                if let tag = play.broadcastTag {
                    Text(verbatim: tag.title).font(.caption2.weight(.bold)).foregroundStyle(Color.primary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(tag.tint.opacity(0.3), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(width: 86)
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: 8) {
                if people.isEmpty {
                    Text(verbatim: play.filmSituation).font(.subheadline).monospacedDigit().foregroundStyle(Color.secondary)
                } else {
                    ForEach(people.prefix(2)) { PersonRow(person: $0, portrait: 36, file: .player($0.id)) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 88)
        .accessibilityIdentifier("broadcast-last-play")
    }
}

/// One revealed snap: the featured player's portrait, the result, the situation and the yards. Tapping a row
/// with charted detail opens the snap chart.
struct SnapRow: View {
    let play: PlayEvent
    let club: String
    let film: PlayFilm
    let face: BroadcastPerson?
    @State private var expanded = false

    var body: some View {
        let facts = film.credits + film.chart
        VStack(alignment: .leading, spacing: 6) {
            Button { withAnimation { expanded.toggle() } } label: { summary }
                .buttonStyle(.plain).disabled(facts.isEmpty)
                .accessibilityIdentifier("snap-\(play.id)")
                .accessibilityHint(Text(verbatim: facts.isEmpty ? "" : "Show or hide the snap chart"))
            if expanded {
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 3) {
                    ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
                        GridRow {
                            Text(verbatim: fact.label).foregroundStyle(Color.secondary)
                            Text(verbatim: fact.value).foregroundStyle(Color.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: fact.line))
                    }
                }
                .font(.caption).padding(.leading, 46)
            }
        }
        .listRowBackground(play.isHighlight ? Color(uiColor: .tertiarySystemFill) : nil)
    }

    private var summary: some View {
        HStack(spacing: 10) {
            Group {
                if let face {
                    PlayerPortraitView(portrait: face.portrait).clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    ClubCrest(club: play.filmClubID)
                }
            }
            .frame(width: 36, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: film.result).font(.subheadline.weight(play.isHighlight ? .bold : .semibold))
                    .foregroundStyle(Color.primary).lineLimit(2)
                Text(verbatim: [face?.name, play.filmSituation].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).monospacedDigit().foregroundStyle(Color.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: play.broadcastYards).font(.subheadline.weight(.bold)).monospacedDigit()
                    .foregroundStyle(play.broadcastTone)
                Text(verbatim: play.broadcastKind).font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
            }
        }
        .frame(minHeight: 44).contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ([play.filmSituation, club, film.result] + film.credits.map(\.line)).joined(separator: ", ")))
    }
}

/// Both clubs' figures side by side, with a bar from the middle for each.
private struct TeamComparison: View {
    struct Row: Identifiable {
        let title: String
        let away, home: Int
        var awayText: String? = nil
        var homeText: String? = nil
        var id: String { title }
    }

    let rows: [Row]
    let awayID, homeID: Int

    var body: some View {
        Section {
            ForEach(rows) { row in
                let top = CGFloat(max(row.away, row.home, 1))
                VStack(spacing: 4) {
                    HStack {
                        Text(verbatim: row.awayText ?? String(row.away)).font(.subheadline.weight(.bold)).monospacedDigit()
                        Spacer()
                        Text(verbatim: row.title).font(.caption).foregroundStyle(Color.secondary)
                        Spacer()
                        Text(verbatim: row.homeText ?? String(row.home)).font(.subheadline.weight(.bold)).monospacedDigit()
                    }
                    GeometryReader { geo in
                        let half = (geo.size.width - 4) / 2
                        HStack(spacing: 4) {
                            Capsule().fill(clubColor(awayID, away: true))
                                .frame(width: max(2, half * CGFloat(max(row.away, 0)) / top))
                                .frame(width: half, alignment: .trailing)
                            Capsule().fill(clubColor(homeID, away: false))
                                .frame(width: max(2, half * CGFloat(max(row.home, 0)) / top))
                                .frame(width: half, alignment: .leading)
                        }
                    }
                    .frame(height: 6)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: row.title))
                .accessibilityValue(Text(verbatim: "Away \(row.awayText ?? String(row.away)), home \(row.homeText ?? String(row.home))"))
            }
        } header: {
            HStack {
                ClubCrest(club: awayID).frame(width: 22, height: 22)
                Spacer()
                ClubCrest(club: homeID).frame(width: 22, height: 22)
            }
        }
    }
}
