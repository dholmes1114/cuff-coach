# App logic

This folder holds the plain math behind the Cuff Coach iPhone test app, with its tests. It runs on a Mac with no phone and no camera.

Cuff Coach is a setup coach. It takes no blood pressure reading. This is an early prototype tried on one person, and nothing here is a claim of accuracy.

## What the math does

- **Is the upper body in view?** Both shoulders and at least one elbow, each found with enough confidence.
- **Where to look for the marker.** A box around the upper arm, so the phone searches near the cuff first.
- **Which marker counts.** One marker is used. More than one is treated as a conflict.
- **A rough level number.** How far the printed marker sits above or below the shoulder line. The marker's known size (50 mm) is the ruler.
- **A personal reference mark.** The person holds the marker on the middle of their breastbone once. Later positions are compared with that spot.
- **Where a dot goes on screen.** Turning a point in the camera picture into a point on the phone's screen.

## What is not here

The camera, body tracking and screen code are not in this repository.

## Run the tests

You need a Mac with Xcode 16 or later.

```bash
swift test --package-path app-logic
```

Look for "37 tests" and "passed".

## Not tested or not settled

- Every starting value in `CoachDefaults` is a placeholder, not a sourced number.
- The 50 mm marker size has not been checked with calipers.
- The level number is a rough estimate from one camera view. No pass or fail is made from it.
- The tests check the math against made-up points. They do not show how well a phone finds a real person or a real cuff.
