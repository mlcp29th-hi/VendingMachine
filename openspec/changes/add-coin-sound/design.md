# Design

## Context

See `proposal.md` for the motivation and `specs/` for the required behavior. These facts shape the approach:

- `ShopFeature` sets the balance in four actions: `balanceChecked`, `purchaseAccepted`, `refunded` and `refusalExplained`.
- The machine sends no message for a coin. The app finds out from a check every 2 seconds.
- `AppFeature` creates the shop's state with the balance from the login, so the first balance is never a change.
- The `Features` package has no resources yet.

## Goals / Non-Goals

**Goals:**
- Decide in one place whether to play, so that a new source of balances cannot forget it.
- Test the rule without making a sound.

**Non-Goals:**
- A general audio system. One short effect does not need volume, queues or an audio session.

## Decisions

### `ShopFeature` compares the old and new balance

`.onChange(of: \.balance)` on the existing `Reduce` plays the sound when the new balance is higher than the old one. It sees all four actions and compares with the balance that was on screen. A stale check result that the reducer ignores during a purchase therefore makes no sound either.

Use the overload whose closure returns an effect. The one that returns a reducer is deprecated in the TCA version the project uses.

*Alternatives considered:*
- Playing in each action that can raise the balance. The comparison would be repeated, and easy to miss in a new action.
- `.onChange` or `.sensoryFeedback` in `ShopView`. It is shorter, but the rule could not be tested without SwiftUI.

### `SoundClient` plays the sound

A new dependency, built like `NotificationClient`, with one endpoint:

```swift
var playCoin: @Sendable () async -> Void
```

The preview value does nothing. The test value reports a failure when it is called without a replacement.

### System Sound Services, with a bundled file

The live value loads the file from `Bundle.module` once with `AudioServicesCreateSystemSoundID` and plays it with `AudioServicesPlaySystemSound`. This follows silent mode and plays over music without stopping it, with no audio session to set up. If the file cannot be loaded, the app stays silent, because a missing sound must not stop anyone from buying.

*Alternatives considered:*
- `AVAudioPlayer`: offers volume control, but needs an audio session so that it does not interrupt music.
- A built-in iOS sound by its number: needs no file, but the numbers are undocumented and could change.

### The sound is a CC0 recording

The sound is [vending_machine_coin_insert.wav](https://freesound.org/people/Krokulator/sounds/696745/) by Krokulator on Freesound. Its CC0 1.0 license allows any use, including commercial, without credit. The source is recorded here so that the license can be checked later.

Freesound lists it as 16-bit mono WAV at 48 kHz, 1.785 seconds long. System Sound Services plays that format without conversion, up to 30 seconds. It is also shorter than the 2 seconds between checks, so sounds from separate checks should not overlap.

The file goes in `Features/Sources/Features/Resources` as `coin.wav`, otherwise unchanged, and `Package.swift` declares the folder as a resource. Replacing the file is enough to change the sound.

*Alternative considered:* a generated "ding". It needs no source or license either, but sounds less like the machine.

### How it is tested

- **Rule:** `TestStore` with a `soundClient.playCoin` that counts its calls, and a `TestClock` for the checks. Silence means that the count stays 0 after all effects have run.
- **Login:** through `AppFeature`, from the login to the first check, because the shop's state is created there.
- **File and live client:** `afinfo` for the format, and by ear in the Simulator. Item 4 of the simulated machine is always sold out, so buying it gives a refund and one sound.
- **Silent mode, music and real coins:** by hand on an iPhone with the real machine. No automated test can check them, so they are described here and not in the specs.

## Risks / Trade-offs

- [The sound comes up to about 2 seconds after the coin] → Accepted. Checking more often would put more traffic on the Bluetooth link.
- [The recording starts with about a second of quiet rattling before the loud clink] → Accepted after listening to it in the app. Trimming the start would make the clink come sooner.
- [The phone is in silent mode, or its ringer volume is low] → No sound. Accepted after trying it on an iPhone. The balance on screen still changes.
- [Playing music at the same time was not confirmed on an iPhone] → System sounds should not stop music. If they do, `AVAudioPlayer` with an ambient audio session is the fallback.
- [A check answered just before a purchase is handled just after it] → The balance would jump back up for up to 2 seconds, with a false sound. The app already has this unlikely race, and the next check corrects the balance.
- [A coin is found in the seconds between leaving the app and the disconnect] → iOS may or may not play it. Either is harmless.
