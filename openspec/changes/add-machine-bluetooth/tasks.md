# Tasks

Each RED task is complete when its tests fail on their expectations, and each GREEN task when all unit tests pass (command in `AGENTS.md`).

Work through the groups in order. Only groups 22 and 23 need the hardware, and group 22 can start any time after group 4:

```mermaid
flowchart LR
    A["1-4<br/>Protocol and client"] --> B["5-9<br/>Connection"]
    B --> C["10-12<br/>Login"]
    C --> D["13-20<br/>Shop"]
    D --> E["21<br/>Simulated machine"]
    E --> G["23<br/>Final check"]
    A --> F["22<br/>Real Bluetooth"]
    F --> G
```

## 1. Read replies from bytes

- [x] 1.1 RED: test `LineBuffer` and `MachineReply` for *Reply split across packets*, *Two replies in one packet*, *Unknown text* and *Malformed balance*, plus one test that parses every reply in the design's protocol table
- [x] 1.2 GREEN: implement `LineBuffer` and `MachineReply`

## 2. Send one command at a time

- [x] 2.1 RED: test `MachineLink` with a fake transport for *Two commands issued together*, *Refund arrives while waiting* and *Waiting request is abandoned*
- [x] 2.2 GREEN: implement the `MachineLink` queue, reply matching, refund events and cancellation

## 3. Close the link when a reply is missing

- [x] 3.1 RED: test `MachineLink` with a `TestClock` for *Purchase gets no reply* and *Commands still waiting when the link closes*, plus a reply of the wrong kind
- [x] 3.2 GREEN: implement the 2-second timeout and the failure of waiting commands

## 4. Define the machine client

- [x] 4.1 RED: test the link-backed `MachineClient` endpoints: the exact text sent for each command, with names in uppercase, and the error for each refusal. Covers the machine's side of *Name is taken*, *Machine is full* and *Machine is busy*
- [x] 4.2 GREEN: add `MachineClient` as a `@DependencyClient` and map its command endpoints onto `MachineLink`

## 5. List nearby machines

- [x] 5.1 RED: test `ConnectFeature` for *Two machines are nearby* and *A machine has no name*
- [x] 5.2 GREEN: implement scanning in `ConnectFeature`
- [x] 5.3 Add `ConnectView` with the list, and check it in a preview

## 6. Explain unavailable Bluetooth

- [x] 6.1 RED: test `ConnectFeature` for *Bluetooth is off*, *Permission is denied*, *Device has no Bluetooth* and *Bluetooth is turned on afterwards*
- [x] 6.2 GREEN: implement the messages and show them in `ConnectView`, checking each in a preview

## 7. Connect to a machine

- [x] 7.1 RED: test `ConnectFeature` for *Connection fails*, *Connection takes too long* and *Second selection while connecting*, and `AppFeature` for *Connection succeeds*
- [x] 7.2 GREEN: implement connecting in `ConnectFeature`, and the `screen` enum in `AppFeature` with an empty `LoginFeature`. Switch screens in `AppView`

## 8. Return when the connection is lost

- [x] 8.1 RED: test `AppFeature` for *Connection drops on the login screen*
- [x] 8.2 GREEN: subscribe to `events` in `AppFeature` and return to the connection screen with the message

## 9. Disconnect from the login screen

- [x] 9.1 RED: test `AppFeature` for *Wrong machine chosen*
- [x] 9.2 GREEN: implement disconnecting in `LoginFeature` and `AppFeature`

## 10. Check credentials

- [x] 10.1 RED: test `Credentials` for *Valid credentials*, *Invalid names* and *Invalid PINs*, using parameterized tests
- [x] 10.2 GREEN: implement `Credentials` and use it in `LoginFeature` to enable the actions
- [x] 10.3 Add `LoginView` with the name and PIN fields and the log in, register and disconnect actions, and check it in a preview

## 11. Log in

- [x] 11.1 RED: test `LoginFeature` for *Wrong name or PIN* and *Repeated tap*, and `AppFeature` for *Login succeeds*
- [x] 11.2 GREEN: implement logging in, with a `ShopFeature` that holds the name and balance

## 12. Register

- [x] 12.1 RED: test `LoginFeature` for *Name is taken* and *Machine is full*, and `AppFeature` for *Registration succeeds*
- [x] 12.2 GREEN: implement registering

## 13. Show items and what is affordable

- [x] 13.1 RED: test `ShopFeature.State` for *Shop screen opens*, *Balance covers some items*, *Coin makes an item affordable* and *New account with no money*
- [x] 13.2 GREEN: implement `Item`, item availability and the insert-coins hint
- [x] 13.3 Add `ShopView` with the balance, hint and items, and check in a preview that it offers no top-up

## 14. Keep the balance current

- [x] 14.1 RED: test `ShopFeature` with a `TestClock` for *Coin inserted at the machine*
- [x] 14.2 GREEN: implement the 2-second balance check

## 15. Log out

- [x] 15.1 RED: test `AppFeature` for *Logout* and *Checks stop after logging out*
- [x] 15.2 GREEN: implement logging out, with its action in `ShopView`

## 16. Notice when the machine logs the user out

- [x] 16.1 RED: test `AppFeature` for *Idle user is logged out*
- [x] 16.2 GREEN: return to the login screen with the message when a balance check is refused

## 17. Buy an item

- [x] 17.1 RED: test `ShopFeature` for *Purchase succeeds*, *Dispensing message ends* and *Tap during a purchase*, plus that a balance result arriving while a purchase awaits its reply is ignored
- [x] 17.2 GREEN: implement buying and the 4-second dispensing message, and show it in `ShopView`

## 18. Report refunds

- [x] 18.1 RED: test `AppFeature` for *Sold-out item* and *Refund is handled before the acceptance*
- [x] 18.2 GREEN: pass refund events to `ShopFeature` and show the message

## 19. Explain refused purchases

- [x] 19.1 RED: test `ShopFeature` for *Machine is busy* and *Balance is too low*, and `AppFeature` for *User was logged out*
- [x] 19.2 GREEN: implement the busy message and the follow-up balance request

## 20. Handle a connection lost in the shop

- [x] 20.1 RED: test `AppFeature` for *Connection drops while logged in* and *Connection lost during a purchase*. The first may already pass because of task 8.2. If so, record that instead of forcing a failure. It did pass at once, so only *Connection lost during a purchase* was seen to fail
- [x] 20.2 GREEN: choose the message from the pending purchase

## 21. Simulate a machine

- [x] 21.1 RED: test `MachineClient.simulated`: a new account has $50, buying item 1 leaves $40, and buying item 4 is refunded. This is a development aid, so no spec scenario covers it
- [x] 21.2 GREEN: implement it and use it for previews and the iOS Simulator
- [x] 21.3 Run the app in the Simulator and check connecting, registering, buying items 1 and 4, and logging out

## 22. Connect over real Bluetooth

This is radio code and project settings, so it has no RED task. It is checked by building here and on hardware in group 23.

- [x] 22.1 Add the Bluetooth usage description to both app build configurations, and confirm that it is in the built app's `Info.plist`
- [x] 22.2 Confirm that the module advertises `FFE0` and has `FFE1`. Confirmed by the app connecting to the real machine, since it scans for `FFE0` and talks over `FFE1`
- [x] 22.3 Implement `BluetoothCentral` and use it in `liveValue` on devices, and confirm that the app builds for a generic iOS device

## 23. Check everything together

- [ ] 23.1 On an iPhone with the real machine, check: the permission prompt, finding and connecting, registering, a coin updating the balance, buying an item, a sold-out refund, logging out, the 2-minute logout, and switching the machine off while connected
- [x] 23.2 Run the full unit test suite and confirm that every test passes

## Workflow follow-up

- Archive the change on this branch before its pull request is merged.
