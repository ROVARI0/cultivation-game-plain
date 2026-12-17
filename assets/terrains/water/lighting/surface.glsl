    extern Image lakebed;
    extern Image caustics;
    extern vec2 canvasSize;
    extern vec2 worldOrigin;
    extern float phase;
    extern float seconds;

    float glints(vec2 world) {
        vec2 size = vec2(170.0, 97.0);
        vec2 cell = floor(world / size);
        float seed = fract(sin(dot(cell, vec2(31.7, 73.1))) * 437.25);
        vec2 p = mod(world, size) - size * (0.24 + 0.52 * fract(seed * vec2(11.0, 17.0)));
        float pulse = sin(seconds * (1.2 + seed) + seed * 35.0);
        if (seed < 0.48) return 0.0;
        p.x += 4.0 * pulse;
        float a = length(vec2(max(abs(p.x) - 11.0, 0.0), p.y));
        float b = length(vec2(max(abs(p.x - 7.0) - 6.5, 0.0), p.y - 4.0));
        return (1.0 - smoothstep(0.65, 1.5, min(a,b))) * (0.53 + 0.28 * pulse);
    }

    vec4 effect(vec4 tint, Image surface, vec2 uv, vec2 screen) {
        vec4 water = Texel(surface, uv);
        if (water.a == 0.0) discard;

        vec4 bed = Texel(lakebed, screen / canvasSize);
        float depth = clamp((1.0 - tint.r) / 0.78, 0.0, 1.0);
        vec3 haze = mix(vec3(0.07, 0.74, 0.63), vec3(0.01, 0.42, 0.46), depth);
        vec3 color = mix(bed.rgb + haze * (1.0 - bed.a), haze, 0.04 + 0.20 * depth);

        vec2 world = screen - worldOrigin;
        vec2 uvLight = world / vec2(352.0, 202.0);
        vec2 warp = sin(uvLight.yx * 12.0 + seconds * vec2(0.68, 0.53));
        vec2 sampleUV = uvLight + phase * vec2(3.0, -2.0) + 0.013 * warp;
        float light = Texel(caustics, sampleUV).r;
        vec2 offset = vec2(0.004, 0.0);
        float halo = Texel(caustics, sampleUV + offset).r + Texel(caustics, sampleUV - offset).r
                   + Texel(caustics, sampleUV + offset.yx).r + Texel(caustics, sampleUV - offset.yx).r;
        float strength = mix(0.22, 0.035, depth) * (0.76 + 0.24 * warp.x);
        color = mix(color, vec3(0.62, 1.0, 0.88), strength * (0.55 * light + 0.1125 * halo));
        color = mix(color, vec3(1.0, 0.99, 0.79), glints(world));
        return vec4(color, water.a * tint.a);
    }
