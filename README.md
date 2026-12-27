<img src="Docs/Icon.png" width="96" align="right" alt="Liftlet icon">

# Liftlet

Swipe up with two fingers on a Magic Mouse to open Mission Control.

I made this little macOS menu bar app because I prefer swiping to double-tapping. It works well on my Mac. Maybe you'll find it useful too.

## Build and install

You'll need a Magic Mouse, macOS 15 or later and Apple developer tools with Swift 6.2 or later. Liftlet is free and distributed as source. The first build downloads the pinned dependencies and can take a few minutes.

```sh
git clone https://github.com/flomaxker/Liftlet.git
cd Liftlet
./build.sh
open .
```

Drag **Liftlet.app** to Applications and open it there. The build signs the app locally with an ad hoc signature. There is no notarized download.

## Try a swipe

1. Liftlet starts in preview mode. Rest two fingers on the mouse, then slide both toward the front. The swipe counter should go up.
2. Turn on **Open Mission Control** and try again. Lift both fingers between swipes.
3. Click the double chevron in the menu bar to reopen settings. Try **Light** for shorter swipes or **Firm** if you trigger it accidentally. You can also reverse the direction or enable launch at login.

To uninstall, turn off launch at login, quit Liftlet from the menu bar and move the app to the Trash.

## Limitations and privacy

Liftlet uses [Subsurface](https://github.com/mrkai77/Subsurface) to read Apple's private MultitouchSupport framework. A macOS update could break it. The gesture was tested on one Apple silicon Mac. Normal scrolling stays active, so a page may move during a swipe.

The monitor can see other multitouch devices. Liftlet only uses Magic Mouse contacts for gesture detection. It processes touches in memory, saves preferences locally and has no accounts, analytics or network service. Dependencies may log device identifiers locally. Please remove identifiers from logs before sharing them in an issue.

## Tests

Run `swift test --disable-automatic-resolution` for the gesture tests. With a Magic Mouse connected, run `SWIPE_HARDWARE=1 swift test --disable-automatic-resolution` to also test recovery after simulated session and wake notifications.

## License

Liftlet's code and original icon are available under the [MIT license](LICENSE). The build includes the licenses for [Subsurface](https://github.com/mrkai77/Subsurface), [Scribe](https://github.com/SenpaiHunters/Scribe) and [SwiftSyntax](https://github.com/swiftlang/swift-syntax) in the app bundle.

Liftlet is an independent project with no affiliation with Apple Inc. Apple, Mac, macOS, Magic Mouse and Mission Control are trademarks of Apple Inc.
