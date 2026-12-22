# Reading Log for iPhone

A native SwiftUI app (iOS 17+): per-book reading timers, minutes and pages logging,
daily / monthly / yearly goals, stats with charts, history, and book search with real
covers from Open Library. Reading data is stored on the device with SwiftData.

## What you need
- An Apple Developer Program membership ($99/year). Apple requires it for TestFlight.
- An app record in App Store Connect (Apps > + > New App) with a bundle ID such as
  `com.yourname.readinglog`.

## Upload with GitHub (no Mac needed)
1. In App Store Connect > Users and Access > Integrations > App Store Connect API,
   create a key with the **Admin** role (needed so the build can create signing
   certificates). Download the .p8 file and note the Key ID and Issuer ID.
2. In the GitHub repository: Settings > Secrets and variables > Actions, add
   `APPLE_TEAM_ID`, `APP_BUNDLE_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8`
   (paste the whole .p8 file).
3. Actions tab > "Upload to TestFlight" > Run workflow. The build appears in
   TestFlight after Apple finishes processing it (usually 5–30 minutes).

## Upload from a Mac
    brew install xcodegen
    cd ios
    TEAM_ID=YOURTEAMID BUNDLE_ID=com.yourname.readinglog ./upload.sh

To run it in the simulator, run `xcodegen generate` with the same variables, open
ReadingLog.xcodeproj and press Run.
