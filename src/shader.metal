// BLOCKS v2 - one swarm of 24,576 blocks (plus 8,192 link/gate cubes) acts out the whole story.
// Pure function of time; 120 BPM, 1 bar = 2 s.
#include <metal_stdlib>
using namespace metal;
struct U { float t, a, h, n; };                  // time, aspect, EDR headroom, target height
struct V { float4 p [[position]]; float2 u; };
struct F { float4 p [[position]]; float3 n, w, c, e; float2 u, s; float k; };
struct B { float3 p, s, c, e; float2 r; };       // position, half size, colour, emission, yaw/pitch
struct C { float3 o, l; float f; };              // eye, look-at, focal length
constexpr sampler S(filter::linear, mip_filter::nearest, address::clamp_to_edge);
constant int N = 32768, M = 24576;

// brand palette, linear light: #9161F2 #A587F7 #FFBF6E #F06A5C #EFEEF3
constant float3 VI = float3(.283, .119, .888), LA = float3(.376, .242, .93), GO = float3(1, .521, .156), RE = float3(.871, .144, .107), IN = float3(.863, .855, .896);

static float2x2 R(float a) { float c = cos(a), s = sin(a); return float2x2(c, s, -s, c); }
static uint pcg(uint s) { s = s * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28) + 4)) ^ s) * 277803737u; return (w >> 22) ^ w; }
static float hs(uint s) { return pcg(s) * 2.3283064e-10; }
static float ha(float2 p) { float3 q = fract(float3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
static float ss(float a, float b, float x) { return smoothstep(a, b, x); }
static float kick(float t) { return (t > 16 && t < 32) || (t > 40 && t < 60) ? exp(-5 * fract(t * 2)) : 0; }

// 128x64 one-bit world map (Natural Earth, public domain) and twelve cities to call between (latitude, longitude)
constant uint E[] = {0,0,0,0,0,0,0,0,0,0x3f03fe,0,0,0xc0000000,0x7ffffff,112,6,0x61200000,0x1ffffcf,32,48,0xd3f00000,0x1fff807,0xc0380000,0x1600ff,0x77d00100,0xffe03f,0xff080000,0x3fbfff,0xefffffe1,0x7fe0e6,0xfff43fc0,0xffffffff,0xffffffe7,0x70fe3c3,0xfffffff0,0xffffffff,0xffffffc0,0x301c1c4,0xfffffffc,0xffffffff,0x7fffffe0,0x18070,0xffffff3c,0x1e7fffff,0xffff8300,0x400003e0,0xffffff34,0x303ffff,0xfffe0040,0xa00007f3,0xffffffd8,0x181ffff,0xfffc0000,0xc0000fff,0xffffffff,0x87ffff,0xfff80000,0x800019ff,0xffffffff,0x7ffff,0xfff00000,0x800003ff,0xffffffff,0x1ffff,0xfff00000,0xe00000ff,0xfffdc3df,0x4ffff,0xfff00000,0xe000003f,0xffffffa9,0x3fff,0xfff00000,0xe000001f,0xfffbfea0,0x227ff,0xffe00000,0xc000001f,0xffffe00f,0x327ff,0xffc00000,0xe000000f,0xfffff19f,0x47ff,0xff000000,0xf0000004,0xffffffff,2047,0x3f800000,0xf8000008,0xffffefff,2047,0x1c000000,0xfc000000,0xff1fdfff,1023,0x3c000000,0xfc000011,0x7e1fdfff,254,0xf8000000,0xfc000041,0x3c0fbfff,62,0xe0000000,0xfc000003,0x1c03bfff,120,0,0xfc000002,0x1800ffff,120,0,0xf80007e4,0x1803ffff,2088,0,0xf00007f0,0x1003ffff,0x1000,0,0x20003ff0,0x1fffc,540,0,0x3ff0,0xfff8,2968,0,0xfff8,0x7ff8,0x8b90,0,0x7fff8,0x3ff0,0xf8c20,0,0xffff8,0x3ff0,0x1e0080,0,0x7fff0,0x3fe0,0x100000,0,0x3ffe0,0x7fe0,0x48000,0,0x3ffe0,0x33ff0,0xdf000,0,0x3ff80,0x39ff0,0xff800,0,0x3ff80,0x19fe0,0x1ffe00,0,0xff80,0x19fe0,0x3fff00,0,0x7f80,4064,0x7fff00,0,0x3fc0,1984,0x7ffe00,0,0x3fc0,960,0x3fbe00,0,0x1fc0,0,0x3e0200,0,1984,0,0x401c0000,0,960,0,0x60000000,0,480,0,0x10000000,0,224,0,0x8000000,0,224,0,0,0,224,0,0,0,192,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,256,0xc0000,0xf190,0,384,0xf1ffd000,0xffffff,0x30000000,0xf0000340,0xffffffff,0xfffffff,0xffffc000,0xfc0003ff,0xffffffff,0x7ffffff,0xffffff00,0xfff0807f,0xffffffff,0x3ffffff,0xfffff800,0xfff0e27f,0xffffffff,0x1ffffff,0xfffffe00,0xffffffff,0xffffffff,0xfffffff,0xffffffff,0xffffffff,0xffffffff,0xffffffff,0xffffffff,0xffffffff,0xffffffff,0xffffffff};
constant float2 CI[] = {{37.8,-122.4},{40.7,-74},{51.5,0},{-23.5,-46.6},{6.5,3.4},{-1.3,36.8},{25.2,55.3},{19,72.9},{1.4,103.8},{35.7,139.7},{-33.9,151.2},{19.4,-99.1}};
static bool land(float3 d) {
  int x = int((atan2(d.x, d.z) / 6.2831853 + .5) * 128) & 127, y = clamp(int((.5 - asin(d.y) / 3.1415927) * 64), 0, 63);
  return E[y * 4 + x / 32] >> (x & 31) & 1;
}
static float3 fib(uint i, float n) { float y = 1 - (2 * i + 1) / n, a = i * 2.3999632; return float3(sqrt(1 - y * y) * float2(sin(a), cos(a)), y).xzy; }
static float3 city(uint i) { float2 c = CI[i % 12] * .0174533; return float3(cos(c.x) * sin(c.y), sin(c.x), cos(c.x) * cos(c.y)); }
static float3 spin(float3 d, float a) { d.xz = R(a) * d.xz; d.yz = R(.3) * d.yz; return d; }
static float3 turn(float3 d) { d.xz = R(-2.1) * d.xz; return d; }                // toward the globe camera
static float2 face(float3 d) { return float2(-asin(clamp(d.x, -1., 1.)), atan2(-d.y, d.z)); }     // turn a block's z axis outward

// Exact distance to the Blocks.ai mark, in its own SVG units (y up, origin at the centre)
static float logo(float2 p) {
  float2 q = abs(p);
  // hexagon with side distance 31.26, rounded by 12: fold onto the nearer side, then measure
  float2 k = q.x > q.y * 1.7320508 ? q : float2(dot(q, float2(.5, .8660254)), abs(dot(q, float2(-.8660254, .5))));
  k -= float2(19.26, 11.12);
  float x = k.x > 0 ? length(max(k, 0.)) : k.x;
  float r = abs(x - 12) - 2.977;
  float g = max(abs(abs(p.y) - 6.7) - 3.72, 25 - p.x * sign(p.y));            // the two openings
  r = max(r, -g);
  float s = max(abs(length(q - 20.84) - 20.84) - 2.977, max(q.x, q.y) - 20.84);  // four-point star
  s = min(s, max(q.y - 2.977, abs(q.x - 27.5) - 6.73));                       // arms joining the ring
  return min(r, s);
}

static C cam1(int k, float t) {
  C c; float a;
  if (k == 0) { a = .5 + t * .045; c.o = float3(sin(a) * 25, 3.2 + t * .42, cos(a) * 25); c.l = float3(0, 5, 0); c.f = 1.5; }
  else if (k == 1) { float q = t - 16; a = 1.3 + q * .1; float r = mix(28, 34, ss(2., 8., q)); c.o = float3(sin(a) * r, mix(12.5, 19, ss(2., 8., q)), cos(a) * r); c.l = float3(0, 5.5 - q * .15, 0); c.f = 1.35; }
  else if (k == 2) { float q = t - 24; a = 2.1; c.o = float3(sin(a), 0, cos(a)) * mix(26, 22.5, ss(0., 8., q)); c.o.y = 11; c.l = float3(0, 6.5, 0); c.f = 1.5; }
  else if (k == 3) { a = 3.2 + (t - 32) * .09; c.o = float3(sin(a) * 23, 9.5 + (t - 32) * .5, cos(a) * 23); c.l = float3(0, 3.6, 0); c.f = 1.5; }
  else if (k == 4) { a = .62 - .55 * ss(40., 52., t); c.o = float3(sin(a) * 19 + 3, 3.4, cos(a) * 19); c.l = float3(1.2, -.9, 0); c.f = 1.3; }
  else { float z = 1 - ss(52., 57.2, t); c.o = float3(sin(z * 1.5) * 16, z * 4, cos(z * 1.5) * 16); c.l = float3(0, -1.75 * (1 - z), 0); c.o.y += c.l.y; c.f = 1.95; }
  return c;
}
constant float CUT[] = {16, 24, 32, 40, 52, 99};
static int seg(float t) { int k = 0; while (t >= CUT[k]) k++; return k; }
static C cam(float t) {
  int k = seg(t); C c = cam1(k, t);
  if (k > 0) { float m = ss(0., 1.6, t - CUT[k - 1]); C b = cam1(k - 1, t); c.o = mix(b.o, c.o, m); c.l = mix(b.l, c.l, m); c.f = mix(b.f, c.f, m); }
  c.o += .05 * kick(t) * float3(sin(t * 91), cos(t * 83), sin(t * 77));
  return c;
}
static float flo(float t) { return mix(0., -5.6, ss(40., 41.5, t)); }          // height of the mirror floor

static float3 tower(uint s) {                                                   // x, z, height in layers
  float2 g = float2(s % 8, s / 8) - 3.5; g += (float2(hs(s + 900), hs(s + 1900)) - .5) * .45;
  return float3(g * 4.6, floor(5 + 19 * hs(s + 77) * hs(s + 78) + 5 * exp(-dot(g, g) * .12)));
}
static B block(int k, uint i, float t) {
  B b; b.r = 0; b.e = 0; b.s = 0; b.c = IN; b.p = 0;
  float h = hs(i), h2 = hs(i + 70001), h3 = hs(i + 140003), kk = kick(t); bool L = i >= uint(M); uint j = i - M;
  if (k < 2) {
    if (!L) {                                                                   // the stack: towers of 4x4 layers
      uint s = i / 384, q = i % 384; float3 w = tower(s); float y = q / 16;
      b.p = float3(w.x + (q % 4 - 1.5) * .6, y * .6 + .3, w.y + (q / 4 % 4 - 1.5) * .6);
      b.s = y < w.z ? .27 : 0; 
      float a = max(0., .6 + y * .26 + h * 1.6 - t); b.p.y += a * a * 9; b.r = a * (h2 - .5) * 9;
      float v = floor(hs(s + 5) * 4); b.c = v < 1 ? float3(.86) : v < 2 ? float3(.5, .48, .56) : v < 3 ? float3(.25, .24, .3) : float3(.1, .097, .13);
      b.e = GO * step(.988, h2) * (.35 + .35 * sin(t * 2 + h * 40)) * step(a, .01);        // a few lit windows
      if (k == 1) {
        float o = t - 16 - hs(s + 31) * 1.5, c = saturate(o * 2);
        b.c = mix(b.c, b.c * .3 + VI * .12, c);
        b.e = c * ((h2 > .86 ? LA : 0) * .5 + (h3 > .93 ? GO * 1.2 : VI * 2.4) * exp(-1.1 * abs(y - fract(t * .5 + hs(s)) * 26)) * step(.35, h) + VI * kk * step(.7, h) * 1.4);
      }
    } else if (k == 1) {                                                        // the links: packets on arcs
      uint s = j / 128, a = pcg(s + 5) % 64, d = a % 8 < 7 ? a + 1 : a - 1; if (s & 1) d = (a + 8) % 64; if (s % 5 == 0) d = pcg(s + 99) % 64;
      float3 A = tower(a), D = tower(d); float f = (j % 128) / 127., g = distance(A.xy, D.xy);
      b.p = float3(mix(A.xy, D.xy, f), 0).xzy; b.p.y = mix(A.z, D.z, f) * .6 + .2 + f * (1 - f) * g * 1.3;
      float o = (t - 16.2 - hs(s + 11) * 2.5) * 1.1;
      float w = pow(fract(f * 1.5 - t * .75 - hs(s)) , 9.);
      b.s = step(f, o) * (.055 + .13 * w + .1 * exp(-20 * abs(f - o)));
      b.e = (hs(s + 3) > .72 ? GO : LA) * (.5 + 7 * w + 3 * exp(-20 * abs(f - o)));
      b.r = t + f * 9;
    }
  } else if (k == 2) {
    float G = -1 + (t - 24) * .27; float3 o = float3(0, 9, 0);                  // longitude facing us: Americas -> Europe -> Asia
    if (!L) {                                                                   // the same blocks, now the whole world
      float3 d = fib(i, M), w = turn(spin(d, G)); bool l = land(d); float q = 9;
      for (uint z = 0; z < 12; z++) q = min(q, acos(clamp(dot(d, city(z)), -1., 1.)));
      float pu = exp(-26 * abs(q - fract(t) * .62)) * (1 - fract(t)), cy = ss(.034, .024, q);
      float ht = l ? .16 + .1 * h + .35 * pu : .05; ht = mix(ht, .55 + .5 * h + .45 * kk, cy);
      b.p = o + w * (8.4 + ht); b.s = float3(.088, .088, .06 + ht); b.r = face(w);
      b.c = l ? mix(float3(.3, .27, .4), VI * .7, h2) : float3(.03, .026, .05);
      b.e = l ? VI * (.12 + 1.6 * step(.82, h3)) + LA * 4 * pu : VI * (pu + .03); b.e = mix(b.e, GO * (1.6 + 2.5 * kk), cy);
    } else {                                                                    // calls between continents
      uint s = j / 128, a = s % 12, d = (a + 1 + pcg(s + 3) % 11) % 12; float f = (j % 128) / 127.; float3 A = city(a), D = city(d);
      float an = acos(clamp(dot(A, D), -1., 1.)); float3 v = (A * sin((1 - f) * an) + D * sin(f * an)) / sin(an);
      float up = f * (1 - f) * 4 * an, st = (t - 25 - hs(s + 11) * 2) * 1.1, w = pow(fract(f * 1.3 - t * .7 - hs(s)), 9.);
      b.p = o + turn(spin(v, G)) * (9.1 + up * 1.15); b.r = t + f * 9;
      b.s = step(f, st) * (.03 + .1 * w + .08 * exp(-20 * abs(f - st))); b.e = (hs(s + 3) > .66 ? GO : LA) * (.7 + 8 * w + 3 * exp(-20 * abs(f - st)));
    }
  } else if (k == 3) {
    if (!L) {                                                                   // the call: a ringing field
      float2 g = (float2(i % 157, i / 157) - 78) * .43; float r = length(g), q = t - 32;
      float w = 0; for (int z = 0; z < 3; z++) { float f = q - r / 13 - z * .5; f = fract(f / 2) * 2; if (q - r / 13 - z * .5 > 0) w += exp(-f * 5) * (z < 2); }
      w *= exp(-r * .035);
      b.p = float3(g.x, .25 + w * 1.6, g.y); b.s = float3(.185, .22 + w * 1.6, .185);
      b.c = mix(float3(.04, .036, .055), VI * .4, saturate(w)); 
      b.e = (r < 1.6 ? GO * 2.5 : mix(VI, LA, h)) * (w * w * 2.2 + .5 * step(.985, h2)) + (r < 1.6 ? GO * .5 : 0);
    } else {                                                                    // signal shells rising from the middle
      float z = j / 1024, f = fract(z / 8 + t * .25), a = (j % 1024) * .0061359 ; float q = f * 11;
      b.p = float3(cos(a) * q, 1.5 + 13 * pow(f, .8), sin(a) * q); b.r = float2(-a, t * 2);
      b.s = .055 * sin(f * 3.14) * ss(32., 34., t) * (step(.4, hs(j / 16 + 7)) * .8 + .2); b.e = mix(GO, LA, saturate(f * 3)) * 2 * (1 - f);
    }
  } else if (k == 4) {
    if (!L) {                                                                   // the traffic, checked at the gate
      float x = fract(h + (t - 40) * .15) * 56 - 32, a = h2 * 6.283 + x * .06, r = .2 + 4 * h3; bool z = hs(i + 9) < .16; float h4 = hs(i + 33);
      b.p = float3(x, r * cos(a), r * sin(a)); float s = .05 + .2 * pow(hs(i + 21), 3.);
      b.r = float2(x * .3 + h * 9, h2 * 9 + x * .2); b.s = s; b.c = float3(.3, .29, .35);
      float d = max(x, 0.);
      if (z) {
        b.c = RE * .5; b.e = RE * 2.6 * exp(-d * .2); b.s *= 1.4;
        if (x > 0) { float q = d; b.p = float3(-q * (.35 + h2 * .8), b.p.yz * (1 + q * (.18 + .3 * h)) + float2(-.012 * q * q, 0)); b.r += q * 2; b.s *= ss(20., 6., q); b.e += RE * 5 * exp(-q * 1.5); }
      } else if (x > 0) { b.c = mix(b.c, VI * .8, .8); b.e = LA * 6 * exp(-d * .9) + (h4 > .6 ? VI * 1.6 : h4 > .53 ? GO * 2.2 : 0); }
    } else {                                                                    // the policy gate: a hexagon of light
      float f = (j % 1024) / 1024., a = f * 6.28318; float2 q = float2(cos(a), sin(a)); float3 e; uint l = j / 1024;
      float w = fmod(a + .5236, 1.047198) - .5236, r = (4.9 + (l % 4) * .28) / cos(w);
      b.p = float3((l / 4 - .5) * .34, q.y * r, q.x * r); b.r = float2(0, 0); b.s = .1; b.c = VI * .3;
      b.e = mix(VI, LA, h) * (.5 + 2.2 * kk + 3 * pow(fract(f * 3 - t * .5 + (l % 4) * .06), 12.)) * (l % 4 == 1 ? .15 : 1);
    }
  } else {
    if (!L) {                                                                   // everything becomes the mark
      float2 g = float2(i % 160, i / 160) - float2(79.5, 76.5); g *= .49;
      float d = logo(g);
      if (d < .1) { b.p = float3(g * .1, 0); b.p.y += .9; b.s = float3(.0235, .0235, .3 + .12 * h * (1 - ss(55., 57., t))); b.c = VI * 1.05; b.e = VI * (.22 + .5 * kk * h) + LA * 3 * exp(-1.2 * abs(g.x + g.y * .5 + 60 - fract((t - 52) * .25) * 170)); }
      else { b.p = (float3(h, h2, h3) - .5) * float3(46, 26, 30); b.p.z -= 14; b.p += .6 * sin(t * .4 + b.p.yzx); b.s = (.03 + .06 * h * h2) * step(.8, hs(i + 5)); b.r = t * (h - .5) * 2 + h2 * 9; b.c = float3(.3); b.e = (h3 > .8 ? GO : LA) * step(.7, h2) * .8; }
    } else {
      float3 d = fib(j, 8192), w = spin(d, t * .2 - 12); bool l = land(d);    // and the world stays behind it
      b.p = float3(0, 1.1, -12) + w * 11.2; b.r = face(w); b.s = l ? .1 : .025; b.c = l ? VI * .3 : 0;
      b.e = (l ? VI * 1.3 + GO * 2 * step(.96, h3) + LA * 2.5 * exp(-9 * abs(d.y + 1 - fract(t * .25) * 2.6)) : VI * .35) * mix(1., .3, ss(56., 58., t)) * ss(-.25, .35, w.z);
    }
  }
  return b;
}

static float3 env(float3 d, float t) {                                          // studio: softboxes in brand colours
  float3 c = mix(float3(.006, .005, .01), float3(.05, .035, .1), ss(-.2, .8, d.y));
  c += float3(1, .96, .92) * 2.4 * ss(.86, .93, dot(d, normalize(float3(.5, .8, .35))));
  c += LA * 1.5 * ss(.8, .95, dot(d, normalize(float3(-.85, .25, -.2)))) + GO * .9 * ss(.9, .97, dot(d, normalize(float3(.7, .1, -.75))));
  return c;
}

vertex V vq(uint i [[vertex_id]]) { V o; o.u = float2(i & 1, i >> 1) * 4 - 1; o.p = float4(o.u, 1, 1); return o; }

fragment float4 fs(V i [[stage_in]], constant U &g [[buffer(0)]]) {             // backdrop
  float t = g.t; C c = cam(t); float3 f = normalize(c.l - c.o), x = normalize(cross(f, float3(0, 1, 0))), y = cross(x, f), v = normalize(i.u.x * g.a * x + i.u.y * y + c.f * f);
  float w = exp(-abs(v.y + .02) * 6), e = .5 + .5 * sin(atan2(v.x, v.z) * 2 + t * .1);
  float3 o = float3(.004, .0036, .0056) + mix(VI, LA, e) * w * .05 * (.4 + .6 * e) * (1 + kick(t)) * mix(.5, 1, ss(-.12, .1, v.y)) * ss(0., 8., t);
  o += VI * .07 * exp(-dot(i.u, i.u) * 1.2) * ss(52., 57., t);
  return float4(o, 1);
}

vertex F vp(uint q [[vertex_id]], uint id [[instance_id]], constant U &g [[buffer(0)]]) {
  float t = g.t; bool m = id >= uint(N); uint i = id % N; F o; C c = cam(t); int k = seg(t);
  B b = block(k, i, t);
  if (k > 1) {                                                                  // swarm flies between formations
    float z = ss(0., 1., (t - CUT[k - 1] - hs(i + 7) * .9) / 1.1);
    if (z < 1) { B a = block(k - 1, i, t); float w = 4 * z * (1 - z);
      b.p = mix(a.p, b.p, z) + w * (float3(hs(i + 3), hs(i + 4), hs(i + 5)) - .5) * float3(7, 5, 7); b.p.y += w; b.s = mix(a.s, b.s, z); b.c = mix(a.c, b.c, z); b.e = mix(a.e, b.e, z) + VI * w * .6; b.r = mix(a.r, b.r, z) + w * 3 * hs(i + 6); }
  }
  float fl = flo(t); float3 eye = c.o; if (m) eye.y = 2 * fl - eye.y;            // reflections: seen by a mirrored eye
  float2x2 A = R(b.r.x), P = R(b.r.y);
  float3 le = eye - b.p; le.yz = le.yz * P; le.xz = le.xz * A;                   // eye in block space picks the 3 visible faces
  uint fa = q / 6, z = q % 6; float2 uv = float2(z == 1 || z == 2 || z == 4, z == 2 || z == 4 || z == 5) * 2 - 1;
  float3 n = 0, l; n[fa] = le[fa] > 0 ? 1 : -1; l = n; l[(fa + 1) % 3] = uv.x; l[(fa + 2) % 3] = uv.y; o.u = uv; o.s = float2(b.s[(fa + 1) % 3], b.s[(fa + 2) % 3]);
  l *= b.s; l.xz = A * l.xz; l.yz = P * l.yz; n.xz = A * n.xz; n.yz = P * n.yz;
  float3 w = b.p + l; o.w = w; o.n = n; o.c = b.c; o.e = b.e; o.k = m ? .32 * exp(-(w.y - fl) * .16) * step(fl, w.y) : 1;
  if (m) w.y = 2 * fl - w.y;
  float3 f = normalize(c.l - c.o), x = normalize(cross(f, float3(0, 1, 0))), y = cross(x, f), d = w - c.o; float D = dot(d, f);
  o.p = float4(dot(d, x) * c.f / g.a, dot(d, y) * c.f, D * 1.001 - .2, D); if (b.s.x <= 0) o.p = float4(0, 0, -1, 1);
  return o;
}
fragment float4 fp(F i [[stage_in]], constant U &g [[buffer(0)]]) {
  float t = g.t; C c = cam(t); float3 v = normalize(i.w - c.o), n = i.n, r;
  float2 e = (1 - abs(i.u)) * i.s; float ed = min(e.x, e.y), wd = min(i.s.x, i.s.y);
  float bv = ss(wd * .16, 0., ed);                                              // bevel: bend the normal at the rim
  n = normalize(n + bv * .35 * (float3(0, 1, 0) - v * .6)); r = reflect(v, n);
  float fr = .06 + .94 * pow(1 - saturate(dot(n, -v)), 5.);
  float3 L = normalize(float3(.5, .8, .35)); float df = saturate(dot(n, L));
  float ao = mix(.15, 1., saturate(i.w.y * .12 + .1)); ao = mix(ao, 1., t > 36 ? ss(40., 41., t) : ss(24., 25., t) * ss(33., 32., t));
  float3 o = i.c * (df * float3(1, .95, .9) * .75 + (.5 + .5 * n.y) * float3(.05, .045, .085) + saturate(dot(n, normalize(float3(-.85, .25, -.2)))) * LA * .35) * ao;
  o += env(r, t) * (fr * .7 + bv * .12) * ao;
  o += i.e * (.22 + .5 * df + .2 * saturate(n.y) + .9 * bv);
  float dist = distance(i.w, c.o); o = mix(VI * .02, o, exp(-dist * (t < 40 ? .017 : .008)));
  return float4(min(o * i.k, 30.), 1);
}

// ---------------------------------------------------------------- post: bloom, type, mark, EDR tone map
static float3 smp(texture2d<float> x, float2 u) { return x.sample(S, u, level(0)).xyz; }
static float txt(texture2d<float> x, float2 p, int r, float2 c, float s, float a, float b, float t) {
  if (t < a || t > b + .8) return 0;
  float2 q = (p - c) / s; if (abs(q.y) > .124 || abs(q.x) > 1) return 0;        // atlas row: 2 wide, .25 tall
  float2 k = floor(q * 44); float h = ha(k + r * 13) * .55 + (q.x + 1) * .2;    // type assembles from blocks too
  float o = step(h, (t - a) * 1.3) * step((t - b) * 1.6, h);
  float2 w = fract(q * 44) - .5; float gr = (t - a) * 1.3 - h; o *= gr < .12 ? step(max(abs(w.x), abs(w.y)), gr * 4.2) : 1;
  return o * x.sample(S, float2(q.x * .5 + .5, (r + .5 - q.y * 4) / 8), level(0)).x;
}
fragment float4 ps(V i [[stage_in]], constant U &g [[buffer(0)]], texture2d<float> x [[texture(0)]], texture2d<float> y [[texture(1)]]) {
  float2 u = float2(i.u.x, -i.u.y) * .5 + .5, d = u - .5, p = i.u * float2(g.a, 1); float t = g.t, k = kick(t), b = 9;
  for (float e : {16., 24., 32., 40., 52.}) if (t >= e) b = t - e;
  u -= d * .05 * exp(-b * 6);
  float r2 = dot(d, d), ca = (.0015 + .004 * k + .02 * exp(-b * 5)) * r2 * 4;
  float3 c = float3(smp(x, u - d * ca).x, smp(x, u).y, smp(x, u + d * ca).z), m = c * .3;
  for (int l = 4; l < 9; l++) {
    float2 z = float2(x.get_width(l), x.get_height(l)), h = u * z - .5, f = fract(h); h -= f;
    float2 A = 1 - f, w0 = A * A * A / 6, w3 = f * f * f / 6, w1 = 2. / 3 - .5 * f * f * (2 - f), w2 = 1 - w0 - w1 - w3, g0 = w0 + w1, g1 = w2 + w3, p0 = (h - .5 + w1 / g0) / z, p1 = (h + 1.5 + w3 / g1) / z;
    m += g0.y * (g0.x * x.sample(S, p0, level(l)).xyz + g1.x * x.sample(S, float2(p1.x, p0.y), level(l)).xyz) + g1.y * (g0.x * x.sample(S, float2(p0.x, p1.y), level(l)).xyz + g1.x * x.sample(S, p1, level(l)).xyz);
  }
  c += m * .12 * (1 + .5 * k); c *= 1 - .9 * r2; c += exp(-b * 4) * LA * .7;
  float3 I = IN * 1.3, W = LA * 1.9;
  float lo = ss(-.3, -.75, p.y) * (t < 52 ? .82 : 0) * ss(2., 4., t); c *= 1 - lo;          // calm ground for the type
  #define T(r, y0, s, a, b, col) c = mix(c, col, txt(y, p, r, float2(0, y0), s, a, b, t));
  T(0, -.68, 2.1, 5., 14.6, I)
  T(1, -.68, 2.6, 16.3, 22.6, I)
  T(3, -.72, 1.7, 25., 30.8, I)
  T(2, -.62, 2., 32.8, 38.8, I)
  T(7, -.85, 1.05, 34.6, 38.8, W)
  T(4, -.68, 2.3, 41.5, 50.6, I)
  if (t > 56) {                                                                 // the exact mark, over the blocks that built it
    float2 q = (p * 16 / 1.95 - float2(0, 2.65)) * 10; float e = logo(q), f = ss(56.4, 57.2, t), w = fwidth(q.x);
    c = mix(c, VI * (1.15 + .25 * q.y / 37) + LA * 1.6 * exp(-.25 * abs(q.x + q.y * .5 + 60 - (t - 57.4) * 90)), ss(w, -w, e * 1.) * f);
    c += VI * exp(-max(e, 0.) * .16) * .16 * f * ss(-w, w, e) + LA * 2 * exp(-abs(t - 57.2) * 5) * exp(-max(e, 0.) * .2);
  }
  T(5, -.4, 2.2, 57., 90., I)
  T(6, -.68, 1.25, 58.5, 90., W)
  c = max(c, 0.); c += max(c - 1, 0.).gbr * .06 + max(c - 1, 0.).brg * .06;
  c = g.h * (1 - exp(-c / g.h * 1.05)); c += (ha(i.p.xy + fract(t) * 977) - .5) * .006;
  return float4(max(c, 0.) * ss(0., 1.5, t) * ss(64., 63., t), 1);
}
