/*
** luart_sampler.h
** Plays notes from recordings, for the 'music' library: from SoundFont files,
** which the app has for its own instruments, and from a script's own sounds.
** Also the sound of the room that the music is in. Like luart_synth.h, this
** needs no Lua state and may be called from any thread.
*/

#ifndef luart_sampler_h
#define luart_sampler_h

#include <stddef.h>
#include <stdint.h>

/* A recording, and how its volume changes while a note lasts. */
typedef struct luart_zone {
  uint32_t count;        /* samples, 16 bits each, low byte first */
  uint32_t loop_start;   /* what goes round while the note lasts; */
  uint32_t loop_end;     /* 0 for a recording that is played once */
  int loops_after;       /* goes round after the end of the note too */
  double gain;
  double delay;          /* seconds, as are the next ones */
  double attack;
  double hold;
  double decay;          /* to become 100 decibels softer */
  double sustain;        /* decibels below the loudest */
  double release;        /* to become 100 decibels softer after the note */
  double cutoff;         /* hertz; 0 leaves the high tones in */
  double resonance;      /* decibels */
  double vibrato;        /* cents */
  double vibrato_delay;  /* seconds */
  double vibrato_speed;  /* hertz */
} luart_zone;

/*
** How many samples a note makes that ends after 'seconds'. 'step' is how far
** it goes in the recording for each of them.
*/
size_t luart_sampler_length (const luart_zone *zone, double step,
                             double seconds, double rate);

/* Fills 'out' with the note. 'data' has 2 * zone->count bytes. */
void luart_sampler_note (const luart_zone *zone, const uint8_t *data,
                         double step, double seconds, double rate,
                         float *out, size_t count);

/*
** Turns 'frames' frames of a WAV file with 'channels' channels of 'bytes'
** bytes (1 to 4, or 4 and 8 for decimal numbers) into the samples that the
** functions above want, as loud as 'peak' allows.
*/
void luart_sampler_convert (const uint8_t *data, size_t frames, int channels,
                            int bytes, int decimal, float peak, uint8_t *out);

/*
** Where the first (or, with 'last', after which the last) sample is that is
** louder than a part of the loudest: a recording starts before the sound.
*/
size_t luart_sampler_edge (const uint8_t *data, size_t count, double part,
                           int last);

/*
** Adds the echo of a small room to a stereo sound. 'amount' is 0 for none, and
** 1 for as much echo as sound.
** Returns 0 when there is no memory.
*/
int luart_sampler_room (float *left, float *right, size_t count, double rate,
                        float amount);

/* How long the echo lasts, in seconds. */
double luart_sampler_room_tail (void);

#endif
