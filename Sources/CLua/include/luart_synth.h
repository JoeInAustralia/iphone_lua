/*
** luart_synth.h
** Computed instruments for the 'music' library: makes the samples of single notes
** and drum strokes, mixes them and writes them as a WAV file. It is in C, not
** Swift, as a song takes millions of samples: that is quick even in a debug
** build. Nothing here needs a Lua state, and all of it may be called from any
** thread.
*/

#ifndef luart_synth_h
#define luart_synth_h

#include <stddef.h>
#include <stdint.h>

typedef enum luart_instrument {
  LUART_PIANO, LUART_GUITAR, LUART_BASS, LUART_ORGAN, LUART_STRINGS,
  LUART_FLUTE, LUART_BRASS, LUART_BELLS, LUART_MUSIC_BOX, LUART_MARIMBA,
  LUART_SYNTH
} luart_instrument;

typedef enum luart_drum {
  LUART_KICK, LUART_SNARE, LUART_HAT, LUART_OPEN_HAT, LUART_CLAP,
  LUART_HIGH_TOM, LUART_TOM, LUART_LOW_TOM, LUART_CRASH, LUART_RIDE,
  LUART_COWBELL, LUART_RIM, LUART_SHAKER
} luart_drum;

/* How long a note goes on sounding after its end, in seconds. */
double luart_synth_tail (luart_instrument instrument);

/* How long a drum stroke sounds, in seconds. */
double luart_synth_drum_length (luart_drum drum);

/*
** Fill 'out' with 'count' samples of a note that ends after 'seconds', or
** of a drum stroke. The same arguments always give the same samples. They
** are scaled so that all instruments seem about equally loud, within -1..1.
** Return 0 when there is no memory.
*/
int luart_synth_note (luart_instrument instrument, double frequency,
                      double seconds, double rate, float *out, size_t count);
int luart_synth_drum (luart_drum drum, double rate, float *out, size_t count);

/* Adds the samples of a note, times 'gain', to 'mix'. */
void luart_synth_add (float *mix, const float *note, size_t count, float gain);

/* The largest absolute value. */
float luart_synth_peak (const float *samples, size_t count);

/*
** Writes a stereo WAV file (16 bits) of the samples times 'gain' to 'out',
** which has room for luart_synth_wav_size(count) bytes.
*/
size_t luart_synth_wav_size (size_t count);
void luart_synth_wav (const float *left, const float *right, size_t count,
                      unsigned rate, float gain, uint8_t *out);

#endif
