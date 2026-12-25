# Privacy, age rating and app content answers (draft)

Based on the app's code on 23 December 2026. Check again if the security fixes change what is stored.

## What leaves the phone

| Data | Where it goes | Why |
|---|---|---|
| Email address | Hostinger and Titan (our mailbox), to send the sign-in code | Sign-in |
| Name, username, age, gender, city, level, bio, play preferences | Firebase, visible to other players | Profile |
| Match chat and direct messages, notes on join requests | Firebase | Chat |
| Games hosted and joined, including the court address or map pin | Firebase, visible to other players | Finding games |
| Friend list | Firebase | Friends |
| Reports about players | Firebase | Safety |
| Account ID | Firebase | Linking the above to a player |

These stay on the phone: profile photo, date of birth and blocked players. The app doesn't ask for a phone number. The app never reads the phone's location. The map in the host screen goes to Google Maps, which can receive technical data such as an IP address.

The app has no advertising or analytics SDK, but the Google Maps SDK collects its own crash reports, device details, map interactions and a pseudonymous ID ([Google's disclosure](https://developers.google.com/maps/documentation/android-sdk/play-data-disclosure)). Firebase also receives an app ID and IP address ([Firebase's disclosure](https://firebase.google.com/docs/android/play-data-disclosure)).

## When server sign-in goes live

Checked on 23 December 2026 against `claude/project-thread-5u72th` (9fd188f). The email and profile are then stored in Firebase, linked to the account. Date of birth and photo still stay on the phone.

- **App Store:** no change. App functionality already covers preventing fraud.
- **Google Play:** add the purpose "Fraud prevention, security, and compliance" to Email address, because a hash of it stops someone repeating the 23 days, and codes are limited per email.
- After deletion, a hashed email with the trial's end date, and hashed purchase ids with their dates, are kept. The privacy policy and deletion page on that branch say so and must go live with it.
- Reviewer notes must say 6-digit code and include the reviewer login.

## When notifications go live

Checked on 24 December 2026 against the notifications branch.

| New data | Where it goes | Why |
|---|---|---|
| Push token and phone type (iPhone or Android), if the player allows notifications | Firebase | Sending notifications |
| Blocked players' account ids, stored with that token. They used to stay on the phone | Firebase | A blocked player must not cause a notification |
| Alerts (title, text, who and which game), deleted after about 30 days | Firebase | The alerts list |
| Player names, game details and the first 150 characters of a message, inside notifications | Firebase Cloud Messaging, and Apple on iPhone | Showing them |

- **App Store and Google Play answers:** no new data types. Device ID, User IDs, messages and other user content are already declared for app functionality and linked to the user.
- **Privacy policy and deletion page:** both change on that branch and must go live before or with the app version.
- Signing out removes the token. Deleting the account removes the tokens, the alerts and other players' alerts about that person.

## When profile photos go live

Checked on 25 December 2026 against the profile photo branch. This replaces what is said above about photos staying on the phone.

| New data | Where it goes | Why |
|---|---|---|
| Profile photo, if the player adds one. A small copy without location or camera details | Firebase, visible to every signed-in player | Profile |

- **App Store:** add **Photos or Videos**, for app functionality, linked to the user, not used for tracking.
- **Google Play:** add **Photos**: collected, not shared, optional, for app functionality and account management.
- **Privacy policy and deletion page:** both change on that branch and must go live before or with the app version.
- **Age rating:** no change. User-generated content, reporting and blocking are already declared.
- Photos chosen in earlier versions stay on the phone. Players are asked to add one again.
- Deleting the account deletes the photo.

## Google Play: Data safety

- Does the app collect or share user data? **Yes**
- Encrypted in transit? **Yes**
- Can users ask for deletion? **Yes**, in the app and at https://padelpartner-74b7d.web.app/delete-account.html

| Data type | Collected | Shared | Required | Purpose |
|---|---|---|---|---|
| Name | Yes | No | Yes | App functionality, account management |
| Email address | Yes | No | Yes | App functionality, account management |
| User IDs | Yes | No | Yes | App functionality, account management |
| Other personal info (age, gender, city, bio) | Yes | No | Yes, except bio | App functionality, account management |
| Purchase history (Pro) | Yes | No | No | App functionality |
| Other in-app messages | Yes | No | No | App functionality, safety |
| Other user-generated content (games, notes, reports) | Yes | No | No | App functionality, safety |
| App interactions (Google Maps) | Yes | No | Yes | Analytics |
| Crash logs, diagnostics (Google Maps) | Yes | No | Yes | Analytics |
| Device or other IDs (Google Maps, Firebase) | Yes | No | Yes | App functionality, analytics |

"Shared" is No because Firebase, Hostinger and Titan work as service providers, and players choose to publish their own profile and games.

## App Store: App Privacy

Saved in App Store Connect on 23 December 2026, not published. None are used for tracking.

| Data type | Purpose | Linked to the user |
|---|---|---|
| Name, email address, emails or text messages (chat), other user content, user ID, purchase history | App functionality | Yes |
| Device ID, other data (age, gender, city) | App functionality, analytics | Yes |
| Product interaction, crash data, performance data, other diagnostic data (Google Maps) | Analytics | No |

## Age rating

| Question | Answer |
|---|---|
| Violence, sexual content, drugs, gambling, horror, medical | None |
| User-generated content | Yes (profiles, games, chat) |
| Messaging or chat | Yes |
| Report and block tools | Yes |
| Social media features | Yes: players discover and respond to other players' game posts in a public feed. Apple then sets the rating to at least 13+ |
| Dating and relationships | No |
| Shared location | No: hosts share a court's location, not their own |
| Unrestricted web access | No |
| Contests | Frequent (XP, levels and win rates) |
| Advertising | No |

The sign-up date picker only allows people aged 13 or over, matching the terms.

## Google Play: App content

- **Ads:** No. The unused sample ad banners in the code are never shown.
- **Sign-in details:** Google's reviewers can't create accounts, so they need a ready-made review account with a code that always works. The app has no such account yet. This also blocks the target audience form.
- **Content rating:** completed on 23 December 2026 after the owner approved IARC's terms, and not sent for review. Answers: social app, digital purchases, block and report tools; no chat moderation, no location sharing. Most regions give 12+; Brazil gives 14+.
- **Data safety:** every question is answered and saved as a draft. Play only allows the final save after the target audience form is done.
- **Privacy policy:** https://padelpartner-74b7d.web.app/privacy.html, saved.
- **Saved in Play Console on 23 December 2026:** ads, advertising ID (No), government, financial and health.
- **Target audience:** 13 and over (owner to confirm)
- **Government app, financial features, health features, news app:** No
