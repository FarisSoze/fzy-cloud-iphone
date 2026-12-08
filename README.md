# Fzy Cloud for iPhone

تطبيق آيفون أصلي (SwiftUI) يتابع سحابة البيت: حالة البرامج، النسخ الاحتياطي وزر «انسخ الآن»، الأحداث، والتقرير الأسبوعي، ويفتح تطبيقات السحابة بضغطة.

A native SwiftUI iPhone app (Arabic, right-to-left) for a self-hosted home cloud. It talks to the Fzy Cloud desktop app's small phone API.
The app ships with no server addresses: everything (server, app links, alert settings) comes from the pairing QR code and the server itself.

- **Pairing:** the desktop app shows a one-time QR code (`fzycloud://pair?s=<server>&c=<code>`, valid 10 minutes). The phone trades it for its own token, kept in the Keychain.
- **Alerts:** instant alerts come through the free [ntfy](https://ntfy.sh) app; tapping one opens this app (`fzycloud://events`).
- **Demo:** launch with `-demo` (and `-screen home|backup|events|report|settings|welcome`) for fake data and no network.

## Build

There is no Mac in the loop: GitHub Actions builds it (`.github/workflows/ios.yml`, started by hand). XcodeGen makes the project from `project.yml`.
The result is an **unsigned** `.ipa` plus simulator screenshots; sign the `.ipa` with your own certificate before installing.

The API contract is in [docs/SPEC.md](docs/SPEC.md).
