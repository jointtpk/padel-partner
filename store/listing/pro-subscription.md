# Pro subscription

Checked against the code on 23 December 2026.

## What the owner decided

- Free plan: host 2 games, join 4 games and start 5 new chats per calendar month.
- Pro removes those limits, adds the gold tick and lets a player create tournaments. Entering and following tournaments is free. The 23 days without limits don't include creating tournaments.
- Introductory prices: Rs 100 a month or Rs 960 a year.
- New accounts have no limits for their first 23 days.

Until Pro is on sale, everyone can create tournaments for free. When it goes on sale, open Firestore in the Firebase console and add the document `config/app` with the boolean field `tournamentsNeedPro` set to `true`. It works at once, without an app update, and tournaments that already exist carry on. Set it to `false` to open creating again.

## How the 23 days work

Apple only offers fixed free-trial lengths (3 days, 1 or 2 weeks, 1, 2, 3 or 6 months, 1 year), so 23 days can't be set up as a store trial. The app gives them itself: no payment method is asked for, nothing is charged, and the account then moves to the free plan. Don't call it a free trial of the subscription in the listings. Apple's rules don't say whether an app may do this, so if review objects, switch to a 1-month store trial.

## Not promised any more

- Priority matching: it doesn't exist.
- Full stats and history: match results are never recorded, so there is nothing to sell yet.

## Still needed before Pro can be sold

1. Purchase checks on a server. Until then `entitlement_service.dart` is a placeholder that never unlocks Pro. **Don't make the products available in the stores before the real one ships**, or players would pay and get nothing.
2. The server also has to enforce the monthly limits and set the end of the 23 days. The app only counts on the phone, so reinstalling resets it.
3. Paid Apps agreement, bank and tax details in App Store Connect, and a payments profile in Play Console.
4. The products below in both stores.

| Field | Monthly | Yearly |
|---|---|---|
| Product ID, both stores | `padel_pro_monthly` | `padel_pro_annual` |
| Name | Padel Partner Pro, monthly | Padel Partner Pro, yearly |
| Renews | Every month | Every year |
| Price in Pakistan | Rs 100 | Rs 960 |
| App Store subscription group | Padel Partner Pro | Padel Partner Pro |

The app shows whatever price the store returns.

## 14-day coupons

Rules checked on 23 December 2026.

| | Android | iPhone |
|---|---|---|
| Who makes the code | The owner, in the app: Profile, Settings, Coupons | The owner, in App Store Connect |
| Where players enter it | Profile, Settings, Claim coupon | Profile, Settings, Subscription, once Pro is on sale, on Apple's own sheet ("Redeem App Store code") |
| Works from | When the server and the new app are live | When the app and the Pro subscription are approved and on sale |

Why they differ: Apple's [App Review Guideline 3.1.1](https://developer.apple.com/app-store/review/guidelines/#in-app-purchase) says apps may not use their own mechanisms, such as license keys, to unlock features. Google's [Payments policy](https://support.google.com/googleplay/android-developer/answer/9858738) covers charging for features, and these coupons are free. **Never sell them**, or Google Play billing is required. Google's own promo codes don't fit: they need a payment method and renew into a paid subscription.

Pro belongs to the account, so a coupon claimed on Android also counts when that player signs in on an iPhone.

### Making iPhone codes

In App Store Connect, open the monthly subscription and [create an offer code](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-subscription-offer-codes/):

1. Tick the box that stops the subscription renewing after the offer. Without it, players are charged when the 14 days end.
2. Choose new and expired subscribers.
3. Offer type: Free. Duration: 2 weeks.
4. Create a custom code, such as `PADEL14`, with a limit on uses and an expiry date. Codes can take an hour to start working.

Apple lets each customer redeem one code per offer.
