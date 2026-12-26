# Padel Partner

Find a padel game near you, or host one and let other players request to join. Pakistan-first (Karachi, Lahore, Islamabad, …) with a clean Flutter UI and live cross-device sync via Firebase.

## What it does

- **Sign up / sign in** with email + 6-digit code checked by the server (no passwords)
- **Host a match** — pick club, court, day, time, vibe, cost, open spots, manual or auto-approve
- **Browse open courts** — discover games hosted by other users on any device
- **Request to join** — send a request; the host approves or declines
- **Manage requests** — host sees pending requests with each player's profile, level, and stats
- **Court line-up** — host assigns approved players to specific 2v2 court positions
- **Group chats** — one for each game and each tournament, synced live across devices
- **Friends** — send and accept friend requests, manage your list, DM friends
- **Profile** — stats, level progression, history, partners
- **Tournaments** — create one (free until Pro is on sale) with open or invite-only registration; the app makes the draw and schedule, and everyone follows the scores live, also on the web if the organiser turns that on
- **Subscription** — Pro tier (in-app purchase) gives a verified gold tick

## Quick start

```bash
flutter pub get
flutter run
```

## Build a release APK

```bash
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
```

## Configuration

Detailed Firebase / Google Maps / Android setup lives in [`SETUP.md`](SETUP.md).

For the architecture deep-dive, see [`TECHNICAL.md`](TECHNICAL.md).

For the work-in-progress / known issues list, see [`TODO.md`](TODO.md).

## Stack

- **Flutter** 3.3+ (Dart 3)
- **GetX** for state, routing, and reactive bindings
- **Firebase** — Auth (anonymous), Firestore (games / requests / chat / friendships), Storage
- **Google Maps Flutter** for the host's pin picker
- **In-App Purchase** for the Pro subscription
- **shared_preferences** for local persistence
- **app_links** for deep-link sharing (`padelpartner://join?…`)

## License

Proprietary. © Padel Partner.
