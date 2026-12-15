extension MachineClient {
    /// The real machine, over Bluetooth.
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
