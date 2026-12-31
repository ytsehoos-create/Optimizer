# Shot Timer

An iPhone shot timer for live and dry fire. SwiftUI, iOS 17+, no third-party dependencies. All data stays on the phone, and audio is analyzed live and never recorded.

## Run it

1. Open `ShotTimer.xcodeproj` in Xcode 16 or later on a Mac.
2. Select the ShotTimer target, then **Signing & Capabilities**. Choose your team and change the bundle identifier from `com.example.ShotTimer`.
3. Plug in an iPhone and press Run. Use a real phone: the simulator can't show how well shots are detected.

## Features

- **Start beep**: instant, fixed or random delay (0.5–10 s), three tones, adjustable volume
- **Shot detection**: time and split for every shot, adjustable sensitivity and echo filter, one-shot calibration
- **Par time**: second beep, with made/over par
- **Dry fire**: par-beep reps with the microphone off, or optional trigger-click timing
- **Repeats**: chained strings with a rest between them
- **Drills**: Bill Drill, El Presidente, Failure Drill, F.A.S.T. and Box Drill, with setup, instructions and scoring, plus your own
- **History**: saved strings, notes, hit scoring, removal of stray shots, CSV export
- **Theme**: light, dark or system

## Layout

- `Core/`: Swift package with the detector, scoring, drills and storage. No Apple-only frameworks, so `swift test --package-path Core` also works on Linux.
- `App/`: the audio engine and SwiftUI screens.

## How timing works

The beep and the microphone use the same system clock. Shot time is the capture time of the shot's first samples minus the time the beep was scheduled, corrected for the input and output latency iOS reports. Splits don't depend on that correction. The app filters out its own beep tone, so a shot during the par beep still registers.

## Check at the range

These depend on real hardware and have not been tested on a phone:

- Default sensitivity and echo filter. Calibrate first.
- Beep loudness. iOS can play more quietly while the microphone is in measurement mode.
- First-shot time against a hardware timer, especially with Bluetooth hearing protection, whose delay iOS only estimates.

Like any microphone-based timer, it can pick up shots from neighboring lanes.
