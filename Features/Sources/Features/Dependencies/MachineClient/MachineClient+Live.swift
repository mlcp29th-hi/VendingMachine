// MachineClient 的實際版本：用藍牙連真正的販賣機。

extension MachineClient {
    /// 透過藍牙連接的真正販賣機。
    static func live() -> MachineClient {
        let central = BluetoothCentral()
        var client = MachineClient()
        client.scan = { central.scan() }
        client.connect = { try await central.connect(id: $0) }
        client.disconnect = { await central.disconnect() }
        client.events = { central.events() }
        client.sendCommands(over: { try central.activeLink() })
        return client
    }
}
