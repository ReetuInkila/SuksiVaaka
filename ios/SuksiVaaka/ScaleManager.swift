import CoreBluetooth
import Foundation
import Observation

/// Hoitaa BLE-yhteyden SuksiVaaka-laitteeseen: etsii, yhdistää automaattisesti,
/// vastaanottaa mittaukset ja lähettää komennot.
@Observable
final class ScaleManager: NSObject {
    enum State: Equatable {
        case bluetoothOff
        case unauthorized
        case scanning
        case connecting
        case connected
    }

    private(set) var state: State = .bluetoothOff
    private(set) var measurement: ScaleReading?
    private(set) var peakKg: Float = 0
    /// Viimeisin laitteen vastaus komentoon ("OK ..." / "VIRHE: ...")
    private(set) var lastResponse: String?
    private(set) var isBusy = false

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var commandChar: CBCharacteristic?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: Komennot

    func tare() {
        send("t")
    }

    func calibrate(knownKg: Double) {
        send(String(format: "c %.3f", knownKg))
    }

    func resetPeak() {
        peakKg = 0
    }

    private func send(_ command: String) {
        guard let peripheral, let commandChar, let data = command.data(using: .utf8) else { return }
        lastResponse = nil
        isBusy = true
        peripheral.writeValue(data, for: commandChar, type: .withResponse)
    }

    // MARK: Yhteys

    private func startScan() {
        guard central.state == .poweredOn else { return }
        state = .scanning
        central.scanForPeripherals(withServices: [BLEProtocol.service])
    }

    private func reset() {
        peripheral = nil
        commandChar = nil
        measurement = nil
        isBusy = false
    }
}

extension ScaleManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            startScan()
        case .unauthorized:
            reset()
            state = .unauthorized
        default:
            reset()
            state = .bluetoothOff
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        central.stopScan()
        self.peripheral = peripheral
        peripheral.delegate = self
        state = .connecting
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([BLEProtocol.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        reset()
        startScan()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        reset()
        startScan()
    }
}

extension ScaleManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == BLEProtocol.service }) else { return }
        peripheral.discoverCharacteristics(
            [BLEProtocol.measurement, BLEProtocol.command, BLEProtocol.response], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] {
            switch c.uuid {
            case BLEProtocol.measurement, BLEProtocol.response:
                peripheral.setNotifyValue(true, for: c)
            case BLEProtocol.command:
                commandChar = c
            default:
                break
            }
        }
        state = .connected
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }
        switch characteristic.uuid {
        case BLEProtocol.measurement:
            guard let m = ScaleReading(data: data) else { return }
            measurement = m
            if m.isCalibrated { peakKg = max(peakKg, m.kg) }
        case BLEProtocol.response:
            guard let text = String(data: data, encoding: .utf8), !text.isEmpty else { return }
            lastResponse = text
            isBusy = false
        default:
            break
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            lastResponse = "VIRHE: \(error.localizedDescription)"
            isBusy = false
        }
    }
}
