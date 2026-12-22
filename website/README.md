# Padel Partner website

A plain HTML, CSS and JavaScript site. There is nothing to install or build: open `index.html` in a browser, or serve this folder.

| File | What it is |
|---|---|
| `index.html` | Home page with the scroll-driven rally |
| `privacy.html`, `terms.html`, `guidelines.html` | Policies |
| `delete-account.html` | Account deletion page (Google Play asks for this link) |
| `support.html` | Help and contact |
| `g.html` | Opens shared game links (`/g/<id>`) in the app |
| `js/config.js` | **App Store and Google Play links. Paste them here at launch.** |
| `js/scene.js` | The 3D court, rackets and ball. `p` (0 to 1) is the scroll position |
| `js/site.js` | Menu, filters, cost slider and scroll handling |
| `css/site.css` | All styles. Colours match `lib/core/theme/tokens.dart` |

## Before launch

1. Replace every `support email to be added` with the real address (privacy, terms, guidelines, delete-account, support).
2. Have someone qualified check the privacy policy and terms.
3. Paste the store links into `js/config.js`.

## Going live on Firebase Hosting

The app already links to `privacy.html`, `terms.html` and `/g/<id>` on `padelpartner-74b7d.web.app`, and this folder has all three. In `firebase.json`, change `"public": "public"` to `"public": "website"` and run:

    firebase deploy --only hosting --project padelpartner-74b7d

This replaces the pages now served from `public/`.

## Notes

- Visitors who ask their device for less motion, save data, or lack WebGL see still pictures instead of the 3D rally.
- Fonts and three.js are stored here, so the site calls no other servers and sets no cookies. Their licences are next to the files.
