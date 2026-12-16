# Tasks

This change needs the code of `release-idle-machine`. Branch from `develop` once that change is merged there, or from `feature/release-idle-machine` until then. Run the unit tests with the command in `AGENTS.md`. Every RED task is done when the new test fails on its expectation, and every GREEN task when all unit tests pass.

## 1. Prove that iOS reports the beacon

This is iOS and project setup, so it has no RED task. It is checked on a device. Stop and revise the design if it fails.

- [x] 1.1 Add `MachineBeacon.vm07` with UUID `3C9E53E4-B939-4C38-B038-76107808290A`, major 1, minor 7 and name `VM-07`, and the two location usage descriptions to both app build configurations. Confirm that they are in the built app's `Info.plist`
- [x] 1.2 Add `BeaconClient` with its live value, and confirm that the app builds for a generic iOS device
- [ ] 1.3 With temporary code that posts a notification on arrival and on leaving, check on an iPhone with the real HM-10 that the arrival is reported with the app in the background, closed by iOS, and closed from the app switcher. Record how long arriving and leaving take. If nothing is reported, repeat with a second device simulating the beacon to tell the module from the app. Remove the temporary code before committing
- [ ] 1.4 With the real HM-10, connect from the app and stay logged in until leaving is reported, then log out and record how soon the arrival is reported. A second phone is not needed. Also confirm that the app lists the module as `VM-07`

## 2. Limit repeat alerts

- [x] 2.1 RED: test `NearbyAlertPolicy` for *Beacon returns soon after an alert*, *Limit has passed*, *Limit is off for a rehearsal*, *One arrival is reported twice* and *Limit is shortened*, plus a stored date in the future
- [x] 2.2 GREEN: implement the policy

## 3. Announce an arrival

- [x] 3.1 RED: test `AppFeature` for *User arrives* (including the notification's text), *App is already open*, *User leaves*, *App is started again*, *App was restarted*, *Alerts are turned off* and *First start*
- [x] 3.2 GREEN: add `NotificationClient`, the stored settings and the `appLaunched` action, and post the alert when the policy allows it
- [x] 3.3 Create the store and send `appLaunched` in the app's initializer, and implement the live `NotificationClient`. Check that the app builds for a device and starts in the Simulator

## 4. Stay quiet after a connection

- [x] 4.1 RED: test `AppFeature` for *Beacon returns after a purchase*, for a connection ended by the app and for a lost one, and for *App is closed while connected*
- [x] 4.2 GREEN: restart the quiet period whenever a connection is made or ends

## 5. Connect after a tap

- [x] 5.1 RED: test `AppFeature` for *Machine is found*, *Connection is being made* and *Already connected*
- [x] 5.2 GREEN: pass taps to `ConnectFeature` and connect when the target is found

## 6. Give up the search

- [ ] 6.1 RED: test `ConnectFeature` with a `TestClock` for *Machine is not found*, *User chooses another machine* and *Bluetooth is off*, and `AppFeature` for *User leaves while searching*
- [ ] 6.2 GREEN: add the 10-second limit and its notice, and clear the target in all four cases

## 7. Settings screen

- [ ] 7.1 RED: test `AlertSettingsFeature` for the permission requests in *Alerts are turned on* and for storing both choices, and `AppFeature` for starting to watch when the switch is turned on and stopping when it is turned off
- [ ] 7.2 GREEN: implement the feature and the delegate action that reports the switch to `AppFeature`, and present it from the connection screen. Check it in a preview

## 8. Explain missing permissions

- [ ] 8.1 RED: test `AlertSettingsFeature` for *Notifications are denied*, *Location is allowed only while using the app* (both cases) and *Everything is permitted*, and that permissions are read again when the app becomes active
- [ ] 8.2 GREEN: add the message and the link to the Settings app

## 9. Check everything together

- [ ] 9.1 With the real machine, check on an iPhone: the permission prompts, an alert with the app closed, no second alert within the limit, and a second alert with no limit
- [ ] 9.2 With the real machine, check that tapping the alert leads to the login screen, and that the beacon returning after a session causes no alert within the limit
- [ ] 9.3 Rehearse the demo from turning the beacon on to buying an item, and record the timing
- [ ] 9.4 Run the full unit test suite and confirm that every test passes

## Workflow follow-up

- Archive the change on its branch before its pull request is merged.
