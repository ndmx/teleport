import SwiftUI

struct PresetView: View {
    let presets: [LocationPreset]
    let selectedPresetID: String?
    let isBusy: Bool
    let onSelect: (LocationPreset) -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 150), spacing: 10)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(presets) { preset in
                Button {
                    onSelect(preset)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(preset.name)
                            .font(.headline)
                            .lineLimit(1)
                        Text(String(format: "%.4f, %.4f", preset.latitude, preset.longitude))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .tint(selectedPresetID == preset.id ? .accentColor : .secondary)
                .disabled(isBusy)
            }
        }
    }
}
