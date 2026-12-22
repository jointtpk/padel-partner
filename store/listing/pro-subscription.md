# Pro subscription: what has to happen before it can be sold

Checked against the code on 23 December 2026.

## Problems

1. **Pro unlocks only the gold tick.** The Pro screen promises unlimited joins, hosting and messages, priority matching and full stats, but free players already have no limits. Priority matching doesn't exist.
2. **Pro is forgotten on restart.** The app starts every session as a trial and doesn't check the store, so a paying player has to tap Restore purchases each time.
3. **The yearly plan can't be bought.** The Annual switch shows Rs 960, but the button always buys the monthly plan at Rs 100.
4. **The free trial isn't real.** It always says 23 days left and never ends.
5. **Prices are typed into the app** instead of coming from the store.
6. **On iPhone, the payment sheet says Google Play.**
7. **Purchases aren't verified on a server.** Listed as a TODO in `billing_service.dart`.

## Store setup, once those are fixed

| Field | Value |
|---|---|
| Product ID, both stores | `padel_pro_monthly` |
| Name | Padel Partner Pro |
| Period | 1 month, renews automatically |
| Price | Rs 100 a month (owner to confirm) |
| App Store subscription group | Padel Partner Pro |

The owner also has to accept Apple's Paid Apps agreement and set up tax and bank details in both stores.
