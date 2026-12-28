# Padel Partner server

Cloud Functions that do what the app can't be trusted to do itself: check sign-in codes, check purchases with Apple and Google, and apply the free-plan limits. `firestore.rules` accepts only sign-ins issued here.

**Nothing here is live yet.** Going live needs the owner's go-ahead.

| Function | What it does |
|---|---|
| `requestSignInCode` | Emails a 6-digit code. Limits: 10 a day per email, 40 an hour per address, 500 an hour in total |
| `verifySignInCode` | Checks it (5 tries, 10 minutes, one use) and signs in |
| `createGame`, `requestToJoin`, `startChat` | Apply the free limits: host 2, join 4, start 5 chats per calendar month, Pakistan time |
| `inviteToGame`, `endInvite` | A host invites a friend to a place in their game, or the invite is declined or taken back |
| `searchPlayers`, `onProfile` | Finds players by name or username, 200 searches an hour each, and keeps the list it searches up to date. The first search ever adds everyone who signed up before. See `src/players.js` |
| `searchPlaces`, `placeLocation` | Google Maps search when hosting. Limits per hour: 200 searches and 60 picks a player, 3,000 and 1,000 in total |
| `tournament` | Everything about tournaments except adding points: creating (needs Pro only once `config/app` says so), entering, invites, the draw and schedule, results. `data.action` says which; see `src/tournaments.js` |
| `verifyPurchase` | Checks a purchase with the store and links it to one account |
| `appStoreNotifications`, `playNotifications` | Renewals, cancellations and refunds |
| `claimCoupon` | Gives 14 days of Pro for a coupon. Once per person, 10 tries an hour |
| `createCoupon`, `listCoupons`, `stopCoupon` | The owner's Coupons screen. Refused for everyone else |
| `countGames` | Every hour, adds finished games to `stats/{uid}`. A game counts once, for the host and each approved player, if at least two people were in it. Cancelled games don't count, nor do games from app versions that don't send a start time |
| `registerDevice`, `forgetDevice` | Which phone gets a player's push notifications, and who is blocked on it. See `src/push.js` |
| `onGameMessage`, `onTournamentMessage`, `onDirectMessage` | Push a chat message to the other players |
| `onJoinRequest`, `onGame`, `onFriend`, `onMatch` | Add an alert when someone asks to join, joins, is accepted or declined, when a friend hosts a game (at most 3 a day from one host and 5 to one player), when a game changes or is cancelled, for friend requests, and when a tournament match moves. See `src/alerts.js`; tournaments add theirs in `src/tournaments.js` |
| `onAlert` | Pushes each new alert to the player's phones |
| `remindPlayers` | Every 10 minutes, reminds everyone in a game that starts within the hour, once |
| `deleteAccount` | Deletes the account's data |
| `gameInvite` | Public. The game details a shared link shows in a browser, through the website's `/api/game/<id>`, with the court's location if the host gave one. Names nobody |
| `tournamentScoreboard` | Public. The scoreboard at `/t/<id>`, through the website's `/api/tournament/<id>`. Only for tournaments whose organiser turned it on, and with first names only. See `src/scoreboard.js` |

How the limits count: cancelling a hosted game doesn't give it back. A join request counts when it is sent and is given back if the host declines or cancels. Replying in a chat someone else opened never counts. New accounts have no limits for 23 days.

Pro is one date, `proExpiresAt` on `entitlements/{uid}`: the later of `storeExpiresAt` (subscription) and `couponEndsAt`. Check it only through `planOf` in `src/shared.js`.

## Who can make coupons

Accounts with `owner: true` on their `entitlements/{uid}` document. Nobody can set it from the app. In the Firebase console, open Firestore, find the `accounts` document with your email, copy its `uid`, then add the boolean field `owner` = `true` to `entitlements/{that uid}`. The app then shows Coupons in Profile, Settings. Deleting the account removes the right.

## Test locally

Needs Node 22 and Java 17 or newer. Nothing touches the live project.

```bash
(cd functions && npm ci) && (cd test/firestore_rules && npm ci && npm test)
```

```bash
(cd functions && npm test && npm run test:emulator)
```

To use the app against the local copy, start it, then run a debug build. Codes are printed in the emulator's log instead of being emailed.

```bash
(cd functions && node test/local-secrets.js && ../test/firestore_rules/node_modules/.bin/firebase emulators:start --config ../firebase.server.json --only auth,firestore,functions --project demo-padel-partner)
```

```bash
flutter run --dart-define=FIREBASE_EMULATORS=true
```

## Turning on notifications

Everything here only adds to the server, so app versions without notifications keep working.

1. **Permissions.** Enable the Firebase Cloud Messaging API, and give `97454348674-compute@developer.gserviceaccount.com` these roles in this project: Firebase Cloud Messaging API Admin, Eventarc Event Receiver, Cloud Run Invoker. Without the first, alerts appear in the app but nothing is pushed, and the log says `Push failed`.
2. **Indexes and rules** first.
   ```bash
   test/firestore_rules/node_modules/.bin/firebase deploy --config firebase.server.json --only firestore:indexes,firestore:rules
   ```
   In the Firebase console, open Firestore, Indexes, and wait until `alerts.fromUid` is enabled. Until then the new `deleteAccount` fails.
3. **Functions.** The nine new ones, and the two that changed. No `--force` needed.
   ```bash
   test/firestore_rules/node_modules/.bin/firebase deploy --config firebase.server.json --only functions:registerDevice,functions:forgetDevice,functions:onAlert,functions:onGameMessage,functions:onDirectMessage,functions:onJoinRequest,functions:onGame,functions:onFriend,functions:remindPlayers,functions:deleteAccount,functions:tournament
   ```
   The ones that follow the database can fail the first time, while Google sets up Eventarc. Wait a few minutes and run it again.
4. **iPhone.** In Firebase, Project settings, Cloud Messaging, upload an Apple push key (APNs) for the iOS app. The App ID `pk.jointt.padelpartner` needs the Push Notifications capability; Xcode's automatic signing adds it. Android needs neither.
5. **Website.** Publish the privacy policy and deletion page before the app version goes out.
6. **Check on real phones:** a message, a join request and a friend request, each with the app closed. Tap each one.

### The app's own sound

`tool/make_tone.py` makes it. Deploy the server before releasing the first app version that has it: that version replaces its Android notification channels when it opens. Phones with older versions keep the standard sound.

```bash
test/firestore_rules/node_modules/.bin/firebase deploy --config firebase.server.json --only functions:registerDevice,functions:requestToJoin,functions:onAlert,functions:onGameMessage,functions:onTournamentMessage,functions:onDirectMessage,functions:onJoinRequest,functions:onGame,functions:onMatch
```

## Turning on profile photos

Photos are small JPEGs in Firestore (`photos/{uid}`), so there is no storage bucket to set up. App versions without them keep working. With the old rules, the new app shows initials and can't save a photo.

1. **Rules and `deleteAccount`**, before the app version goes out.
   ```bash
   test/firestore_rules/node_modules/.bin/firebase deploy --config firebase.server.json --only firestore:rules,functions:deleteAccount
   ```
2. **Website.** Publish the privacy policy and deletion page.
3. **Store answers.** Add photos in App Store Connect and Play Console, see `store/listing/privacy-and-rating.md`.

To take down a reported photo: in the Firebase console, open Firestore, `photos`, the document named after the report's `reportedUid`. Delete its `jpeg` field and add the boolean `removed` = `true`. The player can't add another until that document is deleted. Phones that already have the photo open can show it for about 10 more minutes.

## Going live

The order matters: the current app stops working once the new rules are published, and the new app needs the server.

1. **Billing.** Turn on the pay-as-you-go (Blaze) plan for `padelpartner-74b7d` and set a budget alert.
2. **Mailbox.** Sign-in codes come from `codes@jointt.pk`, a Titan mailbox at Hostinger, over `smtp.titan.email`. The domain needs Titan's SPF and DKIM records and a DMARC record. The free plan allows 50 emails an hour and 300 a day; past that, people see "Couldn't send the code" until it frees up. The email itself is in `src/email.js`. It goes out as plain text and HTML together. Gmail has put longer versions in spam, so after changing it, send one from the mailbox to a Gmail address before deploying.
3. **Secrets.** Each command asks for the value. Never put them in this repository, which is public.
   - `CODE_SECRET`: a long random text
   - `CODES_MAIL_PASSWORD`: the password of the `codes@jointt.pk` mailbox. After changing it, set it here and redeploy `requestSignInCode`
   - `REVIEWER_EMAIL` and `REVIEWER_CODE`: the login for the stores' reviewers. The code must be 6 random digits. Set either to `off` to disable the login, then redeploy.
   ```bash
   firebase functions:secrets:set CODE_SECRET --config firebase.server.json
   ```
4. **Permissions.** The functions run as `97454348674-compute@developer.gserviceaccount.com`. In this project only, give it Cloud Build Service Account, Cloud Datastore User, Firebase Authentication Admin, and Service Account Token Creator on itself. Without the last one, correct codes fail.
   For the court search, also enable **Places API (New)** in this project. The server signs in to it as itself, so it needs no API key.
5. **Google Play.** Enable the Google Play Android Developer API, invite the same service account in Play Console with permission to view financial data and manage orders, and point real-time developer notifications at the `play-billing` topic. Let `google-play-developer-notifications@system.gserviceaccount.com` publish to it.
6. **App Store.** In App Store Connect, set the version 2 server notification address, for production and sandbox, to the `appStoreNotifications` URL.
7. **Deploy the server** with the project's own Firebase tool on Node 22. The one installed on the Mac carries an older Node and fails. `--force` accepts that failed Google Play notifications are retried.
   ```bash
   test/firestore_rules/node_modules/.bin/firebase deploy --config firebase.server.json --only functions,firestore:indexes --force
   ```
8. **Release the new app** to testers, then publish the rules. From here old versions stop working, and testers sign in again. Games and chats from before stay under the old ids, so they no longer belong to anyone: delete them after a backup.
   ```bash
   test/firestore_rules/node_modules/.bin/firebase deploy --config firebase.server.json --only firestore:rules
   ```
9. **Close the old way in.** Turn off anonymous sign-in in Firebase Authentication.
10. **Check with real purchases:** buy, renew, cancel and refund with a sandbox tester on iPhone and a licence tester on Android.
11. Turn the reviewer login off when it's no longer needed.
