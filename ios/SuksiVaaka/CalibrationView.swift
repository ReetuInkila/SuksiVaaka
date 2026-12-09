import SwiftUI

/// Kaksivaiheinen kalibrointi: 1) nollaus ilman kuormaa, 2) tunnettu kuorma.
struct CalibrationView: View {
    @Environment(ScaleManager.self) private var scale
    @Environment(\.dismiss) private var dismiss

    @State private var knownKg: Double?
    @State private var tared = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Poista kaikki kuorma kennolta ja nollaa vaaka.")
                    Button(tared ? "Nollattu ✓" : "Nollaa") {
                        scale.tare()
                        tared = true
                    }
                    .disabled(scale.isBusy)
                } header: {
                    Text("1. Nollaus")
                }

                Section {
                    Text("Kuormita kennoa tunnetulla voimalla ja syötä se kiloina.")
                    TextField("Kuorma (kg)", value: $knownKg, format: .number)
                        .keyboardType(.decimalPad)
                        .focused($fieldFocused)
                    Button("Kalibroi") {
                        fieldFocused = false
                        if let knownKg { scale.calibrate(knownKg: knownKg) }
                    }
                    .disabled(!tared || (knownKg ?? 0) <= 0 || scale.isBusy)
                } header: {
                    Text("2. Tunnettu kuorma")
                } footer: {
                    if let m = scale.measurement {
                        Text("Raakalukema nyt: \(m.raw)")
                            .monospacedDigit()
                    }
                }

                if scale.isBusy {
                    Section { ProgressView("Odotetaan vaakaa…") }
                } else if let response = scale.lastResponse {
                    Section {
                        ResponseText(text: response)
                        if let m = scale.measurement, m.isCalibrated, response.contains("Kalibroitu") {
                            Text("Kerroin: \(m.factor, format: .number.precision(.fractionLength(1))) lukemaa/kg")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Kalibrointi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Valmis") { dismiss() }
                }
            }
        }
    }
}
