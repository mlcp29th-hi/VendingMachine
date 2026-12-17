# machine-account Specification

## Purpose

Lets a user register an account on the connected vending machine, log in and out of it, and see a balance that stays current while they insert coins or buy at the machine.

## Requirements

### Requirement: Credentials are checked before sending
The app SHALL accept only names of 1 to 8 English letters or digits and PINs of exactly 4 digits, and SHALL keep the login and register actions disabled until both are valid.

#### Scenario: Valid credentials
- **WHEN** the user enters the name "ALICE123" and the PIN "0420"
- **THEN** the login and register actions are enabled

#### Scenario: Invalid names
- **WHEN** the PIN is "1234" and the name is "", "ALICE1234", "AL ICE", "A,B" or "小明"
- **THEN** the login and register actions are disabled

#### Scenario: Invalid PINs
- **WHEN** the name is "ALICE" and the PIN is "", "123", "12345", "12a4" or "１２３４"
- **THEN** the login and register actions are disabled

### Requirement: User logs in
The app SHALL log in to an existing account on the machine and SHALL then show the items and the account's balance. Names are not case-sensitive.

#### Scenario: Login succeeds
- **WHEN** the user logs in as "alice" with PIN "1234" and the machine accepts with a balance of 50
- **THEN** the shop screen appears for "ALICE" with a balance of $50

#### Scenario: Wrong name or PIN
- **WHEN** the user logs in and the machine refuses
- **THEN** the login screen stays and says that the name or PIN is wrong

#### Scenario: Repeated tap
- **WHEN** a login is in progress and the user tries to log in or register again
- **THEN** no second request is sent

### Requirement: User registers
The app SHALL create an account on the machine and SHALL treat the new user as logged in, with a clear reason when the machine refuses.

#### Scenario: Registration succeeds
- **WHEN** the user registers "BOB" with PIN "5678" and the machine accepts
- **THEN** the shop screen appears for "BOB" with a balance of $0

#### Scenario: Name is taken
- **WHEN** the user registers "ALICE" and the machine replies that the name is taken
- **THEN** the login screen stays and says that the name is already in use

#### Scenario: Machine is full
- **WHEN** the user registers and the machine replies that it holds no more accounts
- **THEN** the login screen stays and says that the machine cannot hold more accounts

### Requirement: Balance stays current
The app SHALL ask the machine for the balance every 2 seconds while the shop screen is showing, because the machine does not announce coins or purchases made at the machine.

#### Scenario: Coin inserted at the machine
- **WHEN** the balance shown is $0 and a $10 coin is inserted at the machine
- **THEN** the balance shown is $10 after the next 2-second check

#### Scenario: Checks stop after logging out
- **WHEN** the user has logged out and 10 seconds pass
- **THEN** no further balance requests are sent

### Requirement: User is told how to add money
The shop screen SHALL say that money is added by inserting coins at the machine, and the app SHALL NOT offer a way to add money from the phone.

#### Scenario: New account with no money
- **WHEN** the shop screen shows a balance of $0
- **THEN** it says to insert coins at the machine to add money, and no top-up action exists

### Requirement: User logs out
The app SHALL log out of the machine on request, close the connection and return to the connection screen, so that the next person can connect.

#### Scenario: Logout
- **WHEN** the logged-in user logs out and the machine confirms
- **THEN** the connection is closed and the connection screen appears, searching again, without a connection-lost message

#### Scenario: Machine had already logged the user out
- **WHEN** the user logs out and the machine refuses because it has already logged the user out
- **THEN** the connection is closed and the connection screen appears, searching again, without an error message

### Requirement: Machine logout is noticed
The app SHALL return to the login screen and explain why when the machine has logged the user out, which it does without notice after 2 minutes without activity.

#### Scenario: Idle user is logged out
- **WHEN** the shop screen is showing and the machine refuses a balance request
- **THEN** the login screen appears with a message that the machine logged the user out

### Requirement: Rising balance is heard
The app SHALL play one coin sound each time the balance shown on the shop screen goes up, whatever the reason and the amount.

#### Scenario: Coin is heard
- **WHEN** the balance shown is $0 and the next check returns 10
- **THEN** the coin sound plays once

#### Scenario: Several coins between two checks
- **WHEN** the balance shown is $0 and the next check returns 20
- **THEN** the coin sound plays once

#### Scenario: Coins found by separate checks
- **WHEN** the balance shown is $0, the next check returns 10 and the one after it returns 20
- **THEN** the coin sound plays twice

#### Scenario: Refund is heard
- **WHEN** the balance shown is $30 after buying item 1, and the machine refunds with a balance of 50
- **THEN** the coin sound plays once

### Requirement: Other balances are silent
The app SHALL NOT play the coin sound when the balance shown goes down, stays the same, or is shown for the first time after a login.

#### Scenario: Balance is unchanged
- **WHEN** the balance shown is $10 and the next check returns 10
- **THEN** no sound plays

#### Scenario: Purchase in the app
- **WHEN** the balance shown is $50, the user buys item 3 and the machine accepts with a balance of 40
- **THEN** no sound plays

#### Scenario: Purchase at the machine
- **WHEN** the balance shown is $50 and the next check returns 40
- **THEN** no sound plays

#### Scenario: Refused purchase shows a lower balance
- **WHEN** the balance shown is $10, the user buys item 3, the machine refuses, and the balance request then returns 0
- **THEN** no sound plays

#### Scenario: Refund handled before the acceptance is silent
- **WHEN** the balance shown is $50, and the refund with a balance of 50 is handled before the acceptance with a balance of 30
- **THEN** no sound plays, because the balance shown never changed

#### Scenario: Balance after login
- **WHEN** the user logs in with a balance of 50 and the first check returns 50
- **THEN** no sound plays
