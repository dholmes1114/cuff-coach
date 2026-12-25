// Cuff Coach clip: moving = red, still = blue.
//
// Board: a Feather-style nRF52840 board with a built-in color light.
// Sensor: a 3-axis motion sensor (LIS3DH) on the I2C pins.
//
// The deciding is done in motion_logic.h, which is also tested on a laptop.
// This file only reads the sensor and sets the light.
//
// Light:
//   red   = moving
//   blue  = still
//   purple blink = the motion sensor did not answer
//
// Still is blue, not green: still does not mean the cuff is in place.
//
// The color light needs the "Adafruit NeoPixel" library. Without it, set
// USE_COLOR_PIXEL to 0 below: the board's small red light then means moving
// and its small blue light means still.
//
// Design test only. It takes no blood pressure reading.

#include <Arduino.h>
#include <Wire.h>

#include "motion_logic.h"

#ifndef USE_COLOR_PIXEL
#define USE_COLOR_PIXEL 1
#endif

#if USE_COLOR_PIXEL
#include <Adafruit_NeoPixel.h>
#ifndef PIN_NEOPIXEL
#error "This board has no built-in color light. Set USE_COLOR_PIXEL to 0."
#endif
static Adafruit_NeoPixel pixel(1, PIN_NEOPIXEL, NEO_GRB + NEO_KHZ800);
#endif

// LIS3DH registers, from the sensor's public datasheet.
static const uint8_t REG_WHO_AM_I = 0x0F;   // answers 0x33
static const uint8_t REG_CTRL1 = 0x20;
static const uint8_t REG_CTRL4 = 0x23;
static const uint8_t REG_OUT_X_L = 0x28;
static const uint8_t AUTO_INCREMENT = 0x80;
static const uint8_t WHO_AM_I_VALUE = 0x33;

static const uint32_t SAMPLE_EVERY_MS = 10;   // 100 samples a second
static const uint32_t RETRY_EVERY_MS = 2000;
static const uint32_t REPORT_EVERY_MS = 1000;

static clipmotion::MotionState motion;
static clipmotion::MotionConfig config;
static uint8_t sensor_address = 0;            // 0 = not found yet
static uint32_t last_sample_ms = 0;
static uint32_t last_retry_ms = 0;
static uint32_t last_report_ms = 0;

static bool write_register(uint8_t address, uint8_t reg, uint8_t value) {
  Wire.beginTransmission(address);
  Wire.write(reg);
  Wire.write(value);
  return Wire.endTransmission() == 0;
}

static bool read_registers(uint8_t address, uint8_t reg, uint8_t *out, uint8_t count) {
  Wire.beginTransmission(address);
  Wire.write(reg);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(address, count) != count) return false;
  for (uint8_t i = 0; i < count; ++i) out[i] = Wire.read();
  return true;
}

// The sensor sits at one of two addresses, depending on how it is wired.
static bool find_sensor() {
  const uint8_t candidates[2] = {0x18, 0x19};
  for (uint8_t i = 0; i < 2; ++i) {
    uint8_t id = 0;
    if (read_registers(candidates[i], REG_WHO_AM_I, &id, 1) && id == WHO_AM_I_VALUE) {
      // 100 samples a second, all three axes on.
      if (!write_register(candidates[i], REG_CTRL1, 0x57)) continue;
      // Hold both bytes of a value together, 12-bit mode, +/-2 g range.
      if (!write_register(candidates[i], REG_CTRL4, 0x88)) continue;
      sensor_address = candidates[i];
      return true;
    }
  }
  sensor_address = 0;
  return false;
}

static bool read_motion(int16_t &x, int16_t &y, int16_t &z) {
  uint8_t raw[6];
  if (!read_registers(sensor_address, REG_OUT_X_L | AUTO_INCREMENT, raw, 6)) return false;
  x = clipmotion::decode_axis_mg(raw[0], raw[1]);
  y = clipmotion::decode_axis_mg(raw[2], raw[3]);
  z = clipmotion::decode_axis_mg(raw[4], raw[5]);
  return true;
}

static void show(uint8_t red, uint8_t green, uint8_t blue) {
#if USE_COLOR_PIXEL
  pixel.setPixelColor(0, pixel.Color(red, green, blue));
  pixel.show();
#else
  // Two small lights: red = moving, blue = still. Both blinking = no sensor.
  (void)green;
  digitalWrite(LED_RED, red > 0 ? LED_STATE_ON : !LED_STATE_ON);
  digitalWrite(LED_BLUE, blue > 0 ? LED_STATE_ON : !LED_STATE_ON);
#endif
}

static void show_state(clipmotion::ClipState state) {
  if (state == clipmotion::STILL) show(0, 0, 40);
  else show(40, 0, 0);
}

void setup() {
  Serial.begin(115200);
#if USE_COLOR_PIXEL
#ifdef PIN_NEOPIXEL_POWER
  pinMode(PIN_NEOPIXEL_POWER, OUTPUT);
  digitalWrite(PIN_NEOPIXEL_POWER, HIGH);
#endif
  pixel.begin();
  pixel.setBrightness(40);
#else
  pinMode(LED_RED, OUTPUT);
  pinMode(LED_BLUE, OUTPUT);
#endif
  Wire.begin();
  show(40, 0, 0);  // red until the clip has been still for the hold time
  find_sensor();
}

void loop() {
  const uint32_t now = millis();

  if (sensor_address == 0) {
    // No sensor: blink purple and look again every 2 seconds.
    const bool on = (now / 500) % 2 == 0;
    show(on ? 40 : 0, 0, on ? 40 : 0);
    if (now - last_retry_ms >= RETRY_EVERY_MS) {
      last_retry_ms = now;
      if (find_sensor()) Serial.println("motion sensor found");
      else Serial.println("no motion sensor");
    }
    return;
  }

  if (now - last_sample_ms < SAMPLE_EVERY_MS) return;
  last_sample_ms = now;

  int16_t x, y, z;
  if (!read_motion(x, y, z)) {
    // A failed read. The logic starts over by itself if the silence lasts.
    if (now - motion.last_ms > config.max_gap_ms) {
      sensor_address = 0;
      last_retry_ms = now;
    }
    return;
  }

  const clipmotion::ClipState state = clipmotion::update(motion, config, now, x, y, z);
  show_state(state);

  if (now - last_report_ms >= REPORT_EVERY_MS) {
    last_report_ms = now;
    Serial.print(state == clipmotion::STILL ? "still" : "moving");
    Serial.print("  activity ");
    Serial.print(motion.activity_mg, 0);
    Serial.println(" mg");
  }
}
