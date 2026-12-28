<img src="Docs/Icon.png" width="96" align="right" alt="Liftlet icon">

# Liftlet

Swipe up with two fingers on a Magic Mouse to open Mission Control.

I made this little macOS menu bar app because I prefer swiping to double-tapping. It works well on my Mac. Maybe you'll find it useful too.

**New in 0.6.4** · You can keep the window under the pointer still during a swipe, switch back to Liftlet Settings with **⌘ Tab**, and choose whether Settings stays on top.

## Build and install

You'll need a Magic Mouse, macOS 15 or later and Apple developer tools with Swift 6.2 or later. Liftlet is free and distributed as source. The first build downloads the pinned dependencies and can take a few minutes.

```sh
git clone https://github.com/flomaxker/Liftlet.git
cd Liftlet
./build.sh
open .
```

Drag **Liftlet.app** to Applications and open it there. The default build uses an ad hoc signature. If you have an Apple Development certificate, you can [configure local signing](#local-signing) before building to keep the same identity across updates. There is no notarized download.

## Try a swipe

1. Liftlet starts in preview mode. Rest two fingers on the mouse, then slide both toward the front. The swipe counter should go up.
2. Turn on **Open Mission Control** and try again. Lift both fingers between swipes.
3. Click the double chevron in the menu bar to reopen Settings. Try **Light** for shorter swipes or **Firm** if you trigger it accidentally. You can also reverse the direction or enable launch at login.

## Prevent scrolling during swipes

If a page moves when you open Mission Control, enable **Prevent scrolling during swipes** in Liftlet Settings. This option is off by default. Preview and Mission Control work without the extra permission.

1. With **Open Mission Control** on, click **Prevent scrolling during swipes**.
2. If Liftlet says permission is required, click **Open Privacy Settings…**. On macOS 27.3 or later, this opens **System & App Protection Override**. On earlier versions, look for **Accessibility** under **Privacy & Security**.
3. Use **+** to add the installed copy of Liftlet from Applications. Review the system warnings before approving.
4. Return to Liftlet. The switch stays off until the filter is running. Liftlet rechecks while Settings is open. Click **Retry** to test the filter immediately or **Cancel** to clear the pending request.

**What access does this give?** The five warnings on macOS 27.3 describe one broad permission. It allows control of your Mac and access to sensitive information. Liftlet uses it only to filter scroll events. You can skip this option if you prefer. [Apple explains the scope of the permission](https://support.apple.com/en-us/149699).

**Test it** by pointing at a long page. Scroll with one finger, then swipe up with two. Mission Control should open without moving the page. Return to the page and check that one-finger scrolling still works.

### If the switch stays off

Check that the Magic Mouse is connected, then click **Retry**. If necessary, quit and reopen Liftlet. An older build can still appear in Privacy & Security after its signing identity changes. Remove only the old Liftlet entry with **−**, then use **+** to add the current copy from Applications and review the permission again.

## Settings and shortcuts

- **Always on Top** keeps Liftlet Settings above ordinary windows by default. Turn it off for normal window ordering. Liftlet steps behind System Settings during permission setup.
- **⌘ Tab** switches back to Liftlet while Settings is open. Liftlet also appears in the Dock during that time.
- **⌘ W**, **Done** or the red close button closes Settings and leaves gestures running from the menu bar. **⌘ Q** quits Liftlet when it’s the active app.

## Local signing

If you have an Apple Development certificate, find its fingerprint and save it for this checkout before building.

```sh
security find-identity -v -p codesigning
git config --local liftlet.signIdentity "<fingerprint>"
./build.sh
```

Replace `<fingerprint>` with the fingerprint next to your Apple Development certificate. The selection stays in local Git configuration. For a single build, `LIFTLET_SIGN_IDENTITY` overrides that setting. Without either setting, the build uses ad hoc signing. Changing signing identities can require fresh approval in Privacy & Security.

## Updating or uninstalling

To update, quit Liftlet, build the new source, replace the copy in Applications and reopen it. To uninstall, turn off launch at login, quit Liftlet from the menu bar, remove its permission if granted and move the app to the Trash.

## Limitations and privacy

Liftlet uses [Subsurface](https://github.com/mrkai77/Subsurface) to read Apple's private MultitouchSupport framework. A macOS update could break it. The gesture was tested on one Apple silicon Mac.

Scroll prevention is off by default. When enabled with Mission Control and a connected Magic Mouse, Liftlet uses a session event tap subscribed only to scroll events. It drops matching vertical, pixel-based scrolling as soon as a two-finger swipe looks possible and follows momentum after a recognized swipe. Preview mode leaves scrolling alone.

The mouse sends touches and scrolls separately. A very early scroll can slip through, and a short two-finger movement that falls below the swipe distance may still lose some scroll. A simultaneous trackpad scroll in the same direction can also be affected. Turn the option off to restore normal scrolling immediately.

The monitor can see other multitouch devices. Liftlet only uses Magic Mouse contacts for gesture detection. It processes touches in memory, saves preferences locally and has no accounts, analytics or network service. Dependencies may log device identifiers locally. Please remove identifiers from logs before sharing them in an issue.

## Tests

Run `swift test --disable-automatic-resolution` for gesture detection, scroll filtering, event routing and permission handling. With a Magic Mouse connected, run `SWIPE_HARDWARE=1 swift test --disable-automatic-resolution` to also test recovery after simulated session and wake notifications.

## License

Liftlet's code and original icon are available under the [MIT license](LICENSE). The build includes the licenses for [Subsurface](https://github.com/mrkai77/Subsurface), [Scribe](https://github.com/SenpaiHunters/Scribe) and [SwiftSyntax](https://github.com/swiftlang/swift-syntax) in the app bundle.

Liftlet is an independent project with no affiliation with Apple Inc. Apple, Mac, macOS, Magic Mouse and Mission Control are trademarks of Apple Inc.
