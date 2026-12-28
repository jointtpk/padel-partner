# Store screenshots

Draws the app's real screens with made-up players, then puts each one in a phone
with a headline. Run both from the project folder after the design changes:

```
FLUTTER_ROOT=<your Flutter folder> flutter test tool/store_screenshots/capture_test.dart
node tool/store_screenshots/compose.js
```

The second command needs Node with Playwright. It replaces everything in
`store/listing/screenshots/` and `store/listing/feature-graphic.png`. The
headlines and the order are at the top of `compose.js`.
