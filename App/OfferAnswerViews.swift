import SwiftUI

// The agent's answer to a free agent offer (#468): yes or no first, then why, in the agent's own numbers.
// Every reason names something already on the player's file: his contract priorities, the job the club
// projects for him and the club's results.

/// The answer as list sections: the verdict and reasons, what the offer was worth to him, and what would change it.
struct OfferAnswerSections: View {
    let answer: OfferAnswer
    let regularSeasonWeeks: Int
    var title = "His answer"

    private var symbol: String {
        switch answer.verdict {
        case .yes: "checkmark.circle.fill"
        case .no: "xmark.circle.fill"
        case .pending: "clock.fill"
        case .void: "minus.circle.fill"
        }
    }

    var body: some View {
        let date = answer.dateLabel(regularSeasonWeeks: regularSeasonWeeks)
        Section {
            HStack(alignment: .firstTextBaseline) {
                Label(answer.verdict.rawValue, systemImage: symbol).font(.title3.weight(.bold)).foregroundStyle(Color.primary)
                Spacer(minLength: 8)
                Text(verbatim: date).font(.subheadline).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "Answer"))
            .accessibilityValue(Text(verbatim: "\(answer.verdict.rawValue), \(date)"))
            .accessibilityIdentifier("offer-answer-verdict")
            Text(verbatim: "Your offer · \(answer.terms.marketSummary)").font(.subheadline)
            ForEach(answer.reasons, id: \.self) { Text(verbatim: $0) }
        } header: { Text(verbatim: title) }
        if !answer.factors.isEmpty {
            Section {
                FigureTable(columns: answer.signedWith != nil && answer.rivalWorth != nil ? ["Per year", "Yours", "Theirs"] : ["Per year", "Yours"],
                            rows: worthRows)
                    .accessibilityIdentifier("offer-answer-worth")
                let notes = answer.factors.compactMap { factor in factor.note.map { "\(factor.name): \($0)" } }
                Text(verbatim: notes.joined(separator: "\n")).font(.footnote).foregroundStyle(.secondary)
            } header: { Text("What it was worth to him") } footer: {
                Text("His agent's own figures. Pay counts unguaranteed later years for less, and each priority scales its row.")
            }
        }
        if !answer.changes.isEmpty {
            Section {
                FigureTable(columns: ["Change one", "From", "To"], rows: answer.changes.map { [$0.name, $0.from, $0.to] })
                    .accessibilityIdentifier("offer-answer-changes")
            } header: { Text("What would have met his ask") } footer: {
                Text("Any one of these alone. Another club can still outbid you.")
            }
        }
    }

    private var worthRows: [[String]] {
        let rival = answer.signedWith != nil ? answer.rivalWorth : nil
        func row(_ name: String, _ yours: Int?, _ theirs: Int?) -> [String] {
            let cells = [name, yours.map(OfferAnswer.money) ?? ""]
            return rival == nil ? cells : cells + [theirs.map(OfferAnswer.money) ?? ""]
        }
        var rows = answer.factors.map { row($0.name, $0.yours, $0.theirs) }
        rows.append(row("Total", answer.worth, rival))
        if let ask = answer.ask { rows.append(row("His ask", ask, nil)) }
        if let short = answer.shortfall { rows.append(row("Short by", short, nil)) }
        return rows
    }
}

/// One answer on its own screen, with the way back to the offer while he is still a free agent.
struct OfferAnswerRoom: View {
    @EnvironmentObject private var store: FrontOffice
    let answer: OfferAnswer
    let club: Int

    var body: some View {
        List {
            if let career = store.career {
                Section {
                    MarketLineText(line: career.marketLine(for: answer.player, observer: club))
                    LabeledContent("Contract priorities", value: career.contractPriorities(of: answer.player).summary)
                }
                OfferAnswerSections(answer: answer, regularSeasonWeeks: career.regularSeasonWeeks)
                if career.market?.freeAgents.contains(where: { $0.id == answer.id }) == true {
                    Section {
                        NavigationLink(answer.counter == nil ? "Make a new offer" : "Review the counter and offer again") {
                            DealEditor(player: answer.player, club: club, extending: false)
                        }
                        .accessibilityIdentifier("offer-answer-reoffer")
                    }
                }
            }
        }
        .navigationTitle(answer.player.name).navigationBarTitleDisplayMode(.inline)
    }
}

/// A row for each answer, newest first. Used on the personnel screen and the weekly desk.
struct OfferAnswerRows: View {
    let career: Career
    let club: Int
    let answers: [OfferAnswer]

    var body: some View {
        ForEach(answers) { answer in
            let date = answer.dateLabel(regularSeasonWeeks: career.regularSeasonWeeks)
            NavigationLink { OfferAnswerRoom(answer: answer, club: club) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    MarketLineText(line: career.marketLine(for: answer.player, observer: club))
                    Text(verbatim: "\(answer.label) · \(date)").font(.subheadline)
                    if let short = answer.shortfall, answer.verdict == .no {
                        Text(verbatim: "Short by \(money(short)) a year").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityIdentifier("offer-answer-\(answer.id)")
        }
    }
}

/// Every answer this league year.
struct OfferAnswersRoom: View {
    @EnvironmentObject private var store: FrontOffice
    let club: Int

    var body: some View {
        List {
            if let career = store.career {
                let answers = career.offerAnswers
                if answers.isEmpty {
                    Text("No answers yet. Each offer you make to a free agent is answered here with a yes or a no and the reason.")
                        .foregroundStyle(.secondary)
                } else {
                    OfferAnswerRows(career: career, club: club, answers: answers)
                }
            }
        }
        .navigationTitle("Offer answers")
    }
}

/// "1 Yes · 2 No", for the link to the latest answers.
enum OfferAnswerTally {
    static func summary(_ answers: [OfferAnswer]) -> String {
        let order: [OfferAnswer.Verdict] = [.yes, .no, .pending, .void]
        return order.compactMap { verdict -> String? in
            let count = answers.filter { $0.verdict == verdict }.count
            return count == 0 ? nil : "\(count) \(verdict.rawValue)"
        }.joined(separator: " · ")
    }
}
