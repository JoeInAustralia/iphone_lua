/*
** sampler.c
** Notes from recordings, and the sound of a room (see luart_sampler.h).
*/

#include <math.h>
#include <stdlib.h>
#include <string.h>

#include "luart_sampler.h"

#define TWO_PI 6.283185307179586

/* Softer than this, in decibels, a note has ended. */
#define SILENCE 75.0

/* No note rings on longer than this after its end, in seconds. */
#define LONGEST_TAIL 5.0


/* {======================================================
** Notes
** ======================================================= */

static double seconds_to_silence (const luart_zone *zone) {
  double before = zone->delay + zone->attack + zone->hold;
  if (zone->sustain < SILENCE || zone->decay <= 0) return HUGE_VAL;
  return before + zone->decay * SILENCE / 100;
}


size_t luart_sampler_length (const luart_zone *zone, double step,
                             double seconds, double rate) {
  double tail = zone->release * SILENCE / 100;
  double length, silence = seconds_to_silence(zone);
  if (tail > LONGEST_TAIL) tail = LONGEST_TAIL;
  if (tail < 0.01) tail = 0.01;
  length = seconds + tail;
  if (length > silence) length = silence;
  if (zone->loop_end == 0) {
    double all = zone->delay + (double)zone->count / step / rate;
    if (length > all) length = all;
  }
  return (size_t)(length * rate) + 1;
}


static double sample_at (const uint8_t *data, uint32_t i) {
  return (int16_t)(uint16_t)(data[2 * i] | data[2 * i + 1] << 8) / 32768.0;
}


/* Takes out high tones (the usual second order filter). */
static void soften (const luart_zone *zone, double rate, float *out,
                    size_t count) {
  double w = TWO_PI * zone->cutoff / rate;
  double q = pow(10, (zone->resonance - 3.01) / 20);
  double alpha = sin(w) / (2 * q), c = cos(w), a0 = 1 + alpha;
  double b = (1 - c) / 2 / a0, a1 = -2 * c / a0, a2 = (1 - alpha) / a0;
  double x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  size_t i;
  for (i = 0; i < count; i++) {
    double x = out[i], y = b * (x + 2 * x1 + x2) - a1 * y1 - a2 * y2;
    x2 = x1; x1 = x;
    y2 = y1; y1 = y;
    out[i] = (float)y;
  }
}


/* The volume 'time' seconds after the start, in decibels below the loudest.
   The attack goes up evenly in volume, not in decibels. */
static double level_at (const luart_zone *zone, double time) {
  time -= zone->delay;
  if (time < 0) return 200;
  if (time < zone->attack) return -20 * log10(time / zone->attack + 1e-6);
  time -= zone->attack + zone->hold;
  if (time <= 0) return 0;
  if (zone->decay > 0 && time * 100 / zone->decay < zone->sustain)
    return time * 100 / zone->decay;
  return zone->sustain;
}


/* So many samples go by between two looks at the volume. */
#define STRETCH 32

void luart_sampler_note (const luart_zone *zone, const uint8_t *data,
                         double step, double seconds, double rate,
                         float *out, size_t count) {
  double place = 0, now = step;
  double last = zone->count - 1;
  double around = (double)zone->loop_end - zone->loop_start;
  double end = seconds, level = 0;
  size_t i, fade = (size_t)(0.01 * rate);
  double release = zone->release > 0.01 ? zone->release : 0.01;
  int loops = zone->loop_end > zone->loop_start + 1 && zone->loop_end <= zone->count;
  size_t wait = (size_t)(zone->delay * rate);
  memset(out, 0, count * sizeof(float));
  if (zone->count < 4 || step <= 0) return;
  if (end < zone->delay + zone->attack) end = zone->delay + zone->attack;
  level = pow(10, -level_at(zone, 0) / 20);
  for (i = 0; i < count; i += STRETCH) {
    /* The volume goes evenly from one look to the next. */
    size_t stretch = count - i < STRETCH ? count - i : STRETCH, k;
    double time = (double)(i + stretch) / rate, next, change;
    double decibels = level_at(zone, time < end ? time : end);
    if (time > end) decibels += (time - end) * 100 / release;
    next = pow(10, -decibels / 20);
    change = (next - level) / (double)stretch;
    if (zone->vibrato > 0 && time > zone->vibrato_delay) {
      double since = time - zone->vibrato_delay;
      double depth = zone->vibrato * (since < 0.4 ? since / 0.4 : 1);
      now = step * pow(2, depth / 1200 * sin(TWO_PI * zone->vibrato_speed * since));
    }
    for (k = 0; k < stretch; k++) {
      uint32_t at;
      double part, a, b, c, d;
      level += change;
      if (i + k < wait) continue;
      if (loops && (zone->loops_after || time < end || zone->loop_end >= zone->count - 2)) {
        if (place >= zone->loop_end) place -= around * floor((place - zone->loop_end) / around + 1);
      }
      at = (uint32_t)place;
      if (place >= last && !(loops && at + 1 == zone->loop_end)) goto done;
      part = place - at;
      /* A curve through the four samples around the place. */
      b = sample_at(data, at);
      a = at > 0 ? sample_at(data, at - 1) : b;
      if (loops && at + 1 == zone->loop_end) {
        c = sample_at(data, zone->loop_start);
        d = sample_at(data, zone->loop_start + 1);
      }
      else {
        c = sample_at(data, at + 1);
        d = at + 2 < zone->count ? sample_at(data, at + 2) : c;
      }
      out[i + k] = (float)(zone->gain * level *
        (b + 0.5 * part * (c - a + part * (2 * a - 5 * b + 4 * c - d +
                                           part * (3 * (b - c) + d - a)))));
      place += now;
    }
  }
done:
  if (zone->cutoff > 0 && zone->cutoff < rate * 0.45) soften(zone, rate, out, count);
  if (fade > count) fade = count;
  for (i = 0; i < fade; i++) out[count - 1 - i] *= (float)i / (float)fade;
}

/* }====================================================== */


/* {======================================================
** WAV files
** ======================================================= */

static float value_at (const uint8_t *data, int bytes, int decimal) {
  if (decimal && bytes == 4) {
    float value;
    memcpy(&value, data, 4);
    return isfinite(value) ? value : 0;
  }
  if (decimal) {
    double value;
    memcpy(&value, data, 8);
    return isfinite(value) ? (float)value : 0;
  }
  switch (bytes) {
    case 1: return (float)(data[0] - 128) / 128;
    case 2: return (float)(int16_t)(uint16_t)(data[0] | data[1] << 8) / 32768;
    default: {
      uint32_t whole = 0;
      int i;
      for (i = 0; i < bytes; i++) whole |= (uint32_t)data[i] << (8 * (4 - bytes + i));
      return (float)((double)(int32_t)whole / 2147483648.0);
    }
  }
}


void luart_sampler_convert (const uint8_t *data, size_t frames, int channels,
                            int bytes, int decimal, float peak, uint8_t *out) {
  float loudest = 0;
  int round, c;
  for (round = 0; round < 2; round++) {
    const uint8_t *from = data;
    float gain = loudest > 0 ? peak / loudest * 32767 : 0;
    size_t i;
    for (i = 0; i < frames; i++) {
      float sum = 0;
      for (c = 0; c < channels; c++, from += bytes) sum += value_at(from, bytes, decimal);
      if (round == 0) {
        if (sum < 0) sum = -sum;
        if (sum > loudest) loudest = sum;
      }
      else {
        int whole = (int)lrintf(sum * gain);
        out[2 * i] = (uint8_t)(whole & 255);
        out[2 * i + 1] = (uint8_t)((whole >> 8) & 255);
      }
    }
  }
}


size_t luart_sampler_edge (const uint8_t *data, size_t count, double part,
                           int last) {
  double loudest = 0;
  size_t i;
  for (i = 0; i < count; i++) {
    double size = fabs(sample_at(data, (uint32_t)i));
    if (size > loudest) loudest = size;
  }
  for (i = 0; i < count; i++) {
    size_t at = last ? count - 1 - i : i;
    if (fabs(sample_at(data, (uint32_t)at)) > loudest * part) return last ? at + 1 : at;
  }
  return last ? count : 0;
}

/* }====================================================== */


/* {======================================================
** The room
** ======================================================= */

/*
** Eight echoes of different lengths feed each other, so that they soon are
** too many to tell apart. Walls swallow high tones first.
*/
#define ECHOES 8
#define ROOM_SECONDS 1.1   /* to become 60 decibels softer */

double luart_sampler_room_tail (void) { return ROOM_SECONDS; }


int luart_sampler_room (float *left, float *right, size_t count, double rate,
                        float amount) {
  static const double lengths[ECHOES] = {
    0.0297, 0.0371, 0.0411, 0.0437, 0.0533, 0.0597, 0.0671, 0.0733
  };
  float *lines[ECHOES], *memory;
  size_t size[ECHOES], at[ECHOES], all = 0, i;
  float keep[ECHOES], dull[ECHOES] = {0};
  float low_left = 0, low_right = 0;
  float swallow = (float)exp(-TWO_PI * 4500 / rate);
  float rumble = (float)(1 - exp(-TWO_PI * 180 / rate));
  int k, j, half;
  for (k = 0; k < ECHOES; k++) {
    size[k] = (size_t)(lengths[k] * rate) + 1;
    all += size[k];
    keep[k] = (float)pow(10, -3 * lengths[k] / ROOM_SECONDS);
    at[k] = 0;
  }
  memory = (float *)calloc(all, sizeof(float));
  if (memory == NULL) return 0;
  for (k = 0, all = 0; k < ECHOES; all += size[k], k++) lines[k] = memory + all;
  for (i = 0; i < count; i++) {
    float v[ECHOES], in_left, in_right, out_left, out_right;
    /* Low tones would only make it boom. */
    low_left += rumble * (left[i] - low_left);
    low_right += rumble * (right[i] - low_right);
    in_left = left[i] - low_left;
    in_right = right[i] - low_right;
    for (k = 0; k < ECHOES; k++) {
      dull[k] = lines[k][at[k]] * (1 - swallow) + dull[k] * swallow;
      v[k] = dull[k] * keep[k];
    }
    out_left = v[0] - v[2] + v[4] - v[6];
    out_right = v[1] - v[3] + v[5] - v[7];
    /* Each echo goes into all the others, without getting louder. */
    for (half = 1; half < ECHOES; half *= 2) {
      for (k = 0; k < ECHOES; k += 2 * half) {
        for (j = k; j < k + half; j++) {
          float a = v[j], b = v[j + half];
          v[j] = a + b;
          v[j + half] = a - b;
        }
      }
    }
    for (k = 0; k < ECHOES; k++) {
      lines[k][at[k]] = v[k] * 0.35355339f + (k % 2 ? in_right : in_left);
      if (++at[k] == size[k]) at[k] = 0;
    }
    left[i] += amount * 0.5f * out_left;
    right[i] += amount * 0.5f * out_right;
  }
  free(memory);
  return 1;
}

/* }====================================================== */
