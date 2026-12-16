@preconcurrency import CoreBluetooth
import Foundation

/// Finds and connects to the machine's HM-10 Bluetooth module, and moves bytes to and from it.
/// It makes no protocol decisions: `MachineLink` does.
///
/// Every CoreBluetooth object is touched on `queue` only, which is what makes this safe to share.
final class BluetoothCentral: NSObject, @unchecked Sendable {
    /// The HM-10's default service, and its one characteristic that carries both directions.
    static let service = CBUUID(string: "FFE0")
    static let characteristic = CBUUID(string: "FFE1")

    private let queue = DispatchQueue(label: "BluetoothCentral")
    private var central: CBCentralManager?

    private var scanContinuation: AsyncStream<ScanUpdate>.Continuation?
    private var scanToken: UUID?
    private var found: [UUID: (peripheral: CBPeripheral, name: String?)] = [:]

    private var connecting: CheckedContinuation<Void, any Error>?
    private var peripheral: CBPeripheral?
    private var characteristic: CBCharacteristic?
    private var received: AsyncStream<Data>.Continuation?
    private var link: MachineLink?

    // MARK: Scanning

    func scan() -> AsyncStream<ScanUpdate> {
        AsyncStream { continuation in
            let token = UUID()
            queue.async { [self] in
                scanContinuation = continuation
                scanToken = token
                found = [:]
                // Creating the manager is what asks the user for permission.
                if central == nil { central = CBCentralManager(delegate: self, queue: queue) }
                if let central, central.state != .unknown { publish(state: central.state) }
            }
            continuation.onTermination = { [self] _ in
                // A newer scan may have started already, and it must not be stopped.
                queue.async { [self] in
                    guard scanToken == token else { return }
                    scanContinuation = nil
                    central?.stopScan()
                }
            }
        }
    }

    private func publish(state: CBManagerState) {
        guard let scanContinuation else { return }
        switch state {
        case .poweredOn:
            central?.scanForPeripherals(withServices: [Self.service])
            scanContinuation.yield(.machines(machines()))
        case .poweredOff:
            found = [:]
            scanContinuation.yield(.unavailable(.poweredOff))
        case .unauthorized:
            scanContinuation.yield(.unavailable(.unauthorized))
        case .unsupported:
            scanContinuation.yield(.unavailable(.unsupported))
        case .resetting, .unknown:
            break
        @unknown default:
            break
        }
    }

    private func machines() -> [DiscoveredMachine] {
        found
            .map { DiscoveredMachine(id: $0.key, name: $0.value.name) }
            .sorted { ($0.name ?? "", $0.id.uuidString) < ($1.name ?? "", $1.id.uuidString) }
    }

    // MARK: Connecting

    func connect(id: UUID) async throws {
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                queue.async { [self] in
                    guard connecting == nil, let central, let machine = found[id] else {
                        continuation.resume(throwing: MachineError.connectionFailed)
                        return
                    }
                    connecting = continuation
                    peripheral = machine.peripheral
                    characteristic = nil
                    central.stopScan()
                    central.connect(machine.peripheral)
                }
            }
        } onCancel: {
            queue.async { [self] in failConnecting(CancellationError()) }
        }
    }

    private func failConnecting(_ error: any Error) {
        guard let continuation = connecting else { return }
        connecting = nil
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        characteristic = nil
        continuation.resume(throwing: error)
    }

    /// Notifications are on, so the machine's first reply cannot be missed.
    private func finishConnecting() {
        guard let continuation = connecting else { return }
        connecting = nil

        let (packets, receivedContinuation) = AsyncStream.makeStream(of: Data.self)
        received = receivedContinuation
        let transport = MachineTransport(
            send: { [self] data in queue.async { [self] in write(data) } },
            received: packets,
            disconnect: { [self] in
                queue.async { [self] in
                    if let peripheral { central?.cancelPeripheralConnection(peripheral) }
                }
            }
        )
        link = MachineLink(transport: transport, clock: ContinuousClock())
        continuation.resume()
    }

    // MARK: Using the connection

    func activeLink() throws -> MachineLink {
        guard let link = queue.sync(execute: { self.link }) else {
            throw MachineError.disconnected
        }
        return link
    }

    func events() -> AsyncStream<MachineEvent> {
        queue.sync { link?.events ?? AsyncStream { $0.finish() } }
    }

    func disconnect() async {
        let link = queue.sync { self.link }
        await link?.disconnect()
    }

    private func write(_ data: Data) {
        guard let peripheral, let characteristic else { return }
        // HM-10 clones differ in which kind of write they accept.
        let type: CBCharacteristicWriteType =
            characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        // The longest command is 20 bytes, which fits one packet, but never write more than allowed.
        let size = max(1, min(20, peripheral.maximumWriteValueLength(for: type)))
        var start = data.startIndex
        while start < data.endIndex {
            let end = data.index(start, offsetBy: size, limitedBy: data.endIndex) ?? data.endIndex
            peripheral.writeValue(data[start..<end], for: characteristic, type: type)
            start = end
        }
    }
}

extension BluetoothCentral: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        publish(state: central.state)
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        found[peripheral.identifier] = (peripheral, name)
        scanContinuation?.yield(.machines(machines()))
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripheral.discoverServices([Self.service])
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: (any Error)?
    ) {
        failConnecting(MachineError.connectionFailed)
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: (any Error)?
    ) {
        guard peripheral.identifier == self.peripheral?.identifier else { return }
        // Ending the packets makes the link close itself and report the loss.
        received?.finish()
        received = nil
        link = nil
        self.peripheral = nil
        characteristic = nil
        failConnecting(MachineError.connectionFailed)
    }
}

extension BluetoothCentral: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == Self.service })
        else { return failConnecting(MachineError.connectionFailed) }
        peripheral.discoverCharacteristics([Self.characteristic], for: service)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: (any Error)?
    ) {
        guard
            error == nil,
            let characteristic = service.characteristics?.first(where: { $0.uuid == Self.characteristic })
        else { return failConnecting(MachineError.connectionFailed) }
        self.characteristic = characteristic
        peripheral.setNotifyValue(true, for: characteristic)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard error == nil, characteristic.isNotifying else {
            return failConnecting(MachineError.connectionFailed)
        }
        finishConnecting()
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard error == nil, let value = characteristic.value else { return }
        received?.yield(value)
    }
}
