---
name: macos13-support
description: Use when lowering or maintaining Yingxia's macOS minimum version at macOS 13, auditing SwiftUI availability, or fixing Ventura build/runtime issues.
---

# macOS 13 Support

Use this skill when changing the minimum macOS version or making app code work on Ventura. A successful build with the current SDK does not prove that an API exists at runtime on macOS 13; check both compile-time and runtime availability.

## Repository constraints

- The macOS app deployment target is `13.0` in [`project.yml`](../../../project.yml).
- `YingxiaWidgets-macOS` deliberately keeps its own `MACOSX_DEPLOYMENT_TARGET` at `15.0`. Do not lower it just because the main app supports Ventura; macOS 13 users can run the app without the macOS widget extension.
- [`App/MacOS13Compat.swift`](../../../App/MacOS13Compat.swift) is the shared compatibility layer. Search and extend it before adding another one-off fallback.

## Migration workflow

1. Confirm the deployment target for each XcodeGen target. App, widget, helper, and test targets can have different minimum OS versions.
2. Audit shared UI code for APIs newer than the target. For example, check `Observation`/`@Observable`, the two-value or `initial:` forms of `onChange`, `scrollPosition`, `contentMargins`, `onKeyPress`, `inspector`, and newer presentation or symbol-effect modifiers.
3. Keep modern-platform behavior while guarding macOS-only availability:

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

   Prefer a genuine older-API equivalent where one exists (for example, padding for content margins or a sheet for an inspector); use a no-op only when the feature is an optional enhancement. Check the actual introduction version per API—some APIs used here are available from macOS 13.3, while many others require 14 or 15.
4. On macOS 13, SwiftUI cannot observe the newer Observation model pattern. Use Combine `ObservableObject` and `@Published`; own view-lifetime models with `@StateObject` and observe injected models with `@ObservedObject`. The playlist import session, lyrics settings model, and song picker are examples in [`MusicPlaylistMatching.swift`](../../../Sources/TVCore/MusicPlaylistMatching.swift), [`MusicLyricsLook.swift`](../../../App/MusicLyricsLook.swift), and [`MusicSongPicker.swift`](../../../App/MusicSongPicker.swift).
5. Build the macOS scheme for both architectures and run it on an actual macOS 13 environment when possible. A successful build only checks deployment annotations; it does not exercise availability fallbacks or confirm that optional UI behavior degrades acceptably.

The Intel build used to validate the Ventura migration was:

```sh
xcodebuild -project TVBox.xcodeproj -scheme TVBox-macOS \
  -destination 'platform=macOS,arch=x86_64' \
  -derivedDataPath build/DerivedData-mac-intel \
  ARCHS=x86_64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO \
  -quiet build
```

`CODE_SIGNING_ALLOWED=NO` is appropriate for a local compatibility build, not a distributable release. Use the repository's signed/notarized packaging flow for public macOS releases.
