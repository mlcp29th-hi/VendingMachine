# Proposal

## Why

Someone inserting coins looks at the machine, not at the phone, so they cannot tell whether a coin was counted without looking back at the screen. A sound tells them that the money arrived.

## What Changes

- The app plays one short coin sound each time the balance on the shop screen goes up, whether from coins or from a refund.
- The app stays silent when the balance goes down or stays the same, and when the shop screen first shows the balance after a login.

Not in scope:

- A "paid" sound for purchases. The app already says that the item is being dispensed, and the machine can be heard.
- One sound per coin. The app sees only the balance, so coins inserted between two checks make one sound.
- A faster sound. The machine does not announce coins, so the sound can come up to about 2 seconds after the coin.
- Vibration, and a setting that turns the sound off. The phone's silent mode already does that.
- Changing the firmware.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `machine-account`: adds a sound when the balance goes up, and silence for every other balance.

## Impact

- **Code:** `ShopFeature`, and one new dependency that plays the sound.
- **Package:** `Features` gets its first bundled resource, a short recording of a coin going into a vending machine, free to use under CC0, so `Package.swift` changes. No new package dependency.
- **Existing tests:** tests in which the balance goes up need a replacement for the new dependency. What they check stays the same.
- **Testing:** how it sounds, and that silent mode and playing music are respected, can be checked only by ear on an iPhone.
