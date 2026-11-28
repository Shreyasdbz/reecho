# Scenario 5: software update

Use a disposable Mac or VM and two notarized, Developer ID-signed builds
with the same bundle identifier and public update key. Install the lower
build in Applications. The signed test appcast should offer the higher
build. Turn scheduled checks off between runs unless testing scheduling.

1. Open Reecho and go to General → Software Updates. Confirm the initial
   schedule is Manually and automatic installation is off.
2. Pick Daily, then Weekly. Enable automatic installation. Quit, relaunch,
   and confirm both of the saved choices. Switch to Manually and confirm
   automatic installation is off again.
3. Select Check Now. Confirm the offered version matches the feed. Install
   it and confirm Reecho relaunches with the new bundle build number. Check
   for updates again and expect the current-version message.
4. Repeat from a fresh snapshot for automatic installation. Enable checks
   and automatic installation before revealing a newer build. Let the
   next scheduled check run and quit normally if Sparkle stages the
   installation until quit. Confirm the later bundle version and that
   dictionary and history remain readable.
5. Verify release signatures separately with Sparkle's `sign_update`.
   Check the expected appcast and ZIP first, then confirm altered copies
   fail. Never change the live appcast or archive to run this check.

Record exactly which runs were observed, the versions, whether the update
was manual or scheduled, and any missing system or restart conditions.
