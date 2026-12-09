import SwiftUI

/// The short line that says a move went through ("Claim filed for Jordan Tate"), shown once over the screen (#536).
struct ActionToast: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

/// A move that cannot be undone, as the sheet that asks first (#535): what happens, the roster or cap
/// consequence as figures, then one button that does it and one that backs out. The GM's choice is never
/// changed here, only confirmed.
struct MoveConfirmation: Identifiable {
    let id = UUID()
    /// The sheet's title, such as "Accept trade".
    var title: String
    /// What happens, in a sentence or two.
    var summary: String
    /// The consequence as label and value rows.
    var figures: [(label: String, value: String)] = []
    /// Longer lists under their own heading, such as each side of a trade.
    var lists: [(heading: String, lines: [String])] = []
    /// The button that makes the move, such as "Draft Jordan Tate".
    var confirm: String
    /// The button that backs out, such as "Keep the offer open".
    var keep: String = "Cancel"
    var destructive = false
    var action: () -> Void
}

/// The one confirmation sheet, in the release sheet's style.
struct MoveConfirmationSheet: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let move: MoveConfirmation

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(verbatim: move.summary).font(.subheadline)
                        .accessibilityIdentifier("confirm-move-summary")
                    ForEach(Array(move.figures.enumerated()), id: \.offset) { _, figure in
                        LabeledContent(figure.label, value: figure.value)
                    }
                }
                ForEach(Array(move.lists.enumerated()), id: \.offset) { _, list in
                    if !list.lines.isEmpty {
                        Section(list.heading) {
                            ForEach(Array(list.lines.enumerated()), id: \.offset) { _, line in
                                Text(verbatim: line).font(.subheadline)
                            }
                        }
                    }
                }
            }
            // Pinned, so the button that makes the move is on screen however long the lists above it run.
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 6) {
                    Text("This cannot be undone.").font(.footnote).foregroundStyle(Color.secondary)
                    Button {
                        dismiss()
                        move.action()
                    } label: {
                        if move.destructive {
                            Text(verbatim: move.confirm).fontWeight(.semibold).foregroundStyle(Color.white)
                                .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 44)
                        } else {
                            Text(verbatim: move.confirm).fontWeight(.semibold).prominentLabel()
                                .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(move.destructive ? Color.red : Color("PitchAccent"))
                    .disabled(store.busy)
                    .accessibilityIdentifier("confirm-move")
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(.bar)
            }
            .navigationTitle(move.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(move.keep) { dismiss() }.accessibilityIdentifier("keep-move")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Why an action is greyed out, in words under it (#535).
struct DisabledReason: View {
    let text: String

    var body: some View {
        Text(verbatim: text).font(.footnote).foregroundStyle(Color.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Draws the store's toast at the top of the screen for a few seconds. It never takes a tap, and VoiceOver hears
/// it as an announcement instead of finding a new element over the navigation bar.
private struct ActionToastHost: ViewModifier {
    @EnvironmentObject var store: FrontOffice
    /// UI tests pass `-toastsReadable YES` to find the banner by its identifier.
    @AppStorage("toastsReadable") private var readable = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let toast = store.toast {
                    Label {
                        Text(verbatim: toast.text).font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.gain)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: 420)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
                    .padding(.horizontal, 16).padding(.top, 4)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .combine)
                    .accessibilityHidden(!readable)
                    .accessibilityIdentifier("action-toast")
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(toast.id)
                    .task(id: toast.id) {
                        AccessibilityNotification.Announcement(toast.text).post()
                        try? await Task.sleep(for: .seconds(readable ? 6 : 3))
                        if !Task.isCancelled, store.toast?.id == toast.id { store.toast = nil }
                    }
                }
            }
            .animation(.easeOut(duration: 0.2), value: store.toast)
    }
}

private struct MoveConfirmationHost: ViewModifier {
    @EnvironmentObject var store: FrontOffice
    @Binding var pending: MoveConfirmation?

    func body(content: Content) -> some View {
        content.sheet(item: $pending) { MoveConfirmationSheet(move: $0).environmentObject(store) }
    }
}

extension View {
    /// Asks before a move that cannot be undone. Set the binding to open the sheet.
    func confirmsMove(_ pending: Binding<MoveConfirmation?>) -> some View {
        modifier(MoveConfirmationHost(pending: pending))
    }

    /// Shows the store's success banner over this screen. The app's root has it; a sheet that stays open after
    /// an edit adds it too, since a sheet covers the root.
    func actionToasts() -> some View { modifier(ActionToastHost()) }
}

extension Career {
    /// The sheet that asks before the franchise tag is used: its price, the room it leaves and the deadline.
    func tagConfirmation(for player: Athlete, action: @escaping () -> Void) -> MoveConfirmation? {
        guard let tag = franchiseTagQuote(for: player) else { return nil }
        return MoveConfirmation(
            title: "Franchise tag",
            summary: "You use this year's franchise tag on \(player.name). \(FranchiseTagQuote.extensionDeadline)",
            figures: [(label: "Tag contract", value: tag.terms), (label: "Cap", value: tag.budget)],
            confirm: "Apply franchise tag", action: action)
    }
}
