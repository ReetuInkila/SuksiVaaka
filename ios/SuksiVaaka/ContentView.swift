import SwiftUI

struct ContentView: View {
    @Environment(ScaleManager.self) private var scale
    @State private var showCalibration = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                ConnectionBadge(state: scale.state)

                Spacer()

                if let m = scale.measurement {
                    if m.isCalibrated {
                        Text("Puristusvoima")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Text(m.kg, format: .number.precision(.fractionLength(1)))
                            .font(.system(size: 96, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(.default, value: m.kg)
                        Text("kg")
                            .font(.title)
                            .foregroundStyle(.secondary)

                        HStack {
                            Text("Huippu: \(scale.peakKg, format: .number.precision(.fractionLength(1))) kg")
                                .monospacedDigit()
                            Button("Nollaa huippu") { scale.resetPeak() }
                                .buttonStyle(.bordered)
                        }
                        .padding(.top)
                    } else {
                        ContentUnavailableView(
                            "Ei kalibroitu",
                            systemImage: "scalemass",
                            description: Text("Kalibroi vaaka tunnetulla kuormalla.\nRaakalukema: \(m.raw)"))
                    }
                } else if scale.state == .connected {
                    ProgressView("Odotetaan mittausta…")
                } else {
                    ContentUnavailableView(
                        "Ei yhteyttä",
                        systemImage: "antenna.radiowaves.left.and.right.slash",
                        description: Text("Kytke SuksiVaaka päälle ja pidä puhelin lähellä."))
                }

                Spacer()

                HStack(spacing: 16) {
                    Button {
                        scale.tare()
                    } label: {
                        Label("Nollaa", systemImage: "arrow.counterclockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        showCalibration = true
                    } label: {
                        Label("Kalibroi", systemImage: "tuningfork")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .controlSize(.large)
                .disabled(scale.state != .connected)

                if let response = scale.lastResponse, !showCalibration {
                    ResponseText(text: response)
                }
            }
            .padding()
            .navigationTitle("SuksiVaaka")
            .sheet(isPresented: $showCalibration) {
                CalibrationView()
            }
        }
    }
}

struct ConnectionBadge: View {
    let state: ScaleManager.State

    var body: some View {
        Label(text, systemImage: icon)
            .font(.subheadline)
            .foregroundStyle(state == .connected ? .green : .secondary)
    }

    private var text: String {
        switch state {
        case .bluetoothOff: "Bluetooth pois päältä"
        case .unauthorized: "Bluetooth-lupa puuttuu (Asetukset)"
        case .scanning: "Etsitään vaakaa…"
        case .connecting: "Yhdistetään…"
        case .connected: "Yhdistetty"
        }
    }

    private var icon: String {
        state == .connected ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right"
    }
}

struct ResponseText: View {
    let text: String

    var body: some View {
        let isError = text.hasPrefix("VIRHE")
        Label(text, systemImage: isError ? "exclamationmark.triangle.fill" : "checkmark.circle")
            .font(.footnote)
            .foregroundStyle(isError ? .red : .secondary)
    }
}

#Preview {
    ContentView()
        .environment(ScaleManager())
}
