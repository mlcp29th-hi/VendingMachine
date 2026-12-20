# Spec Delta

## ADDED Requirements

### Requirement: Idle login screen releases the machine
The app SHALL disconnect and return to the connection screen when the login screen has been showing for 30 seconds without typing or an attempt to log in or register, so that other people can connect.

#### Scenario: Nothing is entered
- **WHEN** the login screen has been showing for 30 seconds without any input
- **THEN** the connection is closed, and the connection screen says that the app disconnected because the login screen was not used

#### Scenario: Typing restarts the wait
- **WHEN** the user types a character 29 seconds after the login screen appeared
- **THEN** the app is still connected 29 seconds after that character, and disconnects 30 seconds after it

#### Scenario: Refused attempt restarts the wait
- **WHEN** a login attempt made 29 seconds after the login screen appeared is refused
- **THEN** the app is still connected 29 seconds after the refusal, and disconnects 30 seconds after it

#### Scenario: Login succeeds in time
- **WHEN** the user logs in 29 seconds after the login screen appeared, and 30 more seconds pass on the shop screen
- **THEN** the app is still connected and the shop screen is showing

#### Scenario: Machine logged the user out
- **WHEN** the login screen appears because the machine logged the user out, and 30 seconds pass without input
- **THEN** the connection is closed and the connection screen appears

### Requirement: Leaving the app releases the machine
The app SHALL disconnect when it has been in the background for 5 seconds, so that a phone in a pocket does not keep the machine from others. Locking the phone counts as leaving the app.

#### Scenario: User leaves while logged in
- **WHEN** the shop screen is showing with no purchase in progress and the app has been in the background for 5 seconds
- **THEN** the connection is closed, and the connection screen says that the app disconnected because the user left it

#### Scenario: User leaves from the login screen
- **WHEN** the login screen is showing and the app has been in the background for 5 seconds
- **THEN** the connection is closed, and the connection screen says that the app disconnected because the user left it

#### Scenario: User returns in time
- **WHEN** the app returns to the foreground after 4 seconds in the background
- **THEN** it stays connected on the same screen, also after 10 more seconds

#### Scenario: User leaves while connecting
- **WHEN** the app goes to the background while connecting to "HMSoft" and the connection succeeds 7 seconds later
- **THEN** the connection is closed within 1 second of succeeding

#### Scenario: User leaves without a connection
- **WHEN** the connection screen is showing, no connection is being made, and the app has been in the background for 5 seconds
- **THEN** the connection screen stays as it was, without a new message

### Requirement: Purchases are finished before the machine is released
The app SHALL NOT disconnect because it is in the background while a purchase is waiting for its reply or an item is being dispensed. It SHALL disconnect within 1 second of the purchase ending if it is still in the background after 5 seconds.

#### Scenario: Item is still being dispensed
- **WHEN** the app goes to the background while buying item 1, the machine accepts 2 seconds later, and the dispensing message ends 4 seconds after that
- **THEN** the app is still connected 5 seconds after going to the background, and is disconnected 7 seconds after going to the background

#### Scenario: Refund arrives in the background
- **WHEN** item 1 is refunded while the app is in the background, and the app then disconnects
- **THEN** the connection screen says that item 1 could not be dispensed and the money was refunded, and that the app disconnected because the user left it

### Requirement: A machine in use is hinted at
The connection screen SHALL say that a missing machine may be in use by someone else, because a machine that is connected to another phone cannot be found.

#### Scenario: Searching for machines
- **WHEN** the connection screen is searching, whether or not any machine has been found
- **THEN** it says that a machine that is not listed may be in use by someone else

#### Scenario: Bluetooth is unavailable
- **WHEN** Bluetooth is off, not permitted or not supported
- **THEN** the hint is not shown
