# Tasks

This change restructures the project and adds no behavior (`skip_specs: true`), so it has no spec scenarios and no RED/GREEN pairs. Each group says how it is checked instead. Every group is one commit and must leave the project building on an iOS Simulator with all unit tests passing. See `design.md` for the details each task refers to.

## 1. Features package with TCA, tested from the command line

Commit: `build: add Features package with TCA`

- [x] 1.1 Create `Features/Package.swift` (tools 6.2, `.iOS(.v26)`, a `Features` library, a `Features` target and a `FeaturesTests` test target, with TCA pinned to `exact: "1.26.0"` and the `ComposableArchitecture2Deprecations` trait). Copy `Features/.gitignore` from Archery. Check: `cd Features && xcodebuild -list` lists a `Features` scheme.
- [x] 1.2 Add `Features/Sources/Features/App/AppFeature.swift` (an `@Reducer` with an empty `@ObservableState struct State: Equatable` and an empty `Action`) and `App/AppView.swift` (a placeholder view bound to `StoreOf<AppFeature>` showing the text "Vending Machine"). Check: `cd Features && xcodebuild build -scheme Features -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -skipMacroValidation` succeeds.
- [x] 1.3 Add `Features/Tests/FeaturesTests/AppFeatureTests.swift`, a `@MainActor` Swift Testing smoke test that creates `TestStore(initialState: AppFeature.State()) { AppFeature() }` and expects its state to equal `AppFeature.State()`. This checks the wiring, not a behavior. Check: the test passes with the command from 1.4.
- [x] 1.4 Rewrite the unit-test parts of `AGENTS.md` as described in design.md under "Unit tests move to the package": tests live in `Features/Tests/FeaturesTests`, and the new `xcodebuild test -scheme Features` command runs on an iOS Simulator with `-skipMacroValidation`. Keep the `xcresulttool` summary step and the `failureText` note. Check: run the command exactly as written in `AGENTS.md`; the summary reports 1 test passed and 0 failed.

## 2. iOS-only targets

Commit: `build: limit all targets to iOS`

- [ ] 2.1 In all six build configurations in `VendingMachine.xcodeproj/project.pbxproj`, set `SUPPORTED_PLATFORMS = "iphoneos iphonesimulator"`, `TARGETED_DEVICE_FAMILY = "1,2"` and `SDKROOT = iphoneos`, and remove `MACOSX_DEPLOYMENT_TARGET` and `XROS_DEPLOYMENT_TARGET`. Check: `xcodebuild -list -project VendingMachine.xcodeproj` still parses the project, and `xcodebuild -showdestinations -project VendingMachine.xcodeproj -scheme VendingMachine` lists no macOS or visionOS destination.
- [ ] 2.2 Check that the unchanged template app still builds: `xcodebuild build -project VendingMachine.xcodeproj -scheme VendingMachine -destination 'platform=iOS Simulator,name=iPhone 17 Pro'` succeeds, and the unit test command from `AGENTS.md` still reports 1 passed.

## 3. App runs from the Features package

Commit: `refactor: move app entry point into Features`

- [ ] 3.1 Link the package into the `VendingMachine` app target with the four `project.pbxproj` entries described in design.md under "Link the package as a local reference". Check: `xcodebuild -list -project VendingMachine.xcodeproj` still parses the project.
- [ ] 3.2 Add `Features/Sources/Features/VendingMachineApp.swift` (`@main`, showing `AppView` with a `Store` of `AppFeature`). Delete `VendingMachine/VendingMachineApp.swift`, `VendingMachine/ContentView.swift` and `VendingMachine/Item.swift`. Check: `grep -rn "SwiftData" VendingMachine Features` finds nothing.
- [ ] 3.3 Build the app: `xcodebuild build -project VendingMachine.xcodeproj -scheme VendingMachine -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -skipMacroValidation` succeeds, and `VendingMachine.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` exists, with `swift-composable-architecture` at 1.26.0, and is staged. If the link fails because the app target has no sources, apply the fallback in design.md under Risks.
- [ ] 3.4 Launch the app in the iPhone 17 Pro simulator (`xcrun simctl boot`, `install` and `launch` with bundle ID `tw.edu.ncku.csie.VendingMachine`), take a screenshot with `xcrun simctl io booted screenshot`, and confirm it shows the "Vending Machine" placeholder.

## 4. Full unit test suite

- [ ] 4.1 Run the full unit test suite with the command in `AGENTS.md`, and confirm in the `xcresulttool` summary that every test passes with no failures.

## Workflow follow-up

- Do this work on a branch named `chore/adopt-features-package`, created from the branch holding these planning artifacts, and open a pull request into `main` (GitHub Flow in `AGENTS.md`).
- Archive the change on the same branch before the pull request is merged, after running all unit tests. The change sets `skip_specs: true`, so archiving updates no specs.
