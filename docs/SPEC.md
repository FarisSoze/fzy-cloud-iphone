# Fzy Cloud for iPhone: spec

Native SwiftUI app for a home cloud ("Fzy Cloud", a Windows PC running Docker apps). Arabic only, right-to-left.
It talks to the desktop app's phone API at the server address from the pairing link (for example `https://cloud.example.com`, reached through a Cloudflare tunnel; no VPN needed). The app ships with no addresses of its own.

## Build facts (no Mac here)

- Built on Codemagic (`codemagic.yaml`), never on a local Mac. XcodeGen makes the project from `project.yml`.
- Output: an UNSIGNED `.ipa` (`CODE_SIGNING_ALLOWED=NO`). The owner signs it with their own certificate.
  So: no push notifications (APNs), no App Groups, no iCloud, no associated domains / universal links, no extensions in v1.
- Deployment target iOS 17.0. Built with the latest Xcode (iOS 26 SDK). Use iOS 26-only APIs (Liquid Glass `glassEffect`, etc.) only behind `if #available(iOS 26, *)`.
- Swift 6 language mode is NOT required; use Swift 5 mode with `@MainActor` view models and `@Observable` (Observation framework, iOS 17).
- No third-party packages.
- Bundle id `io.github.farissoze.fzycloud` (project.yml), display name `Fzy Cloud`, URL scheme `fzycloud`.

## Phone API (served by the desktop app, src/Api.cs)

All responses are JSON (UTF-8). All times are the PC's local time WITHOUT a zone: `yyyy-MM-ddTHH:mm:ss`; `/v1/status` sends the PC's offset from UTC as `utcOffset` (minutes). The app remembers it and parses every time with it (the phone's own offset until it is known).
One exception: `backup.lastFail.at` is `yyyy-MM-dd HH:mm:ss` (space). Parse both formats with the same offset.
Errors: non-2xx with `{"error": "<Arabic message for the user>"}`. 401 = device not paired / token removed. 429 = too many bad attempts (15 min).

### GET /v1/health (no auth)
`{"ok":true,"name":"Fzy Cloud","version":1}`

### POST /v1/pair (no auth)
Body `{"code":"<one-time code>","name":"<device name, max 40>"}` → `{"token":"fzy_…","deviceId":"…","name":"Fzy Cloud"}`.
The code comes from the QR code shown in the desktop app: `fzycloud://pair?s=https%3A%2F%2Fcloud.example.com&c=<code>`.
`s` = server base URL (must be https), `c` = code (valid 10 minutes, one use). Wrong/expired → 401 with Arabic error.
The token never expires; keep it in the Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`). Send it as `Authorization: Bearer <token>`.

### GET /v1/status
```json
{
  "time": "2026-12-08T10:30:34",
  "mode": "normal",                       // normal | gaming | local  (PC mode: عادي / ألعاب / محلي فقط)
  "engine": true,                         // Docker engine up
  "cloudOff": false,                      // true = the owner turned the cloud off on purpose to free memory (not a fault)
  "apps": [ {"id":"photos","up":true,"state":"running","url":"https://photos.example.com"}, {"id":"drive",...}, {"id":"pass",...}, {"id":"papers",...} ],
                                          // url = the app's website (https); the phone prefers it over its built-in address
  "backup": {
    "running": false, "phase": "",        // phase while running: "files" | "docker" | other text
    "attached": true,                     // backup drive E connected
    "lastError": null,                    // string if the last backup started by hand failed; the PC keeps it until the next one started by hand
    "lastFail": {"at":"2026-12-08 04:30:01","text":"<English log line>","reason":"<Arabic, short>"} | null,
    "lastFiles":  {"at":"2026-12-07T04:41:15","size":561490111003,"errors":0} | null,   // cloud files snapshot
    "lastDocker": {"at":"2026-12-07T04:43:41","size":41778413568,"errors":0} | null,    // Docker disk snapshot
    "next": "2026-12-09T04:30:00"         // next nightly backup
  },
  "drives": { "f": {"used":…,"free":…,"total":…} | null, "e": {…} | null },   // bytes. F = cloud disk, E = backup disk
  "photos": {"photos":105458,"videos":33229,"bytes":453989732962} | absent,
  "ram": {"used":…,"total":…,"cloud":…} | null,                                 // bytes; cloud = the Docker VM
  "net": {"down":0.0,"up":0.0},                                                  // Mbit/s right now
  "updates": 0,                                                                  // apps with an update ready
  "summary": "كل شيء شغّال" | "<problem text>" | null,
  "healthy": true,
  "notify": {"server":"https://ntfy.example.com","topic":"home-cloud","user":"me"},   // ntfy details for the Settings copy rows
  "utcOffset": 180                        // the PC's offset from UTC in minutes
}
```
Show `lastFail` only when it is newer than `lastFiles.at` (a later success clears it).
`lastError` has no time: the phone remembers when it first saw the text (or, when this phone started that backup itself, its start time) and hides it once `lastFiles.at` is newer.
The phone API runs through the same Cloudflare tunnel as the apps, so when the cloud is off or the PC is in gaming mode the phone usually
gets no answer at all; it then shows "الكمبيوتر ما يرد" in grey, with what the last status said.
A backup is "late" when `lastFiles.at` is older than 36 hours.

### POST /v1/backup
Starts a backup of the cloud files now (a snapshot of the cloud folder to drive E; the apps keep running, and the databases are copied by the nightly backup only).
200 `{"started":true,"message":"…"}`; 409 `{"started":false,"message":"<Arabic reason>"}` (already running, drive E not attached).
After starting, poll `/v1/status` every ~4 s while `backup.running` is true (and the app is in the foreground).

### GET /v1/events?limit=60
`{"events":[{"t":"2026-12-08T09:51:53","kind":"ok","text":"…"}, …]}` newest first. kind: `ok` | `info` | `warn` | `bad`.

### GET /v1/report  (optional `?id=2026-12-05`)
`{"report": {...} | null, "history": [{"id":"2026-12-05","range":"…","made":"…","title":"…"}]}`. Report fields:
`id, made, from, to, auto, since?, title, range, lines: [String]` (ready-made Arabic lines that start with an emoji),
`photos?: {total, videos, added?, videosAdded?}`, `backups: {nights (0-7), missing: [String], errors, docker, latestSize, latestAt} | null`,
`e`/`f`: `{used, free, total, growth?, weeksLeft?} | null`, `problems: {bad, warn, items: [{t,kind,text}]}`, `updates`.
Strings in `range`/`missing`/`lines` may contain Unicode isolates (U+2066…U+2069); display them as-is.

### POST /v1/unpair
Removes this device on the PC. → `{"ok":true}`. Then delete the token locally.

## Screens (Arabic, RTL, Apple-like and calm; generous spacing; SF Pro / system font; no custom fonts)

1. **Welcome / pairing** (no token): BrandMark image, title "Fzy Cloud", one line about what the app does (الصور والملفات وكلمات السر والأوراق والنسخ الاحتياطي), numbered steps:
   افتح برنامج Fzy Cloud على الكمبيوتر ← روح للإعدادات، قسم «تطبيق الآيفون» ← اضغط «اربط آيفون» ← امسح الرمز بكاميرا الآيفون، واضغط الرابط اللي يطلع على الشاشة. A secondary paste action (the system `PasteButton`, so iOS shows no "Allow Paste" prompt, under the line "عندك رابط الربط منسوخ؟ الصقه من هنا"), shown only when the clipboard holds text, and a quiet "جرّب بالعرض التجريبي" (demo mode).
   Pairing in progress / error states shown inline (and spoken by VoiceOver).
2. **Home (الرئيسية)**: large status header (a big status symbol + "كل شيء شغّال" / problem summary; "السحابة طافية بطلبك" when `cloudOff`; "الكمبيوتر ما يرد" when unreachable, with last-updated time; a spinner until the first status arrives).
   - **Apps**: one row of four icons (two rows at accessibility text sizes) with their names; a small badge on the icon only when an app is stopped or paused for the backup. Immich (AppPhotos, "الصور"), Drive (AppDrive, "الملفات"), Vaultwarden (AppPass, "كلمات السر"), Paperless (AppPapers, "الأوراق"). Tap opens the native app if installed (custom scheme via `canOpenURL`), else the website in Safari (`openURL`):
     `apps[].url` from the status (kept between launches); until the PC has sent it, the built-in addresses
     Each website address comes from `apps[].url` (cached on the phone). Before the PC has answered once there is no address: a tap then opens the App Store page when the app is not installed.
     Native schemes (verified in each app's Info.plist; all four are in LSApplicationQueriesSchemes):
     photos → `immich://` (Immich, App Store id 1613945652), drive → `opencloud://` (OpenCloud, id 6743121005),
     pass → `bitwarden://` (Bitwarden, works with Vaultwarden, id 1137397744), papers → `x-paperless://v1/close_filter` (Swift Paperless, id 6448698521; a bare scheme shows an error banner there).
     Long-press context menu on a tile: "افتح في Safari", "انسخ الرابط", and "نزّل التطبيق" (App Store link) when the app isn't installed; the same actions are VoiceOver actions on the tile.
   - **Backup card** (AppBackup icon): last files backup + last Docker backup (relative time in Arabic, e.g. "اليوم 4:41 ص" / "أمس" / date), size, a status dot (green < 36 h, amber late, red failed), the failure reason if any, "النسخة الجاية" time, drive E attached or not.
     Primary button **"انسخ الآن"** with a confirmation dialog; while running: the phase banner replaces the button; when the button is disabled, a line under it says why (phone offline, PC not answering, drive E unplugged). Show the 409 message if refused.
   - **Storage**: F and E as two capacity rows or rings (used/total, free).
   - **Photos**: counts (صور / فيديو) and library size.
   - Small footer: RAM in use, network now, updates ready count, PC mode.
   - Pull to refresh; auto refresh every 30 s while visible.
3. **Events (الأحداث)**: list grouped by day (اليوم / أمس / date), each row an SF Symbol tinted by kind (ok: checkmark.circle.fill green, info: info.circle.fill blue, warn: exclamationmark.triangle.fill orange, bad: xmark.octagon.fill red), text, time. Tab badge = number of `bad`/`warn` events newer than the last time the user opened this tab (stored in UserDefaults).
4. **Weekly report (التقرير)**: title + range, the `lines` as rows, backups nights as 7 small dots, problems list; history picker if more than one.
5. **Settings (الإعدادات)** (from a toolbar button on Home, as a sheet): computer address, phone name, "افصل هذا الجوال" (unpair, destructive, confirmation),
   notifications section: explain that instant alerts come through the free **ntfy** app (server, user and topic from `notify` in the status — copy buttons; nothing is built in), and that tapping an alert opens Fzy Cloud on the events page; a button that opens the ntfy app (`ntfy://` if installed) or its App Store page (https://apps.apple.com/app/ntfy/id1625396347).
   Toggle "تنبيهات إضافية من التطبيق" (local notifications from background refresh, off by default).
   About: app version.

## Deep links
- `fzycloud://pair?s=…&c=…` → pair (from any screen; if already paired, ask before replacing).
- `fzycloud://events` → open the Events tab (ntfy alerts carry this as their click action).

## Background (optional, opt-in)
`BGAppRefreshTask` id `io.github.farissoze.fzycloud.refresh` (read from `BGTaskSchedulerPermittedIdentifiers` in Info.plist, set in project.yml): fetch `/v1/events?limit=20`, post local notifications for new `bad`/`warn` events since the last seen time. iOS decides when this runs; say so in Settings.

## Demo mode
Launch argument `-demo` or the welcome button: fake data (healthy cloud, a few events, a report) and no network. Used for simulator screenshots on Codemagic.
`scripts/screens.sh` launches `-demo -screen <name>` with name = `welcome | home | backup | events | report | settings`:
welcome shows the pairing screen even in demo; home = Home tab scrolled to top; backup = Home with a backup RUNNING (progress shown);
events / report = those tabs; settings = Home with the Settings sheet open. Also `-AppleLanguages (ar)`. Demo mode never touches the Keychain or network.
Three more for the states that are not healthy: offline = Home with the PC not answering (last status kept); cloudoff = the cloud turned off;
problems = an app down, drive E unplugged and a failed backup.
In demo mode (outside screenshots) show a small "عرض تجريبي" capsule and a way back to the welcome screen.

## Look
- System backgrounds (`.systemGroupedBackground`), cards with continuous corner radius 22 (26 on iOS 26, like the system's list sections), soft separators, SF Symbols, `.contentTransition(.numericText())` for numbers, subtle spring animations, haptics (`.sensoryFeedback`) on backup start / pair success.
- Accent = AccentColor (#005EBD light, #0A84FF dark, deeper with Increase Contrast). Status colours: system green, orange and red.
- Numbers: Western digits (0-9), sizes as "523 GB" / "1.8 TB", isolated LTR inside Arabic text.
- Dark and light mode both supported; images in the asset catalog already have day/night variants.
- Accessibility: Dynamic Type, VoiceOver labels in Arabic on every icon-only control, 44 pt minimum hit targets.
