// Cuff Coach clip: is the clip moving or still?
//
// Pure logic. No Arduino, no sensor, no light. It takes acceleration samples
// (in milli-g, with a time in milliseconds) and answers MOVING or STILL.
// The same file runs on the board and in the laptop tests.
//
// How it decides:
//   1. Keep two running averages of the acceleration: a quick one and a slow one.
//   2. "Activity" is how far apart the two averages are. At rest they agree.
//      When the clip tilts or shakes, the quick one moves first and they split.
//   3. Above move_mg the clip is MOVING. It turns STILL only after activity has
//      stayed below still_mg for hold_ms, so the light does not flicker.
//
// The numbers in MotionConfig are starting guesses. They have not been tuned
// on a real clip.

#ifndef CUFF_COACH_MOTION_LOGIC_H
#define CUFF_COACH_MOTION_LOGIC_H

#include <math.h>
#include <stdint.h>

namespace clipmotion {

enum ClipState { MOVING = 0, STILL = 1 };

struct MotionConfig {
  float fast_tau_ms = 100.0f;   // quick average: follows the clip within about 0.1 s
  float slow_tau_ms = 700.0f;   // slow average: where the clip was a moment ago
  float move_mg = 60.0f;        // activity above this means MOVING
  float still_mg = 30.0f;       // activity must stay below this to count as quiet
  uint32_t hold_ms = 1000;      // quiet time needed before STILL
  uint32_t max_gap_ms = 500;    // a longer silence from the sensor starts over
};

struct MotionState {
  bool primed = false;
  float fx = 0, fy = 0, fz = 0;   // quick average
  float sx = 0, sy = 0, sz = 0;   // slow average
  uint32_t last_ms = 0;
  bool quiet = false;
  uint32_t quiet_since_ms = 0;
  float activity_mg = 0;
  ClipState state = MOVING;
};

// Start over: MOVING until a full hold time of quiet has been seen.
inline void restart(MotionState &s, uint32_t t_ms, float x, float y, float z) {
  s.primed = true;
  s.fx = s.sx = x;
  s.fy = s.sy = y;
  s.fz = s.sz = z;
  s.last_ms = t_ms;
  s.quiet = true;
  s.quiet_since_ms = t_ms;
  s.activity_mg = 0;
  s.state = MOVING;
}

// Feed one sample. Returns the state after it.
// Time may wrap around (as Arduino's millis() does after about 49 days).
inline ClipState update(MotionState &s, const MotionConfig &c, uint32_t t_ms,
                        float x_mg, float y_mg, float z_mg) {
  if (!s.primed) {
    restart(s, t_ms, x_mg, y_mg, z_mg);
    return s.state;
  }
  const uint32_t dt = t_ms - s.last_ms;  // unsigned math handles the wrap
  if (dt == 0) return s.state;
  if (dt > c.max_gap_ms) {
    restart(s, t_ms, x_mg, y_mg, z_mg);
    return s.state;
  }
  s.last_ms = t_ms;

  const float af = (float)dt / (c.fast_tau_ms + (float)dt);
  const float as = (float)dt / (c.slow_tau_ms + (float)dt);
  s.fx += af * (x_mg - s.fx);
  s.fy += af * (y_mg - s.fy);
  s.fz += af * (z_mg - s.fz);
  s.sx += as * (x_mg - s.sx);
  s.sy += as * (y_mg - s.sy);
  s.sz += as * (z_mg - s.sz);

  const float dx = s.fx - s.sx, dy = s.fy - s.sy, dz = s.fz - s.sz;
  s.activity_mg = sqrtf(dx * dx + dy * dy + dz * dz);

  if (s.activity_mg > c.move_mg) {
    s.state = MOVING;
    s.quiet = false;
  } else if (s.activity_mg < c.still_mg) {
    if (!s.quiet) {
      s.quiet = true;
      s.quiet_since_ms = t_ms;
    }
    if (s.state == MOVING && (uint32_t)(t_ms - s.quiet_since_ms) >= c.hold_ms) {
      s.state = STILL;
    }
  } else {
    // In between the two lines: not enough to call it moving, not quiet
    // enough to count toward the hold time.
    if (s.state == MOVING) s.quiet = false;
  }
  return s.state;
}

// Turn the sensor's two bytes for one axis into milli-g.
// Assumes the sensor's 12-bit mode at the +/-2 g range, where the value sits
// in the top 12 bits and one step is about 1 mg.
inline int16_t decode_axis_mg(uint8_t low, uint8_t high) {
  const int16_t raw = (int16_t)(((uint16_t)high << 8) | low);
  return (int16_t)(raw / 16);
}

}  // namespace clipmotion

#endif
