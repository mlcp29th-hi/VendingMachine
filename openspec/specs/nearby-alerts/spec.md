# nearby-alerts Specification

## Purpose

Lets the app invite a user to buy when they arrive at a vending machine, without the app being open, and takes them from that alert to a connected machine without alerting them too often.

## Requirements

### Requirement: Arrival is announced
The app SHALL show a notification when alerts are on and the user arrives at the machine while the app is not open on screen, and SHALL NOT connect to the machine because of the arrival.

#### Scenario: User arrives
- **WHEN** alerts are on, no alert has been shown before, and the phone detects the machine's beacon while the app is not on screen
- **THEN** one notification says that a vending machine is nearby and to tap to connect, and no connection is made

#### Scenario: App is already open
- **WHEN** the phone detects the beacon while the app is on screen
- **THEN** no notification is shown, and a later arrival is not limited by it

#### Scenario: User leaves
- **WHEN** the phone no longer detects the beacon
- **THEN** no notification is shown

### Requirement: Repeat alerts are limited
The app SHALL NOT show another alert until the repeat limit has passed since the latest of these: an alert was shown, a connection to a machine started, or a connection ended. The limit SHALL be 30 minutes unless the user changes it, and SHALL still apply after the app is restarted. With no limit, arrivals within 5 seconds of the latest of these SHALL still be ignored.

#### Scenario: Beacon returns soon after an alert
- **WHEN** an alert was shown at 12:00 and the beacon is detected again at 12:29
- **THEN** no notification is shown

#### Scenario: Limit has passed
- **WHEN** an alert was shown at 12:00 and the beacon is detected again at 12:30
- **THEN** a notification is shown

#### Scenario: Beacon returns after a purchase
- **WHEN** the user opened the app themselves, their connection ended at 12:10, and the beacon is detected again at 12:11
- **THEN** no notification is shown

#### Scenario: App is closed while connected
- **WHEN** the user connected at 12:00, the app was closed from the app switcher at 12:05 while still connected, and the beacon is detected at 12:06
- **THEN** no notification is shown

#### Scenario: App was restarted
- **WHEN** an alert was shown at 12:00, the app was closed and started again, and the beacon is detected at 12:10
- **THEN** no notification is shown

#### Scenario: Limit is off for a rehearsal
- **WHEN** the repeat limit is set to no limit, an alert was shown at 12:00, and the beacon is detected again at 12:01
- **THEN** a notification is shown

#### Scenario: One arrival is reported twice
- **WHEN** the repeat limit is set to no limit, and iOS reports the same arrival twice within 1 second
- **THEN** one notification is shown

#### Scenario: Limit is shortened
- **WHEN** an alert was shown at 12:00, the repeat limit is then changed to 1 minute, and the beacon is detected again at 12:01
- **THEN** a notification is shown

### Requirement: Tapping an alert connects to the machine
The app SHALL look for the machine named "VM-07" for up to 10 seconds after the user taps the alert, and SHALL connect to it as soon as it is found.

#### Scenario: Machine is found
- **WHEN** the user taps the alert and "HMSoft" and then "VM-07" are found
- **THEN** the app connects to "VM-07" without another tap, and the login screen appears

#### Scenario: Machine is not found
- **WHEN** the user taps the alert and "VM-07" is not found within 10 seconds
- **THEN** the connection screen says that VM-07 was not found and may be in use by someone else, and keeps listing machines without connecting by itself later

#### Scenario: User chooses another machine
- **WHEN** the app is looking for "VM-07" and the user selects "HMSoft"
- **THEN** the app connects to "HMSoft" only

#### Scenario: Bluetooth is off
- **WHEN** the user taps the alert while Bluetooth is off
- **THEN** the app says that Bluetooth must be turned on, and does not connect by itself when it is turned on later

#### Scenario: User leaves while searching
- **WHEN** the user taps the alert, the app goes to the background before "VM-07" is found, and "VM-07" is found afterwards
- **THEN** the app does not connect, neither in the background nor after the user returns

#### Scenario: Connection is being made
- **WHEN** the user taps an old alert while the app is connecting to "HMSoft"
- **THEN** the app goes on connecting to "HMSoft" and does not look for "VM-07"

#### Scenario: Already connected
- **WHEN** the user taps an old alert while the login or shop screen is showing
- **THEN** the screen and the connection stay as they are

### Requirement: User controls the alerts
The app SHALL keep alerts off until the user turns them on, SHALL ask for the permissions they need only then, and SHALL remember the choice and the repeat limit.

#### Scenario: First start
- **WHEN** the app is started for the first time
- **THEN** alerts are off, the repeat limit is 30 minutes, and neither notification nor location access is requested

#### Scenario: Alerts are turned on
- **WHEN** the user turns alerts on
- **THEN** the app asks for notification and location access, and starts watching for the beacon

#### Scenario: Alerts are turned off
- **WHEN** the user turns alerts off and the phone then detects the beacon
- **THEN** no notification is shown

#### Scenario: App is started again
- **WHEN** alerts are on and iOS starts the app again
- **THEN** it watches for the beacon without the user opening any screen

### Requirement: Missing permissions are explained
The settings screen SHALL say which permission is missing when alerts are on but cannot work, and SHALL offer to open the Settings app.

#### Scenario: Notifications are denied
- **WHEN** alerts are on and notifications are not permitted
- **THEN** the settings screen says that notifications must be allowed in Settings

#### Scenario: Location is allowed only while using the app
- **WHEN** alerts are on, notifications are permitted, and location access is "While Using the App" or denied
- **THEN** the settings screen says that location access must be set to "Always" in Settings

#### Scenario: Everything is permitted
- **WHEN** alerts are on and both permissions are granted
- **THEN** no permission message is shown
