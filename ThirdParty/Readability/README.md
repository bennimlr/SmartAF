# Readability.js

Mozilla's [Readability.js](https://github.com/mozilla/readability) (commit ab4027a8b3, 2026-07-09), Apache License 2.0
(see `LICENSE.md`). Used unchanged for SmartAF's reading mode: it runs on a page that is already open in the in-app
browser and returns its main text.

`scripts/embed-readability.sh` turns `Readability.js` into `Sources/SmartAF/ReadabilityJS.swift` (a string constant), so
the app needs no resource bundle.
