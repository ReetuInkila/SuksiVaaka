import CoreBluetooth
import Foundation

/// BLE-protokolla. Pidä samana kuin laiteohjelmassa (src/main.cpp).
enum BLEProtocol {
    static let service = CBUUID(string: "7d0e1000-5a1b-4c8e-9f3a-2b6d8c4e1a00")
    /// read/notify, 12 tavua LE: int32 raw, float32 kg, float32 kerroin (0 = ei kalibroitu)
    static let measurement = CBUUID(string: "7d0e1001-5a1b-4c8e-9f3a-2b6d8c4e1a00")
    /// write, UTF-8: "t" = taaraus, "c <kg>" = kalibrointi
    static let command = CBUUID(string: "7d0e1002-5a1b-4c8e-9f3a-2b6d8c4e1a00")
    /// read/notify, UTF-8: "OK ..." tai "VIRHE: ..."
    static let response = CBUUID(string: "7d0e1003-5a1b-4c8e-9f3a-2b6d8c4e1a00")
}

struct ScaleReading: Equatable {
    let raw: Int32
    let kg: Float
    let factor: Float

    var isCalibrated: Bool { factor != 0 }

    init?(data: Data) {
        guard data.count >= 12 else { return nil }
        raw = data.withUnsafeBytes { Int32(littleEndian: $0.loadUnaligned(fromByteOffset: 0, as: Int32.self)) }
        kg = data.withUnsafeBytes { Float(bitPattern: UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self))) }
        factor = data.withUnsafeBytes { Float(bitPattern: UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 8, as: UInt32.self))) }
    }
}
