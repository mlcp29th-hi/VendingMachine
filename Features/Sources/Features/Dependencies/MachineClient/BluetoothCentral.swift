// 用 Core Bluetooth 掃描、連線販賣機的 HM-10 藍牙模組，並收發原始資料。
// 指令和回覆的規則不在這裡，由 MachineLink 處理。

@preconcurrency import CoreBluetooth
import Foundation

/// 找到並連上販賣機的 HM-10 藍牙模組，負責收發位元組，不處理通訊協定。
///
/// 所有 Core Bluetooth 物件都只在 `queue` 上存取，所以可以安全地跨執行緒共用。
final class BluetoothCentral: NSObject, @unchecked Sendable {
    /// HM-10 預設的服務，以及它唯一的特徵，收發都用這個特徵。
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

    // MARK: 掃描

    /// 開始掃描販賣機，回報找到的販賣機或藍牙無法使用的原因，直到串流結束。
    func scan() -> AsyncStream<ScanUpdate> {
        AsyncStream { continuation in
            let token = UUID()
            queue.async { [self] in
                scanContinuation = continuation
                scanToken = token
                found = [:]
                // 建立 manager 時 iOS 才會詢問藍牙權限。
                if central == nil { central = CBCentralManager(delegate: self, queue: queue) }
                if let central, central.state != .unknown { publish(state: central.state) }
            }
            continuation.onTermination = { [self] _ in
                // 可能已經有較新的掃描開始了，不能把它停掉。
                queue.async { [self] in
                    guard scanToken == token else { return }
                    scanContinuation = nil
                    central?.stopScan()
                }
            }
        }
    }

    /// 依照藍牙的狀態開始掃描，或回報無法使用的原因。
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

    /// 目前找到的販賣機，依名稱排序，讓清單順序固定。
    private func machines() -> [DiscoveredMachine] {
        found
            .map { DiscoveredMachine(id: $0.key, name: $0.value.name) }
            .sorted { ($0.name ?? "", $0.id.uuidString) < ($1.name ?? "", $1.id.uuidString) }
    }

    // MARK: 連線

    /// 連到掃描時找到的販賣機，直到可以收發指令才返回。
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

    /// 連線失敗：取消連線並回報錯誤。
    private func failConnecting(_ error: any Error) {
        guard let continuation = connecting else { return }
        connecting = nil
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        characteristic = nil
        continuation.resume(throwing: error)
    }

    /// 連線完成：建立 MachineLink 來收發指令。
    ///
    /// 這時特徵的通知已經打開，所以不會漏掉販賣機的第一個回覆。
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

    // MARK: 使用連線

    /// 目前連線的 MachineLink；沒有連線時丟出錯誤。
    func activeLink() throws -> MachineLink {
        guard let link = queue.sync(execute: { self.link }) else {
            throw MachineError.disconnected
        }
        return link
    }

    /// 目前連線的事件，例如退款和斷線。
    func events() -> AsyncStream<MachineEvent> {
        queue.sync { link?.events ?? AsyncStream { $0.finish() } }
    }

    /// 中斷目前的連線。
    func disconnect() async {
        let link = queue.sync { self.link }
        await link?.disconnect()
    }

    /// 把資料寫給販賣機，超過一個封包的長度時分段寫出。
    private func write(_ data: Data) {
        guard let peripheral, let characteristic else { return }
        // 不同廠牌的 HM-10 相容模組接受的寫入方式不同。
        let type: CBCharacteristicWriteType =
            characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        // 最長的指令是 20 個位元組，放得進一個封包，但仍然不寫超過允許的長度。
        let size = max(1, min(20, peripheral.maximumWriteValueLength(for: type)))
        var start = data.startIndex
        while start < data.endIndex {
            let end = data.index(start, offsetBy: size, limitedBy: data.endIndex) ?? data.endIndex
            peripheral.writeValue(data[start..<end], for: characteristic, type: type)
            start = end
        }
    }
}

// MARK: 藍牙事件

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
        // 結束封包串流，MachineLink 就會自行關閉並回報連線中斷。
        received?.finish()
        received = nil
        link = nil
        self.peripheral = nil
        characteristic = nil
        failConnecting(MachineError.connectionFailed)
    }
}

// 連線後依序：找服務 → 找特徵 → 打開通知 → 連線完成。收到的資料交給 MachineLink。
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
