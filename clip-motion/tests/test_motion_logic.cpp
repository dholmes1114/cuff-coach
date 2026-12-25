// Laptop tests for the moving-or-still logic. No board needed.
// Build and run:  ./check.sh   (from the top folder)

#include <cmath>
#include <cstdint>
#include <cstdio>

#include "../motion_logic.h"

using namespace clipmotion;

static int passed = 0, failed = 0;
static bool current_ok = true;

#define EXPECT(cond)                                                  \
  do {                                                                \
    if (!(cond)) {                                                    \
      current_ok = false;                                             \
      std::printf("      line %d: expected %s\n", __LINE__, #cond);   \
    }                                                                 \
  } while (0)

static void run(const char *name, void (*fn)()) {
  current_ok = true;
  fn();
  std::printf("  %s %s\n", current_ok ? "\xE2\x9C\x93" : "\xE2\x9C\x97", name);
  if (current_ok) ++passed; else ++failed;
}

// ---- helpers -------------------------------------------------------------

static const uint32_t STEP_MS = 10;        // 100 samples a second
static const float PI_F = 3.14159265f;

// Repeatable "random" noise, so the tests give the same answer every time.
static uint32_t noise_seed = 12345;
static float noise(float size_mg) {
  noise_seed = noise_seed * 1664525u + 1013904223u;
  const float unit = (float)((noise_seed >> 8) & 0xFFFF) / 65535.0f;  // 0..1
  return (unit * 2.0f - 1.0f) * size_mg;
}

struct Rig {
  MotionState s;
  MotionConfig c;
  uint32_t t = 0;
  ClipState feed(float x, float y, float z) {
    ClipState r = update(s, c, t, x, y, z);
    t += STEP_MS;
    return r;
  }
  // Flat on a table: gravity straight down the z axis.
  void rest(uint32_t ms, float noise_mg = 0) {
    for (uint32_t i = 0; i < ms / STEP_MS; ++i)
      feed(noise(noise_mg), noise(noise_mg), 1000 + noise(noise_mg));
  }
  // Shake side to side.
  void shake(uint32_t ms) {
    for (uint32_t i = 0; i < ms / STEP_MS; ++i) {
      const float swing = 400.0f * sinf(2 * PI_F * 3.0f * (float)(i * STEP_MS) / 1000.0f);
      feed(swing, 0, 1000);
    }
  }
  void settle() { rest(3000); }  // long enough to be STILL
};

// ---- tests ---------------------------------------------------------------

static void starts_as_moving() {
  Rig r;
  EXPECT(r.feed(0, 0, 1000) == MOVING);
}

static void still_after_the_hold_time() {
  Rig r;
  r.rest(r.c.hold_ms + 50);
  EXPECT(r.s.state == STILL);
}

static void not_still_before_the_hold_time() {
  Rig r;
  r.rest(r.c.hold_ms - 50);
  EXPECT(r.s.state == MOVING);
}

static void picking_it_up_turns_moving_quickly() {
  Rig r;
  r.settle();
  EXPECT(r.s.state == STILL);
  // Tilt 30 degrees over 0.2 s.
  bool moved = false;
  for (int i = 1; i <= 30; ++i) {
    const float deg = i <= 20 ? 30.0f * (float)i / 20.0f : 30.0f;
    const float a = deg * PI_F / 180.0f;
    if (r.feed(1000 * sinf(a), 0, 1000 * cosf(a)) == MOVING) moved = true;
  }
  EXPECT(moved);  // within 0.3 s of the start of the tilt
}

static void still_again_after_movement_stops() {
  Rig r;
  r.settle();
  r.shake(1000);
  EXPECT(r.s.state == MOVING);
  r.rest(5000);
  EXPECT(r.s.state == STILL);
}

static void sensor_noise_does_not_break_still() {
  Rig r;
  r.rest(3000, 15);
  EXPECT(r.s.state == STILL);
  bool ever_moving = false;
  for (int i = 0; i < 1000; ++i) {  // 10 more seconds of noise
    if (r.feed(noise(15), noise(15), 1000 + noise(15)) == MOVING) ever_moving = true;
  }
  EXPECT(!ever_moving);
}

static void slow_drift_does_not_break_still() {
  Rig r;
  r.settle();
  bool ever_moving = false;
  for (int i = 0; i < 6000; ++i) {  // one minute, drifting 2 mg a second
    const float drift = 2.0f * (float)i * (float)STEP_MS / 1000.0f;
    if (r.feed(drift, 0, 1000) == MOVING) ever_moving = true;
  }
  EXPECT(!ever_moving);
}

static void short_pause_does_not_flicker() {
  Rig r;
  r.settle();
  r.shake(1000);
  bool ever_still = false;
  for (int round = 0; round < 4; ++round) {
    // A pause shorter than the hold time, then more shaking.
    for (uint32_t i = 0; i < 500 / STEP_MS; ++i)
      if (r.feed(0, 0, 1000) == STILL) ever_still = true;
    for (uint32_t i = 0; i < 500 / STEP_MS; ++i) {
      const float swing = 400.0f * sinf(2 * PI_F * 3.0f * (float)(i * STEP_MS) / 1000.0f);
      if (r.feed(swing, 0, 1000) == STILL) ever_still = true;
    }
  }
  EXPECT(!ever_still);
}

static void slow_steady_arm_raise_reads_as_moving() {
  Rig r;
  r.settle();
  bool moved = false;
  for (int i = 0; i < 300; ++i) {  // 10 degrees a second for 3 s
    const float a = (10.0f * (float)i * (float)STEP_MS / 1000.0f) * PI_F / 180.0f;
    if (r.feed(1000 * sinf(a), 0, 1000 * cosf(a)) == MOVING) moved = true;
  }
  EXPECT(moved);
}

static void any_resting_angle_can_be_still() {
  Rig r;
  for (int i = 0; i < 300; ++i) r.feed(1000, 0, 0);  // on its side
  EXPECT(r.s.state == STILL);
  Rig r2;
  for (int i = 0; i < 300; ++i) r2.feed(577, 577, 577);  // tilted on a corner
  EXPECT(r2.s.state == STILL);
}

static void in_between_band_keeps_the_current_answer() {
  // A ramp of 85 mg a second holds activity near 50 mg: between the lines.
  Rig r;
  r.settle();
  bool flipped = false;
  for (int i = 0; i < 300; ++i) {
    const float ramp = 85.0f * (float)i * (float)STEP_MS / 1000.0f;
    if (r.feed(ramp, 0, 1000) == MOVING) flipped = true;
  }
  EXPECT(!flipped);                 // STILL stays STILL
  EXPECT(r.s.activity_mg > r.c.still_mg);
  EXPECT(r.s.activity_mg < r.c.move_mg);

  Rig m;
  m.settle();
  m.shake(1000);
  const float x0 = m.s.fx;
  bool went_still = false;
  for (int i = 0; i < 300; ++i) {
    const float ramp = x0 + 85.0f * (float)i * (float)STEP_MS / 1000.0f;
    if (m.feed(ramp, 0, 1000) == STILL) went_still = true;
  }
  EXPECT(!went_still);              // MOVING stays MOVING
}

static void sensor_silence_starts_over() {
  Rig r;
  r.settle();
  EXPECT(r.s.state == STILL);
  r.t += 2000;  // the sensor says nothing for 2 s
  EXPECT(r.feed(0, 0, 1000) == MOVING);
  r.rest(r.c.hold_ms - 100);
  EXPECT(r.s.state == MOVING);
  r.rest(200);
  EXPECT(r.s.state == STILL);
}

static void repeated_time_is_ignored() {
  Rig r;
  r.settle();
  const float before = r.s.fx;
  update(r.s, r.c, r.s.last_ms, 900, 0, 1000);  // same time again
  EXPECT(r.s.fx == before);
  EXPECT(r.s.state == STILL);
}

static void clock_wraparound_is_handled() {
  Rig r;
  r.t = 0xFFFFFFFFu - 600;  // just before the board's clock wraps
  r.rest(3000);
  EXPECT(r.t < 5000);       // the clock did wrap
  EXPECT(r.s.state == STILL);
}

static void decodes_sensor_bytes() {
  EXPECT(decode_axis_mg(0x00, 0x40) == 1024);    // about +1 g
  EXPECT(decode_axis_mg(0x00, 0xC0) == -1024);   // about -1 g
  EXPECT(decode_axis_mg(0x00, 0x00) == 0);
  EXPECT(decode_axis_mg(0x10, 0x00) == 1);       // one step
  EXPECT(decode_axis_mg(0xF0, 0xFF) == -1);
  EXPECT(decode_axis_mg(0xF0, 0x7F) == 2047);    // top of the range
}

int main() {
  std::printf("Clip motion logic\n");
  run("starts as moving until it has seen a quiet spell", starts_as_moving);
  run("resting on a table turns still after the hold time", still_after_the_hold_time);
  run("does not turn still before the hold time", not_still_before_the_hold_time);
  run("picking it up turns moving within 0.3 s", picking_it_up_turns_moving_quickly);
  run("turns still again after movement stops", still_again_after_movement_stops);
  run("sensor noise at rest stays still", sensor_noise_does_not_break_still);
  run("a slow drift at rest stays still", slow_drift_does_not_break_still);
  run("a short pause while moving does not flicker to still", short_pause_does_not_flicker);
  run("a slow, steady arm raise reads as moving", slow_steady_arm_raise_reads_as_moving);
  run("can be still at any resting angle", any_resting_angle_can_be_still);
  run("between the two lines, the answer does not change", in_between_band_keeps_the_current_answer);
  run("a silent sensor starts the hold time over", sensor_silence_starts_over);
  run("a repeated time stamp is ignored", repeated_time_is_ignored);
  run("the board's clock wrapping around is handled", clock_wraparound_is_handled);
  run("sensor bytes decode to milli-g", decodes_sensor_bytes);
  std::printf("%d passed, %d failed\n", passed, failed);
  return failed == 0 ? 0 : 1;
}
