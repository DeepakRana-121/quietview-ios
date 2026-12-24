# QuietView for iPhone

A small personal app that opens the mobile video website and blocks ads with uBlock Origin Lite. Free, with no ads of its own, no tracking and no server. Needs iOS 18.4 or newer, iOS 18.6 or newer is better.

## Get the install file

1. Open **Actions > Build iPhone app > Run workflow > Run workflow**. This also takes the newest uBlock Origin Lite and its newest filter lists.
2. Wait until the run is green.
3. Open the run and download **QuietView-ipa**. Unzip it to get `QuietView.ipa`.

## Put it on the iPhone (from Windows)

You need the iPhone, its USB cable and an Apple Account. A free account works.

**On the computer, only the first time**

1. Install [iTunes from Apple](https://www.apple.com/itunes/download/win64), the version from Apple's website and not the one from the Microsoft Store.
2. Install iCloud with the link on the [Sideloadly website](https://sideloadly.io/), also not from the Microsoft Store.
3. Install Sideloadly with the **Windows** button on that website. Restart the computer.

**Install the app**

1. Connect the iPhone with the cable and unlock it. Tap **Trust** on the iPhone.
2. Open Sideloadly. The iPhone's name must be visible at the top.
3. Drag `QuietView.ipa` into the window.
4. Type your Apple Account email and click **Start**. Sideloadly asks for the password and then for the code that Apple shows on your iPhone. Type them only in Sideloadly, never give them to anyone.
5. Wait for **Done**.

**On the iPhone, only the first time**

1. Settings > General > VPN & Device Management > tap your email > **Trust**.
2. Settings > Privacy & Security > Developer Mode > on. The iPhone restarts.
3. Open QuietView and tap **Allow**.

**Every 7 days**

With a free account Apple lets the app work for 7 days. Then install it again the same way, with the same Apple Account. Do not delete the old app first, so your sign-in and settings stay. Sideloadly can also do this by itself with **automatic app refreshing**, while the computer is on.

## Test it: 10 points

1. The app opens, asks for permissions, and shows the website after **Allow**.
2. Play 5 different videos. No ad plays before or during them.
3. Scroll the first page and a search. There are no ads and no Shorts.
4. Play a video in full screen and turn the iPhone. The video turns too.
5. Let a video play for 5 minutes without touching the screen. The screen stays on.
6. Play a video, then go to the Home Screen and lock the iPhone. The sound goes on.
7. Swipe from the left edge to go back. Pull the page down to refresh it.
8. Sign in to Google, close the app, open it again. You are still signed in.
9. Tap a link to another website under a video. It opens in Safari.
10. Turn on flight mode and tap Home. The app says **No internet**. Turn flight mode off and tap **Retry**.

## Licence

GNU General Public License 3.0, see [LICENSE](LICENSE). The ad blocker is [uBlock Origin Lite](https://github.com/uBlockOrigin/uBOL-home) by Raymond Hill and its contributors, under the same licence. The build makes it from its official source with one change: in its `manifest.json` all filter lists are off until the ad blocker switches them on itself. Otherwise iOS forgets some of them at every start.
