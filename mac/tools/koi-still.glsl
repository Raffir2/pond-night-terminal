// The still picture shown on a low battery (files/koi-still.png): two koi circling each other among
// lily pads, drawn with the koi of animals-core.glsl. Appended to the part of that file above
// "// == main"; only needed to make the picture again, not installed.

// A koi swimming along a circle: `at` = angle of its head, `turn` = +1 / -1 direction.
void circlingKoi(int id, int variety, vec2 centre, float radius, float at, float turn, float L, inout Cell c) {
    Creature k = blank(id, 1.0, L);
    for (int i = 0; i < NODES; i++) {
        float s = i / float(NODES - 1);
        float a = at - turn * s * L / radius;
        float r = radius + 0.045 * L * pow(s, 1.5) * sin(1.2 - s * 5.0);
        gSpine[i] = centre + r * vec2(cos(a), sin(a));
        gArc[i] = i == 0 ? 0.0 : gArc[i - 1] + length(gSpine[i] - gSpine[i - 1]);
    }
    vec2 hd = gSpine[0] - gSpine[1];
    k.P.p = gSpine[NODES / 2];
    k.P.heading = atan2(hd.y, hd.x);
    k.A = vec4(variety, 1.0, 0, 0);
    k.reach = 0.8;
    k.fog = 0.0;
    k.on = true;
    shape(ANIMAL, 0, k, c);
    postKoi(k, c);
}

void lilyPad(vec2 centre, float r, float notch, float fog, inout Cell c) {
    vec2 d = gCC - centre;
    float q = length(d) / r;
    if (q > 1.0) return;
    float a = angleDiff(notch, atan2(d.y, d.x));
    if (abs(a) < 0.32 * q) return;
    bool rim = q > 0.9, vein = abs(frac(a / TAU * 11.0 + 0.5) - 0.5) < 0.07 / max(q, 0.15);
    vec3 green = rim ? vec3(96, 168, 104) : vein ? vec3(74, 140, 88) : lerp(vec3(30, 84, 62), vec3(46, 112, 74), q);
    c.flag = CELL_SOLID;
    c.fill = fade(green * 0.8, fog);
    c.col = fade(green * 1.35, fog);
    c.glyph = vein ? lineGlyph(atan2(d.y, d.x)) : rim ? G_COLON : G_DOT;
}

void blossom(vec2 centre, float r, inout Cell c) {
    vec2 d = gCC - centre;
    float q = length(d) / r, a = atan2(d.y, d.x);
    float petal = 0.72 + 0.28 * abs(cos(a * 4.0));
    if (q > petal) return;
    c.flag = CELL_SOLID;
    vec3 pink = q < 0.24 ? vec3(244, 196, 44) : lerp(vec3(255, 214, 236), vec3(232, 96, 176), q / petal);
    c.fill = pink * 0.82;
    c.col = min(pink * 1.15, 255.0);
    c.glyph = q < 0.24 ? G_STAR : lineGlyph(a);
}

// Rings on the water: a few thin circles of dots that fade outwards.
void ripple(vec2 centre, float r0, float gap, float strength, inout Cell c) {
    if (c.flag != CELL_NONE) return;
    vec2 d = gCC - centre;
    float r = length(d), ring = round((r - r0) / gap);
    if (ring < 0.0 || ring > 5.0 || abs(r - r0 - ring * gap) > gCS.x * 0.6) return;
    if (hash3(gCI.x, gCI.y, 5) < 0.12 * ring) return;
    c.flag = CELL_SOFT;
    c.col = fade(vec3(110, 196, 220), 1.0 - strength * (1.0 - ring / 6.5));
    c.glyph = lineGlyph(atan2(d.x, -d.y));
}

void mainImage(out vec4 fragColor, in vec2 px) {
    vec2 R = iResolution.xy;
    gCS = vec2(12, 17);
    gCI = ivec2(floor(px / gCS));
    gCC = (vec2(gCI) + 0.5) * gCS;
    gBg = iBackgroundColor * 255.0;
    gT = 11.0; gFog = 0.0; gShimmer = 0.25; gSparkle = 0.05;
    float u = R.y / 1600.0;

    Cell c;
    c.flag = CELL_NONE; c.fill = vec3(0); c.col = vec3(0); c.glyph = 0;
    vec2 pond = vec2(R.x - 640.0 * u, R.y - 610.0 * u);
    circlingKoi(3, 0, pond, 300.0 * u, -0.55, 1.0, 780.0 * u, c);
    circlingKoi(8, 3, pond, 300.0 * u, -0.55 + PI, 1.0, 700.0 * u, c);
    lilyPad(vec2(R.x - 120.0 * u, R.y - 1010.0 * u), 150.0 * u, 2.5, 0.1, c);
    lilyPad(vec2(R.x - 330.0 * u, R.y - 1150.0 * u), 92.0 * u, 0.9, 0.3, c);
    lilyPad(vec2(R.x - 1180.0 * u, R.y - 130.0 * u), 125.0 * u, -0.7, 0.2, c);
    blossom(vec2(R.x - 150.0 * u, R.y - 1035.0 * u), 78.0 * u, c);
    ripple(pond, 520.0 * u, 95.0 * u, 0.34, c);

    vec3 col = c.col;
    float alpha = 0.0;   // transparent wherever nothing is drawn, so the picture suits any background colour
    if (c.flag != CELL_NONE) {
        vec2 lp = px / gCS - vec2(gCI);
        float ink = glyphCoverage(c.glyph, lp);
        bool block = c.flag == CELL_SOLID && lp.x * gCS.x >= 1.0 && lp.y * gCS.y >= 1.0;
        if (block) col = lerp(c.fill, c.col, ink);
        alpha = block ? 1.0 : ink;
    }
    // dim enough for text on top (the brightest parts most): unlike the shader, a picture cannot
    // make room for the letters
    col *= 1.0 - 0.3 * sstep(110.0, 240.0, dot(col, vec3(0.3, 0.59, 0.11)));
    fragColor = vec4(col / 255.0, alpha * INTENSITY);
}
