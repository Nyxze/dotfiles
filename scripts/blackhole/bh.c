// Offline black hole renderer: a Schwarzschild photon integrator with a thin
// accretion disc, written for quality rather than speed. It writes raw RGB24
// frames to stdout, so a still is one frame and the lock-screen loop is many.
//
//   gcc -O3 -march=native -fopenmp -o bh bh.c -lm
//   ./bh WIDTH HEIGHT FRAMES FPS LOOP_SECONDS SS [START_FRAME [GAS.f32 GAS_SIZE]] > frames.rgb
//
// Units: the Schwarzschild radius is 1. The disc runs from 3 (the last stable
// orbit) outwards; its pattern turns with whole numbers of revolutions per
// loop, so the last frame leads straight back into the first.
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define RIN 3.0f
#define ROUT 22.0f
#define PI 3.14159265358979f

static inline float clampf(float x, float a, float b) { return x < a ? a : (x > b ? b : x); }
static inline float sstep(float a, float b, float x) { float t = clampf((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); }
static inline float fade(float t) { return t * t * t * (t * (t * 6 - 15) + 10); }
static inline float lerpf(float a, float b, float t) { return a + (b - a) * t; }

static inline uint32_t ihash(int x, int y, int z) {
    uint32_t h = (uint32_t)x * 374761393u + (uint32_t)y * 668265263u + (uint32_t)z * 2147483647u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return h ^ (h >> 16);
}
static inline float grad(uint32_t hash, float x, float y, float z) {
    int h = hash & 15;
    float u = h < 8 ? x : y;
    float v = h < 4 ? y : (h == 12 || h == 14 ? x : z);
    return ((h & 1) ? -u : u) + ((h & 2) ? -v : v);
}
static float pnoise(float x, float y, float z) {
    int X = (int)floorf(x), Y = (int)floorf(y), Z = (int)floorf(z);
    float fx = x - X, fy = y - Y, fz = z - Z;
    float u = fade(fx), v = fade(fy), w = fade(fz);
    float c[8];
    for (int i = 0; i < 8; i++) {
        int dx = i & 1, dy = (i >> 1) & 1, dz = (i >> 2) & 1;
        c[i] = grad(ihash(X + dx, Y + dy, Z + dz), fx - dx, fy - dy, fz - dz);
    }
    float x00 = lerpf(c[0], c[1], u), x10 = lerpf(c[2], c[3], u), x01 = lerpf(c[4], c[5], u), x11 = lerpf(c[6], c[7], u);
    return lerpf(lerpf(x00, x10, v), lerpf(x01, x11, v), w) * 0.7f; // about [-1, 1]
}
static float fbm(float x, float y, float z, int oct) {
    float a = 0.5f, s = 0;
    for (int i = 0; i < oct; i++) {
        s += a * pnoise(x, y, z);
        x = x * 2.03f + 7.1f; y = y * 2.03f + 3.7f; z = z * 2.03f + 1.3f; a *= 0.5f;
    }
    return s;
}

typedef struct { float r, g, b; } rgb;
typedef struct { int hit; float rr, ang, lum, b; int hor; float mask_moon; } extra_t;
static __thread float g_ang;
static int TOON = 0; // BH_STYLE=toon: flat cel colours instead of the filmic render
static float *GAS = NULL; static int GASN = 0; // optional baked gas density (see gas.py)
static int LOOP_N0 = 14; // revolutions of the innermost ring per loop

// Whole revolutions per loop for a ring, so the pattern closes on itself.
static float ring_turns(float rr) {
    float n = floorf(LOOP_N0 * powf(rr / RIN, -1.5f) + 0.5f);
    return n < 1 ? 1 : n;
}

static float gas_at(float x, float y) {
    float u = (x / ROUT * 0.5f + 0.5f) * GASN - 0.5f, v = (0.5f - y / ROUT * 0.5f) * GASN - 0.5f;
    int x0 = (int)floorf(u), y0 = (int)floorf(v);
    float fx = u - x0, fy = v - y0;
    #define G(ix, iy) GAS[(size_t)(iy < 0 ? 0 : (iy >= GASN ? GASN - 1 : iy)) * GASN + (ix < 0 ? 0 : (ix >= GASN ? GASN - 1 : ix))]
    return lerpf(lerpf(G(x0, y0), G(x0 + 1, y0), fx), lerpf(G(x0, y0 + 1), G(x0 + 1, y0 + 1), fx), fy);
    #undef G
}

// Emission of the disc at a point of the disc plane, viewed along direction v.
static rgb disc(float hx, float hz, float hy, const float *v, float tfrac, float layer) {
    float rr = sqrtf(hx * hx + hz * hz);
    float phi = atan2f(hz, hx);
    float ang = phi - 2 * PI * ring_turns(rr) * tfrac;
    g_ang = ang;
    float cx = cosf(ang), sz = sinf(ang);
    float rn = rr;

    float n1 = fbm(cx * 1.5f, sz * 1.5f, rn * 0.55f + layer, 4) * 0.5f + 0.5f;
    float n2 = fbm(cx * 3.4f + n1 * 0.9f, sz * 3.4f + n1 * 0.9f, rn * 6.0f + n1 * 1.8f + layer * 3, 5);
    float ridge = powf(clampf(1 - fabsf(n2 * 1.9f), 0, 1), 3.6f);
    float n3 = fbm(cx * 8.0f, sz * 8.0f, rn * 22.0f + layer * 5, 3) * 0.5f + 0.5f;

    float prof = sstep(RIN, RIN + 0.35f, rr) / (1 + powf((rr - RIN) / 8.0f, 2.2f));
    float dens = prof * powf(n1, 1.6f) * 1.5f * (0.04f + 1.7f * ridge) * (0.6f + 0.8f * n3);
    if (GAS) {
        float th = -2 * PI * ring_turns(rr) * tfrac + layer * 0.45f;
        float qx = hx * cosf(th) - hz * sinf(th), qz = hx * sinf(th) + hz * cosf(th);
        float g = clampf((gas_at(qx, qz) - 0.10f) / 0.72f, 0, 1);
        dens = prof * powf(g, 1.35f) * 3.2f;
    }
    float emis = powf(RIN / rr, 2.1f);

    float beta = sqrtf(0.5f / rr);
    float vdx = -hz / rr * beta, vdz = hx / rr * beta;
    float dop = vdx * (-v[0]) + vdz * (-v[2]);
    float g = sqrtf(1 - beta * beta) / (1 - dop) * sqrtf(clampf(1 - 1 / rr, 0, 1));
    float boost = powf(clampf(g, 0, 3), 2.6f);

    float I = emis * dens * boost * 1.5f;
    // The gas cools towards the rim: warm-white inside, cool grey outside.
    float cool = sstep(RIN, 14.0f, rr);
    rgb c = { I * lerpf(1.0f, 0.80f, cool), I * lerpf(1.0f, 0.86f, cool), I * lerpf(0.98f, 0.95f, cool) };
    (void)hy;
    return c;
}

static float alpha_of(rgb c) { float m = fmaxf(c.r, fmaxf(c.g, c.b)); return clampf(m * 0.30f, 0, 0.85f); }

typedef struct { float x, y, z; } v3;
static v3 add(v3 a, v3 b) { return (v3){a.x + b.x, a.y + b.y, a.z + b.z}; }
static v3 mul(v3 a, float s) { return (v3){a.x * s, a.y * s, a.z * s}; }
static float dot3(v3 a, v3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static v3 cross3(v3 a, v3 b) { return (v3){a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static v3 norm3(v3 a) { float l = sqrtf(dot3(a, a)); return mul(a, 1 / (l > 1e-9f ? l : 1)); }

static rgb moon(float ux, float uy, float cx, float cy, float rad, float mag, float *mask) {
    float qx = (ux - cx) / rad, qy = (uy - cy) / rad;
    float d = sqrtf(qx * qx + qy * qy);
    *mask = sstep(1.0f, 0.985f, d);
    if (*mask <= 0) return (rgb){0, 0, 0};
    float nz = sqrtf(fmaxf(1 - d * d, 0));
    // Normal perturbed by craters-and-regolith noise, lit from the hole's side.
    float bx = fbm(qx * 4 + 3, qy * 4, 0.5f, 4) - 0, by = fbm(qx * 4, qy * 4 + 9, 1.5f, 4);
    float nx = qx + bx * 0.25f, ny = qy + by * 0.25f;
    float l = clampf((nx * 0.82f - ny * 0.30f + nz * 0.45f) * 1.15f + 0.02f, 0, 1);
    float tex = 0.55f + 0.45f * (fbm(qx * 6 + 1, qy * 6 + 2, 3, 5) * 0.5f + 0.5f);
    float v = l * tex * mag;
    return (rgb){v * 0.78f, v * 0.83f, v * 0.90f};
}

static rgb trace(float u0x, float u0y, float tfrac, extra_t *ex) {
    float rl = -0.30f;
    float ux = cosf(rl) * u0x - sinf(rl) * u0y, uy = sinf(rl) * u0x + cosf(rl) * u0y;
    float el = 0.20f, D = 40.0f;
    v3 ro = {0, D * sinf(el), -D * cosf(el)};
    v3 fw = norm3(mul(ro, -1));
    v3 rt = norm3(cross3((v3){0, 1, 0}, fw));
    v3 up = cross3(fw, rt);
    v3 rd = norm3(add(fw, mul(add(mul(rt, ux), mul(up, uy)), 0.34f)));
    v3 p = ro, v = rd;
    v3 cr = cross3(p, v);
    float h2 = dot3(cr, cr);
    rgb acc = {0, 0, 0};
    float tr = 1;
    int hor = 0;
    static const float planes[3] = {-0.45f, 0.0f, 0.45f};
    static const float pw[3] = {0.45f, 1.0f, 0.45f};
    for (int i = 0; i < 700; i++) {
        float r = sqrtf(dot3(p, p));
        if (r < 1.0f) { hor = 1; break; }
        if (r > 80 && dot3(p, v) > 0) break;
        if (tr < 0.004f) break;
        float dt = clampf(0.035f * r, 0.012f, 1.5f);
        if (r < 4.5f) dt = fminf(dt, 0.02f + 0.05f * fabsf(r - 1.5f));
        v3 pn = add(p, mul(v, dt));
        for (int k = 0; k < 3; k++) {
            float y0 = p.y - planes[k], y1 = pn.y - planes[k];
            if (y0 * y1 < 0) {
                float f = y0 / (y0 - y1);
                v3 hp = add(p, mul(add(pn, mul(p, -1)), f));
                float rr = sqrtf(hp.x * hp.x + hp.z * hp.z);
                if (rr > RIN && rr < ROUT) {
                    float vv[3] = {v.x, v.y, v.z};
                    rgb c = disc(hp.x, hp.z, hp.y, vv, tfrac, (float)k * 2.7f);
                    if (ex && !ex->hit && k == 1) { ex->hit = 1; ex->rr = rr; ex->ang = g_ang; }
                    float a = alpha_of(c) * pw[k];
                    acc.r += c.r * pw[k] * tr; acc.g += c.g * pw[k] * tr; acc.b += c.b * pw[k] * tr;
                    tr *= 1 - a;
                }
            }
        }
        float r2 = r * r, r5 = r2 * r2 * fmaxf(r, 0.5f);
        v = norm3(add(v, mul(p, -1.5f * h2 / r5 * dt)));
        p = pn;
    }
    // The photon ring: a thin, bright, crisp line at the critical impact parameter.
    float b = sqrtf(h2);
    if (ex) { ex->b = b; ex->hor = hor; ex->lum = fmaxf(acc.r, fmaxf(acc.g, acc.b)); }
    float ring = expf(-powf((b - 2.598f) * 30.0f, 2)) * 0.9f + expf(-powf((b - 2.598f) * 7.0f, 2)) * 0.05f;
    rgb col = acc;
    if (TOON) return col;
    if (!hor) {
        v3 d = norm3(v);
        float dust = powf(fmaxf(fbm(d.x * 2.2f + d.z * 1.7f + 5, d.y * 3.0f + d.z * 0.6f, 2.0f, 5) * 0.5f + 0.5f, 0), 3.2f) * 0.035f;
        rgb sky = {dust * 0.60f, dust * 0.68f, dust * 0.78f};
        float m;
        if (!getenv("BH_NOMOON")) {
        rgb m1 = moon(u0x, u0y, -0.78f, 0.33f, 0.105f, 0.95f, &m);
        sky.r = lerpf(sky.r, m1.r, m); sky.g = lerpf(sky.g, m1.g, m); sky.b = lerpf(sky.b, m1.b, m);
        rgb m2 = moon(u0x, u0y, -0.575f, 0.155f, 0.019f, 0.9f, &m);
        sky.r = lerpf(sky.r, m2.r, m); sky.g = lerpf(sky.g, m2.g, m); sky.b = lerpf(sky.b, m2.b, m);
        }
        col.r += sky.r * tr + ring * 0.92f; col.g += sky.g * tr + ring * 0.96f; col.b += sky.b * tr + ring;
    }
    return col;
}

// Filmic curve: keeps the darks black and rolls the highlights off cleanly.
static float aces(float x) { x *= 0.85f; return clampf((x * (2.51f * x + 0.03f)) / (x * (2.43f * x + 0.59f) + 0.14f), 0, 1); }


static float fractf(float x) { return x - floorf(x); }
static float hash1(float x) { return fractf(sinf(x * 12.9898f) * 43758.5453f); }
static const rgb INK = {0.043f, 0.067f, 0.094f}, C1 = {0.106f, 0.153f, 0.200f}, C2 = {0.667f, 0.718f, 0.761f}, C3 = {0.910f, 0.929f, 0.945f};

// The cel version: the same bent light, drawn the way a 1980s OVA would draw it.
// Four flat tones, hard edges, ink lines running along the orbits, a double
// photon ring, four-point glints, and a Ben-Day dot screen in the corners.
static rgb toon(float u, float v, float px, float py, float tq) {
    extra_t ex = {0};
    trace(u, v, tq, &ex);
    float L = ex.lum;
    int tone = L < 0.04f ? 0 : (L < 0.15f ? 1 : (L < 0.40f ? 2 : 3));
    rgb col = tone == 0 ? INK : (tone == 1 ? C1 : (tone == 2 ? C2 : C3));
    if (ex.hor) col = INK;
    if (ex.hit && tone >= 2) {
        float line = fractf(ex.rr * 1.55f), dash = fractf(ex.ang / (2 * PI) * 13.0f);
        if (line < 0.08f && dash < 0.72f) col = INK;
    }
    // Two rings: a hairline on the true shadow edge, a bold one on the lensed rim.
    float db = fabsf(ex.b - 2.598f), dr = fabsf(ex.b - 3.78f);
    int ring = db < 0.016f || dr < 0.030f;
    if (ring) col = C3;
    else if (ex.b > 3.78f && dr < 0.075f && tone < 3) col = INK;
    int plain = (tone == 0 && !ex.hor && !ring);
    // Ben-Day screen: dots that swell towards the corners.
    if (plain) {
        float rad = sqrtf(u * u + v * v);
        float k = clampf((rad - 0.62f) * 1.5f, 0, 1);
        if (k > 0) {
            float cell = 11.0f, a = 0.7853982f;
            float ux = (px * cosf(a) + py * sinf(a)) / cell, uy = (-px * sinf(a) + py * cosf(a)) / cell;
            float dx = ux - roundf(ux), dy = uy - roundf(uy);
            if (sqrtf(dx * dx + dy * dy) < 0.5f * k * 0.95f) col = C1;
        }
    }
    // The two moons, cel shaded.
    static const float mc[2][3] = {{-0.78f, 0.33f, 0.105f}, {-0.575f, 0.155f, 0.019f}};
    for (int m = 0; m < 2; m++) {
        float qx = (u - mc[m][0]) / mc[m][2], qy = (v - mc[m][1]) / mc[m][2];
        float d = sqrtf(qx * qx + qy * qy);
        if (d < 1.0f) {
            float nz = sqrtf(fmaxf(1 - d * d, 0));
            float l = clampf((qx * 0.82f - qy * 0.30f + nz * 0.45f) * 1.15f + 0.02f, 0, 1);
            col = l > 0.58f ? C3 : (l > 0.24f ? C2 : C1);
            if (d > 0.935f) col = INK;
            if (d < 0.935f && d > 0.88f && l > 0.58f) col = C2; // a drawn rim inside the line
        }
    }
    // Four-point glints that breathe in steps.
    static const float gl[6][3] = {{0.62f, 0.30f, 1.0f}, {-0.30f, 0.37f, 0.7f}, {0.93f, -0.22f, 0.9f}, {-0.86f, -0.12f, 0.8f}, {0.33f, -0.36f, 0.6f}, {-0.1f, 0.05f, 0}};
    for (int g = 0; g < 5; g++) {
        float ph = hash1((float)g * 3.1f) * 6.28f;
        float s = gl[g][2] * 0.032f * (0.35f + 0.65f * (0.5f + 0.5f * sinf(tq * 40.0f + ph)));
        float dx = fabsf(u - gl[g][0]), dy = fabsf(v - gl[g][1]);
        if ((dx < s * 0.10f && dy < s) || (dy < s * 0.10f && dx < s * 0.8f)) col = C3;
    }
    return col;
}

int main(int argc, char **argv) {
    if (argc < 7) { fprintf(stderr, "usage: bh W H FRAMES FPS LOOP_SECONDS SS [START]\n"); return 2; }
    int W = atoi(argv[1]), H = atoi(argv[2]), frames = atoi(argv[3]);
    float fps = (float)atof(argv[4]), loop = (float)atof(argv[5]);
    int SS = atoi(argv[6]), start = argc > 7 ? atoi(argv[7]) : 0;
    if (SS < 1) SS = 1;
    if (getenv("BH_STYLE") && strcmp(getenv("BH_STYLE"), "toon") == 0) TOON = 1;
    if (getenv("BH_N0")) LOOP_N0 = atoi(getenv("BH_N0"));
    if (argc > 9) {
        GASN = atoi(argv[9]);
        FILE *gf = fopen(argv[8], "rb");
        if (!gf) { fprintf(stderr, "cannot read %s\n", argv[8]); return 2; }
        GAS = malloc((size_t)GASN * GASN * sizeof(float));
        if (fread(GAS, sizeof(float), (size_t)GASN * GASN, gf) != (size_t)GASN * GASN) { fprintf(stderr, "short gas file\n"); return 2; }
        fclose(gf);
    }
    float *img = malloc((size_t)W * H * 3 * sizeof(float));
    uint8_t *out = malloc((size_t)W * H * 3);
    for (int f = 0; f < frames; f++) {
        float tfrac = fmodf(((float)(start + f) / fps) / loop, 1.0f);
        if (TOON) { float steps = loop * 8.0f; tfrac = floorf(tfrac * steps) / steps; } // drawn on threes
        #pragma omp parallel for schedule(dynamic, 4)
        for (int y = 0; y < H; y++) {
            for (int x = 0; x < W; x++) {
                rgb s = {0, 0, 0};
                for (int j = 0; j < SS; j++) for (int i = 0; i < SS; i++) {
                    float px = x + (i + 0.5f) / SS, py = y + (j + 0.5f) / SS;
                    float u = (px - 0.5f * W) / H, v = -((py - 0.5f * H) / H);
                    rgb c = TOON ? toon(u, v, px, py, tfrac) : trace(u, v, tfrac, NULL);
                    // Clamp each sample so one bright speck cannot ring through the average.
                    if (!TOON) { c.r = fminf(c.r, 8); c.g = fminf(c.g, 8); c.b = fminf(c.b, 8); }
                    s.r += c.r; s.g += c.g; s.b += c.b;
                }
                float k = 1.0f / (SS * SS);
                float *o = img + ((size_t)y * W + x) * 3;
                o[0] = s.r * k; o[1] = s.g * k; o[2] = s.b * k;
            }
        }
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
            float *o = img + ((size_t)y * W + x) * 3;
            float u = (x + 0.5f - 0.5f * W) / H, v = (y + 0.5f - 0.5f * H) / H;
            float vig = 1 - 0.42f * sstep(0.6f, 1.45f, sqrtf(u * u + v * v));
            // Ordered dither, static, so the video encoder keeps it still.
            float dth = ((((x * 7 + y * 13) & 15) / 15.0f) - 0.5f) / 255.0f;
            for (int c = 0; c < 3; c++) {
                float t = TOON ? o[c] : powf(aces(o[c] * 1.0f), 1 / 1.9f) * vig + dth;
                out[((size_t)y * W + x) * 3 + c] = (uint8_t)(clampf(t, 0, 1) * 255.0f + 0.5f);
            }
        }
        fwrite(out, 1, (size_t)W * H * 3, stdout);
        fflush(stdout);
        fprintf(stderr, "frame %d/%d\n", f + 1, frames);
    }
    return 0;
}
