# Tasks

Run the unit tests with the command in `AGENTS.md`. Every RED task is done when the new test fails on its expectation, and every GREEN task when all unit tests pass.

## 1. Play a sound only when the balance goes up

Both pairs go in one commit, because 1.2 alone would play a sound at every check.

- [x] 1.1 RED: add `SoundClient` with `playCoin`, its preview and test values, and a live value that does nothing yet. Test `ShopFeature` with a counting `playCoin` for *Coin is heard*, *Several coins between two checks*, *Coins found by separate checks* and *Refund is heard*. The tests fail because the count stays 0
- [x] 1.2 GREEN: play the sound in each of the four actions that receive a balance. Give existing tests that now reach `playCoin` a replacement that does nothing, without changing what they check
- [x] 1.3 RED: test `ShopFeature` for *Balance is unchanged*, *Purchase in the app*, *Purchase at the machine*, *Refused purchase shows a lower balance* and *Refund handled before the acceptance is silent*, and `AppFeature` for *Balance after login*. The tests fail because every balance plays a sound
- [x] 1.4 GREEN: replace the four calls with one `.onChange(of: \.balance)` that plays only when the balance goes up

## 2. Make the sound audible

No RED task: this is an asset and a thin call to iOS.

- [x] 2.1 Add the Freesound recording named in `design.md` as `Features/Sources/Features/Resources/coin.wav` and declare the folder in `Package.swift`. Check with `afinfo` that it is 16-bit mono at 48 kHz and about 1.8 seconds long, and that the package builds
- [x] 2.2 Implement the live `SoundClient` with System Sound Services. Check in the Simulator with the simulated machine that buying item 3 is silent and that buying item 4 plays one sound when the refund arrives, and that it sounds right

## 3. Check everything together

- [x] 3.1 On an iPhone, check that the coin sound plays with silent mode off, and that needing silent mode off is acceptable. Playing music at the same time was not confirmed (see the risks in `design.md`)
- [x] 3.2 Run the full unit test suite and confirm that every test passes

## Workflow follow-up

- Archive the change on this branch before its pull request is merged.
