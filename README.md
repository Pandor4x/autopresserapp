# PandoraX Auto Touch

Android-only Flutter app for locally configuring and running user-started tap
and swipe sessions. Profiles, tap points, and gestures are stored on device
with SQLite.

## Run and verify

Requires Flutter 3.32 or later and Dart 3.8 or later.

```powershell
flutter pub get
flutter analyze
flutter test
flutter run
```

To build an Android debug APK:

```powershell
flutter build apk --debug
```

## First-use setup

1. Create a Gaming or Social profile.
2. For Gaming, select an initial app and choose **Set up tap points in app**.
   Tap one location; that single point is captured and saved with default
   timing and repeat settings. Use **Settings** in the confirmation message
   or edit the point in PandoraX to customize it. Start setup again to add
   another point.
   For Social, draw and save swipe gestures on the canvas.
3. Open Permission setup and explicitly enable display-over-other-apps and the
   PandoraX accessibility service in Android settings.
4. Start the Gaming controls or Social controls from their profile screen.

Gaming profiles use the selected app as the launch target, then run saved tap
points across user apps and tabs. Tap the PX ball to start or pause; tap again
to resume. Each tap acts immediately. Starting runs the saved
points in execution order. Each point runs its repeat count before moving to
the next point; after the last point, it cycles back to the first and keeps
running until paused or stopped. A repeat count of `0` runs the point once per
cycle before advancing. Double-tap or press and hold the ball to open options
for point setup or Stop. The controller remains available as you switch between user apps and
tabs, using the same screen positions in each app. Tap dispatch suspends on
PandoraX, Home, and system screens, then resumes automatically when a user app
returns; it does not reset or stop the session.
Gaming sessions do not time out; choose **Stop** when finished. When a run is
paused or completes, the ball remains available so you can start or resume it.
Its compact status below the ball shows whether it is running and which point
is active. Double-tap or press and hold the ball and choose point setup to add a point in the
current app. Each setup captures exactly one tap location through a temporary
overlay; the tap is also passed through to the app. The point is immediately
added to the active session and saved locally for the profile, then the
sequence stays paused until you single-tap the ball to run all points. Newly
captured points use 500 ms interval, 50 ms duration, and one repeat by default.

Social profiles remain universal across user apps and use a separate floating
controller. Single tap runs the selected saved swipe, double tap opens gesture
options, and triple tap saves a screenshot to `Pictures/PandoraX`. The Social
controller's compact status sits below the ball at the same width and changes
from Ready to Swiping while a gesture is in progress. It does not select or
launch a target app.

Social sessions stop at the 15-minute safety limit. Gaming sequences cycle
through all configured points until paused or stopped. On Android 11 or later,
the service provides the screenshot action; older
Android versions show an unsupported-version message.

The accessibility service is Android-only and performs configured gestures
only. It does not inspect app content or collect screen data; screenshots are
captured only when the user triple-taps the floating ball.

SQLite uses `sqflite` on Android. Tests use the in-memory SQLite FFI adapter.

## Privacy policy

The policy is available inside the app under **Settings → Privacy Policy**.
The standard HTML version for the store listing is
[`docs/privacy-policy.html`](docs/privacy-policy.html). To publish it with
GitHub Pages, push this project to GitHub and configure Pages to deploy from
the `main` branch's `/docs` folder. Once deployed, verify the HTTPS page is
publicly accessible, then use its URL in the Google Play listing.

## Manual Android checks

- Enable and revoke each permission and confirm the permission screen updates
  when returning from system settings.
- Verify Gaming keeps cycling through user-app and tab switches, suspends on
  PandoraX/Home/system screens, captures one point per setup, and Stop leaves
  the current app open.
- Verify Social gestures work across user apps independently of Gaming.
- Verify ordered tap points, repeat counts, and that
  Gaming stays active until Stop.
- Press Stop and verify gestures stop immediately.
- Verify the in-app point setup, full-path gesture editor, and Social
  double-/triple-tap floating-ball actions.
- Drag the floating ball, rotate the display, and start a second session to
  confirm controls do not duplicate.
