/* SPDX-License-Identifier: MIT
 * lzpack.c - the packer of lz.py: pages of 16 KB from the standard input, each one packed as four
 * blocks of 4 KB (the buffer abertura.asm unpacks to). The parse is the shortest one there is for
 * the format. Token: O LLL MMMM, [LLL = 7: a byte more], literals, offset (a byte, or two if O;
 * negative), [MMMM = 15: a byte more]. A block ends at a token's literals.
 * Output, a page: its size in two bytes, low first, then the data; size 0: it cannot be packed. */
#include <stdio.h>
#include <string.h>
#define N 4096
#define TOKEN 10                        /* bits a token is worth in time, for the parse */
#define MAXLIT 262
#define MAXLEN 128
static unsigned char in[4 * N], out[8 * N];
static int ml[N][2], mo[N][2], mlen[N + 1], moff[N + 1], lit[N + 1];
static long m[N + 1], b[N + 1];

static unsigned char *block(const unsigned char *p, unsigned char *o)
{
	for (int i = 0; i < N; i++) {
		ml[i][0] = ml[i][1] = 0;
		for (int j = i - 1; j >= 0; j--) {
			int k = i - j > 256, l = 0;
			if (p[j] != p[i] || (ml[i][k] && p[j + ml[i][k]] != p[i + ml[i][k]])) continue;
			while (i + l < N && l < MAXLEN && p[j + l] == p[i + l]) l++;
			if (l > ml[i][k]) { ml[i][k] = l; mo[i][k] = i - j; }
			if (l == MAXLEN || i + l == N) { if (k) break; j = i - 256 < 0 ? 0 : i - 256; }
		}
	}
	b[N] = 8; lit[N] = 0; m[N] = 1L << 40;
	for (int i = N - 1; i >= 0; i--) {
		m[i] = 1L << 40;
		for (int k = 0; k < 2; k++)
			for (int l = 3; l <= ml[i][k]; l++) {
				long q = 8 * (1 + k + (l >= 18)) + TOKEN + b[i + l];
				if (q < m[i]) { m[i] = q; mlen[i] = l; moff[i] = mo[i][k]; }
			}
		b[i] = 1L << 40;
		for (int l = 0; l <= MAXLIT && i + l <= N; l++) {
			long q = 8 * (1 + (l >= 7) + l) + (i + l == N ? 0 : m[i + l]);
			if (q < b[i]) { b[i] = q; lit[i] = l; }
		}
	}
	if (b[0] >= 1L << 39) return NULL;	/* more literals in a row than a token holds */
	for (int i = 0;;) {
		int l = lit[i], n, f;
		unsigned char *t = o++;
		if (l >= 7) *o++ = l - 7;
		memcpy(o, p + i, l); o += l; i += l;
		*t = (l < 7 ? l : 7) << 4;
		if (i == N) return o;
		n = mlen[i]; f = -moff[i];
		*o++ = f & 255;
		if (moff[i] > 256) { *t |= 0x80; *o++ = f >> 8 & 255; }
		if (n >= 18) { *t |= 15; *o++ = n - 18; } else *t |= n - 3;
		i += n;
	}
}

int main(void)
{
	size_t n;
	while ((n = fread(in, 1, sizeof in, stdin)) > 0) {
		unsigned char *o = out;
		memset(in + n, 0, sizeof in - n);
		for (int k = 0; k < 4 && o; k++) o = block(in + k * N, o);
		if (!o) o = out;
		putchar((o - out) & 255); putchar((o - out) >> 8);
		fwrite(out, 1, o - out, stdout);
	}
	return 0;
}
