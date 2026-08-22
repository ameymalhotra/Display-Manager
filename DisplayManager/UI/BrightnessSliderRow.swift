import SwiftUI

struct BrightnessSliderRow: View {
    let title: String
    let subtitle: String
    @Binding var value: Double
    let enabled: Bool
    let onEditingChanged: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: $value,
                in: 0...1,
                onEditingChanged: onEditingChanged
            )
            .disabled(!enabled)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
        .opacity(enabled ? 1 : 0.55)
    }
}
