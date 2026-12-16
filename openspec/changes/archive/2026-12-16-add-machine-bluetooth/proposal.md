# Proposal

## Why

The app exists to operate the PIC18F4520 course vending machine from an iPhone, but today it is an empty shell. The machine's firmware already accepts commands through its HM-10 Bluetooth module, so the app can now be built against a working protocol and shown in the course demo.

## What Changes

- Find nearby vending machines over Bluetooth, let the user pick one, and connect to it. The user can disconnect to choose another.
- Register an account on the machine, log in to an existing one, and log out.
- Show the account balance and keep it current, so a coin inserted at the machine appears on the phone.
- Buy one of the machine's four items and show whether it is being dispensed, was refunded, or was refused.
- Return to the right screen when the connection drops or the machine logs the user out.
- Run against a simulated machine in SwiftUI previews and the iOS Simulator, which have no Bluetooth.

Not in scope:

- Topping up from the app. The firmware's `ADD` command creates money without payment, so the app never sends it. Money enters only as coins at the machine.
- Changing the firmware. The app works with the protocol as it is.
- Saved logins, Bluetooth in the background, stock levels and purchase history.

## Capabilities

### New Capabilities

- `machine-connection`: finding, connecting to and losing a vending machine over Bluetooth, and exchanging commands and replies with it reliably.
- `machine-account`: registering, logging in and out, and keeping the displayed balance current.
- `machine-purchase`: showing the items, buying one, and reporting the outcome.

### Modified Capabilities

None.

## Impact

- **Code:** new features and a machine client in the `Features` package. `AppFeature` and `AppView` change from placeholders to the root that switches between screens.
- **Project:** the app target gains a Bluetooth usage description, without which iOS terminates the app when it first uses Bluetooth.
- **Dependencies:** none added. CoreBluetooth ships with iOS, and TCA already includes `swift-dependencies`.
- **Firmware:** no change. The app depends on the protocol in the `vending-machine` repository's `vending_machine.X/bt.h` and `bt.c`, as of commit `0a15344`.
- **Testing:** the Bluetooth radio code can be checked only on a real iPhone with the real machine.
