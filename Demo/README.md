# Prototype 2 demo

- `video/old-version.mp4`: P1 as presented (commit 193ea79). Activities are typed on the watch.
- `video/new-version.mp4`: P2. Activities come from Apple Calendar, the photo comes from the TripleT images website, steps show one at a time, and the reminder opens from a real notification.
- `screenshots/`: `old-*` and `new-*` frames from those runs. `old-vs-new.png` puts them side by side.

## How the new version gets its data
1. An event is added in Apple Calendar (iPhone/Mac/iCloud). A leading emoji in the title becomes the icon. Location stays the location. Each line in the notes becomes one step.
2. A notes line `image: goggles` shows the photo named "goggles" uploaded on https://triplet-images.onrender.com.
3. The watch's Photos screen shows a 6-character code. Enter it on the website's Account page, then tap REFRESH on the watch.
4. A calendar named "TripleT", if it exists, is used on its own. Otherwise all regular calendars are used.

## Re-recording (simulator)
The watch simulator has no paired iPhone, so `seed_calendar.py` writes demo events straight into the simulator's calendar database (shut the simulator down first). The `recorder*/` folders hold xcodegen projects with UI tests that tap through each flow. Run one with
`xcodebuild test` while `xcrun simctl io booted recordVideo out.mp4` is recording.
`recorder-old` expects commit 193ea79 checked out at `Demo/old-src` (`git worktree add Demo/old-src 193ea79`).
