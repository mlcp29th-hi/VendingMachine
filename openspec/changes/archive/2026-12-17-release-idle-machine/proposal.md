# Proposal

## Why

The machine's HM-10 Bluetooth module accepts one phone at a time, and other phones cannot find the machine while one is connected. The app keeps its connection after logout, after the machine logs an idle user out, and possibly after the user leaves the app, so one forgotten phone can lock everyone else out. A planned iBeacon notification also depends on the module being free, because it normally stops advertising while connected.

## What Changes

- Logging out disconnects from the machine and returns to the connection screen. Until now it returned to the login screen and kept the connection.
- The login screen disconnects after 30 seconds without typing or an attempt to log in or register. This also covers a user whom the machine logged out after 2 idle minutes, because that leads to the login screen.
- Leaving the app disconnects after 5 seconds, but never while a purchase is in progress. Returning sooner keeps the connection.
- The connection screen says why the app disconnected, including the result of a refunded or refused purchase that the user could have missed.
- The connection screen hints that a missing machine may be in use by someone else.

Not in scope:

- iBeacon, notifications, and disconnecting on a weak signal.
- Connecting or logging in again automatically.
- Detecting whether a missing machine is really in use. The app cannot tell that from a machine that is off or out of range.
- Changing the firmware.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `machine-connection`: adds releasing an unused connection from the login screen and in the background, explaining the release, and the hint about a machine in use.
- `machine-account`: logging out closes the connection instead of keeping it.

## Impact

- **Code:** `AppFeature`, `LoginFeature`, `ConnectFeature` and their views, the app's entry point, and one new dependency that asks iOS for time in the background.
- **Users:** switching accounts on the same machine now requires connecting again.
- **Existing tests:** tests that expect the login screen after logout change with the requirement.
- **Project settings and packages:** no change. No Bluetooth background mode is needed.
- **Testing:** real background behavior, and the module becoming visible to a second phone, can be checked only on iPhones with the real machine.
