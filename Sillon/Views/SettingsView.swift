import SwiftUI

struct SettingsView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var player = player
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Fondu enchaîné").font(.app(size: 16, weight: .semibold))
                            Spacer()
                            Text(player.crossfade == 0 ? "Désactivé" : "\(Int(player.crossfade)) s")
                                .font(.app(size: 15, weight: .medium).monospacedDigit())
                                .foregroundStyle(player.crossfade == 0 ? Theme.secondary : Theme.accent)
                                .accessibilityIdentifier("crossfade-value")
                        }
                        Slider(value: $player.crossfade, in: 0...12, step: 1)
                            .accessibilityIdentifier("crossfade-slider")
                        Text("Les titres se fondent l'un dans l'autre pendant ce nombre de secondes.")
                            .font(.app(size: 13)).foregroundStyle(Theme.secondary)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Theme.elevated)
                } header: {
                    Text("Lecture").font(.app(size: 13, weight: .bold)).foregroundStyle(Theme.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("OK") { dismiss() }.bold().accessibilityIdentifier("settings-done") } }
        }
    }
}
