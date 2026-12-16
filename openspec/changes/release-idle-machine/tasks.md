# Tasks

Run the unit tests with the command in `AGENTS.md`. Every RED task is done when the new test fails on its expectation, and every GREEN task when all unit tests pass.

## 1. Disconnect on logout

- [x] 1.1 RED: change the `AppFeature` tests for *Logout* and *Checks stop after logging out* to expect the connection screen without a notice and one call to `disconnect`, and add a test for *Machine had already logged the user out*. The old expectation is replaced because the requirement changed
- [x] 1.2 GREEN: add the release helper to `AppFeature` and use it for logging out
- [ ] 1.3 REFACTOR: use the helper for the Disconnect button too, with all unit tests still passing

## 2. Disconnect an idle login screen

- [ ] 2.1 RED: test `LoginFeature` with a `TestClock` for *Typing restarts the wait* and *Refused attempt restarts the wait*, and `AppFeature` for *Nothing is entered* (including the notice text), *Login succeeds in time* and *Machine logged the user out*
- [ ] 2.2 GREEN: implement the 30-second timer, the `idleTimedOut` delegate action and the `.releasedWhenIdle` notice, and start the timer when `LoginView` appears. Give existing login tests with a refused attempt a `TestClock` without changing what they check

## 3. Disconnect in the background

- [ ] 3.1 RED: test `AppFeature` with a `TestClock` and a recording `BackgroundTimeClient` for *User leaves while logged in* and *User leaves from the login screen* (including the notice text, and that background time was held until `disconnect` returned), *User returns in time* and *User leaves without a connection*
- [ ] 3.2 GREEN: implement `enteredBackground`, `becameActive`, the check after 5 seconds, the `.releasedInBackground` notice, and `BackgroundTimeClient` with its preview and live values
- [ ] 3.3 Send both actions from `AppView` when `scenePhase` changes. Check in the Simulator with the simulated machine that leaving for 10 seconds disconnects and that leaving for 2 seconds does not

## 4. Release a connection that completes in the background

- [ ] 4.1 RED: test `AppFeature` for *User leaves while connecting*
- [ ] 4.2 GREEN: repeat the check every second while connecting

## 5. Finish a purchase before disconnecting

- [ ] 5.1 RED: test `AppFeature` for *Item is still being dispensed*
- [ ] 5.2 GREEN: keep checking while a purchase is in progress

## 6. Report a purchase result missed in the background

- [ ] 6.1 RED: test `AppFeature` for *Refund arrives in the background*, including the whole notice text
- [ ] 6.2 GREEN: pass the shop's purchase message to the `.releasedInBackground` notice

## 7. Hint that a machine may be in use

- [ ] 7.1 RED: test `ConnectFeature.State` for *Searching for machines*, with and without a machine listed, and *Bluetooth is unavailable* for all three problems
- [ ] 7.2 GREEN: add `searchHint` with the text "Don't see your machine? Someone else may be using it.", show it below the list in `ConnectView`, and check it in the previews

## 8. Check everything together

- [ ] 8.1 With the real machine and two iPhones, check that the second phone can find the machine after the first one logs out, sits idle on the login screen for 30 seconds, leaves the app for 10 seconds, is locked, and has the app closed from the app switcher
- [ ] 8.2 With the real machine, buy an item and leave the app at once. Check that the item is dispensed, the machine is released within about 10 seconds, and the balance is correct after logging in again. Repeat with a sold-out item and check the refund message
- [ ] 8.3 Run the full unit test suite and confirm that every test passes

## Workflow follow-up

- Archive the change on this branch before its pull request is merged.
