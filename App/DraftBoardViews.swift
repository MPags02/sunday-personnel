import SwiftUI

/// One scouting read drawn on the 45 to 99 rating scale: the potential range underneath and today's range on
/// top. A wide bar means the staff knows little. The numbers beside it carry the meaning for VoiceOver.
struct ReadRangeBar: View {
    let low, high: Int
    var potentialLow: Int? = nil
    var potentialHigh: Int? = nil
    var height: CGFloat = 6
    var track = Color(uiColor: .tertiarySystemFill)
    var nowColor = Color.primary
    var potentialColor = Color("PitchAccent").opacity(0.55)

    static func place(_ rating: Int) -> CGFloat {
        CGFloat(min(max(rating, 45), 99) - 45) / 54
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                if let potentialLow, let potentialHigh {
                    let start = Self.place(min(potentialLow, potentialHigh)) * width
                    let end = Self.place(max(potentialLow, potentialHigh)) * width
                    Capsule().fill(potentialColor).frame(width: max(height, end - start)).offset(x: min(start, width - height))
                }
                let start = Self.place(min(low, high)) * width
                let end = Self.place(max(low, high)) * width
                Capsule().fill(nowColor).frame(width: max(height, end - start)).offset(x: min(start, width - height))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Which of the three kinds of report are on file: film, workout, interview.
struct ReportDots: View {
    let prospect: Prospect

    var body: some View {
        HStack(spacing: 3) {
            ForEach(ScoutMethod.allCases, id: \.self) { method in
                Circle().fill(prospect.visits.contains { $0.method == method } ? Color("PitchAccent") : Color(uiColor: .quaternaryLabel))
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A draft board row (#482): public rank, face, name and position, school, the reports on file, and the staff's
/// read of today and of his potential as numbers over one range bar.
struct ProspectBoardRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let prospect: Prospect
    let career: Career
    let club: Int
    /// A role projection shown under the school, such as "Zone runner 61–73 · Developing".
    let roleLine: String?

    var body: some View {
        let estimate = career.prospectEstimate(for: prospect, observer: club)
        let potential = career.potentialRead(of: prospect, observer: club)
        let rank = [prospect.publicRank.map { "#\($0)" }, prospect.projectedRound].compactMap { $0 }.joined(separator: " · ")
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        MarketLineText(line: career.marketLine(for: prospect, observer: club))
                        if prospect.pinned { Image(systemName: "bookmark.fill").font(.caption).foregroundStyle(Palette.marker) }
                    }
                    Text(verbatim: "Potential \(potential.text)").font(.subheadline.weight(.semibold)).foregroundStyle(Color("PitchAccent"))
                    Text(verbatim: prospect.school).font(.subheadline).foregroundStyle(Color.secondary)
                    Text(verbatim: rank).font(.caption).foregroundStyle(Color.secondary)
                    if let roleLine { Text(verbatim: roleLine).font(.caption).foregroundStyle(Color.primary) }
                }
            } else {
                HStack(spacing: 8) {
                    Text(verbatim: prospect.publicRank.map { String($0) } ?? "–")
                        .font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(Color.secondary)
                        .lineLimit(1).minimumScaleFactor(0.6).scaledColumn(30)
                    PlayerHeadshot(athlete: prospect.athlete, career: career, affiliation: prospect.school)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(verbatim: prospect.athlete.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                                .lineLimit(1).minimumScaleFactor(0.75)
                            Text(verbatim: prospect.athlete.position.rawValue).font(.caption.weight(.bold))
                                .foregroundStyle(Color("PitchAccent")).fixedSize()
                            if prospect.pinned {
                                Image(systemName: "bookmark.fill").font(.caption2).foregroundStyle(Palette.marker)
                            }
                        }
                        HStack(spacing: 5) {
                            ReportDots(prospect: prospect)
                            // The round leads so a long school name is what gets cut, not the round (#531).
                            Text(verbatim: "\(prospect.projectedRound) · Age \(prospect.athlete.age) · \(prospect.school)").font(.caption)
                                .foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        if let roleLine {
                            Text(verbatim: roleLine).font(.caption).foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    Spacer(minLength: 2)
                    VStack(spacing: 4) {
                        HStack(spacing: 4) {
                            Text(verbatim: "\(estimate.low)\u{2060}–\u{2060}\(estimate.high)").foregroundStyle(Color.primary)
                            Spacer(minLength: 0)
                            Text(verbatim: potential.text.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))
                                .foregroundStyle(Color("PitchAccent"))
                        }
                        .font(.footnote.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        ReadRangeBar(low: estimate.low, high: estimate.high, potentialLow: potential.low, potentialHigh: potential.high)
                    }
                    .scaledColumn(112)
                }
            }
        }
        .contentShape(Rectangle())
    }

    /// One line for VoiceOver and the UI tests: position, name and overall first, as the old row read.
    static func spokenLine(_ prospect: Prospect, career: Career, club: Int, roleLine: String?) -> String {
        let line = career.marketLine(for: prospect, observer: club)
        let rank = [prospect.publicRank.map { "#\($0)" }, prospect.projectedRound].compactMap { $0 }.joined(separator: " · ")
        let parts: [String?] = ["\(line.player) · \(line.overall)", prospect.pinned ? "Pinned" : nil, prospect.school, rank,
                                "Potential \(career.potentialRead(of: prospect, observer: club).text)", roleLine]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }
}

/// The header over the board's table. Each heading sorts the board.
struct BoardColumnHeader: View {
    let active: Int
    let sort: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            heading("RK", index: 0, label: "Sort by public rank").scaledColumn(30)
            // The prospect column sorts by the public board too. As a button its label is not a loose text node,
            // which the text size audit flags low on the board.
            Button { sort(0) } label: {
                Text("PROSPECT").foregroundStyle(Color.secondary).lineLimit(1)
                    .frame(minHeight: 32).contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: "Sort prospects by public rank"))
            .accessibilityAddTraits(active == 0 ? .isSelected : [])
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                heading("NOW", index: 1, label: "Sort by today's read")
                Spacer(minLength: 0)
                heading("POTENTIAL", index: 2, label: "Sort by potential")
            }
            .scaledColumn(112)
        }
        .font(.caption2.weight(.bold))
        .buttonStyle(.borderless)
    }

    private func heading(_ title: String, index: Int, label: String) -> some View {
        Button { sort(index) } label: {
            Text(verbatim: title).foregroundStyle(active == index ? Color("PitchAccent") : Color.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(minHeight: 32).contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(active == index ? .isSelected : [])
    }
}

/// One tap position filter over the board.
struct PositionChips: View {
    @Binding var position: Position?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("All", value: nil, label: "All positions")
                ForEach(Position.allCases) { spot in
                    chip(spot.rawValue, value: spot, label: "\(spot.rawValue) prospects")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
        }
        .buttonStyle(.borderless)
        .listRowInsets(EdgeInsets())
    }

    private func chip(_ title: String, value: Position?, label: String) -> some View {
        let selected = position == value
        return Button { position = value } label: {
            Text(verbatim: title).font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? Palette.prominentLabel : Color.primary)
                .padding(.horizontal, 12).frame(minHeight: 36)
                .background {
                    if selected { Capsule().fill(Color("PitchAccent")) }
                    else { Capsule().strokeBorder(Color(uiColor: .separator)) }
                }
                .contentShape(Capsule())
        }
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The green card over the scouting board before the draft: assignments left and, once the order is set,
/// the club's picks.
struct ScoutingBoardCard: View {
    let club: Int
    let assignments: String
    /// The club's picks in this draft: a slot once the order is known, the round before that.
    var picks: [(label: String, first: Bool)] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ClubCrest(club: club).frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Scouting board").font(.system(.title3, design: .serif).bold()).foregroundStyle(.white)
                    Text(verbatim: assignments).font(.subheadline).foregroundStyle(Palette.mist)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            if !picks.isEmpty {
                Divider().overlay(Color.white.opacity(0.25))
                PickChips(picks: picks)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }
}

/// The club's picks as chips. First-round picks are filled.
struct PickChips: View {
    let picks: [(label: String, first: Bool)]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("OUR PICKS").font(.caption2.weight(.bold)).foregroundStyle(Palette.mist)
                ForEach(Array(picks.enumerated()), id: \.offset) { _, pick in
                    Text(verbatim: pick.label).font(.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(pick.first ? Palette.clubGreen : Color.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(pick.first ? Palette.lime : Color.black.opacity(0.3),
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Our picks: " + picks.map { $0.label }.joined(separator: ", ")))
    }
}

/// Draft day's clock card (#482): the pick, the club on the clock and the next eight picks. It turns lime
/// when the GM's club is on the clock.
struct DraftClockCard: View {
    let board: DraftOffice
    let career: Career
    let club: Int
    let assignments: String
    /// Opens the trade desk for the pick on the clock. Only on the GM's own clock.
    var trade: (() -> Void)? = nil
    /// A rival's offer for the pick on the clock: the buyer, a one-line summary and the review it opens.
    var offer: (buyer: Int, summary: String, review: () -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let pick = board.onClock {
            let ours = pick.owner == club
            let ink = ours ? Palette.clubGreen : Color.white
            let soft = ours ? Palette.clubGreen.opacity(0.85) : Palette.mist
            let remaining = board.remainingPicks(for: club)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(verbatim: "ROUND \(pick.round) · PICK \(board.cursor + 1)").foregroundStyle(ours ? Palette.clubGreen : Palette.lime)
                    Spacer(minLength: 8)
                    Text(verbatim: wait(remaining)).foregroundStyle(ink)
                }
                .font(.caption.weight(.bold)).monospacedDigit()
                HStack(spacing: 10) {
                    ClubCrest(club: pick.owner).frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        if career.clubs.indices.contains(pick.owner) {
                            Text(verbatim: career.clubs[pick.owner].name).font(.system(.title3, design: .serif).bold())
                                .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        if ours, let current = remaining.first, current.slot == board.cursor + 1 {
                            Text(verbatim: current.terms).font(.caption).foregroundStyle(soft)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            // Another club's clock: the scouting assignments ride on this line, so the board's
                            // first prospect still shows above the draft bar.
                            Text(verbatim: "On the clock · " + assignments).font(.caption).foregroundStyle(soft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                    if !typeSize.isAccessibilitySize { tradeButton }
                }
                if typeSize.isAccessibilitySize { tradeButton }
                offerButton
                Divider().overlay(ink.opacity(0.25))
                HStack(spacing: 0) {
                    ForEach(Array(board.order.indices.dropFirst(board.cursor).prefix(8)), id: \.self) { index in
                        let mine = board.order[index].owner == club
                        VStack(spacing: 2) {
                            ClubCrest(club: board.order[index].owner).frame(width: 24, height: 24)
                                .padding(2)
                                .overlay { if mine { Circle().strokeBorder(ink, lineWidth: 2) } }
                            Text(verbatim: String(index + 1)).font(.caption2.weight(.bold)).monospacedDigit()
                                .foregroundStyle(mine ? ink : soft)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: upcoming))
                // An offer on the table takes the assignments line's room, so the first prospect still shows.
                if ours && offer == nil { Text(verbatim: assignments).font(.caption).foregroundStyle(soft) }
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
        }
    }

    @ViewBuilder private var tradeButton: some View {
        if let trade {
            Button(action: trade) {
                Text("Trade this pick").font(.subheadline.weight(.bold)).foregroundStyle(Palette.lime)
                    .padding(.horizontal, 12).frame(minHeight: 36)
                    .background(Palette.clubGreen, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("trade-live-pick")
        }
    }

    @ViewBuilder private var offerButton: some View {
        if let offer, career.clubs.indices.contains(offer.buyer) {
            Button(action: offer.review) {
                HStack(spacing: 10) {
                    ClubCrest(club: offer.buyer).frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Offer from " + career.clubs[offer.buyer].name.replacingOccurrences(of: " ", with: "\u{00A0}"))
                            .font(.headline)
                        Text(verbatim: offer.summary).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Text("TRADE").font(.caption.weight(.bold)).foregroundStyle(Palette.lime)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Palette.clubGreen, in: Capsule())
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Palette.clubGreen)
                .padding(10)
                .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("trade-live-pick")
        }
    }

    private func wait(_ remaining: [DraftPickQuote]) -> String {
        guard let next = remaining.first else { return "NO PICKS LEFT" }
        let away = next.slot - board.cursor - 1
        if away <= 0 { return "YOU ARE ON THE CLOCK" }
        return away == 1 ? "YOU ARE NEXT" : "YOUR PICK IN \(away)"
    }

    private var upcoming: String {
        let next = board.order.indices.dropFirst(board.cursor).prefix(8).map { index -> String in
            let owner = board.order[index].owner
            return "\(index + 1) \(career.clubs.indices.contains(owner) ? career.clubs[owner].name : "")"
        }
        return "Next picks: " + next.joined(separator: ", ")
    }
}

extension Career {
    /// The overall the GM's screens show for a drafted player: his true rating once he is on the GM's own roster
    /// (#239), the staff's read for everyone else.
    func draftedRange(of prospect: Prospect, observer: Int) -> String {
        if prospect.teamID == observer, clubs.indices.contains(observer),
           let player = clubs[observer].players.first(where: { $0.id == prospect.id }) {
            return marketLine(for: player, observer: observer).range
        }
        return marketLine(for: prospect, observer: observer).range
    }
}

/// One selection: pick number, face, player, the club that took him and the overall the GM may see.
struct DraftSelectionRow: View {
    let prospect: Prospect
    let career: Career
    let club: Int

    var body: some View {
        let owner = prospect.teamID ?? -1
        HStack(spacing: 8) {
            Text(verbatim: prospect.draftSlot.map { "#\($0)" } ?? "").font(.subheadline.weight(.bold)).monospacedDigit()
                .foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.6).scaledColumn(38, .leading)
            PlayerHeadshot(athlete: prospect.athlete, career: career, affiliation: prospect.school)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(verbatim: prospect.athlete.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Text(verbatim: prospect.athlete.position.rawValue).font(.caption.weight(.bold))
                        .foregroundStyle(Color("PitchAccent")).fixedSize()
                    if prospect.pinned { Image(systemName: "bookmark.fill").font(.caption2).foregroundStyle(Palette.marker) }
                }
                HStack(spacing: 5) {
                    ClubCrest(club: owner).frame(width: 14, height: 14)
                    Text(verbatim: Self.clubLine(prospect, career: career, club: club)).font(.caption)
                        .foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 2)
            RatingChip(range: career.draftedRange(of: prospect, observer: club))
        }
    }

    static func clubLine(_ prospect: Prospect, career: Career, club: Int) -> String {
        let owner = prospect.teamID ?? -1
        let name = career.clubs.indices.contains(owner) ? career.clubs[owner].name : nil
        return [name, prospect.draftInterest(for: club)].compactMap { $0 }.joined(separator: " · ")
    }

    static func spokenLine(_ prospect: Prospect, career: Career, club: Int) -> String {
        let slot = prospect.draftSlot.map { "#\($0) · " } ?? ""
        return "\(slot)\(prospect.athlete.position.rawValue) · \(prospect.athlete.name) · \(career.draftedRange(of: prospect, observer: club)) OVR, "
            + clubLine(prospect, career: career, club: club)
    }
}

/// The latest selection of a live draft (#490), with what it means for the GM's board.
struct DraftReelCard: View {
    let prospect: Prospect
    let career: Career
    let club: Int
    let position: String

    var body: some View {
        let ours = prospect.teamID == club
        let tag = ours ? "OUR PICK" : (prospect.pinned ? "PIN GONE" : (prospect.visits.isEmpty ? position : "SCOUTED"))
        let tint = ours ? Color("PitchAccent") : (prospect.pinned ? Palette.alert : Color.secondary)
        HStack(spacing: 10) {
            VStack(spacing: 1) {
                Text("PICK").font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                Text(verbatim: prospect.draftSlot.map { String($0) } ?? "").font(.system(.title2, design: .serif).bold())
                    .monospacedDigit().foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                    .contentTransition(.numericText())
                Text(verbatim: tag).font(.caption2.weight(.bold)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(width: 64)
            PlayerHeadshot(athlete: prospect.athlete, career: career, affiliation: prospect.school)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(verbatim: prospect.athlete.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Text(verbatim: prospect.athlete.position.rawValue).font(.caption.weight(.bold))
                        .foregroundStyle(Color("PitchAccent")).fixedSize()
                }
                Text(verbatim: DraftSelectionRow.clubLine(prospect, career: career, club: club)).font(.caption)
                    .foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                Text(verbatim: [prospect.school, prospect.publicRank.map { "public #\($0)" }].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).monospacedDigit().foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 2)
            RatingChip(range: career.draftedRange(of: prospect, observer: club))
        }
        .frame(minHeight: 56)
    }
}

/// The scouting report's opening card for a prospect still on the board (#482): who he is, the public board's
/// view, and the staff's read of today and of his potential on one scale.
struct ProspectHero: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let prospect: Prospect
    let career: Career
    let club: Int

    var body: some View {
        let estimate = career.prospectEstimate(for: prospect, observer: club)
        let potential = career.potentialRead(of: prospect, observer: club)
        let filed = ScoutMethod.allCases.filter { method in prospect.visits.contains { $0.method == method } }.count
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PlayerHeadshot(athlete: prospect.athlete, career: career, affiliation: prospect.school, scale: 1.6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: prospect.athlete.name).font(.system(.title3, design: .serif).bold()).foregroundStyle(.white)
                        .lineLimit(2).minimumScaleFactor(0.7)
                    Text(verbatim: "\(prospect.athlete.position.rawValue) · \(prospect.school)").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.lime).lineLimit(1).minimumScaleFactor(0.7)
                    Text(verbatim: "Age \(prospect.athlete.age) · \(prospect.projectedRound)").font(.caption).foregroundStyle(Palette.mist)
                }
                Spacer(minLength: 0)
                if let rank = prospect.publicRank {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(verbatim: "#\(rank)").font(.system(.title2, design: .serif).bold()).monospacedDigit().foregroundStyle(.white)
                        Text("PUBLIC").font(.caption2.weight(.bold)).foregroundStyle(Palette.mist)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "Public rank \(rank)"))
                }
            }
            Divider().overlay(Color.white.opacity(0.25))
            HStack(alignment: .top) {
                figure("NOW", "\(estimate.low)–\(estimate.high)", ink: .white)
                    .accessibilityIdentifier("prospect-now")
                figure("POTENTIAL", potential.text, ink: Palette.lime)
                    .accessibilityIdentifier("prospect-potential")
            }
            ReadRangeBar(low: estimate.low, high: estimate.high, potentialLow: potential.low, potentialHigh: potential.high,
                         height: 12, track: Color.black.opacity(0.3), nowColor: .white, potentialColor: Palette.lime.opacity(0.6))
            if !typeSize.isAccessibilitySize {
                GeometryReader { geometry in
                    ForEach([50, 60, 70, 80, 90], id: \.self) { mark in
                        Text(verbatim: String(mark)).font(.caption2.weight(.bold)).monospacedDigit().foregroundStyle(Palette.mist)
                            .position(x: ReadRangeBar.place(mark) * geometry.size.width, y: geometry.size.height / 2)
                    }
                }
                .frame(height: 14)
                .accessibilityHidden(true)
            }
            HStack {
                Text(verbatim: estimate.confidence).foregroundStyle(estimate.uncertainty <= 6 ? Palette.lime : .white)
                Spacer(minLength: 8)
                Text(verbatim: "\(filed) of 3 reports").monospacedDigit().foregroundStyle(Palette.mist)
            }
            .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }

    private func figure(_ title: String, _ value: String, ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title).font(.caption2.weight(.bold)).foregroundStyle(Palette.mist)
            Text(verbatim: value.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}")).font(.system(.title, design: .serif).bold())
                .monospacedDigit().foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title.capitalized))
        .accessibilityValue(Text(verbatim: value))
    }
}

/// One of the three scouting assignments on a prospect's report: what is on file, or a button that spends
/// an assignment on it.
struct ScoutingTile: View {
    let title: String
    let filed: String?
    let available: Bool
    let identifier: String
    let assign: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button(action: assign) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title).font(.subheadline.weight(.bold))
                    .foregroundStyle(filed == nil && available ? Color("PitchAccent") : Color.primary)
                Text(verbatim: filed ?? (available ? "Assign · 1 visit" : "Not available")).font(.caption)
                    .foregroundStyle(filed == nil ? Color.secondary : Color.primary)
                    .lineLimit(4).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .topLeading)
            .background {
                if filed != nil { shape.fill(Color(uiColor: .tertiarySystemFill)) }
                else { shape.strokeBorder(available ? Color("PitchAccent") : Color(uiColor: .separator), lineWidth: 1.5) }
            }
            .contentShape(shape)
        }
        .disabled(filed != nil || !available)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: filed ?? (available ? "Not filed. Assign for one visit." : "Not available")))
        .accessibilityIdentifier(identifier)
    }
}

/// One scouted rating as a label, a bar on the rating scale and its range.
struct ScoutedRatingRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let rating: ScoutedRating

    var body: some View {
        if let low = rating.low, let high = rating.high, !typeSize.isAccessibilitySize {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: rating.label).font(.subheadline)
                    if rating.publicTape == true {
                        Text("Public tape").font(.caption2).foregroundStyle(Color.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                ReadRangeBar(low: low, high: high, nowColor: rating.publicTape == true ? Color.secondary.opacity(0.6) : Color.primary)
                    .frame(width: 96)
                Text(verbatim: "\(low)\u{2060}–\u{2060}\(high)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    .frame(minWidth: 58, alignment: .trailing)
            }
        } else {
            let estimate = if let low = rating.low, let high = rating.high {
                rating.publicTape == true ? "\(low)–\(high) · public tape" : "\(low)–\(high)"
            } else { "Unscouted" }
            LabeledContent(rating.label, value: estimate).monospacedDigit()
        }
    }
}

/// The club's own players at a prospect's position, by their true ratings.
struct PositionRoomRows: View {
    let position: Position
    let career: Career
    let club: Int

    var body: some View {
        if career.clubs.indices.contains(club) {
            let room = career.clubs[club].depth(at: position)
            ForEach(Array(room.prefix(4).enumerated()), id: \.element.id) { index, player in
                HStack(spacing: 8) {
                    PlayerHeadshot(athlete: player, career: career, affiliation: career.clubs[club].name)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: player.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                        Text(verbatim: "\(position.rawValue)\(index + 1) · Age \(player.age)").font(.caption).monospacedDigit()
                            .foregroundStyle(Color.secondary)
                    }
                    Spacer(minLength: 2)
                    RatingChip(range: career.marketLine(for: player, observer: club).range)
                }
                // The row does nothing else, so all of it opens his file (#500).
                .contentShape(Rectangle())
                .opensPlayerFile(.athlete(player))
            }
        }
    }
}
