/*
** luart_zip.h
** The compression of zip archives, by the system's zlib. ZipArchive.swift
** reads and writes the archives themselves.
*/

#ifndef luart_zip_h
#define luart_zip_h

#include <stddef.h>
#include <stdint.h>

typedef struct luart_deflate luart_deflate;

/* Starts to compress, or to decompress, one file. NULL when out of memory. */
luart_deflate *luart_deflate_new(int compress);
void luart_deflate_free(luart_deflate *stream);

/*
** Takes up to '*in_length' bytes and makes up to '*out_length'; both then say
** how many it took and made. 'finish' tells the compressor that there are no
** more. Returns 1 at the end of the data, 0 to go on, and -1 for data that is
** not valid.
*/
int luart_deflate_run(luart_deflate *stream, const uint8_t *in, size_t *in_length,
                      uint8_t *out, size_t *out_length, int finish);

/* Checksum of the bytes so far (0 at first) and these. */
uint32_t luart_crc32(uint32_t crc, const uint8_t *bytes, size_t length);

#endif
