# Salmon Outlook iOS

iPhone app for the Salmon Outlook supply forecasts. It reads the public JSON of
[EmileviardotFO/saumon](https://github.com/EmileviardotFO/saumon) (read only: no backend, no key in the app)
and keeps the last version for offline use.

- SwiftUI, iOS 17+, no third-party dependency. Liquid Glass tab bar on iOS 26+.
- The list of screens comes from `data/app/manifest.json` in the data repository. Every screen,
  basin outlooks and secondary screens alike, uses the same format (`headline`, `tiles`, `summary`,
  `charts`, `last_year`, `drivers`, `sections`, `links`, `method`), so a new screen or a new block in
  the data shows up without an app update.
- Secondary screens are built by `scripts/build_app_views.py` in the data repository, every 3 hours.

## Build

Open `SalmonOutlook.xcodeproj` in Xcode, pick a simulator or a connected iPhone, press Run.

## Layout

- `SalmonOutlook/Model` – decoding, tolerant to missing or extra fields
- `SalmonOutlook/Data` – manifest, download and offline cache
- `SalmonOutlook/UI` – generic outlook screen, bar charts, theme
- `design/icon-source.svg` – source of the app icon
