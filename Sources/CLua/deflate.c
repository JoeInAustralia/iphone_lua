/*
** deflate.c
** Compression for zip archives (see luart_zip.h).
*/

#include <limits.h>
#include <stdlib.h>
#include <zlib.h>

#include "luart_zip.h"


struct luart_deflate {
  z_stream z;
  int compress;
};


luart_deflate *luart_deflate_new (int compress) {
  luart_deflate *s = (luart_deflate *)calloc(1, sizeof(*s));
  int status;
  if (s == NULL) return NULL;
  s->compress = compress;
  /* negative: without zlib's own header, as in zip archives */
  status = compress ? deflateInit2(&s->z, Z_DEFAULT_COMPRESSION, Z_DEFLATED,
                                   -MAX_WBITS, 8, Z_DEFAULT_STRATEGY)
                    : inflateInit2(&s->z, -MAX_WBITS);
  if (status != Z_OK) {
    free(s);
    return NULL;
  }
  return s;
}


void luart_deflate_free (luart_deflate *s) {
  if (s == NULL) return;
  if (s->compress) deflateEnd(&s->z);
  else inflateEnd(&s->z);
  free(s);
}


int luart_deflate_run (luart_deflate *s, const uint8_t *in, size_t *in_length,
                       uint8_t *out, size_t *out_length, int finish) {
  uInt given = *in_length > UINT_MAX ? UINT_MAX : (uInt)*in_length;
  uInt room = *out_length > UINT_MAX ? UINT_MAX : (uInt)*out_length;
  int status;
  s->z.next_in = (Bytef *)(uintptr_t)in;
  s->z.avail_in = given;
  s->z.next_out = out;
  s->z.avail_out = room;
  status = s->compress ? deflate(&s->z, finish ? Z_FINISH : Z_NO_FLUSH)
                       : inflate(&s->z, Z_NO_FLUSH);
  *in_length = given - s->z.avail_in;
  *out_length = room - s->z.avail_out;
  if (status == Z_STREAM_END) return 1;
  /* Z_BUF_ERROR: nothing could be done this time */
  return status == Z_OK || status == Z_BUF_ERROR ? 0 : -1;
}


uint32_t luart_crc32 (uint32_t crc, const uint8_t *bytes, size_t length) {
  while (length > 0) {
    uInt n = length > UINT_MAX ? UINT_MAX : (uInt)length;
    crc = (uint32_t)crc32(crc, bytes, n);
    bytes += n;
    length -= n;
  }
  return crc;
}
