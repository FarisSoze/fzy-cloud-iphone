# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Stack
SwiftUI, iOS 17+ (built with the latest Xcode; Liquid Glass on iOS 26 behind availability checks). XcodeGen project, built unsigned on GitHub Actions; the owner signs the .ipa himself. No third-party packages.

## Users
The owner of a self-hosted home cloud that runs on his Windows PC. Not a developer; Arabic speaker. He checks the phone away from home, often briefly: "is everything fine?", "did last night's backup run?", and he opens his cloud apps (photos, files, passwords, papers) from here.

## Product Purpose
The phone companion of the Fzy Cloud desktop app: one glance at the cloud's health, backup state with a "back up now" button, recent events, the weekly report, and one-tap launch of the four cloud apps (native app if installed, website otherwise). Reached from anywhere through the desktop app's phone API; pairing by QR code.

## Positioning
Not a server admin tool. A calm, premium status companion: fewer, clearer things than the desktop app.

## Operating Context
Arabic, right to left; product names, numbers and units stay in Latin (Western digits). Day and night appearance. Often outdoors or on mobile data; the PC can be off or unreachable, which must read as a state, not an error wall.

## Capabilities and Constraints
- Reads status/events/report; the only remote action is "back up now" (with confirmation).
- No push service of its own (no APNs: sideloaded with the owner's certificate). Instant alerts come from the ntfy app; this app can also check in the background (opt-in, iOS decides when).
- The public source holds no addresses or personal details: everything comes from pairing and the server.

## Brand Commitments
Name "Fzy Cloud"; app icon = the night version of the cloud-and-house mark (blue cloud #0A84FF, white house). Inside the app, the cloud apps use the owner's own tile icon set, day and night variants. Taste: Apple-like, luxurious, calm; rejects flat/generic looks.

## Evidence on Hand
Icons in the asset catalog (BrandMark, AppPhotos, AppDrive, AppPass, AppPapers, AppBackup, AppStatus, AppShield, AppContainers). Simulator screenshots from CI (`out/screens`).

## Product Principles
- One glance answers "is everything fine?". Status first, details second.
- Say what happened and what to do, in his everyday words; no Docker/Kopia jargon on the surface.
- Quiet until something needs him. Colour only for state.
- Every action says exactly what it will do before it does it.

## Accessibility & Inclusion
Dynamic Type through accessibility sizes, VoiceOver labels in Arabic, 44 pt targets, Reduce Motion honoured, contrast in both appearances.
