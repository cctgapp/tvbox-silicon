---
name: macos13-support
description: Use when lowering or maintaining Yingxia's macOS minimum version at macOS 13, auditing SwiftUI availability, or fixing Ventura build/runtime issues.
---

# macOS 13 Support

Use this skill when changing the minimum macOS version or making app code work on Ventura. A successful build with the current SDK does not prove that an API exists at runtime on macOS 13; check both compile-time and runtime availability.

## Repository constraints

- The macOS app deployment target is `13.0` in [`project.yml`](../../../project.yml), and `Package.swift` uses `.macOS(.v13)`.
- `YingxiaWidgets-macOS` deliberately keeps its own `MACOSX_DEPLOYMENT_TARGET` at `15.0`. Do not lower it just because the main app supports Ventura; macOS 13 users can run the app without the macOS widget extension.
- The `MACOS13` compilation condition is defined for macOS in `project.yml` (`SWIFT_ACTIVE_COMPILATION_CONDITIONS: $(inherited) MACOS13`) and in `Package.swift` (`swiftSettings: [.define("MACOS13", .when(platforms: [.macOS]))]`). It is the single switch for gating out features that cannot be ported to Ventura.
- [`App/MacOS13Compat.swift`](../../../App/MacOS13Compat.swift) is the shared compatibility layer. Search and extend it before adding another one-off fallback.

## Strategy: gate whole features with `#if !MACOS13`

Main has moved far ahead of what Ventura can run (167+ `@Observable` types, macOS 14/15-only SwiftUI and AVFoundation APIs, widgets with App Intents). Porting every feature piecemeal is not worth it: delete whole incompatible blocks on macOS 13 with `#if !MACOS13` / `#if MACOS13`, and give each removed declaration or return value a small fallback. This keeps one source tree for both old and new macOS without trying to emulate newer APIs.

Typical blocks gated out under `MACOS13`:
- `Observation` / `@Observable` / `withObservationTracking` / `@Environment(ObservableObject.self)` — globally converted to Combine `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`, `@EnvironmentObject`; observable models injected through `.environmentObject(...)` instead of `.environment(...)`.
- Newer SwiftUI views and modifiers: `ContentUnavailableView`, `KeyframeAnimator`, `onGeometryChange`, `onScrollGeometryChange`, `buttonStyle(.glass)`, `Color.mix`, `Color.Resolved`, `.inspector`, `@DismissWindow`/`dismissWindow(id:)`, `symbolEffect`, `.onKeyPress` returning `.handled`.
- App Intents in widgets (`Button(intent:)`, `WidgetOpenIntent`) — widget tiles become plain buttons; the widget extension still targets macOS 15.
- `AVSampleBufferVideoRenderer` flush notifications, `MusicLyricsWave.spring`, `WKWebsiteDataStore(forIdentifier:)` — fall back to simpler behavior or `.default()`.
- `KokoroMLX` is restricted to iOS in `Package.swift` (MLX / Swift 6 language requirements).
- `AETHER=0` leaves AetherEngine frameworks out of the build when they are not needed for testing.

## Migration workflow

1. Confirm the deployment target for each XcodeGen target. App, widget, helper, and test targets can have different minimum OS versions.
2. Build the macOS scheme with `MACOS13` and fix errors in batches. Expect cascading errors after wrapping a declaration in `#if !MACOS13`: every reference needs either a `#if MACOS13` fallback (a stored property, `nil`/empty array, `.default()`, a no-op view) or its own `#if !MACOS13` guard around the call site.
3. Watch for functions whose only `return` was inside `#if !MACOS13` ("missing return in instance/static method"). Provide a `MACOS13` return before building for both architectures; some of these only surface when `x86_64` is added to `ARCHS`.
4. SwiftUI type-check timeouts ("unable to type-check this expression in reasonable time") are common in large `View` bodies on macOS 13. Break up expressions into local `let` values or erase subviews with `AnyView` rather than weakening the whole feature; wrapping a complex `#else` branch in `AnyView(...)` is usually enough.
5. `compatOnKeyPress` closures in this repository return `Void`, not `.handled`. Do not write `return .handled` inside them.
   Beware the empty-branch trap: wrapping the only view in a `@ViewBuilder` helper's branch with `#if !MACOS13` makes that branch return `EmptyView` on macOS 13, silently swallowing the whole content (this blanked Settings, sources and other pages via `pageSearchable`). Every gated branch of a view-builder helper must still produce a view — `self`, `content`, or a plain fallback — under `MACOS13`.
6. Converting `@Observable` to `ObservableObject` only works if the view-facing stored properties carry `@Published`. Converted models with no `@Published` never refresh the UI (sidebar taps, play presentation). Add `@Published` to genuine stored state, but never to private caches/derived storage mutated during body evaluation, and never to computed properties, `weak`/`static`/`lazy` properties, or multi-variable declarations. Where a controller relied on `withObservationTracking` (e.g. `PlayerWindowController.track()`), subscribe to `objectWillChange` under `MACOS13` instead. Optional `@Environment(Type.self)` values cannot become `@EnvironmentObject var x: T?` (unsupported); inject a non-optional inert instance (e.g. `LiveGuide.none`) at the root instead.
7. Keep modern-platform behavior while guarding macOS-only availability:

   ```swift
   @ViewBuilder
   func compatExample() -> some View {
       #if os(macOS)
       if #available(macOS 14, *) {
           self.newerModifier()
       } else {
           self
       }
       #else
       self.newerModifier()
       #endif
   }
   ```

   Prefer a genuine older-API equivalent where one exists; use a no-op only when the feature is an optional enhancement. Check the actual introduction version per API—some APIs used here are available from macOS 13.3, while many others require 14 or 15.
8. Build for **both** `arm64` and `x86_64` before packaging. Verify the built executable's `minos 13.0`, version/build number, and ad-hoc signature.

```sh
xcodebuild -project TVBox.xcodeproj -scheme TVBox-macOS -configuration Release \
  -derivedDataPath build/DerivedData-mac13 \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= CODE_SIGNING_ALLOWED=NO \
  AETHER=0 build
```

Local test DMGs are ad-hoc signed and **not notarized**, named `Yingxia-<version>-macos13-{arm64,intel}-local.dmg`, and shipped as a GitHub prerelease for testing only. Keep the `Vendor/*/*.xcframework` symlinks pointing at relative paths in committed work; for local builds, absolute paths into `~/Library/Caches/tvbox-*` may be needed so SwiftPM accepts the binary artifacts, but do not commit those absolute paths.

To validate on an actual macOS 13 environment, run the app there: a successful build only checks deployment annotations, not runtime availability or whether optional UI degrades acceptably.
