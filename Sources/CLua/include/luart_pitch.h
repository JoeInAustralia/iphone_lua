/*
** luart_pitch.h
** Finds the pitch of a sound, for the 'sound' library. It is in C, not Swift, as it
** takes millions of steps a second: that is quick even in a debug build.
** Nothing here needs a Lua state, and all of it may be called from any thread.
*/

#ifndef luart_pitch_h
#define luart_pitch_h

#include <stddef.h>

/* How many samples luart_pitch needs to find pitches from 'low' hertz. */
size_t luart_pitch_length (double rate, double low);

/*
** The pitch in hertz of the last luart_pitch_length(rate, low) of 'count'
** samples, if it is from 'low' to 'high'; 0 when they have none, or are too
** few. 'clarity', from 0 to 1, is how regular the sound is: near 1 for a
** single note. 'high' can be at most an eighth of the rate.
*/
double luart_pitch (const float *samples, size_t count, double rate,
                    double low, double high, double *clarity);

/*
** How much of the sound, from 0 to 1, is a pure tone of this pitch: nearly
** all of a whistle, and much less of a voice or an instrument, which have
** overtones.
*/
double luart_pitch_purity (const float *samples, size_t count, double rate,
                           double pitch);

/*
** Leaves only what is between 'low' and 'high' hertz, and some of what is
** just outside. 'state' has 8 numbers, zero at the start, and is kept for the
** samples that follow. 'out' may be 'in'.
*/
void luart_band_pass (double *state, const float *in, float *out, size_t count,
                      double rate, double low, double high);

#endif
