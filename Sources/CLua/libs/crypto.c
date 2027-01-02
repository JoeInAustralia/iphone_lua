/*
** crypto.c
** The 'crypto' library: hashes (MD5, SHA-1, SHA-256, SHA-512), HMAC,
** CRC-32, Base64 and hexadecimal encodings, random bytes and UUIDs.
**
** The hash functions are written from their specifications (RFC 1321,
** FIPS 180-4) so that the library needs nothing from the platform.
*/

#if defined(__linux__)
#define _GNU_SOURCE
#endif

#include "luart_libs.h"

#include <stdint.h>
#include <string.h>

#if defined(__APPLE__)
#include <stdlib.h>   /* arc4random_buf */
#else
#include <errno.h>
#include <sys/random.h>
#endif


/*
** {======================================================
** Hash functions
** =======================================================
*/

typedef struct hash_ctx {
  union {
    uint32_t h32[8];
    uint64_t h64[8];
  } h;
  unsigned char block[128];
  size_t used;          /* bytes in 'block' */
  uint64_t total;       /* bytes hashed so far */
} hash_ctx;


typedef struct hash_algo {
  const char *name;
  size_t block_size;
  size_t digest_size;
  void (*init)(hash_ctx *);
  void (*compress)(hash_ctx *, const unsigned char *);
  void (*finish)(hash_ctx *, unsigned char *);
} hash_algo;


#define ROL32(x, n) (((x) << (n)) | ((x) >> (32 - (n))))
#define ROR32(x, n) (((x) >> (n)) | ((x) << (32 - (n))))
#define ROR64(x, n) (((x) >> (n)) | ((x) << (64 - (n))))


static uint32_t load32_le (const unsigned char *p) {
  return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) |
         ((uint32_t)p[3] << 24);
}

static uint32_t load32_be (const unsigned char *p) {
  return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) |
         ((uint32_t)p[2] << 8) | (uint32_t)p[3];
}

static uint64_t load64_be (const unsigned char *p) {
  return ((uint64_t)load32_be(p) << 32) | load32_be(p + 4);
}

static void store32_le (unsigned char *p, uint32_t v) {
  p[0] = (unsigned char)v; p[1] = (unsigned char)(v >> 8);
  p[2] = (unsigned char)(v >> 16); p[3] = (unsigned char)(v >> 24);
}

static void store32_be (unsigned char *p, uint32_t v) {
  p[0] = (unsigned char)(v >> 24); p[1] = (unsigned char)(v >> 16);
  p[2] = (unsigned char)(v >> 8); p[3] = (unsigned char)v;
}

static void store64_be (unsigned char *p, uint64_t v) {
  store32_be(p, (uint32_t)(v >> 32));
  store32_be(p + 4, (uint32_t)v);
}


static void hash_update (const hash_algo *a, hash_ctx *c,
                         const unsigned char *data, size_t len) {
  c->total += len;
  while (len > 0) {
    size_t n = a->block_size - c->used;
    if (n > len) n = len;
    memcpy(c->block + c->used, data, n);
    c->used += n;
    data += n;
    len -= n;
    if (c->used == a->block_size) {
      a->compress(c, c->block);
      c->used = 0;
    }
  }
}


/*
** Pads the message: 0x80, zeros, then the length in bits in 'lenbytes'
** bytes (big or little endian).
*/
static void hash_pad (const hash_algo *a, hash_ctx *c, size_t lenbytes,
                      int little) {
  uint64_t bits = c->total * 8;
  size_t i;
  c->block[c->used++] = 0x80;
  if (c->used > a->block_size - lenbytes) {
    memset(c->block + c->used, 0, a->block_size - c->used);
    a->compress(c, c->block);
    c->used = 0;
  }
  memset(c->block + c->used, 0, a->block_size - c->used);
  for (i = 0; i < 8; i++) {
    unsigned char byte = (unsigned char)(bits >> (8 * i));
    if (little) c->block[a->block_size - lenbytes + i] = byte;
    else c->block[a->block_size - 1 - i] = byte;
  }
  a->compress(c, c->block);
}


/* MD5 (RFC 1321) */

static void md5_init (hash_ctx *c) {
  c->h.h32[0] = 0x67452301; c->h.h32[1] = 0xefcdab89;
  c->h.h32[2] = 0x98badcfe; c->h.h32[3] = 0x10325476;
}

static void md5_compress (hash_ctx *c, const unsigned char *p) {
  static const uint32_t K[64] = {
    0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a,
    0xa8304613, 0xfd469501, 0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
    0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821, 0xf61e2562, 0xc040b340,
    0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
    0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8,
    0x676f02d9, 0x8d2a4c8a, 0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
    0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70, 0x289b7ec6, 0xeaa127fa,
    0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
    0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92,
    0xffeff47d, 0x85845dd1, 0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
    0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
  };
  static const int S[64] = {
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
  };
  uint32_t M[16], a, b, cc, d;
  int i;
  for (i = 0; i < 16; i++) M[i] = load32_le(p + 4 * i);
  a = c->h.h32[0]; b = c->h.h32[1]; cc = c->h.h32[2]; d = c->h.h32[3];
  for (i = 0; i < 64; i++) {
    uint32_t f, t;
    int g;
    if (i < 16) { f = (b & cc) | (~b & d); g = i; }
    else if (i < 32) { f = (d & b) | (~d & cc); g = (5 * i + 1) % 16; }
    else if (i < 48) { f = b ^ cc ^ d; g = (3 * i + 5) % 16; }
    else { f = cc ^ (b | ~d); g = (7 * i) % 16; }
    t = d;
    d = cc;
    cc = b;
    b = b + ROL32(a + f + K[i] + M[g], S[i]);
    a = t;
  }
  c->h.h32[0] += a; c->h.h32[1] += b; c->h.h32[2] += cc; c->h.h32[3] += d;
}

static const hash_algo md5_algo;

static void md5_finish (hash_ctx *c, unsigned char *out) {
  int i;
  hash_pad(&md5_algo, c, 8, 1);
  for (i = 0; i < 4; i++) store32_le(out + 4 * i, c->h.h32[i]);
}

static const hash_algo md5_algo = {
  "md5", 64, 16, md5_init, md5_compress, md5_finish
};


/* SHA-1 (FIPS 180-4) */

static void sha1_init (hash_ctx *c) {
  c->h.h32[0] = 0x67452301; c->h.h32[1] = 0xEFCDAB89;
  c->h.h32[2] = 0x98BADCFE; c->h.h32[3] = 0x10325476;
  c->h.h32[4] = 0xC3D2E1F0;
}

static void sha1_compress (hash_ctx *c, const unsigned char *p) {
  uint32_t W[80], a, b, cc, d, e;
  int i;
  for (i = 0; i < 16; i++) W[i] = load32_be(p + 4 * i);
  for (i = 16; i < 80; i++)
    W[i] = ROL32(W[i - 3] ^ W[i - 8] ^ W[i - 14] ^ W[i - 16], 1);
  a = c->h.h32[0]; b = c->h.h32[1]; cc = c->h.h32[2];
  d = c->h.h32[3]; e = c->h.h32[4];
  for (i = 0; i < 80; i++) {
    uint32_t f, k, t;
    if (i < 20) { f = (b & cc) | (~b & d); k = 0x5A827999; }
    else if (i < 40) { f = b ^ cc ^ d; k = 0x6ED9EBA1; }
    else if (i < 60) { f = (b & cc) | (b & d) | (cc & d); k = 0x8F1BBCDC; }
    else { f = b ^ cc ^ d; k = 0xCA62C1D6; }
    t = ROL32(a, 5) + f + e + k + W[i];
    e = d; d = cc; cc = ROL32(b, 30); b = a; a = t;
  }
  c->h.h32[0] += a; c->h.h32[1] += b; c->h.h32[2] += cc;
  c->h.h32[3] += d; c->h.h32[4] += e;
}

static const hash_algo sha1_algo;

static void sha1_finish (hash_ctx *c, unsigned char *out) {
  int i;
  hash_pad(&sha1_algo, c, 8, 0);
  for (i = 0; i < 5; i++) store32_be(out + 4 * i, c->h.h32[i]);
}

static const hash_algo sha1_algo = {
  "sha1", 64, 20, sha1_init, sha1_compress, sha1_finish
};


/* SHA-256 (FIPS 180-4) */

static void sha256_init (hash_ctx *c) {
  static const uint32_t H[8] = {
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
  };
  memcpy(c->h.h32, H, sizeof(H));
}

static void sha256_compress (hash_ctx *c, const unsigned char *p) {
  static const uint32_t K[64] = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
  };
  uint32_t W[64], s[8];
  int i;
  for (i = 0; i < 16; i++) W[i] = load32_be(p + 4 * i);
  for (i = 16; i < 64; i++) {
    uint32_t s0 = ROR32(W[i-15], 7) ^ ROR32(W[i-15], 18) ^ (W[i-15] >> 3);
    uint32_t s1 = ROR32(W[i-2], 17) ^ ROR32(W[i-2], 19) ^ (W[i-2] >> 10);
    W[i] = W[i-16] + s0 + W[i-7] + s1;
  }
  memcpy(s, c->h.h32, sizeof(s));
  for (i = 0; i < 64; i++) {
    uint32_t S1 = ROR32(s[4], 6) ^ ROR32(s[4], 11) ^ ROR32(s[4], 25);
    uint32_t ch = (s[4] & s[5]) ^ (~s[4] & s[6]);
    uint32_t t1 = s[7] + S1 + ch + K[i] + W[i];
    uint32_t S0 = ROR32(s[0], 2) ^ ROR32(s[0], 13) ^ ROR32(s[0], 22);
    uint32_t maj = (s[0] & s[1]) ^ (s[0] & s[2]) ^ (s[1] & s[2]);
    uint32_t t2 = S0 + maj;
    s[7] = s[6]; s[6] = s[5]; s[5] = s[4]; s[4] = s[3] + t1;
    s[3] = s[2]; s[2] = s[1]; s[1] = s[0]; s[0] = t1 + t2;
  }
  for (i = 0; i < 8; i++) c->h.h32[i] += s[i];
}

static const hash_algo sha256_algo;

static void sha256_finish (hash_ctx *c, unsigned char *out) {
  int i;
  hash_pad(&sha256_algo, c, 8, 0);
  for (i = 0; i < 8; i++) store32_be(out + 4 * i, c->h.h32[i]);
}

static const hash_algo sha256_algo = {
  "sha256", 64, 32, sha256_init, sha256_compress, sha256_finish
};


/* SHA-512 (FIPS 180-4) */

static void sha512_init (hash_ctx *c) {
  static const uint64_t H[8] = {
    0x6a09e667f3bcc908ULL, 0xbb67ae8584caa73bULL, 0x3c6ef372fe94f82bULL,
    0xa54ff53a5f1d36f1ULL, 0x510e527fade682d1ULL, 0x9b05688c2b3e6c1fULL,
    0x1f83d9abfb41bd6bULL, 0x5be0cd19137e2179ULL
  };
  memcpy(c->h.h64, H, sizeof(H));
}

static void sha512_compress (hash_ctx *c, const unsigned char *p) {
  static const uint64_t K[80] = {
    0x428a2f98d728ae22ULL, 0x7137449123ef65cdULL, 0xb5c0fbcfec4d3b2fULL,
    0xe9b5dba58189dbbcULL, 0x3956c25bf348b538ULL, 0x59f111f1b605d019ULL,
    0x923f82a4af194f9bULL, 0xab1c5ed5da6d8118ULL, 0xd807aa98a3030242ULL,
    0x12835b0145706fbeULL, 0x243185be4ee4b28cULL, 0x550c7dc3d5ffb4e2ULL,
    0x72be5d74f27b896fULL, 0x80deb1fe3b1696b1ULL, 0x9bdc06a725c71235ULL,
    0xc19bf174cf692694ULL, 0xe49b69c19ef14ad2ULL, 0xefbe4786384f25e3ULL,
    0x0fc19dc68b8cd5b5ULL, 0x240ca1cc77ac9c65ULL, 0x2de92c6f592b0275ULL,
    0x4a7484aa6ea6e483ULL, 0x5cb0a9dcbd41fbd4ULL, 0x76f988da831153b5ULL,
    0x983e5152ee66dfabULL, 0xa831c66d2db43210ULL, 0xb00327c898fb213fULL,
    0xbf597fc7beef0ee4ULL, 0xc6e00bf33da88fc2ULL, 0xd5a79147930aa725ULL,
    0x06ca6351e003826fULL, 0x142929670a0e6e70ULL, 0x27b70a8546d22ffcULL,
    0x2e1b21385c26c926ULL, 0x4d2c6dfc5ac42aedULL, 0x53380d139d95b3dfULL,
    0x650a73548baf63deULL, 0x766a0abb3c77b2a8ULL, 0x81c2c92e47edaee6ULL,
    0x92722c851482353bULL, 0xa2bfe8a14cf10364ULL, 0xa81a664bbc423001ULL,
    0xc24b8b70d0f89791ULL, 0xc76c51a30654be30ULL, 0xd192e819d6ef5218ULL,
    0xd69906245565a910ULL, 0xf40e35855771202aULL, 0x106aa07032bbd1b8ULL,
    0x19a4c116b8d2d0c8ULL, 0x1e376c085141ab53ULL, 0x2748774cdf8eeb99ULL,
    0x34b0bcb5e19b48a8ULL, 0x391c0cb3c5c95a63ULL, 0x4ed8aa4ae3418acbULL,
    0x5b9cca4f7763e373ULL, 0x682e6ff3d6b2b8a3ULL, 0x748f82ee5defb2fcULL,
    0x78a5636f43172f60ULL, 0x84c87814a1f0ab72ULL, 0x8cc702081a6439ecULL,
    0x90befffa23631e28ULL, 0xa4506cebde82bde9ULL, 0xbef9a3f7b2c67915ULL,
    0xc67178f2e372532bULL, 0xca273eceea26619cULL, 0xd186b8c721c0c207ULL,
    0xeada7dd6cde0eb1eULL, 0xf57d4f7fee6ed178ULL, 0x06f067aa72176fbaULL,
    0x0a637dc5a2c898a6ULL, 0x113f9804bef90daeULL, 0x1b710b35131c471bULL,
    0x28db77f523047d84ULL, 0x32caab7b40c72493ULL, 0x3c9ebe0a15c9bebcULL,
    0x431d67c49c100d4cULL, 0x4cc5d4becb3e42b6ULL, 0x597f299cfc657e2aULL,
    0x5fcb6fab3ad6faecULL, 0x6c44198c4a475817ULL
  };
  uint64_t W[80], s[8];
  int i;
  for (i = 0; i < 16; i++) W[i] = load64_be(p + 8 * i);
  for (i = 16; i < 80; i++) {
    uint64_t s0 = ROR64(W[i-15], 1) ^ ROR64(W[i-15], 8) ^ (W[i-15] >> 7);
    uint64_t s1 = ROR64(W[i-2], 19) ^ ROR64(W[i-2], 61) ^ (W[i-2] >> 6);
    W[i] = W[i-16] + s0 + W[i-7] + s1;
  }
  memcpy(s, c->h.h64, sizeof(s));
  for (i = 0; i < 80; i++) {
    uint64_t S1 = ROR64(s[4], 14) ^ ROR64(s[4], 18) ^ ROR64(s[4], 41);
    uint64_t ch = (s[4] & s[5]) ^ (~s[4] & s[6]);
    uint64_t t1 = s[7] + S1 + ch + K[i] + W[i];
    uint64_t S0 = ROR64(s[0], 28) ^ ROR64(s[0], 34) ^ ROR64(s[0], 39);
    uint64_t maj = (s[0] & s[1]) ^ (s[0] & s[2]) ^ (s[1] & s[2]);
    uint64_t t2 = S0 + maj;
    s[7] = s[6]; s[6] = s[5]; s[5] = s[4]; s[4] = s[3] + t1;
    s[3] = s[2]; s[2] = s[1]; s[1] = s[0]; s[0] = t1 + t2;
  }
  for (i = 0; i < 8; i++) c->h.h64[i] += s[i];
}

static const hash_algo sha512_algo;

static void sha512_finish (hash_ctx *c, unsigned char *out) {
  int i;
  /* 128-bit length: the upper 8 bytes stay zero */
  hash_pad(&sha512_algo, c, 16, 0);
  for (i = 0; i < 8; i++) store64_be(out + 8 * i, c->h.h64[i]);
}

static const hash_algo sha512_algo = {
  "sha512", 128, 64, sha512_init, sha512_compress, sha512_finish
};


static const hash_algo *const algorithms[] = {
  &md5_algo, &sha1_algo, &sha256_algo, &sha512_algo, NULL
};


static void digest (const hash_algo *a, const unsigned char *data, size_t len,
                    unsigned char *out) {
  hash_ctx c;
  memset(&c, 0, sizeof(c));
  a->init(&c);
  hash_update(a, &c, data, len);
  a->finish(&c, out);
}


static void hmac (const hash_algo *a, const unsigned char *key, size_t keylen,
                  const unsigned char *data, size_t len, unsigned char *out) {
  unsigned char k[128], pad[128], inner[64];
  hash_ctx c;
  size_t i;
  memset(k, 0, sizeof(k));
  if (keylen > a->block_size) digest(a, key, keylen, k);
  else memcpy(k, key, keylen);
  for (i = 0; i < a->block_size; i++) pad[i] = k[i] ^ 0x36;
  memset(&c, 0, sizeof(c));
  a->init(&c);
  hash_update(a, &c, pad, a->block_size);
  hash_update(a, &c, data, len);
  a->finish(&c, inner);
  for (i = 0; i < a->block_size; i++) pad[i] = k[i] ^ 0x5c;
  memset(&c, 0, sizeof(c));
  a->init(&c);
  hash_update(a, &c, pad, a->block_size);
  hash_update(a, &c, inner, a->digest_size);
  a->finish(&c, out);
}

/* }====================================================== */


static void push_hex (lua_State *L, const unsigned char *data, size_t len) {
  static const char digits[] = "0123456789abcdef";
  luaL_Buffer b;
  char *out = luaL_buffinitsize(L, &b, len * 2);
  size_t i;
  for (i = 0; i < len; i++) {
    out[2 * i] = digits[data[i] >> 4];
    out[2 * i + 1] = digits[data[i] & 15];
  }
  luaL_pushresultsize(&b, len * 2);
}


static void push_digest (lua_State *L, const unsigned char *out, size_t len,
                         int binary) {
  if (binary) lua_pushlstring(L, (const char *)out, len);
  else push_hex(L, out, len);
}


static int hash_with (lua_State *L, const hash_algo *a) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  unsigned char out[64];
  digest(a, (const unsigned char *)s, len, out);
  push_digest(L, out, a->digest_size, lua_toboolean(L, 2));
  return 1;
}

static int crypto_md5 (lua_State *L) { return hash_with(L, &md5_algo); }
void luart_sha1 (const void *data, size_t length, unsigned char *out) {
  digest(&sha1_algo, (const unsigned char *)data, length, out);
}


void luart_sha256 (const void *data, size_t length, unsigned char *out) {
  digest(&sha256_algo, (const unsigned char *)data, length, out);
}


static int crypto_sha1 (lua_State *L) { return hash_with(L, &sha1_algo); }
static int crypto_sha256 (lua_State *L) { return hash_with(L, &sha256_algo); }
static int crypto_sha512 (lua_State *L) { return hash_with(L, &sha512_algo); }


static int crypto_hmac (lua_State *L) {
  const char *name = luaL_checkstring(L, 1);
  size_t keylen, len;
  const char *key = luaL_checklstring(L, 2, &keylen);
  const char *data = luaL_checklstring(L, 3, &len);
  unsigned char out[64];
  int i;
  for (i = 0; algorithms[i] != NULL; i++) {
    if (strcmp(algorithms[i]->name, name) == 0) {
      hmac(algorithms[i], (const unsigned char *)key, keylen,
           (const unsigned char *)data, len, out);
      push_digest(L, out, algorithms[i]->digest_size, lua_toboolean(L, 4));
      return 1;
    }
  }
  return luaL_argerror(L, 1, lua_pushfstring(L,
      "unknown algorithm '%s' (use md5, sha1, sha256 or sha512)", name));
}


static int crypto_crc32 (lua_State *L) {
  size_t len, i;
  const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &len);
  uint32_t crc = 0xFFFFFFFFu;
  for (i = 0; i < len; i++) {
    int k;
    crc ^= s[i];
    for (k = 0; k < 8; k++) crc = (crc >> 1) ^ (0xEDB88320u & (0u - (crc & 1)));
  }
  lua_pushinteger(L, (lua_Integer)(crc ^ 0xFFFFFFFFu));
  return 1;
}


/*
** {======================================================
** Encodings
** =======================================================
*/

static int crypto_base64_encode (lua_State *L) {
  static const char std[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  static const char url[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
  size_t len, i, o = 0;
  const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &len);
  int urlsafe = lua_toboolean(L, 2);
  const char *alphabet = urlsafe ? url : std;
  luaL_Buffer b;
  char *out;
  if (len > ((size_t)-1) / 4 * 3 - 3) return luaL_error(L, "data too large");
  out = luaL_buffinitsize(L, &b, (len + 2) / 3 * 4);
  for (i = 0; i + 2 < len; i += 3) {
    uint32_t v = ((uint32_t)s[i] << 16) | ((uint32_t)s[i+1] << 8) | s[i+2];
    out[o++] = alphabet[v >> 18];
    out[o++] = alphabet[(v >> 12) & 63];
    out[o++] = alphabet[(v >> 6) & 63];
    out[o++] = alphabet[v & 63];
  }
  if (i < len) {
    uint32_t v = (uint32_t)s[i] << 16;
    if (i + 1 < len) v |= (uint32_t)s[i+1] << 8;
    out[o++] = alphabet[v >> 18];
    out[o++] = alphabet[(v >> 12) & 63];
    if (i + 1 < len) out[o++] = alphabet[(v >> 6) & 63];
    else if (!urlsafe) out[o++] = '=';
    if (!urlsafe) out[o++] = '=';
  }
  luaL_pushresultsize(&b, o);
  return 1;
}


static int base64_value (unsigned char c) {
  if (c >= 'A' && c <= 'Z') return c - 'A';
  if (c >= 'a' && c <= 'z') return c - 'a' + 26;
  if (c >= '0' && c <= '9') return c - '0' + 52;
  if (c == '+' || c == '-') return 62;
  if (c == '/' || c == '_') return 63;
  return -1;
}


static int crypto_base64_decode (lua_State *L) {
  size_t len, i, o = 0;
  const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &len);
  luaL_Buffer b;
  char *out = luaL_buffinitsize(L, &b, len / 4 * 3 + 3);
  uint32_t acc = 0;
  int bits = 0, padding = 0;
  for (i = 0; i < len; i++) {
    unsigned char c = s[i];
    int v;
    if (c == ' ' || c == '\n' || c == '\r' || c == '\t') continue;
    if (c == '=') { padding++; continue; }
    v = base64_value(c);
    if (v < 0 || padding > 0) {
      luaL_pushresultsize(&b, 0);
      lua_pushfstring(L, "invalid Base64 at position %d", (int)i + 1);
      return luart_fail(L, LUART_INVALID_DATA);
    }
    acc = (acc << 6) | (uint32_t)v;
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      out[o++] = (char)((acc >> bits) & 0xFF);
    }
  }
  if (bits >= 6 || padding > 2) {
    luaL_pushresultsize(&b, 0);
    lua_pushliteral(L, "invalid Base64 length");
    return luart_fail(L, LUART_INVALID_DATA);
  }
  luaL_pushresultsize(&b, o);
  return 1;
}


static int crypto_hex_encode (lua_State *L) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  push_hex(L, (const unsigned char *)s, len);
  return 1;
}


static int hex_value (unsigned char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}


static int crypto_hex_decode (lua_State *L) {
  size_t len, i, o = 0;
  const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &len);
  luaL_Buffer b;
  char *out = luaL_buffinitsize(L, &b, len / 2 + 1);
  int high = -1;
  for (i = 0; i < len; i++) {
    int v;
    if (s[i] == ' ' || s[i] == '\n' || s[i] == '\r' || s[i] == '\t' || s[i] == ':')
      continue;
    v = hex_value(s[i]);
    if (v < 0) {
      luaL_pushresultsize(&b, 0);
      lua_pushfstring(L, "invalid hexadecimal digit at position %d", (int)i + 1);
      return luart_fail(L, LUART_INVALID_DATA);
    }
    if (high < 0) high = v;
    else {
      out[o++] = (char)((high << 4) | v);
      high = -1;
    }
  }
  if (high >= 0) {
    luaL_pushresultsize(&b, 0);
    lua_pushliteral(L, "odd number of hexadecimal digits");
    return luart_fail(L, LUART_INVALID_DATA);
  }
  luaL_pushresultsize(&b, o);
  return 1;
}

/* }====================================================== */


/*
** {======================================================
** Randomness
** =======================================================
*/

static int fill_random (unsigned char *out, size_t len) {
#if defined(__APPLE__)
  arc4random_buf(out, len);
  return 1;
#else
  while (len > 0) {
    ssize_t n = getrandom(out, len, 0);
    if (n < 0) {
      if (errno == EINTR) continue;
      return 0;
    }
    out += n;
    len -= (size_t)n;
  }
  return 1;
#endif
}


static int crypto_random_bytes (lua_State *L) {
  lua_Integer n = luaL_checkinteger(L, 1);
  luaL_Buffer b;
  char *out;
  luaL_argcheck(L, n >= 0 && n <= 1024 * 1024, 1, "must be 0 to 1048576");
  out = luaL_buffinitsize(L, &b, (size_t)n);
  if (!fill_random((unsigned char *)out, (size_t)n))
    return luaL_error(L, "no random numbers available");
  luaL_pushresultsize(&b, (size_t)n);
  return 1;
}


static int crypto_uuid (lua_State *L) {
  unsigned char u[16];
  char text[37];
  static const char digits[] = "0123456789abcdef";
  int i, o = 0;
  if (!fill_random(u, sizeof(u)))
    return luaL_error(L, "no random numbers available");
  u[6] = (unsigned char)((u[6] & 0x0F) | 0x40);  /* version 4 */
  u[8] = (unsigned char)((u[8] & 0x3F) | 0x80);  /* RFC 4122 variant */
  for (i = 0; i < 16; i++) {
    if (i == 4 || i == 6 || i == 8 || i == 10) text[o++] = '-';
    text[o++] = digits[u[i] >> 4];
    text[o++] = digits[u[i] & 15];
  }
  lua_pushlstring(L, text, (size_t)o);
  return 1;
}

/* }====================================================== */


int luart_open_crypto (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"md5", crypto_md5},
    {"sha1", crypto_sha1},
    {"sha256", crypto_sha256},
    {"sha512", crypto_sha512},
    {"hmac", crypto_hmac},
    {"crc32", crypto_crc32},
    {"base64_encode", crypto_base64_encode},
    {"base64_decode", crypto_base64_decode},
    {"hex_encode", crypto_hex_encode},
    {"hex_decode", crypto_hex_decode},
    {"random_bytes", crypto_random_bytes},
    {"uuid", crypto_uuid},
    {NULL, NULL}
  };
  luaL_newlib(L, funcs);
  return 1;
}
