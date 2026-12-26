# Needles

A full-screen browser for Android and iPhone that opens Instagram and shows only stories and messages.

Needles is unofficial. It opens Instagram's website in a built-in browser, and has no connection to Instagram or Meta.

## Run it on Android

You need Android Studio Otter 3 or newer.

1. In Android Studio, choose **File > Open** and pick this folder. Wait for the sync to finish.
2. On the phone, turn on **USB debugging** in Developer options and plug it in.
3. Press **Run**.

## Run it on iPhone

You need a Mac with Xcode 16 or newer.

1. Open `ios/StoriesAndChats.xcodeproj`.
2. Pick a simulator at the top and press **Run**.
3. For a real iPhone, first open **Signing & Capabilities**. Choose your team, and change the bundle identifier to one of your own, because Apple gives each one to a single account. Then plug the iPhone in, pick it at the top and press **Run**.

With a free Apple account, the app stops opening after 7 days. Your Mac can renew it for you:

1. In `ios/keep-installed.sh`, change `app_id` to your bundle identifier.
2. Once Needles is on your iPhone, run `sh ios/keep-installed.sh` in Terminal, from the project folder.

This signs Needles again every few days and installs it by cable or Wi-Fi. Keep the Mac and iPhone awake on the same network for an hour or so at least every four days. To stop it, run `sh ios/keep-installed.sh stop`.

Log in with your Instagram username and password. The Facebook login button may not work in apps like this.

## Your login and privacy

- You log in on Instagram's own page. Needles doesn't save your password or send it anywhere else. It has no server, ads or analytics.
- You stay logged in until you log out. Log out before you delete the app.
- There is no app lock, so anyone who can open your phone can open your messages.
- Only install Needles from its [releases page](https://github.com/nihvp/needles/releases). Copies from anywhere else aren't mine, and could read what you type.
- The signing key's SHA-256 fingerprint is `b90326772fdbbae7f7fd394545cdd442ea9af29586eb83f631e106de67faa314`. To check an APK, run `apksigner verify --print-certs needles.apk`.
- Needles asks for the microphone when you record a voice message. On iPhone it also asks for the camera, and to save photos.

## Files to know

- `app/src/main/assets/filter.js` decides what is hidden, in both apps. If Instagram changes its design and something reappears, fix it here.
- `app/src/main/java/me/muhammed/storieschats/MainActivity.java` is the Android app.
- `ios/StoriesAndChats/Browser.swift` is the iPhone app.
- `LoadingScreen.java` and `LoadingScreen.swift`, next to those two, draw the loading screen. Its two colours are in `app/src/main/res/values/colors.xml`, `app/src/main/res/values-night/colors.xml` and `ios/StoriesAndChats/Assets.xcassets`.
- `ios/layout-log` appears when you test in the iPhone simulator. It holds outlines of Instagram's Home, Search, post and reel player pages, and which kind of page was open when and how many posts it loaded, to help fix `filter.js`. It has no names, text or pictures. You can delete it.
- Change `START_PAGE` (Android) or `startPage` (iPhone) to open on your messages instead.
- The app ID, `me.muhammed.needles`, is in `app/build.gradle.kts` and in the Xcode project's **Signing & Capabilities**. If you publish your own version, give it a different one.

## What it does

- Home shows the story bar and nothing under it.
- Search opens without the Explore posts.
- If hiding posts ever makes Instagram load more and more of them in the background, the app shows them instead.
- The Reels feed sends you to Messages.
- A reel someone sends you opens, but you can't swipe on to the next one.
- Links in chats open in your normal browser.
- There are no message notifications.
