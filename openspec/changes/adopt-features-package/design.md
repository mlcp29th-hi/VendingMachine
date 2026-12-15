# Design

## Context

The app target holds only Xcode's SwiftData template: `VendingMachineApp.swift` (`@main` with a `ModelContainer`), `ContentView.swift` and `Item.swift`. Every target supports iOS, macOS and visionOS at 26.5 (`SUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx xros xrsimulator"`, `TARGETED_DEVICE_FAMILY = "1,2,7"`). `AGENTS.md` runs unit tests on macOS against `VendingMachineTests`, which contains one empty test.

The project uses Xcode 16+ synchronized folders (`PBXFileSystemSynchronizedRootGroup`, `objectVersion = 77`). Adding or deleting files under `VendingMachine/` therefore needs no edit to `project.pbxproj`. Linking a package and changing build settings do.

The reference is the Archery app (`mlcp29th-hi/Archery`). Its `Features/Package.swift` targets `.iOS(.v26)`, pins TCA exactly, and holds the `@main` entry point. Its app target links the package as a local folder reference.

## Goals / Non-Goals

**Goals:**
- Give the project the shape that every later feature will follow, matching Archery's conventions so that the two projects read alike.
- Keep every commit buildable on an iOS Simulator, with all unit tests passing.

**Non-Goals:**
- Copying Archery's persistence (SQLiteData), its `Dependencies/` clients or its `Shared/` folder. Those folders are created when something first needs them.
- Removing the `VendingMachineTests` and `VendingMachineUITests` targets. They stay as they are, as in Archery.
- Setting up a test plan or CI.

## Decisions

### Package layout mirrors Archery

```
Features/
  .gitignore                      copied from Archery's Features/.gitignore
  Package.swift
  Sources/Features/
    VendingMachineApp.swift       @main
    App/AppFeature.swift          @Reducer, empty @ObservableState State and Action
    App/AppView.swift             placeholder screen bound to StoreOf<AppFeature>
  Tests/FeaturesTests/
    AppFeatureTests.swift         Swift Testing + TestStore
```

`Package.swift` uses `swift-tools-version: 6.2` and `platforms: [.iOS(.v26)]`. It defines one `Features` library product, a `Features` target and a `FeaturesTests` test target. Its single dependency is `.package(url: "https://github.com/pointfreeco/swift-composable-architecture", exact: "1.26.0", traits: ["ComposableArchitecture2Deprecations"])`, the same pin and trait as Archery. It declares no `resources:` because there are none yet. Copy the `extension Target.Dependency { static let tca = ... }` shorthand from Archery, but leave out `sqliteData`.

New features follow Archery's file convention: a `<Name>/` folder holding `<Name>Feature.swift` (`@Reducer`) and `<Name>View.swift`, with tests in `Tests/FeaturesTests/<Name>FeatureTests.swift`.

*Alternatives considered:* a multi-module package with one target per feature was rejected as premature for an empty project, and it would diverge from Archery. Supporting macOS in the package was rejected because the user chose iOS only.

### The `@main` entry point lives in the package

`VendingMachineApp` moves into `Features/Sources/Features/`. It shows `AppView(store: Store(initialState: AppFeature.State()) { AppFeature() })`. Because the app is declared inside the same module as its features, no type needs to be `public`. This matches Archery.

The app target then has no Swift sources of its own, only `Assets.xcassets`. It still links because the linker resolves `main` from the `Features` library, but this is verified explicitly (see Risks).

*Alternative considered:* keep a thin `@main` in the app target that imports `Features`. That would force `AppFeature`, `AppView` and every type they expose to be `public`, adding noise to every future feature for no benefit.

### Link the package as a local reference, the way Archery does

Archery's `project.pbxproj` links its package with four entries, and this project needs the same four (with new 24-hex-digit object IDs):

1. A `PBXFileReference` for the folder: `{isa = PBXFileReference; lastKnownFileType = wrapper; path = Features; sourceTree = "<group>"; }`, listed first in the main group's `children`.
2. An `XCSwiftPackageProductDependency` with `productName = Features;`, listed in the `VendingMachine` target's `packageProductDependencies`.
3. A `PBXBuildFile` with `productRef =` pointing at entry 2, listed in the `VendingMachine` target's Frameworks build phase `files`.
4. A `/* Begin PBXBuildFile section */` block to hold entry 3, if the file has none.

Xcode resolves the package on the next build and writes `VendingMachine.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`. That file is committed, as in Archery. Change a version in `Features/Package.swift`, never by hand-editing `Package.resolved`.

### iOS-only build settings on every target

In all six build configurations (Debug and Release of the app, unit-test and UI-test targets):

- `SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";`
- `TARGETED_DEVICE_FAMILY = "1,2";`
- `SDKROOT = iphoneos;`
- remove `MACOSX_DEPLOYMENT_TARGET` and `XROS_DEPLOYMENT_TARGET`

`IPHONEOS_DEPLOYMENT_TARGET` stays at 26.5, above the package's `.v26` minimum. All other settings stay, including `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` on the app target. That setting does not reach the package, so the package uses Swift's default isolation, as Archery's does.

### Unit tests move to the package

`AGENTS.md` changes as follows. Everything outside its test sections stays as it is.

- "Write unit tests with Swift Testing … in `VendingMachineTests`" becomes `Features/Tests/FeaturesTests`, using TCA's `TestStore` for reducers. XCTest stays only for UI tests in `VendingMachineUITests`.
- "Running unit tests" becomes:

  ```bash
  R="$(mktemp -d)/unit.xcresult"
  cd Features && xcodebuild test -scheme Features \
    -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
    -skipMacroValidation -resultBundlePath "$R" -quiet
  xcrun xcresulttool get test-results summary --path "$R"
  ```

  The line "Run them on macOS, which needs no simulator" is replaced by a note that the package is iOS-only, so `swift test` and macOS destinations do not work.
- The note that `xcodebuild` does not print why a test failed (read `failureText`) stays.

`-skipMacroValidation` is needed because `xcodebuild`, run from the command line, refuses to expand macros from packages that have not been trusted in Xcode, and TCA's `@Reducer` and `@ObservableState` are macros.

### How it is tested

The change adds no behavior, so it has no RED/GREEN pairs (`AGENTS.md` lets project settings and structure skip a failing test, as long as the check is stated). Each step is checked as follows:

- **Package:** the unit test command reports exactly one passing test, `AppFeatureTests`. This proves the package, TCA's macros and the test target are wired together. The test builds a `TestStore(initialState: AppFeature.State()) { AppFeature() }` on the main actor and asserts that its state equals `AppFeature.State()`.
- **App:** `xcodebuild build -project VendingMachine.xcodeproj -scheme VendingMachine -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -skipMacroValidation` succeeds. Booting the app in that simulator shows the placeholder `AppView`.
- **iOS only:** the same build succeeds, and `xcodebuild -showdestinations -project VendingMachine.xcodeproj -scheme VendingMachine` lists no macOS or visionOS destinations.

No seams for time, randomness or persistence are needed, because the root feature has no state or effects.

## Risks / Trade-offs

- [An app target with no Swift sources might not link the package's `main`] → The app build check catches it. If it fails, add a one-line file to `VendingMachine/` that references the module (for example `import Features`) and record why in the commit.
- [`iPhone 17 Pro` may not exist on every machine's Xcode] → If it is missing, pick an available iPhone from `xcrun simctl list devices available` and use the same name in `AGENTS.md`.
- [Hand-editing `project.pbxproj` can corrupt the project] → Make the edits in small commits, and after each one confirm that `xcodebuild -list -project VendingMachine.xcodeproj` still parses the project.
- [The package's TCA pin and the app's `Package.resolved` can drift apart] → Pin TCA exactly in `Package.swift` and commit `Package.resolved`.
- [Dropping macOS and visionOS] → Accepted: the user chose iOS only. Adding them back later means adding platforms to the package and the build settings.

## Migration Plan

There is no data or user to migrate. To roll back, revert the pull request.
