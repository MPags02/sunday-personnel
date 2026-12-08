import SwiftUI

/// Every position as a tappable chip, offense on the first row and defense and kickers on the second, so a
/// position is one tap away and none hides in a menu (#283). The depth chart and the free agent list share
/// it. At accessibility text sizes the grid narrows to four columns so each label keeps its size.
struct PositionStrip: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding private var selection: Position?
    /// The title of a chip that shows every position at once (#480). Nil leaves that chip out.
    private let all: String?

    init(selection: Binding<Position>) {
        _selection = Binding(get: { selection.wrappedValue }, set: { if let position = $0 { selection.wrappedValue = position } })
        all = nil
    }

    /// A strip with a leading chip for every position. A nil selection is that chip.
    init(selection: Binding<Position?>, all: String) {
        _selection = selection
        self.all = all
    }

    private func chip(_ title: String, selected: Bool, pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            Text(verbatim: title).font(.subheadline.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                // A little inset lets "EDGE" scale down before it touches the chip's edges.
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
                .background(selected ? Color.primary : Color(uiColor: .tertiarySystemFill),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        // Borderless lets each chip take its own tap inside one list row.
        .buttonStyle(.borderless)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: typeSize.isAccessibilitySize ? 4 : 7)
        VStack(spacing: 6) {
            if let all {
                chip(all, selected: selection == nil) { selection = nil }
                    .accessibilityIdentifier("position-chip-All")
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Position.allCases) { position in
                    chip(position.rawValue, selected: position == selection) { selection = position }
                        .accessibilityIdentifier("position-chip-\(position.rawValue)")
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
    }
}
