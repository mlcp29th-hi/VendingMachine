# Spec Delta

## ADDED Requirements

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
