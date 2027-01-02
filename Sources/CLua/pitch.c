/*
** pitch.c
** Finds the pitch of a sound. See luart_pitch.h.
**
** This is the method called YIN (de Cheveigne and Kawahara, 2002): a sound
** with a pitch is the same again one period later. For each length that the
** period may have, it sums the squares of the differences between the sound
** and itself that much later, and takes the first length with nearly none.
*/

#include "luart_pitch.h"

#include <math.h>
#include <stdlib.h>

#define PI 3.14159265358979323846

/* A difference below this, compared with those at shorter lengths, is a
** period. */
#define ALIKE 0.15


/* The longest period, in samples, with room to look just beyond it. */
static size_t longest (double rate, double low) {
  return (size_t)ceil(rate / low) + 2;
}


size_t luart_pitch_length (double rate, double low) {
  return 3 * longest(rate, low);
}


/* Where the lowest point is between the samples around 'i': the vertex of the
** parabola through them. */
static double lowest (const double *d, size_t i) {
  double a = d[i - 1], b = d[i], c = d[i + 1];
  double bend = a - 2 * b + c;
  if (bend <= 0) return (double)i;
  return (double)i + 0.5 * (a - c) / bend;
}


double luart_pitch (const float *samples, size_t count, double rate,
                    double low, double high, double *clarity) {
  size_t last, window, tau, found = 0;
  const float *x;
  double *d;
  double sum = 0, period, result = 0;
  *clarity = 0;
  if (!(rate > 0 && low > 0 && high > low)) return 0;
  if (high > rate / 8) high = rate / 8;
  last = longest(rate, low);
  window = 2 * last;
  if (count < last + window) return 0;
  x = samples + (count - last - window);
  d = (double *)malloc((last + 1) * sizeof(double));
  if (d == NULL) return 0;
  d[0] = 1;
  for (tau = 1; tau <= last; tau++) {
    const float *y = x + tau;
    float s = 0;
    double difference;
    size_t i;
    for (i = 0; i < window; i++) {
      float e = x[i] - y[i];
      s += e * e;
    }
    difference = s;
    sum += difference;
    /* Compared with the mean so far. Silence is no sound. */
    d[tau] = sum > 0 ? difference * (double)tau / sum : 1;
  }
  for (tau = 2; tau < last; tau++) {
    if (d[tau] < ALIKE && d[tau] <= d[tau + 1]) {
      found = tau;
      break;
    }
  }
  if (found > 0) {
    size_t periods = 1;
    period = lowest(d, found);
    *clarity = d[found] < 0 ? 1 : 1 - d[found];
    /* Several periods together say more exactly how long one is. */
    while ((double)(periods * 2) * period < (double)(last - 2)) {
      size_t middle = (size_t)((double)(periods * 2) * period + 0.5);
      size_t near = (size_t)(period / 4), best = middle, i;
      size_t from = middle > near + 1 ? middle - near : 2;
      size_t to = middle + near < last ? middle + near : last - 1;
      for (i = from; i <= to; i++) {
        if (d[i] < d[best]) best = i;
      }
      if (d[best] >= 2 * ALIKE || d[best - 1] < d[best] || d[best + 1] < d[best])
        break;
      periods *= 2;
      period = lowest(d, best) / (double)periods;
    }
    result = rate / period;
    if (result < low || result > high) {
      result = 0;
      *clarity = 0;
    }
  }
  free(d);
  return result;
}


double luart_pitch_purity (const float *samples, size_t count, double rate,
                           double pitch) {
  double turn = 2 * PI * pitch / rate;
  double cosine = cos(turn), sine = sin(turn);
  double c = 1, s = 0;
  double total = 0, weight = 0, a = 0, b = 0;
  size_t i;
  if (count < 2) return 0;
  for (i = 0; i < count; i++) {
    /* Fades in and out (Hann), which keeps other tones out of it. */
    double w = 0.5 - 0.5 * cos(2 * PI * (double)i / (double)(count - 1));
    double value = samples[i], next;
    a += w * value * c;
    b += w * value * s;
    total += w * value * value;
    weight += w;
    next = c * cosine - s * sine;
    s = c * sine + s * cosine;
    c = next;
  }
  if (total <= 0) return 0;
  a = 2 * (a * a + b * b) / (weight * total);
  return a > 1 ? 1 : a;
}


/* One filter with two poles (Robert Bristow-Johnson's formulas), which takes
** away what is below, or above, 'frequency'. */
static void filter (double *z, const float *in, float *out, size_t count,
                    double rate, double frequency, int is_high) {
  double turn = 2 * PI * frequency / rate;
  double cosine = cos(turn), alpha = sin(turn) / sqrt(2.0);
  double scale = 1 + alpha;
  double b1 = (is_high ? -(1 + cosine) : 1 - cosine) / scale;
  double b0 = (is_high ? -b1 : b1) / 2;
  double a1 = -2 * cosine / scale, a2 = (1 - alpha) / scale;
  size_t i;
  for (i = 0; i < count; i++) {
    double x = in[i];
    double y = b0 * x + b1 * z[0] + b0 * z[1] - a1 * z[2] - a2 * z[3];
    z[1] = z[0];
    z[0] = x;
    z[3] = z[2];
    z[2] = y;
    out[i] = (float)y;
  }
}


void luart_band_pass (double *state, const float *in, float *out, size_t count,
                      double rate, double low, double high) {
  filter(state, in, out, count, rate, low, 1);
  if (high < rate * 0.45) filter(state + 4, out, out, count, rate, high, 0);
}
