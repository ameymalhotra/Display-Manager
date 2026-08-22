import SwiftUI

/// Menu bar glyph — same outline as the app icon, rendered in primary color for light/dark menu bars.
struct MenuBarDisplayIcon: View {
    private let lineWidth: CGFloat = 1.15

    var body: some View {
        DisplayOutlineShape()
            .stroke(
                Color.primary,
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            )
            .frame(width: 17, height: 15)
            .accessibilityLabel("Display Manager")
    }
}

#Preview {
    HStack(spacing: 24) {
        MenuBarDisplayIcon()
            .padding(8)
            .background(Color(white: 0.92))
        MenuBarDisplayIcon()
            .padding(8)
            .background(Color(white: 0.15))
    }
}
