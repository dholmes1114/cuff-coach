# Clip motion: moving = red, still = blue

![clip motion tests](https://github.com/dholmes1114/cuff-coach/actions/workflows/clip-motion-tests.yml/badge.svg)

(The badge shows a result only after this folder is pushed to GitHub and the checks have run once.)

A small program for the Cuff Coach clip. A motion sensor on the clip tells a light what to show:

- **Red:** the clip is moving.
- **Blue:** the clip has been still for about 1 second.
- **Blinking purple:** the motion sensor did not answer.

Still is blue, not green, on purpose. Still does not mean the cuff is in place.

The idea: the phone app can wait for the arm to stop moving before it coaches cuff setup. This folder is only the clip side. It does not talk to the phone yet.

It is a design test. It takes no blood pressure reading, and I make no accuracy claims.

## What's here

| File | What it is |
| --- | --- |
| `motion_logic.h` | The deciding: moving or still. Plain math, no hardware. |
| `clip-motion.ino` | The board program. Reads the sensor, sets the light. |
| `tests/test_motion_logic.cpp` | 15 tests for the deciding. They run on a laptop with no board. |

## How it decides

1. It keeps two running averages of the sensor's readings, a quick one and a slow one.
2. At rest the two agree. When the clip tilts or shakes, the quick one moves first and they split apart.
3. A big split means moving. The light turns blue only after the split has stayed small for the hold time, so it doesn't flicker.

The numbers (how big a split, how long a hold) are starting guesses at the top of `motion_logic.h`. They have not been tuned on a real clip.

## Parts

- A small microcontroller board with a built-in color light (a Feather-style nRF52840 board).
- A 3-axis motion sensor breakout (LIS3DH), wired to the board's I2C pins.
- A USB cable.

## Run the tests

From the top folder of this repository:

```bash
./check.sh
```

It runs one step at a time and ends with "All clear" or the step to look at. It needs a C++ compiler (`g++` or `clang++`). It changes nothing in the project and sends nothing anywhere.

## Put it on the board

Open `clip-motion.ino` in the Arduino IDE, pick the board, and upload. The color light needs the "Adafruit NeoPixel" library from the IDE's Library Manager. Without that library, set `USE_COLOR_PIXEL` to `0` near the top of the file: the board's small red light then means moving and its small blue light means still.

## What is not tested yet

- **It has never run on the board.** The tests cover the deciding only.
- The board program compiles in its two-small-lights mode. The color-light mode has not been compiled, because the light's library was not installed when this was written.
- The sensor settings come from the sensor's datasheet and have not been checked against a real sensor.
- The thresholds have not been tried on a clip on an arm.
- One open question: a very slow arm movement may read as still.
