# Padel Partner website

A plain HTML, CSS and JavaScript site. There is nothing to install or build: open `index.html` in a browser, or serve this folder.

| File | What it is |
|---|---|
| `index.html` | Home page with the scroll-driven rally |
| `privacy.html`, `terms.html`, `guidelines.html` | Policies |
| `delete-account.html` | Account deletion page (Google Play asks for this link) |
| `support.html` | Help and contact |
| `g.html` | Shared game links (`/g/<id>`): shows the game with its location and directions, and opens it in the app. Details come from the server's `gameInvite`. |
| `t.html` | Tournament links (`/t/<id>`): opens the tournament in the app and, if its organiser put the scores on the web, shows them live. `js/scoreboard.js` asks the server's `tournamentScoreboard` every 10 seconds. `/t/<id>?tv` fills a TV: live matches, knockout, tables, next matches and results take turns, and the left and right keys switch by hand |
| `code.html` | Where the link in a sign-in email leads. The app opens it itself and fills in the code (from version 15); without the app, this page shows it. The code comes after the `#`, so it never reaches the server |
| `img/email-hero.jpg` | Picture in older sign-in emails, which load it from here. New ones have no picture |
| `.well-known/` | Lets iPhone and Android open those links straight in the app. Holds the Apple team ID and all of Google Play's app signing fingerprints |
| `js/config.js` | **App Store and Google Play links. Set `live` to true for each store at launch.** |
| `js/scene.js` | The 3D court, rackets and ball. `p` (0 to 1) is the scroll position |
| `js/site.js` | Menu, filters, cost slider and scroll handling |
| `js/score-demo.js` | The tournament scoreboard to try on the home page, with made-up teams |
| `css/site.css` | All styles. Colours match `lib/core/theme/tokens.dart` |

## Before launch

1. Have someone qualified check the privacy policy and terms.
2. In `js/config.js`, set `live` to true for each store once its page is public.

## Going live on Firebase Hosting

The app already links to `privacy.html`, `terms.html` and `/g/<id>` on `padelpartner-74b7d.web.app`, and this folder has all three. `firebase.json` points here, so run:

    firebase deploy --only hosting --project padelpartner-74b7d

This replaces the pages served from `public/` before.

## Notes

- Visitors who ask their device for less motion, save data, or lack WebGL see still pictures instead of the 3D rally.
- Fonts and three.js are stored here, so the site calls no other servers and sets no cookies. Their licences are next to the files.
- `img/app-store.svg` and `img/google-play.png` are Apple's and Google's own badges. Don't change them, keep a quarter of their height clear around them, and put the App Store first.
