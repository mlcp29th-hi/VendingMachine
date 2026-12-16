# machine-purchase Specification

## Purpose

Lets a logged-in user buy one of the vending machine's items from the phone and learn truthfully what happened to the purchase and to their money.

## Requirements

### Requirement: Items and prices are shown
The shop screen SHALL list items 1 to 4 at $20, $20, $10 and $10, the prices fixed in the machine's firmware.

#### Scenario: Shop screen opens
- **WHEN** the shop screen appears
- **THEN** it lists item 1 at $20, item 2 at $20, item 3 at $10 and item 4 at $10

### Requirement: Only affordable items can be bought
The app SHALL disable every item that costs more than the current balance, and SHALL enable it as soon as the balance covers its price.

#### Scenario: Balance covers some items
- **WHEN** the balance is $10
- **THEN** items 3 and 4 can be bought, and items 1 and 2 cannot

#### Scenario: Coin makes an item affordable
- **WHEN** the balance rises from $10 to $20
- **THEN** items 1 and 2 can be bought

### Requirement: User buys an item
The app SHALL send one purchase to the machine for each tap on an available item, show the new balance, and tell the user that the item is being dispensed for 4 seconds, which covers the machine's dispensing time of about 3.2 seconds.

#### Scenario: Purchase succeeds
- **WHEN** the balance is $50, the user buys item 3 and the machine accepts with a balance of 40
- **THEN** the balance shown is $40 and the app says that item 3 is being dispensed

#### Scenario: Dispensing message ends
- **WHEN** 4 seconds have passed since item 3 started being dispensed
- **THEN** the message disappears and affordable items can be bought again

#### Scenario: Tap during a purchase
- **WHEN** a purchase is waiting for its reply or an item is being dispensed, and the user taps an item
- **THEN** no purchase is sent

### Requirement: Refunds are reported
The app SHALL tell the user that the item could not be dispensed and the money was returned whenever the machine sends a refund, and SHALL show the refunded balance.

#### Scenario: Sold-out item
- **WHEN** the user buys item 1 with a balance of $50, the machine accepts with a balance of 30 and then refunds with a balance of 50
- **THEN** the balance shown is $50, and the app says that item 1 could not be dispensed and was refunded

#### Scenario: Refund is handled before the acceptance
- **WHEN** the refund with a balance of 50 is handled before the acceptance with a balance of 30
- **THEN** the balance shown stays $50, and the app still says that item 1 was refunded

### Requirement: Refused purchases are explained
The app SHALL say why the machine refused a purchase. Because the machine gives the same reply for a low balance and a logged-out user, the app SHALL request the balance to tell them apart.

#### Scenario: Machine is busy
- **WHEN** the user buys item 1 and the machine replies that it is busy
- **THEN** the app says that the machine is busy and to try again, and the balance is unchanged

#### Scenario: Balance is too low
- **WHEN** the app shows $10, the user buys item 3, the machine refuses, and the balance request then returns 0
- **THEN** the balance shown is $0 and the app says that there is not enough money

#### Scenario: User was logged out
- **WHEN** the user buys item 1, the machine refuses, and the balance request is also refused
- **THEN** the login screen appears with a message that the machine logged the user out

### Requirement: Uncertain purchases are not repeated
The app SHALL tell the user to log in again and check the balance when the connection is lost before a purchase is answered, and SHALL NOT retry the purchase.

#### Scenario: Connection lost during a purchase
- **WHEN** the user buys item 1 and the connection drops before the reply
- **THEN** the connection screen says that the purchase may have gone through and to check the balance after logging in, and no second purchase is sent
