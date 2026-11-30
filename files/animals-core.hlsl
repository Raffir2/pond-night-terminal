// ASCII Animals: a living background for Windows Terminal.
//
// A port of DesignerStephen1/ascii-animals (MIT, see LICENSE-ascii-animals) from a
// stateful canvas simulation to a stateless pixel shader: every creature's path is
// a closed-form function of time, and each pixel works out only the one ASCII cell
// it sits in. Runs entirely on the GPU; terminal text is always drawn on top.
//
// This is the shared core. The shader Windows Terminal loads is a two-line file that
// picks the animal and includes this one (animals.ps1 writes it): one animal per
// compile keeps compiling well under a second, so new tabs open instantly.

SamplerState samplerState;
Texture2D shaderTexture : register(t0);
Texture2D image : register(t1); // glyphs.png (experimental.pixelShaderImagePath)

// MOTION (`animals set motion ...`): how often the picture moves, which is what the cost hangs on.
//   0 smooth  redrawn on every monitor refresh
//   1 eco     moves whenever the terminal repaints anyway (cursor blink, typing, output)
//   2 still   a frozen picture
#ifndef MOTION
#define MOTION 0
#endif
#ifndef STILL_AT
#define STILL_AT 60.0      // the moment the still picture shows (seconds into the scene)
#endif

#if MOTION == 1
// Windows Terminal redraws on every refresh only if the shader uses the FIRST variable of this
// buffer: that is how it detects "this shader animates". Here a variable that is never read
// comes first and the real ones keep their places in memory, so Time still arrives with every
// frame, but no frames are drawn just for the animals.
cbuffer PixelShaderSettings {
    float  NotRead    : packoffset(c1.w); // alpha of the background colour
    float  Time       : packoffset(c0.x); // seconds, wraps every 1000 s
    float  Scale      : packoffset(c0.y); // DPI scale
    float2 Resolution : packoffset(c0.z); // px
    float3 Background : packoffset(c1.x); // premultiplied rgb
};
#else
cbuffer PixelShaderSettings {
    float  Time;       // seconds, wraps every 1000 s
    float  Scale;      // DPI scale
    float2 Resolution; // px
    float4 Background; // premultiplied rgba
};
#endif

// -- settings -------------------------------------------------------------
#ifndef ANIMAL
#define ANIMAL 1           // 0 butterfly, 1 koi, 2 jellyfish, 3 dragonfly, 4 frog, 5 crane, 6 crab
#endif
#ifndef BORN
#define BORN 0.0           // Time (mod 1000) when this shader was switched in: animals fade in from here
#endif
// The first four come from your settings (`animals set intensity 0.4` ...): animals.ps1 writes
// them into the wrapper file, these are the defaults.
#ifndef INTENSITY
#define INTENSITY 0.62     // how strongly the animals show through (0..1)
#endif
#ifndef DENSITY
#define DENSITY 0.7        // population, relative to the original
#endif
#ifndef SPEED
#define SPEED 1.0
#endif
#ifndef TEXT_HALO
#define TEXT_HALO 0.9      // how much animals fade near text (0..1)
#endif
#define FADE 2.5          // seconds of fade in / out
#define MAXN 26            // hard cap on creatures per screen (performance)

// -- constants ------------------------------------------------------------
#define PI 3.14159265
#define TAU 6.28318531

#define INK_SCALE 0
#define INK_DARK 1
#define INK_SPOT 2
#define INK_SHIMMER 3
#define INK_GLASS 4
#define INK_GLOW 5
#define INK_BODY 6
#define INK_LIT 7

#define CELL_NONE 0
#define CELL_SOLID 1
#define CELL_SOFT 2

// glyph ids = slots in glyphs.png (see make_atlas.py)
#define G_SP 0
#define G_DOT 1
#define G_COLON 2
#define G_SEMI 3
#define G_PLUS 4
#define G_EQ 5
#define G_STAR 6
#define G_PCT 7
#define G_HASH 8
#define G_AT 9
#define G_O 10
#define G_8 11
#define G_DASH 12
#define G_BSL 13
#define G_BAR 14
#define G_SL 15
#define G_APO 16
#define G_COMMA 17
#define G_TICK 18
#define G_BULLET 19
#define G_LBRACE 20
#define G_RBRACE 21
#define G_TILDE 22
#define G_SECT 23

// A glyph set: count in bits 0-2, then 5 bits per glyph. 0 = the ink kind's default.
#define GS1(a) (1u | ((uint)(a) << 3))
#define GS2(a, b) (2u | ((uint)(a) << 3) | ((uint)(b) << 8))
#define GS3(a, b, c) (3u | ((uint)(a) << 3) | ((uint)(b) << 8) | ((uint)(c) << 13))
#define GS4(a, b, c, d) (4u | ((uint)(a) << 3) | ((uint)(b) << 8) | ((uint)(c) << 13) | ((uint)(d) << 18))

#define SET_DARK GS3(G_HASH, G_PCT, G_AT)
#define SET_SPOT GS2(G_O, G_STAR)
#define SET_BODY GS3(G_8, G_HASH, G_AT)
#define SET_GLOW GS4(G_DOT, G_COLON, G_PLUS, G_STAR)
#define SET_EDGE_HEAVY GS2(G_COLON, G_SEMI)
#define SET_EDGE_LIGHT GS4(G_DOT, G_APO, G_COMMA, G_TICK)
#define SET_LIT GS3(G_DOT, G_COLON, G_STAR)

int gsAt(uint s, uint i) { return (int)((s >> (3u + 5u * (i % max(s & 7u, 1u)))) & 31u); }

// -- per-animal tuning (the original defaults) ------------------------------
//                                 butterfly  koi     jelly   dragonfly frog    crane   crab
static const float A_AREA[7]     = { 48000,   75000,  95000,  150000,   75000,  55000,  70000 };
static const float A_SCALE[7]    = { 1.0,     1.15,   1.6,    2.1,      0.95,   1.45,   0.8 };
static const float A_SPEED[7]    = { 90,      50,     55,     70,       80,     85,     95 };
static const float A_TSPEED[7]   = { 1.05,    1.6,    1.05,   1.0,      1.0,    1.5,    1.0 };
static const float A_DENSITY[7]  = { 1.05,    1.6,    1.0,    2.1,      1.3,    0.8,    1.8 };
static const float A_SIZE[7]     = { 1.25,    1.0,    1.0,    1.0,      1.2,    1.0,    1.0 };
static const float A_FARTHEST[7] = { 0.18,    0.33,   0.3,    0.32,     0.35,   0.35,   0.25 };
static const float A_FARBIAS[7]  = { 1.7,     1.3,    1.4,    3.0,      1.4,    1.3,    0.7 };
static const float A_FOG[7]      = { 0.75,    0.64,   0.75,   0.26,     0.0,    0.75,   0.12 };
static const float A_SHIMMER[7]  = { 0.3,     0.35,   0.3,    0.3,      0.15,   0.1,    0.1 };
static const float A_SPARKLE[7]  = { 0.12,    0.08,   0.1,    0.18,     0.05,   0.04,   0.03 };
static const float A_DETAIL[7]   = { 1.3,     1.3,    1.3,    1.3,      1.3,    1.7,    1.7 };
static const float A_REACH[7]    = { 0.8,     0.75,   2.1,    0.8,      1.25,   0.7,    0.62 };

static const float3 SPARKLES[3] = { float3(255, 255, 255), float3(228, 246, 255), float3(200, 244, 255) };

// -- per-pixel state -------------------------------------------------------
static float  gT;       // local time in the current animal's slot
static float2 gCS;      // cell size, px
static int2   gCI;      // this pixel's cell
static float2 gCC;      // this cell's centre, px
static float3 gBg;      // terminal background, 0..255
static float  gFog, gShimmer, gSparkle;
static float2 gDir, gNrm; // course direction and its normal
static float  gAMin, gAMax, gPMin, gPMax;

struct Ink  { float3 c; int kind; uint glyphs; float au; float av; };
struct Cell { int flag; float3 fill; float3 col; int glyph; };
struct Pose { float2 p; float heading; float span; float depth; int id; };

// -- helpers ---------------------------------------------------------------
uint hash3u(int x, int y, int z) {
    uint h = ((uint)x * 374761393u) ^ ((uint)y * 668265263u) ^ ((uint)z * 1442695041u);
    h = (h ^ (h >> 13)) * 1274126177u;
    h ^= h >> 16;
    return h;
}
float hash3(int x, int y, int z) { return (float)(hash3u(x, y, z) >> 8) * (1.0 / 16777216.0); }

float sstep(float e0, float e1, float x) { float t = saturate((x - e0) / (e1 - e0)); return t * t * (3 - 2 * t); }
float angleDiff(float a, float b) { float d = fmod(b - a, TAU); if (d > PI) d -= TAU; if (d < -PI) d += TAU; return d; }
float3 fade(float3 c, float f) { return c + (gBg - c) * f; }
float fogFor(float depth) { return (1 - depth) * gFog; }
void setInk(inout Ink k, float3 c, int kind, uint glyphs) { k.c = c; k.kind = kind; k.glyphs = glyphs; }

float2 toWorld(Pose p, float u, float v) {
    float c = cos(p.heading), s = sin(p.heading);
    return p.p + float2(u * c - v * s, u * s + v * c) * p.span;
}

bool inCell(float2 q) { return all((int2)floor(q / gCS) == gCI); }

int lineGlyph(float angle) {
    float a = fmod(angle, PI);
    if (a < 0) a += PI;
    return (a < PI / 8 || a >= 7 * PI / 8) ? G_DASH : a < 3 * PI / 8 ? G_BSL : a < 5 * PI / 8 ? G_BAR : G_SL;
}

// A line of glyphs from a to b: marks this cell if the segment runs through it.
void drawLine(float2 a, float2 b, float3 color, float fog, int tip, inout Cell c) {
    if (c.flag == CELL_SOLID) return;
    float2 d = b - a;
    float t = saturate(dot(gCC - a, d) / max(dot(d, d), 1e-4));
    float2 e = abs(gCC - (a + d * t));
    if (e.x > gCS.x * 0.5 || e.y > gCS.y * 0.5) return;
    c.flag = CELL_SOFT;
    c.col = fade(color, fog);
    c.glyph = (tip >= 0 && inCell(b)) ? tip : lineGlyph(atan2(d.y, d.x));
}

void lineBody(Pose p, float u0, float v0, float u1, float v1, float3 color, int tip, inout Cell c) {
    drawLine(toWorld(p, u0, v0), toWorld(p, u1, v1), color, fogFor(p.depth), tip, c);
}

void drawDot(float2 q, int glyph, float3 color, float fog, inout Cell c) {
    if (c.flag == CELL_SOLID || !inCell(q)) return;
    c.flag = CELL_SOFT;
    c.col = fade(color, fog);
    c.glyph = glyph;
}

void drawSpot(float2 q, int glyph, float3 color, float3 fill, float fog, inout Cell c) {
    if (!inCell(q)) return;
    c.flag = CELL_SOLID;
    c.fill = fade(fill, fog);
    c.col = fade(color, fog);
    c.glyph = glyph;
}

// -- the course: everyone crosses the screen on one heading and re-enters upstream --
// Places a creature `travel` px along its lap; each lap gets its own lane across the course.
float2 placeOnCourse(int id, float travel, float margin, float perp, out float aLocal, out float pLane) {
    float L = gAMax - gAMin + 2 * margin;
    float x = travel + hash3(id, 2, 1) * L;
    float lap = floor(x / L);
    aLocal = gAMin - margin + (x - lap * L);
    pLane = lerp(gPMin, gPMax, hash3(id, (int)lap, 3));
    return gDir * aLocal + gNrm * (pLane + perp);
}
float courseAngle() { return atan2(gDir.y, gDir.x); }

// A window of 0..1 that opens now and then: glides, rests.
float glideWindow(int id, float t, float slotLen, float chance, float durMin, float durMax) {
    float x = t / slotLen + hash3(id, 91, 5);
    float k = floor(x);
    float f = (x - k) * slotLen;
    if (hash3(id, (int)k, 17) > chance) return 0;
    float start = 0.25 * slotLen * hash3(id, (int)k, 19);
    float dur = lerp(durMin, durMax, hash3(id, (int)k, 23));
    return sstep(start, start + 0.25, f) * (1 - sstep(start + dur, start + dur + 0.25, f));
}

// == samplers: is body point (u, v) / screen point q inside the animal? ======

// -- butterfly --
float lobeReach(float from, float to, float reach, float peak, float rnd, float scallop, float t) {
    if (t <= 0 || t >= 1) return 0;
    float s = t < peak ? (t / peak) * 0.5 : 0.5 + ((t - peak) / (1 - peak)) * 0.5;
    float R = reach * pow(max(sin(PI * s), 1e-5), rnd);
    return R * (1 - scallop * (0.5 + 0.5 * cos(t * PI * 14)));
}
bool inLobe(bool fore, float du, float vw, out float lt, out float lr) {
    float from = fore ? -0.3 : -1.45, to = fore ? 1.0 : 0.15;
    float phi = atan2(du, vw);
    lt = (phi - from) / (to - from);
    float R = fore ? lobeReach(from, to, 0.56, 0.55, 0.5, 0, lt) : lobeReach(from, to, 0.44, 0.48, 0.42, 0.04, lt);
    float r = length(float2(du, vw));
    lr = r / max(R, 1e-5);
    return r <= R;
}
float bodyHalfWidth(float u) {
    if (u > 0.17 || u < -0.32) return 0;
    if (u > 0.11) return sqrt(max(0, 0.03 * 0.03 - (u - 0.14) * (u - 0.14)));
    if (u > -0.04) return 0.034;
    return 0.03 * (1 - 0.6 * ((-0.04 - u) / 0.28));
}
bool sButterfly(Pose P, float open, float u, float v, inout Ink k) {
    float av = abs(v);
    float bw = bodyHalfWidth(u);
    if (bw > 0 && av * P.span <= max(bw * P.span, gCS.x * 0.4)) { setInk(k, float3(30, 30, 42), INK_BODY, 0); return true; }
    float vw = av / open;
    float t, r;
    bool fore = true;
    if (!inLobe(true, u - 0.06, vw, t, r)) {
        fore = false;
        if (!inLobe(false, u + 0.02, vw, t, r)) return false;
    }
    if (r > 0.86) {
        if (fore && r < 0.95 && abs(frac(t * 5) - 0.5) < 0.14) setInk(k, float3(236, 240, 255), INK_SPOT, 0);
        else setInk(k, float3(22, 28, 62), INK_DARK, 0);
    } else if (r < 0.08) setInk(k, float3(26, 44, 110), INK_DARK, 0);
    else if (fore && t > 0.9) setInk(k, float3(30, 50, 120), INK_DARK, 0);
    else setInk(k, float3(50 + 70 * r, 135 + 60 * r, 255), INK_SHIMMER, 0);
    return true;
}

// -- koi --
#define NODES 10
static float2 gSpine[NODES];
static float  gArc[NODES];

float koiHalfWidth(float s) {
    if (s < 0.12) return 0.1 * pow(max(sin(((s / 0.12) * PI) / 2), 1e-5), 0.6);
    if (s < 0.35) return 0.1 + 0.016 * sin(((s - 0.12) / 0.23) * (PI / 2));
    if (s < 0.82) return 0.116 - 0.088 * sstep(0.35, 0.82, s);
    return 0.028 + ((s - 0.82) / 0.18) * 0.1;
}
float blotch(float s, float a, float seed) {
    return sin(s * 11 + seed) * cos(a * 22 + seed * 1.3) + 0.6 * sin(s * 23 + a * 15 + seed * 2.1) + 0.35 * sin(s * 5 - seed * 0.7);
}
bool sKoi(Pose P, float variety, float finBeat, float2 q, inout Ink k) {
    float L = P.span;
    float total = max(gArc[NODES - 1], 1e-3);
    float best = 1e20, s = 0, a = 0, past = 0;
    [loop] for (int i = 0; i < NODES - 1; i++) {
        float2 A = gSpine[i];
        float2 sv = gSpine[i + 1] - A;
        float len2 = max(dot(sv, sv), 1e-4);
        float2 d = q - A;
        float raw = dot(d, sv) / len2;
        float qq = saturate(raw);
        float sl = sqrt(len2);
        float cr = sv.x * d.y - sv.y * d.x;
        if (i == NODES - 2 && raw > 1) {
            float across = abs(cr) / sl;
            if (across * across < best) { best = across * across; s = 1; past = ((raw - 1) * sl) / L; a = (across / L) * (cr >= 0 ? 1 : -1); }
            continue;
        }
        float2 e = d - sv * qq;
        float d2 = dot(e, e);
        if (d2 < best) { best = d2; s = (gArc[i] + qq * sl) / total; a = (sqrt(d2) / L) * (cr >= 0 ? 1 : -1); past = 0; }
    }
    float aa = abs(a);
    float w = koiHalfWidth(s);
    k.au = s;
    k.av = a;
    if (past > 0) return false;
    const float3 FIN = float3(236, 226, 214), WHITE = float3(244, 240, 230), RED = float3(222, 66, 40), BLACK = float3(34, 34, 40);
    bool pect = s > 0.17 && s < 0.34 && aa < w + 0.1 * finBeat * sin(((s - 0.17) / 0.17) * PI);
    bool pelvic = s > 0.48 && s < 0.6 && aa < w + 0.05 * sin(((s - 0.48) / 0.12) * PI);
    if (aa > w) { if (pect || pelvic) { setInk(k, FIN, INK_GLASS, GS2(G_DASH, G_EQ)); return true; } return false; }
    if (s > 0.82) {
        if (s > 0.93 && aa < ((s - 0.93) / 0.07) * 0.06) return false;
        setInk(k, FIN, INK_GLASS, s > 0.9 ? GS2(G_SL, G_BSL) : GS1(G_EQ));
        return true;
    }
    float seed = P.id * 1.37;
    bool patch = blotch(s, a, seed) > 0.25;
    int vt = (int)variety;
    if (vt == 0) { setInk(k, patch && s < 0.8 ? RED : WHITE, INK_SCALE, 0); }
    else if (vt == 1) {
        if (hash3((int)round(s * 30), (int)round(a * 60), P.id) > 0.9 && s > 0.15) setInk(k, BLACK, INK_DARK, 0);
        else setInk(k, patch && s < 0.8 ? RED : WHITE, INK_SCALE, 0);
    } else if (vt == 2) {
        if (blotch(s, a, seed + 4) > 0.55) setInk(k, WHITE, INK_SCALE, 0);
        else if (patch) setInk(k, RED, INK_SCALE, 0);
        else setInk(k, BLACK, INK_DARK, GS2(G_PCT, G_HASH));
    } else if (vt == 3) { setInk(k, float3(238, 182, 64), INK_SHIMMER, 0); }
    else {
        float across = aa / w;
        setInk(k, float3(236 * (1 - 0.15 * across), 124 * (1 - 0.15 * across), 44), INK_SHIMMER, 0);
    }
    return true;
}

// -- jellyfish --
bool sJellyHalo(float sq, float flash, float u, float v, inout Ink k) {
    float a = 0.32 * (1 + 0.14 * sq), b = 0.3 * (1 - 0.2 * sq), u0 = -0.04;
    float h = 1.3 * (1 + 0.18 * flash);
    float r = length(float2((u - u0) / (a * h), v / (b * h)));
    if (r < 1 && u > u0 - 0.08) { setInk(k, float3(255, 200, 240), INK_GLOW, GS1(G_DOT)); return true; }
    return false;
}
bool sJellyBell(Pose P, float sq, float u, float v, inout Ink k) {
    float a = 0.32 * (1 + 0.14 * sq), b = 0.3 * (1 - 0.2 * sq), u0 = -0.04;
    float du = (u - u0) / a, dv = v / b;
    float r2 = du * du + dv * dv;
    float margin = u0 - 0.04 * dv * dv;
    const float3 RIM = float3(255, 200, 240);
    if (r2 > 1 || u < margin) {
        if (abs(dv) > 1 || u > margin || u < margin - 0.04) return false;
        float lobe = 0.04 * sin(frac((dv + 1) * 5.5) * PI);
        if (u > margin - lobe) { setInk(k, float3(255, 214, 244), INK_LIT, GS1(G_O)); return true; }
        return false;
    }
    float r = sqrt(r2);
    if (r > 0.88) { setInk(k, RIM, INK_LIT, GS2(G_COLON, G_SEMI)); return true; }
    float th = atan2(dv, du);
    if (du > 0.3) {
        float gu = round(du * 11), gv = round(dv * 13);
        bool nearDot = length(float2(du * 11 - gu, dv * 13 - gv)) < 0.32;
        if (nearDot && hash3((int)gu, (int)gv, P.id) > 0.45) { setInk(k, float3(255, 240, 250), INK_LIT, GS2(G_DOT, G_APO)); return true; }
    }
    if (r > 0.35 && frac((th / PI) * 6) < 0.1) { setInk(k, RIM, INK_LIT, GS1(G_BAR)); return true; }
    float glow = 0.75 + 0.25 * max(saturate(du), r * r);
    float3 c = lerp(float3(232, 56, 182), float3(255, 168, 230), saturate(du) * 0.8);
    setInk(k, c * glow, INK_LIT, GS2(G_SP, G_DOT));
    return true;
}

// -- dragonfly --
bool onDWing(bool fore, float u, float vw, out float hs, out float hx) {
    float wu = fore ? 0.11 : 0.06, wv = 0.02, ang = fore ? 0.08 : -0.05, len = fore ? 0.5 : 0.48, wid = fore ? 0.062 : 0.07, broad = fore ? 0 : 0.5;
    float du = u - wu, dv = vw - wv;
    float sa = sin(ang), ca = cos(ang);
    hs = (du * sa + dv * ca) / len;
    hx = 0;
    if (hs < 0 || hs > 1) return false;
    float across = du * ca - dv * sa;
    float half = wid * pow(max(sin(PI * (0.1 + 0.9 * hs)), 1e-5), 0.45) * (1 + broad * (1 - hs) * (1 - hs));
    if (abs(across) > half) return false;
    hx = across / half;
    return true;
}
bool sDragonfly(Pose P, float phase, float u, float v, inout Ink k) {
    float av = abs(v);
    float S = P.span;
    float tu = (u - 0.12) / 0.07, tv = av / 0.046;
    if (tu * tu + tv * tv <= 1) { setInk(k, frac((u + av) * 22) < 0.5 ? float3(96, 232, 130) : float3(28, 70, 44), INK_LIT, GS2(G_HASH, G_8)); return true; }
    if (u < 0.06 && u > -0.74) {
        float half = max(0.017 - 0.006 * ((0.06 - u) / 0.8), gCS.x * 0.38 / S);
        if (av <= half) {
            if (u < -0.66) { setInk(k, float3(18, 40, 28), INK_DARK, 0); return true; }
            float sg = frac(u * 20);
            if (sg < 0.1) setInk(k, float3(200, 255, 220), INK_LIT, GS1(G_DASH));
            else if (sg < 0.45) setInk(k, float3(50, 220, 120), INK_LIT, GS1(G_EQ));
            else setInk(k, float3(24, 72, 46), INK_LIT, GS2(G_COLON, G_EQ));
            return true;
        }
    }
    float glintAt = frac(phase / TAU);
    int tick = (int)floor(gT * 24);
    float side = v >= 0 ? 1 : -1;
    // which wing (forewing over hindwing), then one classification for both
    float s, x;
    bool fore = onDWing(true, u, av / (0.86 + 0.14 * cos(phase)), s, x);
    if (!fore && !onDWing(false, u, av / (0.86 + 0.14 * cos(phase + 1.7)), s, x)) return false;
    float ang = fore ? 0.08 : -0.05;
    float3 col = float3(226, 236, 214); // vein
    int kind = INK_GLOW;
    uint gl;
    if (s > 0.82 && s < 0.9 && x > 0.35) { col = float3(176, 70, 40); kind = INK_LIT; gl = GS1(G_HASH); }
    else if (x > 0.72) { col = float3(236, 168, 70); gl = GS1(lineGlyph(P.heading + atan2(side * cos(ang), sin(ang)))); }
    else if (abs(s - glintAt) < 0.05 && hash3((int)round(u * 60), (int)round(v * 60), tick) > 0.45) { col = 255; gl = GS2(G_STAR, G_PLUS); }
    else {
        bool lengthwise = abs(x + 0.15) < 0.09 || abs(x - 0.35) < 0.07 || x < -0.85 || s > 0.97;
        bool cross = frac(s * 9) < 0.09;
        if (lengthwise) gl = GS1(cross ? G_PLUS : lineGlyph(P.heading + atan2(side * cos(ang), sin(ang))));
        else if (cross) gl = GS1(lineGlyph(P.heading + atan2(-side * sin(ang), cos(ang))));
        else if (s < 0.18) { col = float3(90, 220, 140); kind = INK_GLASS; gl = GS1(G_DOT); }
        else if (hash3((int)round(u * 50), (int)round(v * 50), P.id) > 0.6) gl = GS1(G_DOT);
        else return false;
    }
    setInk(k, col, kind, gl);
    return true;
}

// -- frog --
static const float2 HIND_REST[4]  = { float2(-0.16, 0.11), float2(0.0, 0.22), float2(-0.19, 0.25), float2(-0.04, 0.31) };
static const float2 HIND_KICK[4]  = { float2(-0.17, 0.09), float2(-0.38, 0.15), float2(-0.56, 0.13), float2(-0.68, 0.15) };
static const float  HIND_RADII[3] = { 0.056, 0.04, 0.026 };
static const float2 FRONT_REST[3]  = { float2(0.06, 0.1), float2(0.09, 0.19), float2(0.18, 0.2) };
static const float2 FRONT_AIR[3]   = { float2(0.06, 0.1), float2(0.02, 0.16), float2(-0.06, 0.15) };
static const float2 FRONT_REACH[3] = { float2(0.08, 0.11), float2(0.16, 0.19), float2(0.27, 0.19) };
static const float  FRONT_RADII[2] = { 0.028, 0.022 };
static float2 gHind[4];
static float2 gFront[3];

float segDist(float2 p, float2 a, float2 b, out float t) {
    float2 d = b - a;
    t = saturate(dot(p - a, d) / max(dot(d, d), 1e-8));
    return length(p - a - d * t);
}
bool spotted(float u, float v, float cell, float radius, int seed) {
    float gu = u / cell, gv = v / cell;
    float cu = floor(gu), cv = floor(gv);
    float jx = 0.25 + 0.5 * hash3((int)cu, (int)cv, seed);
    float jy = 0.25 + 0.5 * hash3((int)cu, (int)cv, seed + 11);
    float r = (radius / cell) * (0.6 + 0.6 * hash3((int)cu, (int)cv, seed + 23));
    float dx = gu - cu - jx, dy = gv - cv - jy;
    return dx * dx + dy * dy < r * r;
}
float frogHalfWidth(float u, float breathe) {
    float t1 = (u + 0.1) / 0.18, t2 = (u - 0.12) / 0.18;
    float trunk = 0.155 * sqrt(max(0, 1 - t1 * t1));
    float head = 0.15 * breathe * sqrt(max(0, 1 - t2 * t2));
    if (u > 0.18) { float t3 = (u - 0.18) / 0.12; head *= 1 - 0.5 * t3 * t3; }
    return max(trunk, head);
}
bool sFrog(Pose P, float breathe, float u, float v, inout Ink k) {
    float av = abs(v);
    float hw = frogHalfWidth(u, breathe);
    const float3 SKIN = float3(104, 184, 76);
    if (av <= hw && u > -0.29 && u < 0.3) {
        if (abs(av - 0.11) < 0.012 && u > -0.22 && u < 0.14) { setInk(k, float3(206, 226, 150), INK_LIT, 0); return true; }
        if (u < 0.1) {
            if (spotted(u, v, 0.085, 0.024, P.id)) { setInk(k, float3(30, 70, 30), INK_DARK, 0); return true; }
            if (spotted(u, v, 0.085, 0.036, P.id)) { setInk(k, float3(190, 222, 130), INK_LIT, 0); return true; }
        }
        float g = 0.9 + 0.2 * (1 - av / max(hw, 1e-3));
        setInk(k, SKIN * g, INK_LIT, 0);
        return true;
    }
    float2 foot = gHind[3], ankle = gHind[2];
    float dir = atan2(foot.y - ankle.y, foot.x - ankle.x);
    float off = atan2(av - foot.y, u - foot.x) - dir;
    if (length(float2(u - foot.x, av - foot.y)) < 0.06 && abs(atan2(sin(off), cos(off))) < 0.5) { setInk(k, float3(120, 190, 90), INK_GLASS, GS1(G_DOT)); return true; }
    float2 p = float2(u, av);
    float t;
    [unroll] for (int i = 0; i < 3; i++) {
        if (segDist(p, gHind[i], gHind[i + 1], t) <= HIND_RADII[i] * (1 - 0.25 * t)) {
            float st = (i + t) / 3.0;
            if (frac(st * 4.5) < 0.3) setInk(k, float3(36, 80, 32), INK_DARK, 0); else setInk(k, float3(92, 164, 66), INK_LIT, 0);
            return true;
        }
    }
    [unroll] for (int j = 0; j < 2; j++) {
        if (segDist(p, gFront[j], gFront[j + 1], t) <= FRONT_RADII[j] * (1 - 0.25 * t)) {
            float st = (j + t) / 2.0;
            if (frac(st * 4.5) < 0.3) setInk(k, float3(36, 80, 32), INK_DARK, 0); else setInk(k, float3(92, 164, 66), INK_LIT, 0);
            return true;
        }
    }
    return false;
}

// -- crane --
#define C_ROOT 0.045
#define C_WRIST 0.25
#define C_TIP 0.5
bool inEllipse(float u, float v, float cu, float cv, float a, float b) { float x = (u - cu) / a, y = (v - cv) / b; return x * x + y * y <= 1; }
bool onCraneWing(float u, float vw, out float ws, out float wq) {
    ws = 0; wq = 0;
    if (vw < C_ROOT || vw > C_TIP) return false;
    float s = (vw - C_ROOT) / (C_TIP - C_ROOT);
    float le = 0.12 + 0.03 * s - 0.09 * s * s;
    float te0 = (-0.075 + 0.03 * s) * 1.2;
    if (s < 0.78) te0 += 0.012 * (0.5 + 0.5 * cos(s * TAU * 9));
    float te = s > 0.72 ? lerp(te0, le - 0.015, pow((s - 0.72) / 0.28, 1.4)) : te0;
    if (u > le || u < te) return false;
    float q = (u - te) / (le - te);
    if (s > 0.78 && q < 0.92 && frac(q * 6) < 0.24) return false;
    ws = s; wq = q;
    return true;
}
bool sCrane(Pose P, float open, float u, float v, inout Ink k) {
    float av = abs(v);
    float S = P.span;
    float neckW = max(0.018, gCS.x * 0.45 / S), headR = max(0.032, gCS.x * 0.6 / S);
    const float3 WHITE = float3(236, 238, 242), BLACK = float3(32, 32, 38);
    if (length(float2(u - 0.44, av)) < headR) { setInk(k, BLACK, INK_DARK, 0); return true; }
    if (u > 0.12 && u < 0.43 && av < neckW) { if (u > 0.28) setInk(k, float3(78, 78, 92), INK_DARK, 0); else setInk(k, WHITE, INK_SCALE, 0); return true; }
    float tb = max(0, -0.12 - u);
    if (inEllipse(u, av, -0.19, 0, 0.08, 0.045 + 0.4 * pow(tb, 1.2))) { setInk(k, WHITE, INK_SCALE, 0); return true; }
    if (inEllipse(u, av, 0, 0, 0.16, 0.055)) { setInk(k, WHITE, INK_SCALE, 0); return true; }
    if (av <= C_ROOT) return false;
    // even stroke: the arm and hand open alike, no sweep
    float wristV = C_ROOT + (C_WRIST - C_ROOT) * open;
    float fv = av <= wristV ? C_ROOT + (av - C_ROOT) / open : C_WRIST + (av - wristV) / open;
    float ws, wq;
    if (!onCraneWing(u, fv, ws, wq)) return false;
    if (wq < 0.42 && ws < 0.7) { setInk(k, BLACK, INK_DARK, 0); return true; }
    setInk(k, WHITE * (0.9 + 0.1 * wq), INK_SCALE, 0);
    return true;
}

// -- crab --
bool sCrab(Pose P, float u, float v, inout Ink k) {
    float av = abs(v);
    float su = abs(u / 0.17), sv = av / 0.27;
    float teeth = u > 0.06 ? 0.06 * (0.5 + 0.5 * cos(sv * PI * 7)) : 0;
    const float3 FLECK = float3(140, 46, 32), CLAW = float3(214, 92, 56);
    if (pow(su, 2.2) + pow(sv, 2.4) <= 1 - teeth) {
        if (spotted(u, v, 0.05, 0.012, P.id)) { setInk(k, FLECK, INK_DARK, 0); return true; }
        if (abs(av - 0.08) < 0.01 && u > -0.08 && u < 0.05) { setInk(k, FLECK, INK_DARK, GS1(G_BAR)); return true; }
        setInk(k, inEllipse(u, av, 0.01, 0, 0.1, 0.13) ? float3(232, 132, 92) : float3(204, 82, 52), INK_SCALE, 0);
        return true;
    }
    float t;
    if (segDist(float2(u, av), float2(0.12, 0.17), float2(0.26, 0.25), t) < 0.034) { setInk(k, CLAW, INK_SCALE, 0); return true; }
    float cu = 0.34, cv = 0.19, ang = 0.55;
    float lx = (u - cu) * cos(ang) - (av - cv) * sin(ang);
    float ly = (u - cu) * sin(ang) + (av - cv) * cos(ang);
    if ((lx / 0.09) * (lx / 0.09) + (ly / 0.055) * (ly / 0.055) <= 1) {
        if (lx > 0.02 && abs(ly) < 0.15 * (lx - 0.02)) return false;
        if (lx > 0.06) setInk(k, float3(60, 30, 30), INK_DARK, 0); else setInk(k, CLAW, INK_SCALE, 0);
        return true;
    }
    return false;
}

// -- dispatch --
// part: which silhouette of the animal (jellyfish: 0 halo, 1 bell). A: per-creature animation state.
bool sampleAt(int animal, int part, Pose P, float4 A, float2 q, inout Ink k) {
    float2 d = q - P.p;
    float hc = cos(P.heading), hs = sin(P.heading);
    float u = (d.x * hc + d.y * hs) / P.span;
    float v = (d.y * hc - d.x * hs) / P.span;
    k.glyphs = 0;
    k.au = u;
    k.av = v;
#if ANIMAL == 0
    return sButterfly(P, A.x, u, v, k);
#elif ANIMAL == 1
    return sKoi(P, A.x, A.y, q, k);
#elif ANIMAL == 2
    if (part == 0) return sJellyHalo(A.y, A.z, u, v, k);
    return sJellyBell(P, A.y, u, v, k);
#elif ANIMAL == 3
    return sDragonfly(P, A.x, u, v, k);
#elif ANIMAL == 4
    return sFrog(P, A.x, u, v, k);
#elif ANIMAL == 5
    return sCrane(P, A.x, u, v, k);
#else
    return sCrab(P, u, v, k);
#endif
}

// == creatures ==================================================================
// Each animal: make() works out where it is and how it moves (closed form in time),
// pre() / post() draw its lines and dots, and one shared shape() call rasterises
// its silhouette. Keeping a single shape() call site keeps the compiled shader small.

struct Creature {
    Pose P;
    float4 A;     // animation state handed to the sampler
    float4 B;     // extra state for pre/post
    float reach, light, tilt, fog;
    bool on;      // anywhere near this cell?
};

Creature blank(int id, float depth, float span) {
    Creature k;
    k.P.p = 0; k.P.heading = 0; k.P.span = span; k.P.depth = depth; k.P.id = id;
    k.A = 0; k.B = 0;
    k.reach = 0.75; k.light = 1; k.tilt = 0; k.fog = fogFor(depth);
    k.on = false;
    return k;
}
bool near(float2 p, float r) { return all(abs(gCC - p) <= r + gCS); }

// -- butterfly: steady flight, flapping with glides --
Creature makeButterfly(int id, float depth, float span, float cruise) {
    Creature k = blank(id, depth, span);
    float aL, pL;
    float2 pos = placeOnCourse(id, cruise * gT, span * 0.9, 0, aL, pL);
    if (!near(pos, span)) return k;
    float phase = hash3(id, 4, 4) * TAU + gT * TAU * 2.6 * 1.1;
    float glide = glideWindow(id, gT, 3.0, 0.55, 0.5, 1.4);
    float beat = pow(0.5 + 0.5 * cos(phase), 0.8);
    float open = 0.1 + 0.9 * (beat * (1 - glide) + 0.96 * glide);
    k.P.p = pos;
    k.P.heading = courseAngle() + 0.06 * sin(phase);
    k.A = float4(max(0.08, open), 0, 0, 0);
    k.reach = 0.75; k.light = 0.6 + 0.4 * open; k.tilt = open * 3;
    k.on = true;
    return k;
}
void postButterfly(Creature k, inout Cell c) {
    float sw = 0.012 * sin(gT * 3 + k.P.id);
    int tip = k.P.span / Scale > 120 ? G_O : -1;
    lineBody(k.P, 0.16, -0.012, 0.37 + sw, -(0.12 + sw), float3(150, 160, 200), tip, c);
    lineBody(k.P, 0.16, 0.012, 0.37 + sw, 0.12 + sw, float3(150, 160, 200), tip, c);
}

// -- koi: the path meanders in lazy S-curves and the spine follows it --
Creature makeKoi(int id, float depth, float span, float cruise) {
    Creature k = blank(id, depth, span);
    float L = span;
    float aL, pL;
    float2 head = placeOnCourse(id, cruise * gT, span * 1.3, 0, aL, pL);
    if (!near(head, 1.1 * span)) return k;
    float om = TAU / (18.0 * cruise);
    float amp = 0.245 / om;
    float ph = hash3(id, 9, 9) * TAU;
    float seg = L / (NODES - 1);
    float phase = hash3(id, 4, 4) * TAU + gT * (2 + cruise / Scale / 25);
    float2 n[NODES];
    [unroll] for (int i = 0; i < NODES; i++) {
        float a = aL - i * seg;
        n[i] = gDir * a + gNrm * (pL + amp * sin(a * om + ph));
    }
    // travelling wave, growing toward the tail
    [unroll] for (int j = 0; j < NODES; j++) {
        float s = j / (float)(NODES - 1);
        float2 tg = normalize(n[max(0, j - 1)] - n[min(NODES - 1, j + 1)]);
        float off = L * 0.06 * pow(s, 1.6) * sin(phase - s * 4.5);
        gSpine[j] = n[j] + float2(-tg.y, tg.x) * off;
        gArc[j] = 0;
        if (j > 0) gArc[j] = gArc[j - 1] + length(gSpine[j] - gSpine[j - 1]);
    }
    float2 hd = n[0] - n[1];
    k.P.p = gSpine[NODES / 2];
    k.P.heading = atan2(hd.y, hd.x);
    k.A = float4(floor(hash3(id, 7, 3) * 5), 0.8 + 0.2 * sin(phase * 0.7), 0, 0);
    k.reach = 0.72;
    k.on = true;
    return k;
}
void postKoi(Creature k, inout Cell c) {
    // glossy eyes, on koi big enough for them
    float L = k.P.span;
    float across = koiHalfWidth(0.09) * 0.55 * L;
    if (2 * across < gCS.x) return;
    float along = 0.09 * gArc[NODES - 1];
    int i = 0;
    [unroll] for (int m = 0; m < 3; m++) if (i < NODES - 2 && gArc[i + 1] < along) i++;
    float sl = max(gArc[i + 1] - gArc[i], 1e-3);
    float2 dd = (gSpine[i + 1] - gSpine[i]) / sl;
    float2 h = gSpine[i] + dd * (along - gArc[i]);
    float2 sideV = float2(dd.y, -dd.x) * across;
    drawSpot(h + sideV, G_BULLET, float3(255, 252, 246), float3(14, 12, 16), k.fog, c);
    drawSpot(h - sideV, G_BULLET, float3(255, 252, 246), float3(14, 12, 16), k.fog, c);
}

// -- jellyfish: pulse, then coast --
Creature makeJelly(int id, float depth, float span, float cruise, float roll) {
    Creature k = blank(id, depth, span);
    float rate = 0.6 * (0.9 + 0.2 * roll);
    float phase = hash3(id, 4, 4) * TAU + gT * TAU * rate;
    float cyc = floor(phase / TAU);
    float p = phase / TAU - cyc;
    float g = p < 0.22 ? p * p / 0.44 : 0.11 + (1 - exp(-4 * (p - 0.22))) / 4;
    float aL, pL;
    float2 pos = placeOnCourse(id, cruise / rate * (cyc + g / 0.349), span * 1.9, 0, aL, pL);
    if (!near(pos, 2.0 * span)) return k;
    float sq = p < 0.22 ? sstep(0, 0.22, p) : 1 - sstep(0.22, 1, p);
    float flash = p < 0.16 ? sstep(0, 0.16, p) : exp(-(p - 0.16) * 4.5);
    float bias = (hash3(id, 5, 5) * 2 - 1) * 0.08;
    k.P.p = pos;
    k.P.heading = courseAngle() + bias + 0.04 * (sin(gT * 0.13) + 0.5 * sin(gT * 0.31 + 1.7));
    k.A = float4(phase, sq, flash, 0);
    k.on = true;
    return k;
}
void preJelly(Creature k, inout Cell c) {
    Pose P = k.P;
    float phase = k.A.x, sq = k.A.y;
    float S = P.span;
    float base = k.fog;
    float b = 0.3 * (1 - 0.2 * sq), u0 = -0.04;
    float2 d = gCC - P.p;
    float hc = cos(P.heading), hs = sin(P.heading);
    float cu = (d.x * hc + d.y * hs) / S, cv = (d.y * hc - d.x * hs) / S;
    if (cu > 0.1) return; // everything below sits behind the bell
    float ext = 0.5 * (abs(hc) * gCS.x + abs(hs) * gCS.y) / S;
    // thin tentacles: each is a curve v(u), so a cell just checks its own row of it
    if (c.flag != CELL_SOLID) {
        [loop] for (int nT = 0; nT < 8; nT++) {
            float v0 = (nT / 7.0 - 0.5) * 2 * b * 0.6;
            float len = 1.5 * (0.75 + 0.35 * hash3(P.id, nT, 4)) * (1 - 0.12 * sq);
            float f = (u0 - 0.02 - cu) / len;
            if (f <= 0 || f > 1) continue;
            float w = phase - f * 3.5 + nT * 1.3;
            float vt = v0 * (1 - 0.3 * f) + 0.04 * sin(w) * f;
            if (abs(cv - vt) > ext) continue;
            float dv = -0.3 * v0 + 0.04 * (sin(w) - 3.5 * f * cos(w));
            c.flag = CELL_SOFT;
            c.col = fade(float3(232, 100, 204), min(0.95, base + 0.45 + 0.35 * f));
            c.glyph = lineGlyph(P.heading + atan2(dv, -len));
        }
    }
    // frilly oral arms: a core of : and | with frills either side
    [loop] for (int nA = 0; nA < 4; nA++) {
        float v0 = (nA / 3.0 - 0.5) * 0.11;
        float len = 1.05 * (0.8 + 0.3 * hash3(P.id, nA, 7));
        float fi = (u0 - cu) / len * 26;
        if (fi < 0.5 || fi > 27) continue;
        [loop] for (int di = -1; di <= 1; di++) {
            int i = (int)round(fi) + di;
            if (i < 1 || i > 26) continue;
            float f = i / 26.0;
            float u = u0 - f * len;
            float v = v0 * (1 - 0.4 * f) + 0.05 * sin(phase * 0.9 - f * 4.5 + nA * 1.7) * f;
            float w = 0.055 * (1 - 0.5 * f) * cos(f * 9 + nA * 1.3 + gT * 0.6);
            float fg = min(0.95, base + 0.3 * f);
            drawDot(toWorld(P, u, v), (i % 3) != 0 ? G_COLON : G_BAR, float3(204, 56, 172), min(0.95, fg + 0.15), c);
            drawDot(toWorld(P, u, v - w), G_LBRACE + (i + nA) % 4, float3(255, 214, 240), fg, c);
            drawDot(toWorld(P, u, v + w), G_LBRACE + (i + nA + 1) % 4, float3(255, 214, 240), fg, c);
        }
    }
}

// Marine snow drifting up: each column of cells scrolls at its own pace.
void drawSnow(inout Cell c) {
    float rise = (3 + 9 * hash3(gCI.x, 3, 1)) * Scale;
    float vy = gCC.y + gT * rise + hash3(gCI.x, 6, 1) * 4000;
    int k = (int)floor(vy / gCS.y);
    if (hash3(gCI.x, k, 11) > 0.034) return;
    float tw = 0.5 + 0.5 * sin(gT * (0.8 + 1.6 * hash3(gCI.x, k, 4)) + k);
    bool big = hash3(gCI.x, k, 5) > 0.92;
    c.flag = CELL_SOFT;
    c.col = fade(float3(255, 170, 226), min(0.95, 0.35 + 0.5 * (1 - tw) + (big ? 0 : 0.15)));
    c.glyph = big ? G_STAR : G_DOT;
}

// -- dragonfly: hover, then dart to the next waypoint --
Creature makeDragonfly(int id, float depth, float span, float cruise) {
    Creature k = blank(id, depth, span);
    float period = 1.2 + 1.2 * hash3(id, 31, 1);
    float x = gT / period + hash3(id, 32, 1);
    float kf = floor(x), f = x - kf;
    int ki = (int)kf;
    float dart = (0.15 + 0.3 * hash3(id, ki, 41)) / period;
    float step = cruise * period;
    float q0 = (hash3(id, ki, 43) - 0.5) * span, q1 = (hash3(id, ki + 1, 43) - 0.5) * span, qm = (hash3(id, ki - 1, 43) - 0.5) * span;
    float m = sstep(1 - dart, 1, f);
    float along = (kf + m) * step + cos(gT * 3 + id) * 4.4 * Scale;
    float perp = lerp(q0, q1, m) + sin(gT * 4.3 + id * 2) * 2.2 * Scale;
    float aL, pL;
    float2 pos = placeOnCourse(id, along, span, perp, aL, pL);
    if (!near(pos, 0.8 * span)) return k;
    float C = courseAngle();
    float hPrev = C + atan2(q0 - qm, step), hNext = C + atan2(q1 - q0, step);
    float heading = C + angleDiff(C, hPrev) * exp(-2.5 * f * period);
    if (f > 1 - dart) heading += angleDiff(heading, hNext) * sstep(1 - dart, 1 - dart * 0.6, f);
    float phase = hash3(id, 4, 4) * TAU + gT * TAU * 7;
    k.P.p = pos;
    k.P.heading = heading;
    k.A = float4(phase, 0, 0, 0);
    k.reach = 0.74; k.light = 0.92 + 0.08 * (0.86 + 0.14 * cos(phase));
    k.on = true;
    return k;
}
void preDragonfly(Creature k, inout Cell c) {
    const float3 LEGS = float3(40, 60, 44);
    lineBody(k.P, 0.14, 0.03, 0.2, 0.07, LEGS, -1, c);
    lineBody(k.P, 0.14, -0.03, 0.2, -0.07, LEGS, -1, c);
    lineBody(k.P, 0.1, 0.03, 0.12, 0.08, LEGS, -1, c);
    lineBody(k.P, 0.1, -0.03, 0.12, -0.08, LEGS, -1, c);
}
void postDragonfly(Creature k, inout Cell c) {
    if (0.068 * k.P.span < gCS.x) return;
    drawSpot(toWorld(k.P, 0.2, 0.034), G_BULLET, float3(10, 10, 12), float3(240, 240, 232), k.fog, c);
    drawSpot(toWorld(k.P, 0.2, -0.034), G_BULLET, float3(10, 10, 12), float3(240, 240, 232), k.fog, c);
}

// -- frog: sit, breathe, blink... then leap --
Creature makeFrog(int id, float depth, float span, float cruise) {
    Creature k = blank(id, depth, span);
    float period = (1.0 + 1.4 * hash3(id, 51, 1)) / SPEED;
    float dur = 0.28 + 0.09 * hash3(id, 52, 1);
    float x = gT / period + hash3(id, 53, 1);
    float kf = floor(x);
    float local = (x - kf) * period;
    int ki = (int)kf;
    bool leaping = local > period - dur;
    float s = leaping ? (local - (period - dur)) / dur : 0;
    float step = span * 1.35;
    float q0 = (hash3(id, ki, 55) - 0.5) * 0.5 * span, q1 = (hash3(id, ki + 1, 55) - 0.5) * 0.5 * span, qm = (hash3(id, ki - 1, 55) - 0.5) * 0.5 * span;
    float aL, pL;
    float2 pos = placeOnCourse(id, (kf + s) * step, span * 1.2, lerp(q0, q1, s), aL, pL);
    if (!near(pos, 1.3 * span)) return k;
    float C = courseAngle();
    float hPrev = C + atan2(q0 - qm, step), hNext = C + atan2(q1 - q0, step);
    float h = 4 * s * (1 - s);
    k.P.p = pos;
    k.P.heading = leaping ? hNext : hPrev + angleDiff(hPrev, hNext) * (1 - exp(-2.5 * local));
    k.P.span = span * (1 + 0.35 * h);
    float kick = leaping ? sstep(0, 0.16, s) * (1 - sstep(0.72, 1, s)) : 0;
    [unroll] for (int i = 0; i < 4; i++) gHind[i] = lerp(HIND_REST[i], HIND_KICK[i], kick);
    [unroll] for (int j = 0; j < 3; j++) {
        gFront[j] = !leaping ? FRONT_REST[j]
            : s < 0.6 ? lerp(FRONT_REST[j], FRONT_AIR[j], sstep(0, 0.2, s))
            : lerp(FRONT_AIR[j], FRONT_REACH[j], sstep(0.6, 0.95, s));
    }
    float breathe = leaping ? 1 : 1 + 0.045 * sin(gT * 6 + id);
    bool blinking = !leaping && frac(gT * 0.21 + id * 0.37) < 0.035;
    k.A = float4(breathe, 0, 0, 0);
    k.B = float4(blinking ? 1 : 0, 0, 0, 0);
    k.reach = 0.9; k.light = 1 + 0.15 * h;
    k.on = true;
    return k;
}
void preFrog(Creature k, inout Cell c) {
    // webbed toes: 4 on the hind feet, 3 on the front
    [loop] for (int t = 0; t < 14; t++) {
        bool hind = (t % 7) < 4;
        float side = t < 7 ? -1 : 1;
        int i = hind ? t % 7 : t % 7 - 4;
        int n = hind ? 4 : 3;
        float2 from = hind ? gHind[2] : gFront[1];
        float2 to = hind ? gHind[3] : gFront[2];
        float len = hind ? 0.075 : 0.045, fan = hind ? 1.2 : 1.1;
        float a = atan2(to.y - from.y, to.x - from.x) + (i / (float)(n - 1) - 0.5) * fan;
        lineBody(k.P, to.x, to.y * side, to.x + cos(a) * len, (to.y + sin(a) * len) * side, float3(120, 190, 90), -1, c);
    }
}
void postFrog(Creature k, inout Cell c) {
    [unroll] for (int e = 0; e < 2; e++) {
        float2 q = toWorld(k.P, 0.18, e == 0 ? -0.1 : 0.1);
        if (k.B.x > 0) drawSpot(q, G_DASH, float3(20, 30, 16), float3(104, 184, 76), k.fog, c);
        else drawSpot(q, G_BULLET, float3(16, 16, 12), float3(240, 240, 228), k.fog, c);
    }
}

// -- crane: slow, even wingbeats, gliding now and then --
Creature makeCrane(int id, float depth, float span, float cruise) {
    Creature k = blank(id, depth, span);
    float aL, pL;
    float2 pos = placeOnCourse(id, cruise * gT, span, 0, aL, pL);
    if (!near(pos, 0.7 * span)) return k;
    float pace = 0.8 + 0.4 * hash3(id, 5, 9);
    float glide = glideWindow(id, gT, 6.0, 0.5, 1.0, 2.5);
    float phase = hash3(id, 4, 4) * TAU + gT * TAU * 1.25 * pace;
    float beat = pow(0.5 + 0.5 * cos(phase), 0.8);
    float open = max(0.12, 0.25 + 0.75 * (beat * (1 - glide) + glide));
    k.P.p = pos;
    k.P.heading = courseAngle();
    k.A = float4(open, 0, 0, 0);
    k.reach = 0.66; k.light = 0.82 + 0.18 * open;
    k.on = true;
    return k;
}
void preCrane(Creature k, inout Cell c) {
    const float3 LEGS = float3(60, 60, 66);
    lineBody(k.P, -0.2, -0.014, -0.62, -0.022, LEGS, -1, c);
    lineBody(k.P, -0.2, 0.014, -0.62, 0.022, LEGS, -1, c);
    lineBody(k.P, 0.47, 0, 0.6, 0, float3(196, 196, 150), -1, c);
}
void postCrane(Creature k, inout Cell c) {
    drawSpot(toWorld(k.P, 0.445, 0), G_AT, float3(255, 214, 200), float3(226, 36, 36), k.fog, c);
    if (0.064 * k.P.span < gCS.x * 1.2) return;
    float eyeV = max(0.032, gCS.x / k.P.span);
    drawSpot(toWorld(k.P, 0.44, eyeV), G_BULLET, float3(255, 252, 246), float3(14, 12, 16), k.fog, c);
    drawSpot(toWorld(k.P, 0.44, -eyeV), G_BULLET, float3(255, 252, 246), float3(14, 12, 16), k.fog, c);
}

// -- crab: scuttles sideways in bursts --
Creature makeCrab(int id, float depth, float span, float cruise) {
    Creature k = blank(id, depth, span);
    float run = 0.5 + 1.1 * hash3(id, 61, 1), rest = 0.3 + 1.1 * hash3(id, 62, 1);
    float period = run + rest;
    float x = gT / period + hash3(id, 63, 1);
    float kf = floor(x);
    float r = saturate((x - kf) * period / run);
    float aL, pL;
    float2 pos = placeOnCourse(id, cruise * run * (kf + r * r * (3 - 2 * r)), span, 0, aL, pL);
    if (!near(pos, 0.62 * span)) return k;
    float facing = hash3(id, 64, 1) < 0.5 ? 1 : -1;
    k.P.p = pos;
    k.P.heading = courseAngle() - facing * PI / 2;
    k.B = float4((aL - gAMin) / max(4 * Scale, span * 0.09), 0, 0, 0); // gait
    k.reach = 0.62;
    k.on = true;
    return k;
}
void preCrab(Creature k, inout Cell c) {
    const float3 LEG = float3(186, 72, 44);
    [loop] for (int l = 0; l < 8; l++) {
        float side = l < 4 ? -1 : 1;
        int i = l % 4;
        float hu = i == 0 ? 0.07 : i == 1 ? -0.01 : i == 2 ? -0.08 : -0.14;
        float ph = k.B.x + i * PI * 0.5 + (side > 0 ? PI : 0);
        float lift = max(0, sin(ph));
        float splay = (i - 1.5) * 0.06;
        float kneeU = hu + splay * 0.6, kneeV = (0.36 - 0.03 * lift) * side;
        float tipU = hu + splay * 1.4 + 0.04 * cos(ph), tipV = (0.52 + 0.03 * cos(ph) - 0.06 * lift) * side;
        lineBody(k.P, hu, 0.22 * side, kneeU, kneeV, LEG, -1, c);
        lineBody(k.P, kneeU, kneeV, tipU, tipV, LEG, -1, c);
    }
}
void postCrab(Creature k, inout Cell c) {
    float eyeV = min(0.14, max(0.06, (gCS.x * 0.55) / k.P.span));
    drawSpot(toWorld(k.P, 0.2, eyeV), G_BULLET, float3(255, 252, 246), float3(14, 10, 10), k.fog, c);
    drawSpot(toWorld(k.P, 0.2, -eyeV), G_BULLET, float3(255, 252, 246), float3(14, 10, 10), k.fog, c);
}

// == shape: the one place a silhouette gets rasterised ===========================
// Supersampled coverage (centre + 4) decides a solid block vs a soft edge glyph.
static const float2 SUB[5] = { float2(0.5, 0.5), float2(0.25, 0.3), float2(0.75, 0.3), float2(0.25, 0.72), float2(0.75, 0.72) };

void shape(int animal, int part, Creature cr, inout Cell c) {
    Pose P = cr.P;
    float reach = cr.reach, light = cr.light, fog = cr.fog;
#if ANIMAL == 2
    {
        float sq = cr.A.y, flash = cr.A.z;
        if (part == 0) { reach = 0.32 * (1 + 0.14 * sq) * 1.3 * (1 + 0.18 * flash) + 0.1; light = 1; fog = clamp(fog + 0.55 - 0.3 * flash, 0, 0.95); }
        else { reach = 0.42; light = (0.92 + 0.18 * sq) * (1 + 0.6 * flash); }
    }
#endif
    if (!near(P.p, reach * P.span)) return;

    Ink k;
    k.c = 0; k.kind = INK_SCALE; k.glyphs = 0; k.au = 0; k.av = 0;
    bool center = false;
    int hits = 0;
    float3 ic = 0;
    int kind = INK_SCALE;
    uint glyphs = 0;
    float au = 0, av = 0;
    float2 o = gCC - 0.5 * gCS;
    [loop] for (int s = 0; s < 5; s++) {
        bool hit = sampleAt(animal, part, P, cr.A, o + SUB[s] * gCS, k);
        if (s == 0) { center = hit; kind = k.kind; glyphs = k.glyphs; au = k.au; av = k.av; ic = k.c; }
        else if (hit && hits == 0) ic = k.c;
        if (hit) hits++;
    }
    if (hits == 0) return;
    float coverage = hits / 5.0;
    bool solid = center && coverage >= 0.6;
    if (!solid && c.flag == CELL_SOLID) return;

    float kk = light * (1 + (hash3(gCI.x, gCI.y, (int)floor(gT * 6)) - 0.5) * 0.06);
    if (solid && kind == INK_SHIMMER) kk *= 1 - 0.4 * gShimmer + gShimmer * sin(gT * 2.2 + au * 9 + av * 6 + cr.tilt + P.heading * 2);
    ic *= kk;
    float S = P.span;
    uint key = hash3u((int)round((au * S) / (gCS.x * 0.9)), (int)round((av * S) / (gCS.x * 0.9)), P.id);

    if (!solid) {
        c.flag = CELL_SOFT;
        c.col = fade(ic, min(1, fog + 0.55 - 0.45 * coverage));
        c.glyph = gsAt(coverage >= 0.5 ? SET_EDGE_HEAVY : SET_EDGE_LIGHT, key >> 8);
        return;
    }
    if (kind == INK_GLOW) {
        if (c.flag == CELL_SOLID) return;
        float lum = dot(ic, float3(0.3, 0.59, 0.11)) / 255;
        c.flag = CELL_SOFT;
        c.col = fade(ic, fog);
        c.glyph = glyphs != 0 ? gsAt(glyphs, key >> 8) : gsAt(SET_GLOW, (uint)clamp(floor(lum * 4), 0, 3));
        return;
    }
    c.flag = CELL_SOLID;
    float roll = hash3((int)key, (int)floor(gT * 2.4 + (key % 997u) / 97.0), 7);
    float3 spark = SPARKLES[key % 3u];
    if (kind == INK_GLASS) {
        c.fill = fade(ic, min(1, 0.62 + fog * 0.38));
        c.col = roll < gSparkle ? spark : fade(ic, fog);
        c.glyph = glyphs != 0 ? gsAt(glyphs, key >> 8) : 1 + (int)((key >> 8) % 8u);
        return;
    }
    if (kind == INK_LIT) {
        c.fill = fade(ic * 0.58, fog);
        c.col = roll < gSparkle ? spark : fade(min(255, ic * 1.05 + 50), fog);
        c.glyph = gsAt(glyphs != 0 ? glyphs : SET_LIT, key >> 8);
        return;
    }
    float3 fill = clamp(round(fade(ic, fog)), 0, 255);
    c.fill = fill;
    float3 g = fill * 0.42;
    uint set = 0;
    if (kind == INK_BODY) { set = SET_BODY; g = fill * 1.6 + float3(44, 40, 36); }
    else if (kind == INK_DARK) { set = SET_DARK; g = fill * 1.7 + float3(34, 30, 30); }
    else if (kind == INK_SPOT) { set = SET_SPOT; g = fill * 0.4; }
    if (glyphs != 0 || (kind != INK_SCALE && kind != INK_SHIMMER)) c.glyph = gsAt(glyphs != 0 ? glyphs : set, key >> 8);
    else {
        float lum = dot(fill, float3(0.3, 0.59, 0.11)) / 255;
        int jitter = (int)((key >> 4) % 3u) - 1;
        c.glyph = 1 + clamp((int)floor((1 - lum) * 7.99) + jitter, 0, 7);
    }
    float glints = kind == INK_SHIMMER ? gSparkle : kind == INK_SCALE ? gSparkle / 3 : 0;
    c.col = roll < glints ? spark : min(g, 255);
}

// == main ==========================================================================

// text-proximity taps: offset in px (x, y) and weight (z), on rings of 6, 13 and 24 px
static const float3 TAPS[16] = {
    float3(6, 0, 1), float3(0, 6, 1), float3(-6, 0, 1), float3(0, -6, 1),
    float3(12, 5, 0.9), float3(5, 12, 0.9), float3(-5, 12, 0.9), float3(-12, 5, 0.9),
    float3(-12, -5, 0.9), float3(-5, -12, 0.9), float3(5, -12, 0.9), float3(12, -5, 0.9),
    float3(24, 0, 0.6), float3(0, 24, 0.6), float3(-24, 0, 0.6), float3(0, -24, 0.6)
};

float textAt(float2 uv) {
    float3 d = abs(shaderTexture.SampleLevel(samplerState, uv, 0).rgb - Background.rgb);
    return saturate(max(d.r, max(d.g, d.b)) * 8);
}

float4 main(float4 pos : SV_POSITION, float2 tex : TEXCOORD) : SV_TARGET {
    float4 term = shaderTexture.Sample(samplerState, tex);
    float3 bg = Background.rgb;

    // Time wraps every 1000 s; counting from BORN keeps motion continuous across that wrap,
    // so the only jump is once per 1000 s, hidden by a short fade.
    const int animal = ANIMAL;
#if MOTION == 2
    gT = STILL_AT;   // Time is not read at all: nothing ever needs redrawing for the animals
#else
    gT = Time - BORN;
    if (gT < 0) gT += 1000;
#endif
    float env = sstep(0, FADE, gT) * (1 - sstep(1000 - FADE, 999.95, gT));

    float textMask = textAt(tex);
    if (env <= 0 || textMask >= 1) return term;

    float2 px = tex * Resolution;
    float S = max(Scale, 0.5);
    float W = Resolution.x / S, H = Resolution.y / S; // CSS px
    float cw = clamp(round(W / 124 / A_DETAIL[animal]), 5, 24);
    gCS = float2(cw, round(cw * 1.45)) * S;
    gCI = (int2)floor(px / gCS);
    gCC = (gCI + 0.5) * gCS;
    gBg = bg * 255;
    gFog = A_FOG[animal];
    gShimmer = A_SHIMMER[animal];
    gSparkle = A_SPARKLE[animal];

    // course: bottom-left to top-right at 49 degrees
    float C = -49 * PI / 180;
    gDir = float2(cos(C), sin(C));
    gNrm = float2(-gDir.y, gDir.x);
    float2 R = Resolution;
    float4 ca = float4(0, R.x * gDir.x, R.y * gDir.y, R.x * gDir.x + R.y * gDir.y);
    float4 cp = float4(0, R.x * gNrm.x, R.y * gNrm.y, R.x * gNrm.x + R.y * gNrm.y);
    gAMin = min(min(ca.x, ca.y), min(ca.z, ca.w)); gAMax = max(max(ca.x, ca.y), max(ca.z, ca.w));
    gPMin = min(min(cp.x, cp.y), min(cp.z, cp.w)); gPMax = max(max(cp.x, cp.y), max(cp.z, cp.w));

    // population, sizes and speeds as in the original
    float baseCss = clamp(min(W, H) * 0.2, 80, 190) * A_SCALE[animal];
    float shrink = pow(baseCss / A_SCALE[animal] / 160, 2);
    int n = (int)clamp(round(W * H / (A_AREA[animal] * shrink) * A_DENSITY[animal] * DENSITY), 1, MAXN);

    Cell c;
    c.flag = CELL_NONE; c.fill = 0; c.col = 0; c.glyph = 0;
#if ANIMAL == 2
    drawSnow(c);
#endif

    [loop] for (int i = 0; i < n; i++) {
        int id = i + 1;
        // ascending depth, so nearer creatures draw on top
        float roll = saturate((i + 0.5 + 0.8 * (hash3(id, 1, 7) - 0.5)) / n);
        float depth = A_FARTHEST[animal] + (1 - A_FARTHEST[animal]) * pow(roll, A_FARBIAS[animal]);
        float span = baseCss * depth * A_SIZE[animal] * S;
        float cruise = A_SPEED[animal] * (0.55 + 0.45 * depth) * A_TSPEED[animal] * SPEED * S;

#if ANIMAL == 0
        Creature cr = makeButterfly(id, depth, span, cruise);
        if (!cr.on) continue;
        shape(animal, 0, cr, c);
        postButterfly(cr, c);
#elif ANIMAL == 1
        Creature cr = makeKoi(id, depth, span, cruise);
        if (!cr.on) continue;
        shape(animal, 0, cr, c);
        postKoi(cr, c);
#elif ANIMAL == 2
        Creature cr = makeJelly(id, depth, span, cruise, roll);
        if (!cr.on) continue;
        preJelly(cr, c);
        shape(animal, 0, cr, c);
        shape(animal, 1, cr, c);
#elif ANIMAL == 3
        Creature cr = makeDragonfly(id, depth, span, cruise);
        if (!cr.on) continue;
        preDragonfly(cr, c);
        shape(animal, 0, cr, c);
        postDragonfly(cr, c);
#elif ANIMAL == 4
        Creature cr = makeFrog(id, depth, span, cruise);
        if (!cr.on) continue;
        preFrog(cr, c);
        shape(animal, 0, cr, c);
        postFrog(cr, c);
#elif ANIMAL == 5
        Creature cr = makeCrane(id, depth, span, cruise);
        if (!cr.on) continue;
        preCrane(cr, c);
        shape(animal, 0, cr, c);
        postCrane(cr, c);
#else
        Creature cr = makeCrab(id, depth, span, cruise);
        if (!cr.on) continue;
        preCrab(cr, c);
        shape(animal, 0, cr, c);
        postCrab(cr, c);
#endif
    }
    if (c.flag == CELL_NONE) return term;

    // paint the cell: a block of colour (with a hairline gap, like the original grid) and a glyph
    float2 o = gCI * gCS;
    float2 lp = (px - o) / gCS;
    float3 col = gBg;
    if (c.flag == CELL_SOLID && px.x - o.x >= S && px.y - o.y >= S) col = c.fill;
    int g = c.glyph;
    float2 uv = (float2(g % 8, g / 8) + clamp(lp, 0.01, 0.99)) / float2(8, 4);
    float cov = image.SampleLevel(samplerState, uv, 0).r;
    col = lerp(col, c.col, cov) / 255;

    // Keep text readable: a soft "text nearby" field from 16 taps on three rings (about two
    // characters out). Close to text the animals fade to a faint, desaturated ghost, so letters,
    // the gaps between words and the space between lines stay calm; away from text they show fully.
    float2 px1 = S / Resolution;
    float nearText = textMask;
    [loop] for (int k = 0; k < 16; k++) nearText = max(nearText, TAPS[k].z * textAt(tex + TAPS[k].xy * px1));
    float lum = dot(col, float3(0.3, 0.59, 0.11));
    col = lerp(col, lum.xxx, 0.6 * nearText);
    float a = INTENSITY * env * (1 - TEXT_HALO * nearText);
    float3 scene = lerp(bg, col, a);
    return float4(lerp(scene, term.rgb, textMask), term.a);
}
