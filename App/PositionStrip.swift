import SwiftUI

/// Every position as a tappable chip, offense on the first row and defense and kickers on the second, so a
/// position is one tap away and none hides in a menu (#283). The depth chart and the free agent list share
/// it. At accessibility text sizes the grid narrows to four columns so each label keeps its size.
struct PositionStrip: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var selection: Position

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: typeSize.isAccessibilitySize ? 4 : 7)
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(Position.allCases) { position in
                let selected = position == selection
                Button { selection = position } label: {
                    Text(position.rawValue).font(.subheadline.weight(.semibold))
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
                .accessibilityIdentifier("position-chip-\(position.rawValue)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
    }
}
