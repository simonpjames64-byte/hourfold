# Hourfold for macOS

A native menu bar utility for macOS 13 or later. The prebuilt preview is for Apple silicon. It is locally signed and has not been notarized by Apple. macOS may block a downloaded copy. To build from source with Apple's Command Line Tools and Python 3, run `bash mac/build.sh` at the repository root. This downloads the pinned 2026f land boundaries and checks their SHA-256 before indexing. Allow several GB of memory for the one-time index build. The app runs offline after that.

## Set up the menu bar

1. Place Hourfold.app in its final folder and open it. Click the clock with two arrows in the menu bar. There is no Dock icon.
2. Turn on **Use device location**, then allow macOS Location Services when prompted. Use **Location privacy settings** to review permission. You can switch location off at any time. **Open at login** is optional and may require approval in System Settings.
3. Check the zone and its source in the menu. Choose **Convert a message…**, set the other person's time zone and select Sending or Receiving. Enter or paste text, check the result and use **Copy result**. Only the last chosen target zone is remembered. This works without Chrome. It does not monitor keystrokes or intercept Apple Mail or Messages.

The app requests a kilometer-scale fix on enable, launch, wake, system time-zone changes and approximately every ten minutes while running. Refresh manually after travel if needed. It looks up the coordinates in a bundled offline map and checks nearby points for a competing zone. If the reading is missing, stale, outside mapped land, too imprecise or ambiguous, the Mac clock provides the fallback. Boundary data and location accuracy can be imperfect. Check the displayed zone before relying on it.

## Optional Chrome pairing

1. Load or update the 0.2.0 Chrome extension, reload its tabs and open its settings. Under **Connect the Mac menu bar app**, copy the extension ID.
2. Choose **Connect Chrome…** in the Hourfold menu and paste the ID. Only pair your own Hourfold extension. The app registers a native messaging host with Google Chrome for this Mac user.
3. In extension settings choose **Use Mac time zone** and grant native messaging access. Leave **Your time zone** on Automatic. A manual override takes priority. Chrome checks every two minutes while running. Select **Refresh connection** for an immediate check.

If the app moves, disconnect both sides and pair again. Before deleting the app, disconnect in the Mac menu to remove the Chrome host registration and current zone file. Disconnect in the extension to remove its optional permission and cached zone. Quit Hourfold and turn off its login item before uninstalling.

## Verification

Run `build/Hourfold.app/Contents/MacOS/Hourfold --self-test` from a Mac graphical session. It uses fictional inputs and fixed coordinates. Real travel, location permission prompts, Chrome pairing and login behavior must also be checked on a consenting test device. See [database attribution](NOTICE.txt).
