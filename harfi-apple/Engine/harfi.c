#include "harfi.h"
#include <fcntl.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#pragma pack(push, 1)
typedef struct { uint16_t ch; uint8_t fr, mx; uint32_t kf; } node_t;
typedef struct { uint32_t node, start; } prev_t;
#pragma pack(pop)

#define KSPAN 0x1000
#define ARENA 30000
#define HASH 65536
#define LAMBDA 2.7f
#define KIDS(d, i) ((d)->nodes[i].kf >> 8)
#define LAST(d, i) ((d)->nodes[i].kf & 1)
#define Z(v) ((v) / 30.0f)

typedef struct { uint16_t w[HF_MAXLEN + 1]; int n; float z; } uword;
typedef struct { float ub, cost; uint32_t node; int32_t parent; uint8_t i, len, fin; } st_t;

struct hf_dict {
    void *map; size_t size;
    const node_t *nodes; const prev_t *prevs; const uint32_t *nexts; const uint16_t *pool;
    uint32_t nn, np, nx;
    float kx[KSPAN], ky[KSPAN];
    uword *user; int un, ucap;
    st_t *arena; int32_t *heap; uint32_t *seen; uint32_t stamp; uint32_t *seenStamp;
};

hf_dict *hf_open(const char *path) {
    int fd = open(path, O_RDONLY);
    if (fd < 0) return NULL;
    struct stat s;
    if (fstat(fd, &s) || s.st_size < 20) { close(fd); return NULL; }
    void *m = mmap(NULL, s.st_size, PROT_READ, MAP_PRIVATE, fd, 0);
    close(fd);
    if (m == MAP_FAILED) return NULL;
    const uint32_t *h = m;
    if (memcmp(m, "HRF1", 4) || 20 + (size_t)h[1] * 8 + (size_t)h[2] * 8 + (size_t)h[3] * 4 + h[4] != (size_t)s.st_size) { munmap(m, s.st_size); return NULL; }
    hf_dict *d = calloc(1, sizeof *d);
    d->map = m; d->size = s.st_size; d->nn = h[1]; d->np = h[2]; d->nx = h[3];
    const char *p = (const char *)m + 20;
    d->nodes = (const node_t *)p; p += (size_t)d->nn * 8;
    d->prevs = (const prev_t *)p; p += (size_t)d->np * 8;
    d->nexts = (const uint32_t *)p; p += (size_t)d->nx * 4;
    d->pool = (const uint16_t *)p;
    d->arena = malloc(sizeof(st_t) * ARENA); d->heap = malloc(4 * ARENA);
    d->seen = calloc(HASH, 4); d->seenStamp = calloc(HASH, 4);
    for (int i = 0; i < KSPAN; i++) d->kx[i] = -100;
    return d;
}
void hf_close(hf_dict *d) {
    if (!d) return;
    munmap(d->map, d->size);
    free(d->arena); free(d->heap); free(d->seen); free(d->seenStamp); free(d->user); free(d);
}

static uint16_t base(uint16_t c) {
    static const char *t =   // 0xE0..0xFF
        "aaaaaaaceeeeiiiidnooooo/ouuuuyty";
    if (c >= 0xE0 && c <= 0xFF) return c == 0xF7 ? c : (uint16_t)t[c - 0xE0];
    switch (c) {
        case 0x101: case 0x103: case 0x105: return 'a'; case 0x107: case 0x10D: return 'c';
        case 0x113: case 0x119: case 0x11B: return 'e'; case 0x11F: return 'g';
        case 0x131: case 0x12B: return 'i'; case 0x142: return 'l'; case 0x144: return 'n';
        case 0x151: case 0x153: return 'o'; case 0x15B: case 0x15F: case 0x161: return 's';
        case 0x16B: case 0x171: return 'u'; case 0x17A: case 0x17C: case 0x17E: return 'z';
        case 0x451: return 0x435;
        case 0x623: case 0x625: case 0x622: case 0x671: return 0x627;
        case 0x649: case 0x6CC: return 0x64A; case 0x629: return 0x647;
        case 0x6A9: return 0x643; case 0x624: return 0x648; case 0x626: return 0x64A;
        case 0x2019: return '\'';
    }
    return c;
}
void hf_keys(hf_dict *d, const uint16_t *ch, const float *x, const float *y, int n) {
    for (int i = 0; i < KSPAN; i++) d->kx[i] = -100;
    for (int i = 0; i < n; i++) if (ch[i] < KSPAN) { d->kx[ch[i]] = x[i]; d->ky[ch[i]] = y[i]; }
    for (int i = 0x80; i < KSPAN; i++) if (d->kx[i] < -50) {   // المشكّل يأخذ مكان أصله
        uint16_t b = base(i);
        if (b != i && b < KSPAN && d->kx[b] > -50) { d->kx[i] = d->kx[b]; d->ky[i] = d->ky[b]; }
    }
    if (d->kx[0x621] > -50 && d->kx[0x626] < -50) { d->kx[0x626] = d->kx[0x621]; d->ky[0x626] = d->ky[0x621]; }
}

static int pairof(uint16_t a, uint16_t b, uint16_t x, uint16_t y) { return (a == x && b == y) || (a == y && b == x); }
// ثمن كتابة t والمقصود c
static float subst(const hf_dict *d, uint16_t t, uint16_t c, float x, float y) {
    if (t == c) return 0;
    uint16_t bt = base(t), bc = base(c);
    if (bt == bc) {
        if (t == bt) return (c == 0x624 || c == 0x626) ? 0.4f : 0.13f;
        return 0.22f;
    }
    float cost = 1.25f;
    if (c < KSPAN && d->kx[c] > -50 && x > -50) {
        float dx = d->kx[c] - x, dy = d->ky[c] - y, r = sqrtf(dx * dx + dy * dy);
        cost = fminf(cost, 0.08f + 0.68f * r);
    }
    if (pairof(t, c, 0x636, 0x638)) cost = fminf(cost, 0.4f);        // ض ظ
    else if (pairof(t, c, 0x630, 0x62F) || pairof(t, c, 0x630, 0x632) || pairof(t, c, 0x62B, 0x62A)) cost = fminf(cost, 0.6f);
    else if (pairof(t, c, 0x633, 0x635) || pairof(t, c, 0x62A, 0x637)) cost = fminf(cost, 0.65f);
    else if (pairof(t, c, 0x621, 0x626) || pairof(t, c, 0x621, 0x623) || pairof(t, c, 0x624, 0x626)) cost = fminf(cost, 0.35f);
    return cost;
}
static float insertc(uint16_t prevc, uint16_t c) {
    if (c == '\'' || c == 0x2019) return 0.15f;
    if (c == '-' || c == 0x200C) return 0.25f;
    if (c == prevc) return 0.5f;
    if (c == 0x621) return 0.6f;   // همزة منسية
    return 0.95f;
}
static float limit(int n) { return n <= 1 ? 0.35f : n == 2 ? 0.85f : n == 3 ? 1.25f : n <= 5 ? 1.75f : 2.3f; }

// ---- أدوات الشجرة
static uint32_t child(const hf_dict *d, uint32_t i, uint16_t c) {
    uint32_t k = KIDS(d, i);
    if (!k) return 0;
    for (;; k++) { if (d->nodes[k].ch == c) return k; if (LAST(d, k)) return 0; }
}
static uint16_t lower(uint16_t c) {
    if ((c >= 'A' && c <= 'Z') || (c >= 0xC0 && c <= 0xDE && c != 0xD7)) return c + 32;
    if (c >= 0x410 && c <= 0x42F) return c + 32;
    if (c == 0x401) return 0x451;
    if (c == 0x130) return 'i';
    if (c >= 0x100 && c <= 0x137) return c | 1;
    if (c >= 0x139 && c <= 0x148) return (c & 1) ? c + 1 : c;
    if (c >= 0x14A && c <= 0x177) return c | 1;
    if (c == 0x178) return 0xFF;
    if (c == 0x179 || c == 0x17B || c == 0x17D) return c + 1;
    if (c == 0x2019) return '\'';
    return c;
}
static uint16_t upper(uint16_t c) {
    if ((c >= 'a' && c <= 'z') || (c >= 0xE0 && c <= 0xFE && c != 0xF7)) return c - 32;
    if (c >= 0x430 && c <= 0x44F) return c - 32;
    if (c == 0x451) return 0x401;
    if (c == 0x131) return 'I';
    if (c >= 0x100 && c <= 0x137) return c & ~1;
    if (c >= 0x139 && c <= 0x148) return (c & 1) ? c : c - 1;
    if (c >= 0x14A && c <= 0x177) return c & ~1;
    if (c == 0x17A || c == 0x17C || c == 0x17E) return c - 1;
    return c;
}
static uint32_t walk(const hf_dict *d, const uint16_t *w, int n) {
    uint32_t i = 0;
    for (int k = 0; k < n; k++) if (!(i = child(d, i, lower(w[k])))) return 0;
    return n ? i : 0;
}
static int finduser(const hf_dict *d, const uint16_t *w, int n) {
    for (int u = 0; u < d->un; u++) {
        if (d->user[u].n != n) continue;
        int k = 0;
        while (k < n && lower(d->user[u].w[k]) == lower(w[k])) k++;
        if (k == n) return u;
    }
    return -1;
}
float hf_zipf(hf_dict *d, const uint16_t *w, int n) {
    uint32_t i = walk(d, w, n);
    float z = i ? Z(d->nodes[i].fr) : 0;
    int u = finduser(d, w, n);
    return u >= 0 ? fmaxf(z, d->user[u].z) : z;
}
void hf_user_clear(hf_dict *d) { d->un = 0; }
void hf_user_add(hf_dict *d, const uint16_t *w, int n, int count) {
    if (n < 1 || n > HF_MAXLEN) return;
    if (d->un == d->ucap) { d->ucap = d->ucap ? d->ucap * 2 : 64; d->user = realloc(d->user, sizeof(uword) * d->ucap); }
    uword *u = &d->user[d->un++];
    memcpy(u->w, w, n * 2); u->w[n] = 0; u->n = n;
    u->z = 3.6f + fminf(2.4f, log2f((float)(count < 1 ? 1 : count)) * 0.45f);
}

static void applycase(const hf_dict *d, uint32_t node, hf_result *r) {
    uint32_t f = d->nodes[node].kf;
    if (f & 4) for (int i = 0; i < r->len; i++) r->text[i] = upper(r->text[i]);
    else if (f & 2) r->text[0] = upper(r->text[0]);
}
static int same(const hf_result *a, const uint16_t *t, int n) {
    if (a->len != n) return 0;
    for (int i = 0; i < n; i++) if (lower(a->text[i]) != lower(t[i])) return 0;
    return 1;
}
// يضيف أو يرفع نتيجة
static int put(hf_result *out, int cnt, int max, const hf_result *r) {
    for (int i = 0; i < cnt; i++) if (same(&out[i], r->text, r->len)) {
        if (r->score > out[i].score) {
            hf_result keep = *r;
            keep.cost = fminf(keep.cost, out[i].cost); keep.zipf = fmaxf(keep.zipf, out[i].zipf);
            out[i] = keep;
        }
        return cnt;
    }
    if (cnt < max) { out[cnt] = *r; return cnt + 1; }
    int lo = 0;
    for (int i = 1; i < cnt; i++) if (out[i].score < out[lo].score) lo = i;
    if (out[lo].score < r->score) out[lo] = *r;
    return cnt;
}
static int cmp(const void *a, const void *b) {
    float x = ((const hf_result *)a)->score, y = ((const hf_result *)b)->score;
    return x < y ? 1 : x > y ? -1 : 0;
}
static float extra(int k, int n) { return k <= 0 ? 0 : 0.55f + 0.13f * k + (n < 3 ? 0.25f : 0); }

// ثمن الكلمة كاملة (مع السماح بأن تكون أطول)
static float wordcost(const hf_dict *d, const uint16_t *t, int n, const float *tx, const float *ty, const uint16_t *w, int m, int *comp) {
    float D[HF_MAXLEN + 2][HF_MAXLEN + 2];
    if (n > HF_MAXLEN || m > HF_MAXLEN) return 99;
    for (int i = 0; i <= n; i++) for (int j = 0; j <= m; j++) {
        float b = (i | j) ? 99 : 0;
        if (i && j) b = fminf(b, D[i-1][j-1] + subst(d, t[i-1], lower(w[j-1]), tx[i-1], ty[i-1]) * (i == 1 ? 1.25f : 1));
        if (j) b = fminf(b, D[i][j-1] + insertc(j > 1 ? lower(w[j-2]) : 0, lower(w[j-1])));
        if (i) b = fminf(b, D[i-1][j] + (i > 1 && t[i-1] == t[i-2] ? 0.5f : 0.95f));
        if (i > 1 && j > 1 && t[i-1] == lower(w[j-2]) && t[i-2] == lower(w[j-1]) && t[i-1] != t[i-2]) b = fminf(b, D[i-2][j-2] + 0.7f);
        D[i][j] = b;
    }
    int bj = m;
    for (int j = n > 1 ? n - 1 : 1; j < m; j++) if (D[n][j] + extra(m - j, n) / LAMBDA < D[n][bj] + extra(m - bj, n) / LAMBDA) bj = j;
    *comp = m - bj;
    return D[n][bj];
}

static const prev_t *findprev(const hf_dict *d, const uint16_t *p, int n) {
    uint32_t node = 0;
    if (n && !(node = walk(d, p, n))) return NULL;
    int lo = 0, hi = (int)d->np - 2;
    while (lo <= hi) {
        int m = (lo + hi) / 2;
        if (d->prevs[m].node == node) return &d->prevs[m];
        if (d->prevs[m].node < node) lo = m + 1; else hi = m - 1;
    }
    return NULL;
}
static void nextword(const hf_dict *d, uint32_t k, hf_result *r, float *lp) {
    uint32_t e = d->nexts[k];
    const uint16_t *s = d->pool + (e >> 8);
    memset(r, 0, sizeof *r);
    r->len = s[0] > HF_MAXLEN ? HF_MAXLEN : s[0];
    memcpy(r->text, s + 1, r->len * 2);
    *lp = ((int)(e & 255) - 255) / 85.0f;   // لوغاريتم الاحتمال
}
int hf_next(hf_dict *d, const uint16_t *prev, int pn, hf_result *out, int max) {
    const prev_t *p = findprev(d, prev, pn);
    if (!p) return 0;
    int c = 0;
    for (uint32_t k = p[0].start; k < p[1].start && c < max; k++) {
        float lp; nextword(d, k, &out[c], &lp);
        out[c].score = lp; out[c].completion = 1; c++;
    }
    return c;
}

// ---- الكومة
static void hpush(hf_dict *d, int *hn, int32_t s) {
    int i = (*hn)++;
    while (i) {
        int p = (i - 1) / 2;
        if (d->arena[d->heap[p]].ub >= d->arena[s].ub) break;
        d->heap[i] = d->heap[p]; i = p;
    }
    d->heap[i] = s;
}
static int32_t hpop(hf_dict *d, int *hn) {
    int32_t top = d->heap[0], s = d->heap[--(*hn)];
    int i = 0, n = *hn;
    for (;;) {
        int c = 2 * i + 1;
        if (c >= n) break;
        if (c + 1 < n && d->arena[d->heap[c + 1]].ub > d->arena[d->heap[c]].ub) c++;
        if (d->arena[d->heap[c]].ub <= d->arena[s].ub) break;
        d->heap[i] = d->heap[c]; i = c;
    }
    if (n) d->heap[i] = s;
    return top;
}
static int seen(hf_dict *d, uint32_t key) {
    uint32_t h = key * 2654435761u >> 16;
    for (int k = 0; k < 24; k++, h = (h + 1) & (HASH - 1)) {
        if (d->seenStamp[h] != d->stamp) { d->seenStamp[h] = d->stamp; d->seen[h] = key; return 0; }
        if (d->seen[h] == key) return 1;
    }
    return 0;
}

int hf_suggest(hf_dict *d, const uint16_t *typed0, int n, const float *tx0, const float *ty0,
               const uint16_t *prev, int pn, hf_result *out, int max) {
    if (n < 1 || n > 30 || max < 1) return 0;
    uint16_t t[32]; float tx[32], ty[32];
    for (int i = 0; i < n; i++) {
        t[i] = lower(typed0[i]);
        if (tx0 && tx0[i] > -50) { tx[i] = tx0[i]; ty[i] = ty0[i]; }
        else if (t[i] < KSPAN) { tx[i] = d->kx[t[i]]; ty[i] = d->ky[t[i]]; }
        else tx[i] = ty[i] = -100;
    }
    float lim = limit(n);
    int hn = 0, an = 0, cnt = 0, pops = 0, want = max < 16 ? 16 : max;
    hf_result tmp[32];
    if (want > 32) want = 32;
    d->stamp++;
#define PUSH(ND, I, C, PA, LN, FIN) do { float c_ = (C); if (an < ARENA && c_ <= lim) { \
        const node_t *q_ = &d->nodes[ND]; int over_ = (FIN) ? 0 : 0; (void)over_; \
        float ub_ = Z((FIN) ? q_->fr : q_->mx) - LAMBDA * c_ - ((I) >= n ? extra((LN) - lenAt, n) : 0); \
        d->arena[an] = (st_t){ub_, c_, ND, PA, (uint8_t)(I), (uint8_t)(LN), FIN}; hpush(d, &hn, an++); } } while (0)
    int lenAt = 0;
    d->arena[an] = (st_t){20, 0, 0, -1, 0, 0, 0}; hpush(d, &hn, an++);
    // عند انتهاء المكتوب نحتاج طول الكلمة لحظتها: نخزنه في i كإزاحة فوق n
    while (hn && pops++ < 9000 && cnt < want) {
        int32_t si = hpop(d, &hn);
        st_t s = d->arena[si];
        if (s.fin) {
            hf_result r; memset(&r, 0, sizeof r);
            r.len = s.len;
            for (int32_t p = si, k = s.len; p >= 0 && k > 0; p = d->arena[p].parent) {
                if (d->arena[p].fin || d->arena[p].len != k) continue;
                r.text[--k] = d->nodes[d->arena[p].node].ch;
            }
            applycase(d, s.node, &r);
            r.cost = s.cost; r.zipf = Z(d->nodes[s.node].fr); r.score = s.ub; r.completion = s.i > n;
            cnt = put(tmp, cnt, want, &r);
            continue;
        }
        if (seen(d, s.node * 40u + (s.i > n ? n : s.i))) continue;
        if (s.i >= n && d->nodes[s.node].fr) { lenAt = s.len - (s.i - n); PUSH(s.node, s.i, s.cost, si, s.len, 1); }
        if (s.i + 1 < n + 1 && s.len && s.i < n) {   // حرف زائد
            lenAt = s.len;
            PUSH(s.node, s.i + 1, s.cost + (s.i && t[s.i] == t[s.i - 1] ? 0.5f : 0.95f), si, s.len, 0);
        }
        uint32_t k = KIDS(d, s.node);
        if (!k || s.len >= 30) continue;
        uint16_t pc = s.len ? d->nodes[s.node].ch : 0;
        for (;; k++) {
            uint16_t c = d->nodes[k].ch;
            if (s.i >= n) { lenAt = s.len - (s.i - n); PUSH(k, s.i + 1, s.cost, si, s.len + 1, 0); }
            else {
                lenAt = s.len + 1;
                PUSH(k, s.i + 1, s.cost + subst(d, t[s.i], c, tx[s.i], ty[s.i]) * (s.i ? 1 : 1.25f), si, s.len + 1, 0);
                PUSH(k, s.i, s.cost + insertc(pc, c), si, s.len + 1, 0);
                if (s.i + 1 < n && c == t[s.i + 1] && c != t[s.i]) {   // تبديل حرفين
                    uint32_t g = child(d, k, t[s.i]);
                    if (g && an + 1 < ARENA && s.cost + 0.7f <= lim) {
                        d->arena[an] = (st_t){0, 0, k, si, 0, (uint8_t)(s.len + 1), 0};   // عقدة وسيطة للنص فقط
                        int mid = an++;
                        lenAt = s.len + 2;
                        PUSH(g, s.i + 2, s.cost + 0.7f, mid, s.len + 2, 0);
                    }
                }
            }
            if (LAST(d, k)) break;
        }
    }
#undef PUSH
    // السياق
    const prev_t *p = prev || pn == 0 ? findprev(d, prev, pn) : NULL;
    if (p) for (uint32_t k = p[0].start; k < p[1].start; k++) {
        hf_result r; float lp; nextword(d, k, &r, &lp);
        int comp; float c = wordcost(d, t, n, tx, ty, r.text, r.len, &comp);
        if (c > lim) continue;
        r.cost = c; r.completion = comp > 0;
        uint32_t nd = walk(d, r.text, r.len);
        r.zipf = nd ? Z(d->nodes[nd].fr) : 3;
        r.score = r.zipf - LAMBDA * c - extra(comp, n) + fmaxf(0, 2.0f + 0.75f * lp);
        cnt = put(tmp, cnt, 32, &r);
    }
    for (int u = 0; u < d->un; u++) {
        uword *w = &d->user[u];
        if (w->n < n - 1) continue;
        int comp; float c = wordcost(d, t, n, tx, ty, w->w, w->n, &comp);
        if (c > lim) continue;
        hf_result r; memset(&r, 0, sizeof r);
        memcpy(r.text, w->w, w->n * 2); r.len = w->n; r.cost = c; r.completion = comp > 0; r.user = 1; r.zipf = w->z;
        r.score = w->z - LAMBDA * c - extra(comp, n) + 0.4f;
        cnt = put(tmp, cnt, 32, &r);
    }
    // مسافة منسية بين كلمتين
    if (n >= 5 && hf_zipf(d, t, n) == 0) {
        hf_result best; best.score = -99;
        for (int i = 2; i <= n - 2; i++) {
            uint32_t a = walk(d, t, i), b = walk(d, t + i, n - i);
            if (!a || !b) continue;
            float za = Z(d->nodes[a].fr), zb = Z(d->nodes[b].fr), sc = fminf(za, zb) - 1.9f;
            if (fminf(za, zb) < 4.3f || sc <= best.score) continue;
            memset(&best, 0, sizeof best);
            memcpy(best.text, t, i * 2); best.text[i] = ' '; memcpy(best.text + i + 1, t + i, (n - i) * 2);
            best.len = n + 1; best.cost = 0.7f; best.zipf = fminf(za, zb); best.score = sc;
        }
        if (best.score > -50) cnt = put(tmp, cnt, 32, &best);
    }
    qsort(tmp, cnt, sizeof *tmp, cmp);
    if (cnt > max) cnt = max;
    memcpy(out, tmp, cnt * sizeof *out);
    return cnt;
}

int hf_autocorrect(hf_dict *d, const uint16_t *typed, int n, const hf_result *r, int count, int strength) {
    if (n < 2 || strength < 1) return -1;
    float own = hf_zipf(d, typed, n);
    if (finduser(d, typed, n) >= 0) return -1;
    float need = strength == 1 ? 1.6f : strength == 2 ? 0.6f : -0.3f;
    for (int i = 0; i < count; i++) {
        if (r[i].completion) continue;
        if (r[i].cost < 0.001f) return -1;   // الكلمة نفسها هي الأفضل
        if (n == 2 && r[i].cost > 0.3f) return -1;
        if (own > 0) {
            // كلمة موجودة لكنها نادرة جداً: لا نغيّرها إلا لبديل قريب وأشيع بكثير
            if (own >= 2.7f || r[i].zipf - own < 2.0f + (3 - strength) * 0.4f || r[i].cost > 0.55f) return -1;
            return i;
        }
        if (r[i].score < need || r[i].zipf < 2.6f) i = -1;
        // حرف أخير منسي: الشارق ← الشارقة
        if (r[0].completion && r[0].cost <= 0.3f && r[0].len == n + 1 && r[0].zipf >= 3.4f && n >= 4 && (i < 0 || r[0].score > r[i].score + 0.7f)) return 0;
        return i;
    }
    return -1;
}

// ---- الكتابة بالسحب
#define GN 32
typedef struct {
    hf_dict *d; const float *x, *y; int n; float sx[GN], sy[GN]; float len;
    uint16_t w[32]; float kx[32], ky[32]; int cnt; hf_result res[32]; int visits;
    const prev_t *p;
} glide;
static void resample(const float *x, const float *y, int n, float *ox, float *oy) {
    float L = 0;
    for (int i = 1; i < n; i++) L += hypotf(x[i] - x[i-1], y[i] - y[i-1]);
    float step = L / (GN - 1), acc = 0; int k = 0, i = 1;
    ox[k] = x[0]; oy[k++] = y[0];
    while (k < GN && i < n && step > 0) {
        float s = hypotf(x[i] - x[i-1], y[i] - y[i-1]);
        while (k < GN && acc + s >= step * k) {
            float f = s > 0 ? (step * k - acc) / s : 0;
            ox[k] = x[i-1] + f * (x[i] - x[i-1]); oy[k++] = y[i-1] + f * (y[i] - y[i-1]);
        }
        acc += s; i++;
    }
    for (; k < GN; k++) { ox[k] = x[n-1]; oy[k] = y[n-1]; }
}
static void gdfs(glide *g, uint32_t node, int len, int j, float cost) {
    hf_dict *d = g->d;
    if (g->visits++ > 60000) return;
    if (len >= 2 && d->nodes[node].fr) {
        float ex = g->x[g->n-1] - g->kx[len-1], ey = g->y[g->n-1] - g->ky[len-1], e = hypotf(ex, ey);
        if (e < 1.35f) {
            float tx[GN], ty[GN], s = 0;
            resample(g->kx, g->ky, len, tx, ty);
            for (int i = 0; i < GN; i++) s += hypotf(tx[i] - g->sx[i], ty[i] - g->sy[i]);
            s /= GN;
            if (s < 1.6f) {
                float z = Z(d->nodes[node].fr);
                hf_result r; memset(&r, 0, sizeof r);
                memcpy(r.text, g->w, len * 2); r.len = len; r.zipf = z; r.cost = s;
                r.score = 0.75f * z - 4.6f * s - 1.6f * cost / len - 0.8f * e + 0.10f * len;
                if (g->p) for (uint32_t k = g->p[0].start; k < g->p[1].start; k++) {
                    const uint16_t *q = d->pool + (d->nexts[k] >> 8);
                    if (q[0] != len) continue;
                    int m = 0; while (m < len && lower(q[m+1]) == r.text[m]) m++;
                    if (m == len) { r.score += fmaxf(0, 1.4f + 0.6f * (((int)(d->nexts[k] & 255) - 255) / 85.0f)); break; }
                }
                applycase(d, node, &r);
                g->cnt = put(g->res, g->cnt, 32, &r);
            }
        }
    }
    uint32_t k = KIDS(d, node);
    if (!k || len >= 24) return;
    for (;; k++) {
        uint16_t c = d->nodes[k].ch;
        if (c == '\'' || c == '-' || c == 0x200C) { /* لا تُلمس */ }
        else if (c < KSPAN && d->kx[c] > -50) {
            float cx = d->kx[c], cy = d->ky[c], R = len ? 0.95f : 1.05f, best = 9; int bj = -1;
            if (!len) { best = hypotf(g->x[0] - cx, g->y[0] - cy); bj = 0; if (best > R) bj = -1; }
            else for (int q = j; q < g->n; q++) {
                float r = hypotf(g->x[q] - cx, g->y[q] - cy);
                if (r < best) { best = r; bj = q; }
                else if (best < R && r > R + 0.15f) break;   // نكتفي بأول مرور
            }
            if (bj >= 0 && best < R) {
                g->w[len] = c; g->kx[len] = cx; g->ky[len] = cy;
                gdfs(g, k, len + 1, bj, cost + best);
            }
        }
        if (LAST(d, k)) break;
    }
}
int hf_glide(hf_dict *d, const float *x, const float *y, int n, const uint16_t *prev, int pn, hf_result *out, int max) {
    if (n < 4) return 0;
    glide *g = calloc(1, sizeof *g);
    // نقاط متساوية التباعد حتى لا تعتمد على سرعة الإصبع
    static const int M = 160;
    float *px = malloc(sizeof(float) * 2 * M), *py = px + M;
    float L = 0; for (int i = 1; i < n; i++) L += hypotf(x[i] - x[i-1], y[i] - y[i-1]);
    int m = (int)(L / 0.16f) + 2; if (m > M) m = M; if (m < 4) m = 4;
    float acc = 0; int k = 0, i = 1; px[k] = x[0]; py[k++] = y[0];
    while (k < m && i < n) {
        float s = hypotf(x[i] - x[i-1], y[i] - y[i-1]);
        while (k < m && acc + s >= L / (m - 1) * k) {
            float f = s > 0 ? (L / (m - 1) * k - acc) / s : 0;
            px[k] = x[i-1] + f * (x[i] - x[i-1]); py[k++] = y[i-1] + f * (y[i] - y[i-1]);
        }
        acc += s; i++;
    }
    for (; k < m; k++) { px[k] = x[n-1]; py[k] = y[n-1]; }
    g->d = d; g->x = px; g->y = py; g->n = m; g->len = L; g->p = findprev(d, prev, pn);
    resample(px, py, m, g->sx, g->sy);
    gdfs(g, 0, 0, 0, 0);
    qsort(g->res, g->cnt, sizeof(hf_result), cmp);
    int c = g->cnt < max ? g->cnt : max;
    memcpy(out, g->res, c * sizeof *out);
    free(px); free(g);
    return c;
}
