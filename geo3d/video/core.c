// SPDX-License-Identifier: MIT
// Block search and mode decision of the V9968 video encoder (see enc.py).
// Colours are int16 triples in the metric space of enc.py; pictures are 256
// dots wide; blocks are 8 x 8.
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#define W 256
typedef int16_t P[3];
enum { SKIP, MOVE, FILL, DICT, NEW, HALF };
typedef struct { int32_t mode, a, b, d; } Block;      // MOVE a,b = dx,dy; FILL a = colour; DICT a = tile

static inline int ssd8(const P *s, const P *p, int ps, int lim) {
    int d = 0;
    for (int y = 0; y < 8; y++, s += W, p += ps) {
        for (int x = 0; x < 8; x++) for (int c = 0; c < 3; c++) { int e = s[x][c] - p[x][c]; d += e * e; }
        if (d >= lim) return d;
    }
    return d;
}
static int fill_d(const P *s, const int16_t *c) {
    int d = 0;
    for (int y = 0; y < 8; y++, s += W) for (int x = 0; x < 8; x++) for (int k = 0; k < 3; k++) { int e = s[x][k] - c[k]; d += e * e; }
    return d;
}
// best motion vector, best stored tile and best flat colour of every block
void search(const P *src, const P *prev, int H, int rx, int ry, const P *tiles, const float *mean, int lo, int hi, int cap,
            const P *pal, int npal, int32_t *mv, int32_t *md, int32_t *tid, int32_t *td, int32_t *fc, int32_t *fd) {
    int nb = 32 * (H / 8);
#pragma omp parallel for schedule(dynamic, 8)
    for (int n = 0; n < nb; n++) {
        int bx = n % 32 * 8, by = n / 32 * 8; const P *s = src + by * W + bx;
        int best = ssd8(s, prev + by * W + bx, W, 1 << 30), vx = 0, vy = 0;
        for (int r = 1; r <= (rx > ry ? rx : ry) && best > 64; r++)
            for (int dy = -r; dy <= r; dy++) {
                if (abs(dy) > ry || by + dy < 0 || by + dy + 8 > H) continue;
                for (int dx = -r; dx <= r; dx += (abs(dy) == r ? 1 : 2 * r)) {
                    if (abs(dx) > rx || bx + dx < 0 || bx + dx + 8 > W) continue;
                    int d = ssd8(s, prev + (by + dy) * W + bx + dx, W, best);
                    if (d < best) best = d, vx = dx, vy = dy;
                }
            }
        mv[2 * n] = vx; mv[2 * n + 1] = vy; md[n] = best;
        float m[3] = {0, 0, 0};
        for (int y = 0; y < 8; y++) for (int x = 0; x < 8; x++) for (int c = 0; c < 3; c++) m[c] += s[y * W + x][c];
        for (int c = 0; c < 3; c++) m[c] /= 64;
        int tb = 1 << 30, ti = -1;
        for (int k = lo; k < hi; k++) {
            int i = k % cap; const float *q = mean + 3 * i; float a = m[0] - q[0], b = m[1] - q[1], c = m[2] - q[2];
            if (64 * (a * a + b * b + c * c) >= tb) continue;
            int d = ssd8(s, tiles + 64 * i, 8, tb); if (d < tb) tb = d, ti = i;
        }
        tid[n] = ti; td[n] = tb;
        float fb = 1e30f; int f = 0;
        for (int i = 0; i < npal; i++) { float a = m[0] - pal[i][0], b = m[1] - pal[i][1], c = m[2] - pal[i][2], e = a * a + b * b + c * c; if (e < fb) fb = e, f = i; }
        fc[n] = f; fd[n] = fill_d(s, pal[f]);
    }
}
// modes for one lambda. cost[]: cycles of a command (0), of joining the block
// to its left neighbour's command (1), of a full tile's upload (2), of a half one's (3)
double decide(const P *src, const P *prev, int H, const P *tiles, const P *pal, const int32_t *mv, const int32_t *md, const int32_t *tid,
              const int32_t *td, const int32_t *fc, const int32_t *fd, const int32_t *sd, const int32_t *nd, const int32_t *hd, const double *cost, double lam, Block *o) {
    int nb = 32 * (H / 8); double tot = 0;
#define TRY(M, D, C, A, B) do { double j_ = (D) + lam * (C); if (j_ < J) J = j_, b.mode = M, b.a = A, b.b = B, b.d = (int)(D); } while (0)
    for (int n = 0; n < nb; n++) {
        int bx = n % 32 * 8, by = n / 32 * 8; const P *s = src + by * W + bx; Block b = {SKIP, 0, 0, sd[n]}; double J = sd[n];
        const Block *l = n % 32 ? o - 1 : 0, *u = n >= 32 ? o - 32 : 0;
        TRY(MOVE, md[n], cost[0], mv[2 * n], mv[2 * n + 1]);
        TRY(FILL, fd[n], cost[0], fc[n], 0);
        if (tid[n] >= 0) TRY(DICT, td[n], cost[0], tid[n], 0);
        TRY(NEW, nd[n], cost[2] + (l && l->mode == NEW ? cost[1] : cost[0]), 0, 0);
        TRY(HALF, hd[n], cost[3] + (l && l->mode == HALF ? cost[1] : cost[0]), 0, 0);
        for (int k = 0; k < 2; k++) {
            const Block *q = k ? u : l; if (!q) continue;
            double c = k ? cost[0] * .4 : cost[1];
            if (q->mode == MOVE && bx + q->a >= 0 && bx + q->a + 8 <= W && by + q->b >= 0 && by + q->b + 8 <= H)
                TRY(MOVE, ssd8(s, prev + (by + q->b) * W + bx + q->a, W, 1 << 30), c, q->a, q->b);
            else if (q->mode == FILL) TRY(FILL, fill_d(s, pal[q->a]), c, q->a, 0);
            else if (q->mode == DICT && !k && q->a % 32 != 31) TRY(DICT, ssd8(s, tiles + 64 * (q->a + 1), 8, 1 << 30), c, q->a + 1, 0);
        }
        *o++ = b; tot += b.d;
    }
    return tot;
}
void nearest(const float *a, int n, const float *pal, int npal, uint8_t *o, float *e) {
#pragma omp parallel for
    for (int i = 0; i < n; i++) {
        float b = 1e30f; int k = 0;
        for (int j = 0; j < npal; j++) { float x = a[3 * i] - pal[3 * j], y = a[3 * i + 1] - pal[3 * j + 1], z = a[3 * i + 2] - pal[3 * j + 2], d = x * x + y * y + z * z; if (d < b) b = d, k = j; }
        o[i] = k; e[i] = b;
    }
}
