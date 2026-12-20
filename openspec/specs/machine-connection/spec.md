# machine-connection Specification

## Purpose

Lets the app find a vending machine over Bluetooth, connect to it, and exchange commands and replies without mixing them up, so that account and purchase features can rely on the link.

## Requirements

### Requirement: Nearby machines are listed
The app SHALL search for vending machines when the connection screen appears and SHALL list each one found by name, so that the user can choose between several machines in the same room.

#### Scenario: Two machines are nearby
- **WHEN** the connection screen is searching and machines named "HMSoft" and "Team7" are found
- **THEN** both "HMSoft" and "Team7" are listed

#### Scenario: A machine has no name
- **WHEN** a machine that advertises no name is found
- **THEN** it is listed as "Unnamed machine"

### Requirement: Unavailable Bluetooth is explained
The app SHALL tell the user why it cannot search when Bluetooth is off, not permitted or not supported, and SHALL start listing machines once Bluetooth becomes available.

#### Scenario: Bluetooth is off
- **WHEN** the connection screen appears while Bluetooth is off
- **THEN** the app shows that Bluetooth must be turned on

#### Scenario: Permission is denied
- **WHEN** the connection screen appears and the user has denied Bluetooth permission
- **THEN** the app shows that Bluetooth access must be allowed in Settings

#### Scenario: Device has no Bluetooth
- **WHEN** the connection screen appears on a device that does not support Bluetooth
- **THEN** the app shows that the device does not support Bluetooth

#### Scenario: Bluetooth is turned on afterwards
- **WHEN** the app is showing that Bluetooth is off, and Bluetooth is turned on and the machine "HMSoft" is found
- **THEN** the message disappears and "HMSoft" is listed

### Requirement: User connects to a chosen machine
The app SHALL connect to the machine the user selects and SHALL show the login screen once the machine can receive commands.

#### Scenario: Connection succeeds
- **WHEN** the user selects "HMSoft" and the connection succeeds
- **THEN** the login screen appears

#### Scenario: Connection fails
- **WHEN** the user selects "HMSoft" and the connection fails
- **THEN** the app shows that it could not connect, and the user can select a machine again

#### Scenario: Connection takes too long
- **WHEN** the user selects "HMSoft" and it has not connected after 10 seconds
- **THEN** the attempt is abandoned and reported as a failed connection

#### Scenario: Second selection while connecting
- **WHEN** the app is connecting to "HMSoft" and the user selects "Team7"
- **THEN** the second selection is ignored

### Requirement: User can leave a machine
The login screen SHALL let the user disconnect, so that someone who picked the wrong machine can choose another.

#### Scenario: Wrong machine chosen
- **WHEN** the login screen is showing and the user disconnects
- **THEN** the connection is closed and the connection screen appears, searching again, without a connection-lost message

### Requirement: Lost connection returns to the connection screen
The app SHALL return to the connection screen and say that the connection was lost whenever the link to the machine drops, because the machine logs the user out at the same moment.

#### Scenario: Connection drops while logged in
- **WHEN** the user is logged in with a balance of 50 and the connection drops
- **THEN** the connection screen appears with a message that the connection was lost

#### Scenario: Connection drops on the login screen
- **WHEN** the login screen is showing and the connection drops
- **THEN** the connection screen appears with a message that the connection was lost

### Requirement: Replies are read regardless of packet boundaries
The app SHALL treat each line ending in a newline as one reply, however Bluetooth splits or joins the bytes, and SHALL ignore text that is not a known reply.

#### Scenario: Reply split across packets
- **WHEN** the packets "OK,BA" and "L=50\r\n" arrive
- **THEN** one reply with a balance of 50 is read

#### Scenario: Two replies in one packet
- **WHEN** the packet "OK,BAL=40\r\nREFUND,BAL=50\r\n" arrives
- **THEN** a reply with a balance of 40 is read, followed by a refund with a balance of 50

#### Scenario: Unknown text
- **WHEN** the line "AT+NOTI1ERR\r\n" arrives
- **THEN** it is ignored

#### Scenario: Malformed balance
- **WHEN** the line "OK,BAL=abc\r\n" arrives
- **THEN** it is ignored

### Requirement: Commands are sent one at a time
The app SHALL wait for the reply to one command before sending the next, because the machine's replies do not say which command they answer.

#### Scenario: Two commands issued together
- **WHEN** a purchase of item 1 is issued while a balance request is waiting for its reply
- **THEN** "BUY,1" is sent only after the balance reply arrives, and each command receives its own reply

#### Scenario: Refund arrives while waiting
- **WHEN** a balance request is waiting and "REFUND,BAL=50" arrives followed by "OK,BAL=50"
- **THEN** the refund is reported separately, and the balance request receives 50

#### Scenario: Waiting request is abandoned
- **WHEN** a balance request is abandoned before its reply and a logout is issued
- **THEN** the late balance reply is discarded and the logout receives its own "OK"

### Requirement: A missing reply ends the connection
The app SHALL close the connection when a command gets no reply within 2 seconds, and SHALL NOT send that command again. Closing the link prevents a late reply from being taken as the answer to a later command.

#### Scenario: Purchase gets no reply
- **WHEN** "BUY,1" is sent and no reply arrives for 2 seconds
- **THEN** the connection is closed, and "BUY,1" has been sent exactly once

#### Scenario: Commands still waiting when the link closes
- **WHEN** the connection drops while one command awaits its reply and another is queued
- **THEN** both fail, and the queued command is never sent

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
