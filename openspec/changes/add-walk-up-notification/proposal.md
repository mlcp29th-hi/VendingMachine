# Proposal

## Why

Today a user must remember the app, open it, wait for a scan and pick the machine. The machine's HM-10 module also works as an iBeacon, which lets iOS tell the app that the user has arrived even when the app is closed. The course demo can then start with the phone inviting the user to buy.

The module is set up as a beacon, and the current app still finds and connects to it. A first test on an iPhone showed that iOS reports the beacon and wakes the app, even after the user closed it from the app switcher.

## What Changes

- Notify the user when they arrive at the machine while the app is not open.
- Tapping the notification opens the app, which finds that machine and connects to it. The app never connects before the tap, because one connected phone blocks all others.
- Limit repeat notifications to one every 30 minutes by default, also counted from the start and the end of the last connection. The module stops advertising during a connection, so the beacon appears to "arrive" again afterwards.
- Add a settings screen that turns the alerts on and off, sets the repeat limit (30 minutes, 1 minute or no limit, the last two for rehearsals), and explains missing permissions.
- Alerts are off until the user turns them on, so nobody is asked for location access without a reason.

Opening the app and picking a machine stays as it is.

Not in scope:

- Distance, or an alert when the user walks away.
- Logging in automatically or saving the PIN.
- More than one beacon. The app knows one machine, VM-07.
- Automatic disconnection, which is the separate change `release-idle-machine`. This change builds on it: without it, a forgotten phone keeps the beacon off.

## Capabilities

### New Capabilities

- `nearby-alerts`: telling the user that they have arrived at a vending machine, limiting how often, and taking them from the alert to a connection.

### Modified Capabilities

None.

## Impact

- **Code:** a settings feature, two new dependencies (beacon and notifications), and additions to `AppFeature`, `ConnectFeature` and the app's entry point.
- **Project:** two location usage descriptions in the app target.
- **Permissions:** notifications and "Always" location access. iOS treats beacons as location, and only "Always" lets the app react while it is closed.
- **Machine setup:** done. The HM-10 (firmware HMSoft V608) is in iBeacon mode with UUID `3C9E53E4-B939-4C38-B038-76107808290A`, major 1 and minor 7, and the module name `VM-07`.
- **Testing:** the Simulator has no beacons. The real machine is needed, or a second iPhone or iPad that simulates the beacon for everything up to the tap.
