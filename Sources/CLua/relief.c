/*
** relief.c
** The shape of surfaces (see luart_relief.h).
*/

#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

#include "luart_relief.h"

#define PI 3.14159265358979323846


struct luart_surface {
  int width, height;
  float *distance;            /* of a depth sensor, 0 for gaps; or NULL */
  double focal, center_x, center_y;
  float *relief;              /* from photos; or NULL */
  int measured;
  double pitch;               /* how far apart pixels are, in units of height */
  double coverage;
  float *cached;              /* the heights asked for last */
  int cached_flatten;
  double cached_smooth;
};


/*
** {======================================================
** Averages of a depth sensor's frames
** =======================================================
*/

struct luart_depth_sum {
  int width, height, frames;
  double *sum;
  int *count;
};


luart_depth_sum *luart_depth_sum_new (int width, int height) {
  luart_depth_sum *s = (luart_depth_sum *)calloc(1, sizeof(*s));
  size_t n = (size_t)width * (size_t)height;
  if (s == NULL) return NULL;
  s->width = width;
  s->height = height;
  s->sum = (double *)calloc(n, sizeof(double));
  s->count = (int *)calloc(n, sizeof(int));
  if (s->sum == NULL || s->count == NULL) {
    luart_depth_sum_free(s);
    return NULL;
  }
  return s;
}


void luart_depth_sum_free (luart_depth_sum *s) {
  if (s == NULL) return;
  free(s->sum);
  free(s->count);
  free(s);
}


static int is_distance (float z) { return z > 0 && z < 1000; }


void luart_depth_sum_add (luart_depth_sum *s, const void *rows, size_t bytes_per_row) {
  int x, y;
  double *sum = s->sum;
  int *count = s->count;
  for (y = 0; y < s->height; y++) {
    const float *row = (const float *)(const void *)((const char *)rows + (size_t)y * bytes_per_row);
    for (x = 0; x < s->width; x++, sum++, count++) {
      if (is_distance(row[x])) {
        *sum += row[x];
        *count += 1;
      }
    }
  }
  s->frames++;
}


void luart_depth_sum_average (const luart_depth_sum *s, float *out) {
  size_t i, n = (size_t)s->width * (size_t)s->height;
  /* A place that shows up now and then is at the edge of something, and
     its distance is wrong. */
  int least = (s->frames + 1) / 2;
  for (i = 0; i < n; i++)
    out[i] = s->count[i] > 0 && s->count[i] >= least ? (float)(s->sum[i] / s->count[i]) : 0;
}

/* }====================================================== */


/*
** {======================================================
** Helpers
** =======================================================
*/

/* The value that would be at 'k' if 'a' were sorted; changes the order. */
static float nth (float *a, size_t n, size_t k) {
  size_t low = 0, high = n - 1;
  while (low < high) {
    float pivot = a[low + (high - low) / 2];
    size_t i = low, j = high;
    for (;;) {
      while (a[i] < pivot) i++;
      while (a[j] > pivot) j--;
      if (i >= j) break;
      {
        float t = a[i];
        a[i] = a[j];
        a[j] = t;
      }
      i++;
      j--;
    }
    if (k <= j) high = j;
    else low = j + 1;
  }
  return a[k];
}


/*
** Fits z = a x + b y + c to 'n' points, going by what most of them agree on:
** what stands out of a surface does not tilt it. 'work' has room for n.
*/
static void fit_plane (const float *x, const float *y, const float *z, size_t n,
                       float *work, double plane[3]) {
  double scale = 0;  /* of the differences; 0 the first time */
  int round;
  plane[0] = plane[1] = plane[2] = 0;
  for (round = 0; round < 12; round++) {
    double sw = 0, mx = 0, my = 0, mz = 0;
    double xx = 0, xy = 0, yy = 0, xz = 0, yz = 0, det;
    size_t i;
    int pass;
    for (pass = 0; pass < 2; pass++) {
      for (i = 0; i < n; i++) {
        double w = 1;
        if (scale > 0) {
          double r = (z[i] - plane[0] * x[i] - plane[1] * y[i] - plane[2]) / scale;
          if (r <= -1 || r >= 1) continue;
          w = (1 - r * r) * (1 - r * r);
        }
        if (pass == 0) {
          sw += w;
          mx += w * x[i];
          my += w * y[i];
          mz += w * z[i];
        }
        else {
          double dx = x[i] - mx, dy = y[i] - my, dz = z[i] - mz;
          xx += w * dx * dx;
          xy += w * dx * dy;
          yy += w * dy * dy;
          xz += w * dx * dz;
          yz += w * dy * dz;
        }
      }
      if (pass == 0) {
        if (!(sw > 0)) return;
        mx /= sw;
        my /= sw;
        mz /= sw;
      }
    }
    det = xx * yy - xy * xy;
    if (!(det > 1e-12 * xx * yy)) {  /* all in a line */
      if (round == 0) plane[2] = mz;
      return;
    }
    plane[0] = (xz * yy - yz * xy) / det;
    plane[1] = (yz * xx - xz * xy) / det;
    plane[2] = mz - plane[0] * mx - plane[1] * my;
    for (i = 0; i < n; i++)
      work[i] = (float)fabs(z[i] - plane[0] * x[i] - plane[1] * y[i] - plane[2]);
    /* 1.48 times the median is the standard deviation of noise. */
    scale = 4.685 * 1.4826 * nth(work, n, n / 2);
    if (!(scale > 1e-9)) return;  /* fits exactly */
  }
}


/* Fills places that are not numbers from those around them. Returns 0 when
   out of memory. */
static int fill_gaps (float *a, int w, int h) {
  size_t n = (size_t)w * (size_t)h, i, gaps = 0;
  int cw = (w + 1) / 2, ch = (h + 1) / 2, x, y;
  float *coarse;
  for (i = 0; i < n; i++) gaps += isnan(a[i]) != 0;
  if (gaps == 0) return 1;
  if (gaps == n) {
    memset(a, 0, n * sizeof(float));
    return 1;
  }
  coarse = (float *)malloc((size_t)cw * (size_t)ch * sizeof(float));
  if (coarse == NULL) return 0;
  for (y = 0; y < ch; y++) {
    for (x = 0; x < cw; x++) {
      double sum = 0;
      int count = 0, dx, dy;
      for (dy = 0; dy < 2; dy++) {
        for (dx = 0; dx < 2; dx++) {
          int px = 2 * x + dx, py = 2 * y + dy;
          if (px < w && py < h && !isnan(a[(size_t)py * w + px])) {
            sum += a[(size_t)py * w + px];
            count++;
          }
        }
      }
      coarse[(size_t)y * cw + x] = count > 0 ? (float)(sum / count) : NAN;
    }
  }
  if (!fill_gaps(coarse, cw, ch)) {
    free(coarse);
    return 0;
  }
  for (y = 0; y < h; y++) {
    for (x = 0; x < w; x++) {
      float *v = &a[(size_t)y * w + x];
      if (isnan(*v)) {
        double fx = (x - 0.5) / 2, fy = (y - 0.5) / 2;
        int x0 = (int)floor(fx), y0 = (int)floor(fy), x1, y1;
        double tx = fx - x0, ty = fy - y0;
        x1 = x0 + 1 < cw ? x0 + 1 : cw - 1;
        y1 = y0 + 1 < ch ? y0 + 1 : ch - 1;
        if (x0 < 0) x0 = 0;
        if (y0 < 0) y0 = 0;
        *v = (float)((1 - ty) * ((1 - tx) * coarse[(size_t)y0 * cw + x0] + tx * coarse[(size_t)y0 * cw + x1]) +
                     ty * ((1 - tx) * coarse[(size_t)y1 * cw + x0] + tx * coarse[(size_t)y1 * cw + x1]));
      }
    }
  }
  free(coarse);
  return 1;
}


/* A Gaussian blur, which takes the edge to go on as it is. */
static int blur (float *a, int w, int h, double radius) {
  int reach = (int)ceil(radius * 3), i, x, y, turn;
  double *kernel, sum = 0;
  float *line;
  if (!(radius > 0)) return 1;
  kernel = (double *)malloc((size_t)(reach + 1) * sizeof(double));
  line = (float *)malloc((size_t)(w > h ? w : h) * sizeof(float));
  if (kernel == NULL || line == NULL) {
    free(kernel);
    free(line);
    return 0;
  }
  for (i = 0; i <= reach; i++) {
    kernel[i] = exp(-0.5 * i * i / (radius * radius));
    sum += i == 0 ? kernel[i] : 2 * kernel[i];
  }
  for (i = 0; i <= reach; i++) kernel[i] /= sum;
  for (turn = 0; turn < 2; turn++) {
    int lines = turn == 0 ? h : w, length = turn == 0 ? w : h;
    size_t step = turn == 0 ? 1 : (size_t)w;
    for (y = 0; y < lines; y++) {
      float *start = a + (turn == 0 ? (size_t)y * w : (size_t)y);
      for (x = 0; x < length; x++) line[x] = start[(size_t)x * step];
      for (x = 0; x < length; x++) {
        double value = kernel[0] * line[x];
        for (i = 1; i <= reach; i++) {
          int before = x - i < 0 ? 0 : x - i;
          int after = x + i >= length ? length - 1 : x + i;
          value += kernel[i] * ((double)line[before] + line[after]);
        }
        start[(size_t)x * step] = (float)value;
      }
    }
  }
  free(kernel);
  free(line);
  return 1;
}

/* }====================================================== */


/*
** {======================================================
** Heights from slopes: the surface whose slopes are nearest to the given
** ones, which is the solution of a Poisson equation. The cosine transform
** solves that, by way of the Fourier transform.
** =======================================================
*/

typedef struct { double re, im; } complex_t;

static complex_t times (complex_t a, complex_t b) {
  complex_t c;
  c.re = a.re * b.re - a.im * b.im;
  c.im = a.re * b.im + a.im * b.re;
  return c;
}

static complex_t turned (double angle) {
  complex_t c;
  c.re = cos(angle);
  c.im = sin(angle);
  return c;
}


/* Transforms of one length. Lengths that are no power of two go by
   Bluestein's algorithm, with transforms of length 'm' that are. */
typedef struct {
  int n, m;
  complex_t *roots;   /* m / 2: exp(-2 pi i k / m) */
  complex_t *chirp;   /* n: exp(-pi i k^2 / n); NULL for a power of two */
  complex_t *filter;  /* m: the transform of the opposite chirp */
  complex_t *work;    /* m */
  complex_t *shift;   /* n: exp(-pi i k / 2n) */
  complex_t *line;    /* n */
} plan;


/* In place, for a power of two. */
static void fft_power (const plan *p, complex_t *a) {
  int m = p->m, i, j = 0, size;
  for (i = 1; i < m; i++) {
    int bit = m >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
    if (i < j) {
      complex_t t = a[i];
      a[i] = a[j];
      a[j] = t;
    }
  }
  for (size = 2; size <= m; size <<= 1) {
    int half = size / 2, stride = m / size, start, k;
    for (start = 0; start < m; start += size) {
      for (k = 0; k < half; k++) {
        complex_t *u = &a[start + k], *v = &a[start + k + half];
        complex_t t = times(*v, p->roots[k * stride]);
        v->re = u->re - t.re;
        v->im = u->im - t.im;
        u->re += t.re;
        u->im += t.im;
      }
    }
  }
}


/* Transforms p->line. */
static void fft (const plan *p) {
  complex_t *a = p->line, *b = p->work;
  int i;
  if (p->chirp == NULL) {
    fft_power(p, a);
    return;
  }
  for (i = 0; i < p->n; i++) b[i] = times(a[i], p->chirp[i]);
  memset(b + p->n, 0, (size_t)(p->m - p->n) * sizeof(*b));
  fft_power(p, b);
  /* Conjugated, so that the next transform goes back. */
  for (i = 0; i < p->m; i++) {
    b[i] = times(b[i], p->filter[i]);
    b[i].im = -b[i].im;
  }
  fft_power(p, b);
  for (i = 0; i < p->n; i++) {
    complex_t c;
    c.re = b[i].re / p->m;
    c.im = -b[i].im / p->m;
    a[i] = times(c, p->chirp[i]);
  }
}


static void plan_free (plan *p) {
  free(p->roots);
  free(p->chirp);
  free(p->filter);
  free(p->work);
  free(p->shift);
  free(p->line);
}


static int plan_make (plan *p, int n) {
  int i, m = 1, power = (n & (n - 1)) == 0;
  memset(p, 0, sizeof(*p));
  while (m < (power ? n : 2 * n)) m <<= 1;
  p->n = n;
  p->m = m;
  p->roots = (complex_t *)malloc((size_t)(m / 2 + 1) * sizeof(complex_t));
  p->shift = (complex_t *)malloc((size_t)n * sizeof(complex_t));
  p->line = (complex_t *)malloc((size_t)n * sizeof(complex_t));
  if (!power) {
    p->chirp = (complex_t *)malloc((size_t)n * sizeof(complex_t));
    p->filter = (complex_t *)calloc((size_t)m, sizeof(complex_t));
    p->work = (complex_t *)malloc((size_t)m * sizeof(complex_t));
  }
  if (p->roots == NULL || p->shift == NULL || p->line == NULL ||
      (!power && (p->chirp == NULL || p->filter == NULL || p->work == NULL))) {
    plan_free(p);
    return 0;
  }
  for (i = 0; i < m / 2; i++) p->roots[i] = turned(-2 * PI * i / m);
  for (i = 0; i < n; i++) p->shift[i] = turned(-PI * i / (2.0 * n));
  if (!power) {
    for (i = 0; i < n; i++) {
      long long square = (long long)i * i % (2LL * n);
      complex_t c = turned(-PI * (double)square / n);
      p->chirp[i] = c;
      c.im = -c.im;
      p->filter[i] = c;
      if (i > 0) p->filter[m - i] = c;
    }
    fft_power(p, p->filter);
  }
  return 1;
}


/* The cosine transform (DCT-II, without factors) of two lines at once, or
   back. Their numbers are 'step' apart. */
static void cosine_lines (const plan *p, double *a, double *b, size_t step, int back) {
  int n = p->n, k;
  complex_t *z = p->line;
  if (!back) {
    /* The even places, then the odd ones from the end. */
    for (k = 0; k < n; k++) {
      size_t to = (size_t)(k % 2 == 0 ? k / 2 : n - 1 - k / 2);
      z[to].re = a[(size_t)k * step];
      z[to].im = b[(size_t)k * step];
    }
    fft(p);
    for (k = 0; k < n; k++) {
      complex_t u = z[k], v = z[k == 0 ? 0 : n - k], s = p->shift[k], f, g;
      f.re = (u.re + v.re) / 2;
      f.im = (u.im - v.im) / 2;
      g.re = (u.im + v.im) / 2;
      g.im = (v.re - u.re) / 2;
      a[(size_t)k * step] = times(f, s).re;
      b[(size_t)k * step] = times(g, s).re;
    }
  }
  else {
    for (k = 0; k < n; k++) {
      complex_t s = p->shift[k], f, g;
      s.im = -s.im;
      f.re = a[(size_t)k * step];
      f.im = k == 0 ? 0 : -a[(size_t)(n - k) * step];
      g.re = b[(size_t)k * step];
      g.im = k == 0 ? 0 : -b[(size_t)(n - k) * step];
      f = times(f, s);
      g = times(g, s);
      z[k].re = f.re - g.im;
      z[k].im = -(f.im + g.re);  /* conjugated, to go back */
    }
    fft(p);
    for (k = 0; k < n; k++) {
      size_t from = (size_t)(k % 2 == 0 ? k / 2 : n - 1 - k / 2);
      a[(size_t)k * step] = z[from].re / n;
      b[(size_t)k * step] = -z[from].im / n;
    }
  }
}


/* All rows and columns. 'spare' has room for the longer side. Returns 0 when
   it is to be given up. */
static int cosine (const plan *rows, const plan *columns, double *a, double *spare, int back,
                   luart_relief_continue keep_going, void *token) {
  int w = rows->n, h = columns->n, i;
  for (i = 0; i < h; i += 2) {
    double *other = i + 1 < h ? a + (size_t)(i + 1) * w : spare;
    if (i + 1 >= h) memset(spare, 0, (size_t)w * sizeof(double));
    cosine_lines(rows, a + (size_t)i * w, other, 1, back);
    if (i % 32 == 0 && keep_going != NULL && !keep_going(token)) return 0;
  }
  for (i = 0; i + 1 < w; i += 2) {
    cosine_lines(columns, a + i, a + i + 1, (size_t)w, back);
    if (i % 32 == 0 && keep_going != NULL && !keep_going(token)) return 0;
  }
  if (i < w) {
    /* The last column, together with itself. */
    int k;
    double *b = spare;
    for (k = 0; k < h; k++) b[k] = a[(size_t)k * w + i];
    {
      /* cosine_lines needs the same step for both. */
      double *pair = (double *)malloc(2 * (size_t)h * sizeof(double));
      if (pair == NULL) return 0;
      for (k = 0; k < h; k++) pair[2 * k] = pair[2 * k + 1] = b[k];
      cosine_lines(columns, pair, pair + 1, 2, back);
      for (k = 0; k < h; k++) a[(size_t)k * w + i] = pair[2 * k];
      free(pair);
    }
  }
  return 1;
}


/* The heights with the slopes 'p' to the right and 'q' down, per pixel. */
static luart_relief_problem integrate (const float *p, const float *q, int w, int h, float *out,
                                       luart_relief_continue keep_going, void *token) {
  size_t n = (size_t)w * (size_t)h, i;
  int x, y, ok;
  plan rows, columns;
  double *f = (double *)calloc(n, sizeof(double));
  double *spare = (double *)malloc((size_t)(w > h ? w : h) * sizeof(double));
  if (f == NULL || spare == NULL || !plan_make(&rows, w)) {
    free(f);
    free(spare);
    return LUART_RELIEF_MEMORY;
  }
  if (!plan_make(&columns, h)) {
    plan_free(&rows);
    free(f);
    free(spare);
    return LUART_RELIEF_MEMORY;
  }
  /* The step between two pixels is the average of their slopes. */
  for (y = 0; y < h; y++) {
    for (x = 0; x < w; x++) {
      i = (size_t)y * w + x;
      if (x + 1 < w) {
        double step = (p[i] + p[i + 1]) / 2;
        f[i] += step;
        f[i + 1] -= step;
      }
      if (y + 1 < h) {
        double step = (q[i] + q[i + w]) / 2;
        f[i] += step;
        f[i + w] -= step;
      }
    }
  }
  ok = cosine(&rows, &columns, f, spare, 0, keep_going, token);
  if (ok) {
    for (y = 0; y < h; y++) {
      double cy = 2 * cos(PI * y / h) - 2;
      for (x = 0; x < w; x++) {
        double c = 2 * cos(PI * x / w) - 2 + cy;
        i = (size_t)y * w + x;
        f[i] = i == 0 ? 0 : f[i] / c;
      }
    }
    ok = cosine(&rows, &columns, f, spare, 1, keep_going, token);
  }
  for (i = 0; ok && i < n; i++) out[i] = (float)f[i];
  plan_free(&rows);
  plan_free(&columns);
  free(f);
  free(spare);
  return ok ? LUART_RELIEF_OK : LUART_RELIEF_STOPPED;
}

/* }====================================================== */


/*
** {======================================================
** Making surfaces
** =======================================================
*/

luart_surface *luart_surface_from_depth (const float *distances, int width, int height,
                                         double focal, double center_x, double center_y) {
  size_t n = (size_t)width * (size_t)height, i, count = 0;
  luart_surface *s = (luart_surface *)calloc(1, sizeof(*s));
  float *work = (float *)malloc(n * sizeof(float));
  if (s != NULL) s->distance = (float *)malloc(n * sizeof(float));
  if (s == NULL || work == NULL || s->distance == NULL) {
    free(work);
    luart_surface_free(s);
    return NULL;
  }
  s->width = width;
  s->height = height;
  s->focal = focal;
  s->center_x = center_x;
  s->center_y = center_y;
  s->measured = 1;
  for (i = 0; i < n; i++) {
    float z = is_distance(distances[i]) ? distances[i] : 0;
    s->distance[i] = z;
    if (z > 0) work[count++] = z;
  }
  s->coverage = (double)count / (double)n;
  s->pitch = count > 0 ? nth(work, count, count / 2) / focal : 1;
  free(work);
  return s;
}


/* Whether at least three directions do not lie in one plane through the
   surface. */
static int lights_differ (const double *lights, int count) {
  double a[6] = {0, 0, 0, 0, 0, 0}, det;
  int i;
  for (i = 0; i < count; i++) {
    const double *l = lights + 3 * i;
    a[0] += l[0] * l[0];
    a[1] += l[0] * l[1];
    a[2] += l[0] * l[2];
    a[3] += l[1] * l[1];
    a[4] += l[1] * l[2];
    a[5] += l[2] * l[2];
  }
  det = a[0] * (a[3] * a[5] - a[4] * a[4]) - a[1] * (a[1] * a[5] - a[4] * a[2]) +
        a[2] * (a[1] * a[4] - a[3] * a[2]);
  return det > 1e-3;
}


/*
** How much to multiply each place of a photo with, as gain = 1 / (base +
** right x + down y). Lamps and exposures differ, but most of a surface faces
** the camera, and must look as bright as the light's direction makes that.
*/
static int photo_gain (const float *photo, int w, int h, double upright, int even, float *work,
                       double gain[3]) {
  size_t n = (size_t)w * (size_t)h, count = 0;
  int step = 1, x, y;
  double middle;
  gain[1] = gain[2] = 0;
  while (n / ((size_t)step * (size_t)step) > 50000) step++;
  for (y = 0; y < h; y += step)
    for (x = 0; x < w; x += step) work[count++] = photo[(size_t)y * w + x];
  middle = nth(work, count, count / 2);
  if (!(middle > 1e-4)) return 0;
  gain[0] = middle;
  if (even) {
    float *px = work, *py = work + count, *pz = work + 2 * count;
    double plane[3], low, corner[4];
    int i;
    count = 0;
    for (y = 0; y < h; y += step) {
      for (x = 0; x < w; x += step) {
        px[count] = (float)x / w - 0.5f;
        py[count] = (float)y / h - 0.5f;
        pz[count++] = photo[(size_t)y * w + x];
      }
    }
    fit_plane(px, py, pz, count, work + 3 * count, plane);
    corner[0] = plane[2] - plane[0] / 2 - plane[1] / 2;
    corner[1] = plane[2] + plane[0] / 2 - plane[1] / 2;
    corner[2] = plane[2] - plane[0] / 2 + plane[1] / 2;
    corner[3] = plane[2] + plane[0] / 2 + plane[1] / 2;
    low = corner[0];
    for (i = 1; i < 4; i++) if (corner[i] < low) low = corner[i];
    /* A lamp does not leave a side quite dark; then it is the picture. */
    if (low > 0.1 * plane[2]) {
      gain[0] = plane[2] - plane[0] / 2 - plane[1] / 2;
      gain[1] = plane[0] / w;
      gain[2] = plane[1] / h;
    }
  }
  gain[0] /= upright;
  gain[1] /= upright;
  gain[2] /= upright;
  return 1;
}


/* The slopes of each pixel, by least squares: a matt surface is as bright as
   the cosine of the angle between it and the light. */
static int find_slopes (const float *const *photos, const double *lights, const double *gains, int count,
                        int w, int h, float *p, float *q, luart_relief_continue keep_going, void *token) {
  int x, y, i;
  const double steepest = 5;
  for (y = 0; y < h; y++) {
    if (y % 16 == 0 && keep_going != NULL && !keep_going(token)) return 0;
    for (x = 0; x < w; x++) {
      size_t at = (size_t)y * w + x;
      double a[6] = {0, 0, 0, 0, 0, 0}, b[3] = {0, 0, 0}, brightest = 0, det, g[3];
      double value[LUART_RELIEF_PHOTOS];
      for (i = 0; i < count; i++) {
        const double *gain = gains + 3 * i;
        value[i] = photos[i][at] / (gain[0] + gain[1] * x + gain[2] * y);
        if (value[i] > brightest) brightest = value[i];
      }
      p[at] = q[at] = 0;
      if (!(brightest > 1e-6)) continue;
      for (i = 0; i < count; i++) {
        const double *l = lights + 3 * i;
        /* Shadows say little, and what is too bright for the photo is
           wrong. With only three photos all are needed. */
        double weight = value[i] / brightest;
        if (photos[i][at] > 0.97f) weight *= 0.02;
        weight = count > 3 ? weight * weight + 1e-4 : 1;
        a[0] += weight * l[0] * l[0];
        a[1] += weight * l[0] * l[1];
        a[2] += weight * l[0] * l[2];
        a[3] += weight * l[1] * l[1];
        a[4] += weight * l[1] * l[2];
        a[5] += weight * l[2] * l[2];
        b[0] += weight * l[0] * value[i];
        b[1] += weight * l[1] * value[i];
        b[2] += weight * l[2] * value[i];
      }
      det = a[0] * (a[3] * a[5] - a[4] * a[4]) - a[1] * (a[1] * a[5] - a[4] * a[2]) +
            a[2] * (a[1] * a[4] - a[3] * a[2]);
      if (!(det > 1e-12)) continue;
      g[0] = b[0] * (a[3] * a[5] - a[4] * a[4]) - a[1] * (b[1] * a[5] - a[4] * b[2]) +
             a[2] * (b[1] * a[4] - a[3] * b[2]);
      g[1] = a[0] * (b[1] * a[5] - b[2] * a[4]) - b[0] * (a[1] * a[5] - a[4] * a[2]) +
             a[2] * (a[1] * b[2] - b[1] * a[2]);
      g[2] = a[0] * (a[3] * b[2] - a[4] * b[1]) - a[1] * (a[1] * b[2] - b[1] * a[2]) +
             b[0] * (a[1] * a[4] - a[3] * a[2]);
      {
        double length = sqrt(g[0] * g[0] + g[1] * g[1]), slope;
        if (!(length > 0)) continue;
        /* Steeper than this, or turned away, it cannot be seen. */
        slope = g[2] > length / steepest ? length / g[2] : steepest;
        p[at] = (float)(-g[0] / length * slope);
        q[at] = (float)(g[1] / length * slope);  /* up is to the top, q down */
      }
    }
  }
  return 1;
}


luart_surface *luart_surface_from_photos (const float *const *photos, const double *lights, int count,
                                          int width, int height, double real_width, int even,
                                          luart_relief_continue keep_going, void *token,
                                          luart_relief_problem *problem, int *which) {
  size_t n = (size_t)width * (size_t)height, i;
  luart_surface *s = NULL;
  float *p = NULL, *q = NULL;
  float *work;
  double gains[3 * LUART_RELIEF_PHOTOS];
  int k;
  *problem = LUART_RELIEF_LIGHTS;
  if (count < 3 || count > LUART_RELIEF_PHOTOS || !lights_differ(lights, count)) return NULL;
  *problem = LUART_RELIEF_MEMORY;
  work = (float *)malloc(4 * n * sizeof(float));
  if (work == NULL) return NULL;
  for (k = 0; k < count; k++) {
    if (!photo_gain(photos[k], width, height, lights[3 * k + 2], even, work, gains + 3 * k)) {
      *problem = LUART_RELIEF_BLACK;
      *which = k;
      free(work);
      return NULL;
    }
  }
  free(work);
  s = (luart_surface *)calloc(1, sizeof(*s));
  p = (float *)malloc(n * sizeof(float));
  q = (float *)malloc(n * sizeof(float));
  if (s != NULL) s->relief = (float *)malloc(n * sizeof(float));
  if (s != NULL && p != NULL && q != NULL && s->relief != NULL) {
    *problem = find_slopes(photos, lights, gains, count, width, height, p, q, keep_going, token)
                 ? integrate(p, q, width, height, s->relief, keep_going, token)
                 : LUART_RELIEF_STOPPED;
  }
  free(p);
  free(q);
  if (*problem != LUART_RELIEF_OK) {
    luart_surface_free(s);
    return NULL;
  }
  s->width = width;
  s->height = height;
  s->coverage = 1;
  s->measured = real_width > 0;
  s->pitch = (real_width > 0 ? real_width : 1) / width;
  for (i = 0; i < n; i++) s->relief[i] = (float)(s->relief[i] * s->pitch);
  return s;
}


void luart_surface_free (luart_surface *s) {
  if (s == NULL) return;
  free(s->distance);
  free(s->relief);
  free(s->cached);
  free(s);
}


int luart_surface_width (const luart_surface *s) { return s->width; }
int luart_surface_height (const luart_surface *s) { return s->height; }
int luart_surface_is_measured (const luart_surface *s) { return s->measured; }
double luart_surface_coverage (const luart_surface *s) { return s->coverage; }

double luart_surface_distance (const luart_surface *s, int x, int y) {
  return s->distance == NULL ? 0 : s->distance[(size_t)y * s->width + x];
}

/* }====================================================== */


/*
** {======================================================
** Heights and maps
** =======================================================
*/

/* Where a pixel is in space, or 0 when that is not known. */
static int place (const luart_surface *s, int x, int y, double at[3]) {
  size_t i = (size_t)y * s->width + x;
  if (s->relief != NULL) {
    at[0] = x * s->pitch;
    at[1] = y * s->pitch;
    at[2] = -s->relief[i];
    return 1;
  }
  at[2] = s->distance[i];
  at[0] = (x - s->center_x) / s->focal * at[2];
  at[1] = (y - s->center_y) / s->focal * at[2];
  return at[2] > 0;
}


const float *luart_surface_heights (luart_surface *s, int flatten, double smooth) {
  size_t n = (size_t)s->width * (size_t)s->height;
  double plane[3] = {0, 0, 0}, upright, at[3];
  int x, y;
  flatten = flatten != 0;
  if (s->cached != NULL && s->cached_flatten == flatten && s->cached_smooth == smooth) return s->cached;
  if (s->cached == NULL) s->cached = (float *)malloc(n * sizeof(float));
  if (s->cached == NULL) return NULL;
  s->cached_smooth = -1;  /* until it is done */
  if (flatten) {
    int step = 1;
    size_t count = 0, room;
    float *work;
    while (n / ((size_t)step * (size_t)step) > 50000) step++;
    room = ((size_t)s->width / step + 1) * ((size_t)s->height / step + 1);
    work = (float *)malloc(4 * room * sizeof(float));
    if (work == NULL) return NULL;
    for (y = 0; y < s->height; y += step) {
      for (x = 0; x < s->width; x += step) {
        if (!place(s, x, y, at)) continue;
        work[count] = (float)at[0];
        work[room + count] = (float)at[1];
        work[2 * room + count++] = (float)at[2];
      }
    }
    if (count > 0) fit_plane(work, work + room, work + 2 * room, count, work + 3 * room, plane);
    free(work);
  }
  else {
    /* Above the farthest place. */
    plane[2] = -HUGE_VAL;
    for (y = 0; y < s->height; y++)
      for (x = 0; x < s->width; x++)
        if (place(s, x, y, at) && at[2] > plane[2]) plane[2] = at[2];
  }
  upright = sqrt(1 + plane[0] * plane[0] + plane[1] * plane[1]);
  for (y = 0; y < s->height; y++) {
    for (x = 0; x < s->width; x++) {
      float *value = &s->cached[(size_t)y * s->width + x];
      *value = place(s, x, y, at)
                 ? (float)((plane[0] * at[0] + plane[1] * at[1] + plane[2] - at[2]) / upright) : NAN;
    }
  }
  if (!fill_gaps(s->cached, s->width, s->height) || !blur(s->cached, s->width, s->height, smooth)) return NULL;
  s->cached_flatten = flatten;
  s->cached_smooth = smooth;
  return s->cached;
}


int luart_surface_range (const luart_surface *s, const float *heights, double *low, double *high) {
  size_t n = (size_t)s->width * (size_t)s->height, stray = n / 10000;
  float *work = (float *)malloc(n * sizeof(float));
  if (work == NULL) return 0;
  memcpy(work, heights, n * sizeof(float));
  *low = nth(work, n, stray);
  *high = nth(work, n, n - 1 - stray);
  free(work);
  return 1;
}


static void put32 (uint8_t *to, uint32_t value) {
  to[0] = (uint8_t)(value >> 24);
  to[1] = (uint8_t)(value >> 16);
  to[2] = (uint8_t)(value >> 8);
  to[3] = (uint8_t)value;
}


/* Writes a chunk whose data is in place already; returns its size. */
static size_t finish_chunk (uint8_t *to, const char *type, size_t length) {
  put32(to, (uint32_t)length);
  memcpy(to + 4, type, 4);
  put32(to + 8 + length, (uint32_t)crc32(0, to + 4, (uInt)(length + 4)));
  return length + 12;
}


/*
** 'raw' has for each row a byte that is free, then the pixels. They are
** stored as differences from the pixel before, which packs better.
*/
static uint8_t *png (uint8_t *raw, int w, int h, int bits, int color, size_t *length) {
  static const uint8_t signature[8] = {137, 'P', 'N', 'G', 13, 10, 26, 10};
  size_t pixel = (size_t)(color == 2 ? 3 : 1) * (size_t)bits / 8, row = pixel * (size_t)w + 1;
  uLongf packed = compressBound((uLong)(row * (size_t)h));
  uint8_t *out = (uint8_t *)malloc(packed + 8 + 25 + 12 + 12);
  size_t at = 8;
  int y;
  if (out == NULL) return NULL;
  for (y = 0; y < h; y++) {
    uint8_t *line = raw + (size_t)y * row;
    size_t i;
    line[0] = 1;
    for (i = row - 1; i > pixel; i--) line[i] = (uint8_t)(line[i] - line[i - pixel]);
  }
  memcpy(out, signature, 8);
  put32(out + at + 8, (uint32_t)w);
  put32(out + at + 12, (uint32_t)h);
  out[at + 16] = (uint8_t)bits;
  out[at + 17] = (uint8_t)color;
  out[at + 18] = out[at + 19] = out[at + 20] = 0;
  at += finish_chunk(out + at, "IHDR", 13);
  if (compress2(out + at + 8, &packed, raw, (uLong)(row * (size_t)h), 6) != Z_OK) {
    free(out);
    return NULL;
  }
  at += finish_chunk(out + at, "IDAT", packed);
  at += finish_chunk(out + at, "IEND", 0);
  *length = at;
  return out;
}


uint8_t *luart_surface_height_map (const luart_surface *s, const float *heights,
                                   double black, double white, size_t *length) {
  int x, y;
  uint8_t *raw = (uint8_t *)malloc((size_t)s->height * (2 * (size_t)s->width + 1)), *to = raw, *out;
  double range = white - black;
  if (raw == NULL) return NULL;
  for (y = 0; y < s->height; y++) {
    to++;
    for (x = 0; x < s->width; x++) {
      double v = range != 0 ? (*heights++ - black) / range : 0.5;
      unsigned value = v <= 0 ? 0 : v >= 1 ? 65535 : (unsigned)(v * 65535 + 0.5);
      *to++ = (uint8_t)(value >> 8);
      *to++ = (uint8_t)value;
    }
  }
  out = png(raw, s->width, s->height, 16, 0, length);
  free(raw);
  return out;
}


uint8_t *luart_surface_normal_map (const luart_surface *s, const float *heights,
                                   double strength, int flip_green, size_t *length) {
  int x, y, w = s->width, h = s->height;
  uint8_t *raw = (uint8_t *)malloc((size_t)h * (3 * (size_t)w + 1)), *to = raw, *out;
  if (raw == NULL) return NULL;
  for (y = 0; y < h; y++) {
    int above = y > 0 ? y - 1 : y, below = y + 1 < h ? y + 1 : y;
    to++;
    for (x = 0; x < w; x++) {
      int left = x > 0 ? x - 1 : x, right = x + 1 < w ? x + 1 : x, i;
      const float *row = heights + (size_t)y * w;
      double n[3], size;
      n[0] = -strength * (row[right] - row[left]) / ((right - left) * s->pitch);
      n[1] = strength * (heights[(size_t)below * w + x] - heights[(size_t)above * w + x]) /
             ((below - above) * s->pitch);
      if (flip_green) n[1] = -n[1];
      n[2] = 1;
      size = sqrt(n[0] * n[0] + n[1] * n[1] + 1);
      for (i = 0; i < 3; i++) *to++ = (uint8_t)((n[i] / size + 1) / 2 * 255 + 0.5);
    }
  }
  out = png(raw, w, h, 8, 2, length);
  free(raw);
  return out;
}

/* }====================================================== */
