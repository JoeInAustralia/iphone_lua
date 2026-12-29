/*
** synth.c
** The instruments of the 'music' library (see luart_synth.h). There are three
** ways of making a note:
**   struck    partials that die away, each at its own speed (piano, bells)
**   plucked   a burst of noise going round a delay line, as a wave on a
**             string (Karplus and Strong's method)
**   steady    a waveform that goes on as long as the note does (organ)
*/

#include <math.h>
#include <stdlib.h>
#include <string.h>

#include "luart_synth.h"

#define TWO_PI 6.283185307179586

/* Partials above this are left out: few hear them. */
#define HIGHEST 16000.0


/* {======================================================
** Helpers
** ======================================================= */

/* The factor per sample that makes a sound 60 decibels softer in 'seconds'. */
static double decay_per_sample (double seconds, double rate) {
  return exp(-6.907755 / (seconds * rate));
}


/* Noise from -1 to 1, the same each time. */
static double noise (uint32_t *state) {
  *state = *state * 1664525u + 1013904223u;
  return (double)(*state >> 8) / 8388608.0 - 1.0;
}


static double limit_of (double rate) {
  return rate * 0.45 < HIGHEST ? rate * 0.45 : HIGHEST;
}


/* Sounds that start or stop at once click. */
static void soften_ends (float *out, size_t count, size_t attack, size_t end) {
  size_t i;
  if (attack > count / 2) attack = count / 2;
  if (end > count / 2) end = count / 2;
  for (i = 0; i < attack; i++) out[i] *= (float)i / (float)attack;
  for (i = 0; i < end; i++) out[count - 1 - i] *= (float)i / (float)end;
}


static void scale_to (float *out, size_t count, float level) {
  float peak = luart_synth_peak(out, count);
  size_t i;
  if (peak <= 0) return;
  for (i = 0; i < count; i++) out[i] *= level / peak;
}


/* Adds a partial that dies away: 'seconds' to become 60 decibels softer. */
static void add_partial (float *out, size_t count, double rate,
                         double frequency, double strength, double seconds) {
  double angle = TWO_PI * frequency / rate;
  double decay = decay_per_sample(seconds, rate);
  double c = cos(angle) * decay, s = sin(angle) * decay;
  double x = strength, y = 0;  /* a point that spirals inwards */
  double heard = seconds * rate * 1.3;
  size_t i;
  if (heard < (double)count) count = (size_t)heard;
  for (i = 0; i < count; i++) {
    double next = x * c - y * s;
    out[i] += (float)y;
    y = x * s + y * c;
    x = next;
  }
}


/* From sample 'end' on, dies away within 'seconds'. */
static void release (float *out, size_t count, double rate, size_t end,
                     double seconds) {
  double gain = 1, factor = decay_per_sample(seconds, rate);
  size_t i;
  for (i = end; i < count; i++) {
    gain *= factor;
    out[i] *= (float)gain;
  }
}

/* }====================================================== */


/* {======================================================
** Struck
** ======================================================= */

typedef struct partial {
  double ratio;     /* to the note's frequency */
  double strength;
  double seconds;   /* to die away, for A4 */
} partial;

static const partial bells[] = {
  {0.5, 0.35, 4.5}, {1, 1, 3.5}, {1.19, 0.35, 2.8}, {1.5, 0.25, 2.2},
  {2, 0.6, 2.4}, {2.51, 0.2, 1.5}, {3.01, 0.22, 1.2}, {4.17, 0.15, 0.8},
  {5.43, 0.08, 0.5}, {0, 0, 0}
};
static const partial music_box[] = {
  {1, 1, 2.2}, {2, 0.12, 1.2}, {3, 0.06, 0.8}, {5.4, 0.22, 0.45},
  {8.9, 0.08, 0.2}, {0, 0, 0}
};
static const partial marimba[] = {
  {1, 1, 0.9}, {3.95, 0.28, 0.25}, {9.4, 0.09, 0.08}, {0, 0, 0}
};


/* High notes die away sooner. */
static double decay_time (double seconds, double frequency) {
  double factor = pow(440.0 / frequency, 0.55);
  if (factor > 3) factor = 3;
  return seconds * factor;
}


static void struck (const partial *list, double frequency, double rate,
                    float *out, size_t count) {
  for (; list->ratio > 0; list++) {
    double f = frequency * list->ratio;
    if (f < limit_of(rate) || list->ratio == 1)
      add_partial(out, count, rate, f, list->strength,
                  decay_time(list->seconds, frequency));
  }
}


static void piano (double frequency, double rate, float *out, size_t count) {
  int n;
  uint32_t state = 7;
  size_t i, knock = (size_t)(0.02 * rate);
  double last = 0;
  /* Low strings have more overtones than high ones. */
  double falloff = 0.62 + 0.1 * log2(frequency / 110.0);
  if (falloff < 0.45) falloff = 0.45;
  for (n = 1; n <= 14; n++) {
    /* Stiff strings: overtones are a little too high. */
    double f = frequency * n * sqrt(1 + 0.0003 * n * n) / sqrt(1.0003);
    /* The hammer hits an eighth of the way along the string. */
    double strength = exp(-falloff * (n - 1)) * (0.25 + fabs(sin(n * TWO_PI / 16)));
    double seconds = decay_time(5.0 / (1 + 0.35 * (n - 1)), frequency);
    if (f >= limit_of(rate) && n > 1) break;
    /* Fast at first, then slowly. */
    add_partial(out, count, rate, f, strength * 0.7, seconds * 0.35);
    add_partial(out, count, rate, f, strength * 0.3, seconds);
  }
  for (i = 0; i < knock && i < count; i++) {
    last += 0.12 * (noise(&state) - last);
    out[i] += (float)(last * 0.35 * (1 - (double)i / (double)knock));
  }
}

/* }====================================================== */


/* {======================================================
** Plucked
** ======================================================= */

/*
** 'softness' is how often the noise is smoothed first, and 'seconds' how long
** the note rings.
*/
static int plucked (double frequency, double rate, int softness,
                    double seconds, float *out, size_t count) {
  double angle = TWO_PI * frequency / rate;
  double period = rate / frequency;
  /* The averaging in the loop delays by half a sample. The rest that is not
     a whole number of samples goes through an all-pass filter. */
  size_t length = (size_t)(period - 0.6), i;
  double rest = period - 0.5 - (double)length;
  double c = sin((1 - rest) * angle / 2) / sin((1 + rest) * angle / 2);
  double gain = pow(10, -3 / (frequency * seconds));
  double before = 0, in = 0, all_pass = 0, mean = 0;
  uint32_t state = 12345;
  size_t at = 0, pick;
  float *line, *source;
  int pass;
  if (frequency > 3000) {
    /* Too few samples for a string. */
    add_partial(out, count, rate, frequency, 1, 0.4);
    return 1;
  }
  line = (float *)malloc(2 * length * sizeof(float));
  if (line == NULL) return 0;
  source = line + length;
  for (i = 0; i < length; i++) source[i] = (float)noise(&state);
  for (pass = 0; pass < softness; pass++) {
    float previous = source[length - 1];
    for (i = 0; i < length; i++) {
      float now = source[i];
      source[i] = (now + previous) / 2;
      previous = now;
    }
  }
  for (i = 0; i < length; i++) mean += source[i] / (double)length;
  /* Plucked a fifth of the way along the string. */
  pick = length / 5;
  for (i = 0; i < length; i++)
    line[i] = (float)(source[i] - mean)
              - 0.8f * (float)(source[(i + length - pick) % length] - mean);
  for (i = 0; i < count; i++) {
    double now = line[at];
    double smooth = gain * (now + before) / 2;
    double next = c * smooth + in - c * all_pass;
    before = now;
    in = smooth;
    all_pass = next;
    line[at] = (float)next;
    if (++at == length) at = 0;
    out[i] = (float)now;
  }
  free(line);
  return 1;
}

/* }====================================================== */


/* {======================================================
** Steady
** ======================================================= */

#define TABLE 2048

typedef struct steady {
  double octave;        /* of the waveform's first partial, as a factor */
  int partials;         /* at most */
  double falloff;       /* the strength of partial n is n ^ -falloff ... */
  const double *strengths;  /* ... or the one given here */
  int voices;           /* playing together, slightly out of tune */
  double detune;        /* in cents */
  double vibrato;       /* in cents */
  double attack;        /* seconds */
  double release;       /* seconds */
  double breath;        /* noise */
} steady;

/* From an octave below the note. */
static const double organ_strengths[] = {
  0.35, 1, 0, 0.7, 0, 0.35, 0, 0.35, 0, 0, 0, 0.12, 0, 0, 0, 0.15
};
static const double flute_strengths[] = {1, 0.32, 0.13, 0.04, 0.015};
static const double brass_strengths[] = {
  0.7, 0.95, 1, 0.85, 0.65, 0.5, 0.36, 0.26, 0.18, 0.12, 0.08, 0.05
};

static const steady organ = {0.5, 16, 0, organ_strengths, 1, 0, 0, 0.012, 0.07, 0};
static const steady strings = {1, 24, 1.25, NULL, 5, 9, 7, 0.09, 0.3, 0.004};
static const steady flute = {1, 5, 0, flute_strengths, 1, 0, 9, 0.05, 0.12, 0.03};
static const steady brass = {1, 12, 0, brass_strengths, 3, 6, 5, 0.045, 0.12, 0};
static const steady synth = {1, 30, 1.0, NULL, 3, 9, 0, 0.006, 0.12, 0};


static void waveform (const steady *s, int partials, double *table) {
  int n, i;
  memset(table, 0, (TABLE + 1) * sizeof(double));
  for (n = 1; n <= partials; n++) {
    double strength = s->strengths ? s->strengths[n - 1] : pow(n, -s->falloff);
    if (strength == 0) continue;
    /* Phases out of step keep the peaks low. */
    for (i = 0; i <= TABLE; i++)
      table[i] += strength * sin(TWO_PI * n * i / TABLE + n * n * 0.7);
  }
}


static int steadily (const steady *s, double frequency, double seconds,
                     double rate, float *out, size_t count) {
  double base = frequency * s->octave;
  int partials = (int)(limit_of(rate) / base), v;
  double *table = (double *)malloc((TABLE + 1) * sizeof(double));
  size_t end = (size_t)(seconds * rate), i;
  size_t attack = (size_t)(s->attack * rate);
  double fade = s->release * rate;
  uint32_t state = 99;
  double last = 0;
  if (table == NULL) return 0;
  if (partials > s->partials) partials = s->partials;
  if (partials < 1) partials = 1;
  waveform(s, partials, table);
  for (v = 0; v < s->voices; v++) {
    /* The first is in tune, and the loudest, so that the others, which are
       lower and higher in turn, can never cancel it out. */
    double spread = v == 0 ? 0 : (v % 2 ? -1 : 1) * (v <= 2 ? 1 : 0.5);
    double share = v == 0 ? 1 : 0.42;
    double step = base * pow(2, spread * s->detune / 1200) / rate * TABLE;
    double phase = v * 397.0, now = step;
    double speed = 5.1 + 0.37 * v;
    for (i = 0; i < count; i++) {
      int k;
      if (s->vibrato > 0 && i % 64 == 0) {
        /* It comes in once the note has started. */
        double t = (double)i / rate, depth = t < 0.5 ? t / 0.5 : 1;
        now = step * (1 + depth * s->vibrato / 1200 * 0.693 * sin(TWO_PI * speed * t + v));
      }
      while (phase >= TABLE) phase -= TABLE;
      k = (int)phase;
      out[i] += (float)(share * (table[k] + (table[k + 1] - table[k]) * (phase - k)));
      phase += now;
    }
  }
  free(table);
  if (s->breath > 0) {
    for (i = 0; i < count; i++) {
      last += 0.3 * (noise(&state) - last);
      out[i] += (float)(s->breath * s->voices * last);
    }
  }
  /* A note shorter than the attack still gets loud. */
  if (attack > end / 2) attack = end / 2;
  for (i = 0; i < attack; i++) out[i] *= (float)i / (float)attack;
  for (i = end; i < count; i++) {
    double left = 1 - (double)(i - end) / fade;
    out[i] *= left > 0 ? (float)(left * left) : 0;
  }
  return 1;
}

/* }====================================================== */


double luart_synth_tail (luart_instrument instrument) {
  switch (instrument) {
    case LUART_PIANO: return 0.35;
    case LUART_GUITAR: return 0.3;
    case LUART_BASS: return 0.15;
    case LUART_BELLS: return 3;
    case LUART_MUSIC_BOX: return 1.5;
    case LUART_MARIMBA: return 0.8;
    case LUART_ORGAN: return organ.release;
    case LUART_STRINGS: return strings.release;
    case LUART_FLUTE: return flute.release;
    case LUART_BRASS: return brass.release;
    case LUART_SYNTH: return synth.release;
  }
  return 0;
}


int luart_synth_note (luart_instrument instrument, double frequency,
                      double seconds, double rate, float *out, size_t count) {
  size_t end = (size_t)(seconds * rate);
  float level = 0.8f;
  int ok = 1;
  memset(out, 0, count * sizeof(float));
  if (count == 0) return 1;
  switch (instrument) {
    case LUART_PIANO:
      piano(frequency, rate, out, count);
      release(out, count, rate, end, 0.4);
      break;
    case LUART_GUITAR:
      ok = plucked(frequency, rate, 1, 4, out, count);
      release(out, count, rate, end, 0.3);
      break;
    case LUART_BASS:
      ok = plucked(frequency, rate, 6, 3, out, count);
      release(out, count, rate, end, 0.15);
      level = 0.9f;
      break;
    /* These ring on, however short the note. */
    case LUART_BELLS: struck(bells, frequency, rate, out, count); level = 0.7f; break;
    case LUART_MUSIC_BOX: struck(music_box, frequency, rate, out, count); break;
    case LUART_MARIMBA: struck(marimba, frequency, rate, out, count); level = 0.9f; break;
    /* Steady ones seem louder than those that die away. */
    case LUART_ORGAN: ok = steadily(&organ, frequency, seconds, rate, out, count); level = 0.42f; break;
    case LUART_STRINGS: ok = steadily(&strings, frequency, seconds, rate, out, count); level = 0.5f; break;
    case LUART_FLUTE: ok = steadily(&flute, frequency, seconds, rate, out, count); level = 0.45f; break;
    case LUART_BRASS: ok = steadily(&brass, frequency, seconds, rate, out, count); level = 0.42f; break;
    case LUART_SYNTH: ok = steadily(&synth, frequency, seconds, rate, out, count); level = 0.38f; break;
  }
  soften_ends(out, count, (size_t)(0.002 * rate), (size_t)(0.02 * rate));
  scale_to(out, count, level);
  return ok;
}


/* {======================================================
** Drums
** ======================================================= */

/* A skin: a tone that falls from 'high' to 'low' hertz. */
static void add_skin (float *out, size_t count, double rate, double high,
                      double low, double fall, double seconds, double strength) {
  double phase = 0, bend = 1, gain = strength;
  double bending = decay_per_sample(fall, rate);
  double decay = decay_per_sample(seconds, rate);
  size_t i;
  for (i = 0; i < count; i++) {
    out[i] += (float)(gain * sin(phase));
    phase += TWO_PI * (low + (high - low) * bend) / rate;
    bend *= bending;
    gain *= decay;
  }
}


/* Noise between about 'low' and 'high' hertz. */
static void add_noise (float *out, size_t from, size_t count, double rate,
                       double low, double high, double seconds, double strength) {
  double a = 1 - exp(-TWO_PI * high / rate), b = 1 - exp(-TWO_PI * low / rate);
  double smooth = 0, slow = 0, slower = 0, gain = strength;
  double decay = decay_per_sample(seconds, rate);
  uint32_t state = 2024 + (uint32_t)from;
  size_t i;
  for (i = from; i < count; i++) {
    double once, twice;
    smooth += a * (noise(&state) - smooth);
    slow += b * (smooth - slow);
    once = smooth - slow;
    slower += b * (once - slower);
    twice = once - slower;
    out[i] += (float)(gain * twice);
    gain *= decay;
  }
}


double luart_synth_drum_length (luart_drum drum) {
  switch (drum) {
    case LUART_KICK: return 0.45;
    case LUART_SNARE: return 0.3;
    case LUART_HAT: return 0.09;
    case LUART_OPEN_HAT: return 0.5;
    case LUART_CLAP: return 0.3;
    case LUART_HIGH_TOM: return 0.4;
    case LUART_TOM: return 0.5;
    case LUART_LOW_TOM: return 0.6;
    case LUART_CRASH: return 1.8;
    case LUART_RIDE: return 1;
    case LUART_COWBELL: return 0.35;
    case LUART_RIM: return 0.08;
    case LUART_SHAKER: return 0.14;
  }
  return 0;
}


int luart_synth_drum (luart_drum drum, double rate, float *out, size_t count) {
  float level = 0.8f;
  int i;
  memset(out, 0, count * sizeof(float));
  if (count == 0) return 1;
  switch (drum) {
    case LUART_KICK:
      add_skin(out, count, rate, 210, 52, 0.12, 0.4, 1);
      /* A click, which small loudspeakers can play. */
      add_noise(out, 0, count, rate, 800, 5000, 0.02, 0.6);
      level = 1;
      break;
    case LUART_SNARE:
      add_skin(out, count, rate, 260, 185, 0.05, 0.16, 0.5);
      add_noise(out, 0, count, rate, 1200, 9000, 0.24, 1);
      break;
    case LUART_HAT: add_noise(out, 0, count, rate, 7000, 16000, 0.06, 1); level = 0.4f; break;
    case LUART_OPEN_HAT: add_noise(out, 0, count, rate, 7000, 16000, 0.45, 1); level = 0.4f; break;
    case LUART_CLAP:
      /* Several hands. */
      for (i = 0; i < 3; i++)
        add_noise(out, (size_t)(i * 0.011 * rate), count, rate, 900, 3500, 0.02, 1);
      add_noise(out, (size_t)(0.033 * rate), count, rate, 900, 3500, 0.22, 0.9);
      level = 0.7f;
      break;
    case LUART_HIGH_TOM: add_skin(out, count, rate, 300, 200, 0.12, 0.36, 1); break;
    case LUART_TOM: add_skin(out, count, rate, 220, 140, 0.14, 0.45, 1); break;
    case LUART_LOW_TOM: add_skin(out, count, rate, 160, 95, 0.16, 0.55, 1); level = 0.9f; break;
    case LUART_CRASH: add_noise(out, 0, count, rate, 4000, 15000, 1.7, 1); level = 0.5f; break;
    case LUART_RIDE: {
      static const double ratios[] = {1, 1.34, 1.79, 2.41, 3.17};
      for (i = 0; i < 5; i++)
        add_partial(out, count, rate, 2200 * ratios[i], 0.2, 0.9 - 0.1 * i);
      add_noise(out, 0, count, rate, 6000, 15000, 0.5, 0.7);
      level = 0.35f;
      break;
    }
    case LUART_COWBELL:
      for (i = 1; i <= 5; i += 2) {
        add_partial(out, count, rate, 562 * i, 1.0 / i, 0.3);
        add_partial(out, count, rate, 845 * i, 1.0 / i, 0.3);
      }
      level = 0.5f;
      break;
    case LUART_RIM:
      add_partial(out, count, rate, 1750, 1, 0.05);
      add_partial(out, count, rate, 460, 0.6, 0.05);
      level = 0.6f;
      break;
    case LUART_SHAKER:
      add_noise(out, 0, count, rate, 5000, 13000, 0.14, 1);
      soften_ends(out, count, (size_t)(0.03 * rate), 0);
      level = 0.35f;
      break;
  }
  soften_ends(out, count, (size_t)(0.0005 * rate), (size_t)(0.01 * rate));
  scale_to(out, count, level);
  return 1;
}

/* }====================================================== */


void luart_synth_add (float *mix, const float *note, size_t count, float gain) {
  size_t i;
  for (i = 0; i < count; i++) mix[i] += note[i] * gain;
}


float luart_synth_peak (const float *samples, size_t count) {
  float peak = 0;
  size_t i;
  for (i = 0; i < count; i++) {
    float size = samples[i] < 0 ? -samples[i] : samples[i];
    if (size > peak) peak = size;
  }
  return peak;
}


/* {======================================================
** WAV files
** ======================================================= */

#define WAV_HEADER 44

size_t luart_synth_wav_size (size_t count) {
  return WAV_HEADER + 2 * count;
}


static uint8_t *put (uint8_t *out, uint32_t value, int bytes) {
  for (; bytes > 0; bytes--, value >>= 8) *out++ = (uint8_t)(value & 255);
  return out;
}


void luart_synth_wav (const float *samples, size_t count, unsigned rate,
                      float gain, uint8_t *out) {
  uint32_t size = (uint32_t)(2 * count);
  size_t i;
  memcpy(out, "RIFF", 4);
  put(out + 4, WAV_HEADER - 8 + size, 4);
  memcpy(out + 8, "WAVEfmt ", 8);
  put(out + 16, 16, 4);
  put(out + 20, 1, 2);  /* plain samples */
  put(out + 22, 1, 2);  /* one channel */
  put(out + 24, rate, 4);
  put(out + 28, rate * 2, 4);
  put(out + 32, 2, 2);
  put(out + 34, 16, 2);
  memcpy(out + 36, "data", 4);
  put(out + 40, size, 4);
  out += WAV_HEADER;
  for (i = 0; i < count; i++) {
    float value = samples[i] * gain * 32767;
    int whole;
    if (value > 32767) value = 32767;
    if (value < -32767) value = -32767;
    whole = (int)(value < 0 ? value - 0.5f : value + 0.5f);
    *out++ = (uint8_t)(whole & 255);
    *out++ = (uint8_t)((whole >> 8) & 255);
  }
}

/* }====================================================== */
