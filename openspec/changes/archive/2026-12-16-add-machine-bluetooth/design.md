# Design

## Context

`AppFeature` is an empty root reducer in an iOS 26-only package built with TCA 1.26.0. See `proposal.md` for the motivation and `specs/` for the required behavior.

The firmware fixes the protocol. It is plain text over an HM-10 module at 9600 baud, one line per command:

| Command sent (ends in `\n`) | Replies (end in `\r\n`) |
|---|---|
| `REG,<name>,<pin>` | `OK,BAL=0`, `ERR,TAKEN`, `ERR,FULL`, `ERR` |
| `LOGIN,<name>,<pin>` | `OK,BAL=<n>`, `ERR` |
| `BAL` | `OK,BAL=<n>`, `ERR` when logged out |
| `BUY,<item>` | `OK,BAL=<n>`, `BUSY`, `ERR` |
| `LOGOUT` | `OK` |
| (none, unrequested) | `REFUND,BAL=<n>` shortly after an accepted `BUY` that cannot be dispensed |

Facts about the firmware that shape the design:

- Replies carry no identifier, so only their order links them to commands.
- `BUY` is acknowledged when paid, not when dispensed. No message says that dispensing finished. The sequence takes 1000 + 600 + 600 + 1000 ms.
- The machine logs out after 2 idle minutes, and when the phone disconnects. It announces neither. `BAL` does not reset the idle timer.
- Credit inserted before login is added to the account just after the `LOGIN` reply, so that reply can be out of date. The next balance check corrects it.
- The longest command, `LOGIN,ABCDEFGH,1234\n`, is 20 bytes, which is exactly one default BLE packet. Commands never need splitting.

## Goals / Non-Goals

**Goals:**
- Run all logic in unit tests without Bluetooth. Only radio code is left to manual checks.
- Make it impossible to charge a user twice through a retry or a mismatched reply.

**Non-Goals:**
- Supporting more than one connected machine, or a machine with a different protocol.
- Reconnecting or logging in again automatically.
- Protecting the PIN. The protocol sends it as plain text, which is accepted for a course demo.

## Decisions

### Three layers, with one dependency for the features

```mermaid
flowchart TD
    Connect[ConnectFeature] --> Client
    Login[LoginFeature] --> Client
    Shop[ShopFeature] --> Client
    Client["MachineClient<br/>dependency"] --> Link["MachineLink<br/>protocol"]
    Client --> Central
    Link --> Transport["MachineTransport<br/>bytes"]
    Transport --> Central["BluetoothCentral<br/>radio"]
    Central <-->|BLE| Machine["HM-10 and PIC18F4520"]
```

| Layer | How it is tested |
|---|---|
| Features | `TestStore` with a fake `MachineClient` |
| `MachineLink` | Plain tests with a fake `MachineTransport` |
| `BluetoothCentral` | By hand on an iPhone |

`MachineClient` is a `@DependencyClient` struct registered in `DependencyValues` as `machineClient`:

```swift
var scan: @Sendable () -> AsyncStream<ScanUpdate> = { .finished }
var connect: @Sendable (_ id: DiscoveredMachine.ID) async throws -> Void
var disconnect: @Sendable () async -> Void
var events: @Sendable () -> AsyncStream<MachineEvent> = { .finished }
var register: @Sendable (_ name: String, _ pin: String) async throws -> Int
var login: @Sendable (_ name: String, _ pin: String) async throws -> Int
var balance: @Sendable () async throws -> Int
var buy: @Sendable (_ item: Int) async throws -> Int
var logout: @Sendable () async throws -> Void
```

- `ScanUpdate` is `.machines([DiscoveredMachine])` or `.unavailable(BluetoothProblem)`, where the problem is `.poweredOff`, `.unauthorized` or `.unsupported`.
- `MachineEvent` is `.refunded(balance: Int)` or `.disconnected`.
- Calls throw `MachineError`: `.refused` (`ERR`), `.nameTaken`, `.full`, `.busy`, `.connectionFailed` or `.disconnected`.
- There is no endpoint for `ADD`, so no feature can top up.

`@DependencyClient` makes any endpoint a test did not override fail that test. This is how tests prove that a request is *not* sent.

*Alternative considered:* a client that exposes raw `send` and `lines`. It would push reply matching into reducers, where every feature would have to repeat it. Putting the matching inside the live client instead would leave the riskiest code untested, which is why `MachineLink` is a separate type.

### `MachineLink` owns framing, ordering and timeouts

`MachineLink` is an actor created for each connection from a `MachineTransport` and a clock. `MachineTransport` is a struct of closures: `send(Data)`, `received` (an `AsyncStream<Data>` that finishes when the link drops) and `disconnect()`.

- **Framing:** a pure `LineBuffer` collects bytes and returns complete lines. A pure `MachineReply(line:)` initializer returns `nil` for unknown text, which is dropped.
- **Ordering:** commands wait in a first-in, first-out queue, and one is sent only when the previous one has been answered. `REFUND` goes to the event stream and never answers a command. A reply that arrives when nothing is waiting is dropped.
- **Cancellation:** cancelling a caller does not free the slot of a command already sent. The link still waits for that reply and discards it. A queued command that has not been sent is removed.
- **Timeout:** after 2 seconds without a reply, the link disconnects and fails every waiting command with `.disconnected`.
- **Wrong kind of reply:** a plain `OK` for a command that expects a balance, or the reverse, means the two sides are out of step. It is handled like a timeout.

*Alternative considered:* keeping the connection after a timeout and sending `BAL` to learn what happened. A late `BUY` reply would then be taken as the answer to `BAL`, and every later reply would be off by one. Closing the link makes the machine log out, so both sides restart clean, and the balance after the next login shows whether the purchase went through.

### A root reducer that switches between three screens

`AppFeature.State` holds an enum-based `screen`: `.connect`, `.login` or `.shop`. Exactly one screen exists at a time, matching the machine's own state (no link, linked, logged in).

```mermaid
stateDiagram-v2
    [*] --> Connect
    Connect --> Login: connected
    Login --> Shop: login or registration accepted
    Login --> Connect: user disconnects
    Shop --> Login: user logs out
    Shop --> Login: machine refuses BAL (message)
    Login --> Connect: connection lost (message)
    Shop --> Connect: connection lost (message)
```

`AppFeature` subscribes to `events` when a connection succeeds and cancels the subscription when it ends, whichever side ended it. It passes refunds to the shop. Child features report transitions through delegate actions.

When a command throws `.disconnected`, child features leave their state untouched and let the `.disconnected` event do the work. Otherwise the shop could clear its pending purchase before `AppFeature` reads it to choose the "may have gone through" message.

### Purchase state in the shop

`ShopFeature` keeps one optional `purchase`: `.buying(item)`, `.dispensing(item)`, `.refunded(item)`, `.busy` or `.notEnoughMoney`.

- Items are disabled during `.buying` and `.dispensing`. The last three are messages that the next purchase replaces.
- The refund event and the `BUY` result reach the reducer through different effects, so either can come first. A refund moves both `.buying` and `.dispensing` to `.refunded`. A `BUY` success is applied only while the state is still `.buying`, so a late one cannot overwrite the refunded balance.
- A refused `BUY` triggers one `balance` request. If it succeeds, the state becomes `.notEnoughMoney`. If it is refused, the user was logged out.
- A balance result that arrives while a purchase is in `.buying` is ignored. It was requested before the purchase, so applying it could replace the newer balance.

The machine's side of a sold-out purchase, which is why a refund can follow an accepted `BUY`:

```mermaid
sequenceDiagram
    participant S as ShopFeature
    participant L as MachineLink
    participant P as PIC18F4520
    S->>L: buy(1)
    L->>P: BUY,1
    P->>P: deduct $10
    P-->>L: OK,BAL=40
    L-->>S: 40
    P->>P: item 1 is sold out, add $10 back
    P-->>L: REFUND,BAL=50
    L-->>S: event refunded(50)
    Note over S: 40 and refunded(50) can be handled in either order
```

### Time and limits

All waiting uses `@Dependency(\.continuousClock)`, and `MachineLink` takes its clock as an argument, so tests drive time with `TestClock`.

| Duration | Value | Where |
|---|---|---|
| Connection attempt | 10 s | `ConnectFeature`, which cancels `connect`. CoreBluetooth never gives up by itself |
| Reply | 2 s | `MachineLink`. Registration, the slowest command, takes well under 0.1 s of EEPROM writes |
| Balance check | every 2 s | `ShopFeature` |
| Dispensing message | 4 s | `ShopFeature` |

### CoreBluetooth stays thin

`BluetoothCentral` wraps `CBCentralManager` and its delegates on one private serial queue. It makes no protocol decisions.

- The manager is created on the first `scan`, because creating it triggers the permission prompt.
- It scans for service `FFE0` and uses characteristic `FFE1` for both directions. Both UUIDs are constants in this file. Filtering by service keeps unrelated devices out of the list.
- `connect` returns only after notifications on `FFE1` are active, so the first reply cannot be missed. If the task is cancelled, it cancels the pending connection.
- It writes without response when the characteristic supports that, and with response otherwise, because HM-10 clones differ.

The app target sets `INFOPLIST_KEY_NSBluetoothAlwaysUsageDescription` in both build configurations.

### A simulated machine for previews and the Simulator

`MachineClient.simulated` is an in-memory machine used as `previewValue`, and as `liveValue` when compiled for the iOS Simulator. New accounts start with $50, since no coins can be inserted, and item 4 is always sold out so that the refund message can be seen. It is not compiled into the live client on a device.

### Files

```
Features/Sources/Features/
  App/            AppFeature, AppView
  Connect/        ConnectFeature, ConnectView
  Login/          LoginFeature, LoginView, Credentials
  Shop/           ShopFeature, ShopView, Item
  Dependencies/MachineClient/
                  MachineClient, MachineClient+Live, MachineClient+Simulated,
                  MachineLink, MachineReply, LineBuffer, BluetoothCentral
```

Tests go in `Features/Tests/FeaturesTests/`, one file per type.

### How it is tested

- **Reducers:** `TestStore` with `machineClient` endpoints overridden per test and a `TestClock`. State that decides what the user sees (messages, enabled items) is computed in `State`, so it can be asserted without SwiftUI.
- **Protocol:** `LineBuffer` and `MachineReply` as plain values. `MachineLink` with a fake transport that records what was sent and lets the test deliver bytes, plus a `TestClock`.
- **Views:** by SwiftUI preview and in the Simulator with the simulated machine.
- **`BluetoothCentral`:** by hand on an iPhone with the real machine, following the checklist in `tasks.md`.

## Risks / Trade-offs

- [The module is an HM-10 clone with other UUIDs, or does not advertise `FFE0`] → Check it with a Bluetooth scanner app before implementing `BluetoothCentral`. UUIDs are constants. If the service is not advertised, scan without the filter and list only named devices.
- [The module does not report `OK+LOST`, so the machine stays logged in after a disconnect] → The next login replaces the previous one, and the machine's 2-minute timeout covers the rest.
- [The machine restarts while the phone is connected] → It has forgotten the login, so the next `BAL` is refused, or its startup text garbles a reply and the timeout closes the link. Both lead to a screen where the user can continue.
- [Several teams use modules named "HMSoft"] → The user can disconnect and choose another. Renaming the module with `AT+NAME` avoids the confusion.
- [Prices are duplicated from the firmware] → They live in one file, `Item`. The machine always charges its own price, and the balance shown comes from the machine.
- [iOS suspends the app in the background] → Accepted. Balance checks pause, and a lost link or machine logout is noticed when the app returns.
- [The machine holds only eight accounts and cannot delete any] → Reuse test accounts during development.
