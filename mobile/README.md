# Posture Pal for iPhone and Apple Watch

First version, not yet tried on a real iPhone or watch. The Pal comes by as a notification at set times: on the iPhone, or on the watch when the iPhone is locked and the watch is on your wrist.

- **iPhone:** days, hours, interval (20 to 90 minutes), character, pause. Tap the Pal for a visit now.
- **Watch:** the full-screen notification plays the visit. The app shows the Pal, the next nudge and the pause buttons.
- **Different from the Mac:** iOS does not let an app see that you are at work or in a call, so this one goes by the clock.
- **Runs dry after a while:** iOS keeps 64 waiting notifications per app. The app plans 60 and tops them up when you open it and, when iOS allows, about once a day. The last one asks you to open the app.
- Nothing leaves your devices.

## Build

Needs Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
cd mobile
xcodegen generate
open PosturePalMobile.xcodeproj
```

Pick your team for the targets PosturePal and PosturePalWatch, choose your iPhone and press Run. The watch app comes along with it. Both devices need Developer Mode. With a free Apple account the app works for 7 days, then it has to be installed again.

`tools/frames.py` makes the pictures in `Shared/Frames` from the Mac artwork. `Tests` covers the planning and the characters. CI builds both apps, runs the tests and keeps simulator pictures under *Artifacts*.
