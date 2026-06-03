struct Uniforms { 
    time: f32, 
    width: f32, 
    height: f32, 
    _pad0: f32,
    cam_pos: vec4<f32>, 
    cam_dir: vec4<f32>
}
@group(0) @binding(0) var<uniform> u: Uniforms;

// --- SDF Primitives ---

fn sdSphere(p: vec3<f32>, r: f32) -> f32 { return length(p) - r; }

fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn sdPlane(p: vec3<f32>, n: vec3<f32>, h: f32) -> f32 { return dot(p, n) + h; }

fn repeat(p: vec3<f32>, c: vec3<f32>) -> vec3<f32> {
    var q = p;
    if (c.x > 1e-6) { q.x = p.x - c.x * floor(p.x / c.x + 0.5); }
    if (c.y > 1e-6) { q.y = p.y - c.y * floor(p.y / c.y + 0.5); }
    if (c.z > 1e-6) { q.z = p.z - c.z * floor(p.z / c.z + 0.5); }
    return q;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn rotateY(p: vec3<f32>, a: f32) -> vec3<f32> {
    let c = cos(a); let s = sin(a);
    return vec3<f32>(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
}

// --- Scene Logic ---

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn palette(t: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.263, 0.416, 0.557);
    return a + b * cos(6.28318 * (c * t + d));
}

// --- Masterpiece Complex Engines ---

fn complex_mult(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> { return vec2<f32>(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
fn complex_mag_squared(z: vec2<f32>) -> f32 { return z.x * z.x + z.y * z.y; }
fn complex_div(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    let b_mag_sq = complex_mag_squared(b);
    if (b_mag_sq < 0.0001) { return vec2<f32>(0.0, 0.0); }
    return vec2<f32>(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / b_mag_sq;
}

fn mandelbrot(c: vec2<f32>) -> f32 {
    var z = vec2<f32>(0.0);
    for (var i = 0u; i < 32u; i++) {
        if (complex_mag_squared(z) > 4.0) { return f32(i) / 32.0; }
        z = complex_mult(z, z) + c;
    }
    return 1.0;
}

fn newton_fractal(start_z: vec2<f32>, t: f32) -> f32 {
    var z = start_z;
    let a = vec2<f32>(0.5 + 0.3 * sin(t * 0.7), 0.2 + 0.4 * cos(t * 0.9));
    let b = vec2<f32>(-0.8 + 0.6 * cos(t * 1.1), 0.3 + 0.5 * sin(t * 0.8));
    for (var i = 0u; i < 24u; i++) {
        let z2 = complex_mult(z, z);
        let z3 = complex_mult(z2, z);
        let fz = z3 + complex_mult(a, z2) + b;
        let dfz = vec2<f32>(3.0, 0.0) * z2 + vec2<f32>(2.0, 0.0) * complex_mult(a, z);
        if (complex_mag_squared(dfz) < 0.0001) { break; }
        let z_next = z - complex_div(fz, dfz);
        if (complex_mag_squared(z_next - z) < 0.0001) { break; }
        z = z_next;
    }
    return fract(atan2(z.y, z.x) / 6.28 + 0.5);
}

fn menger(p_in: vec3<f32>) -> f32 {
    var p = p_in;
    var d = sdBox(p, vec3<f32>(1.0));
    var s = 1.0;
    for (var m = 0; m < 3; m++) {
        let a = fract(p * s * 0.5 + 0.5) - 0.5;
        p = abs(a);
        s *= 3.0;
        let da = max(p.x, p.y);
        let db = max(p.y, p.z);
        let dc = max(p.z, p.x);
        let c = (step(0.16, min(da, min(db, dc))) - 1.0) / s;
        d = max(d, c);
    }
    return d;
}

fn mandelbox(p_in: vec3<f32>) -> f32 {
    let scale = 2.5;
    var p = p_in;
    var v = p;
    var dr = 1.0;
    for (var i = 0; i < 4; i++) {
        v = clamp(v, vec3<f32>(-1.0), vec3<f32>(1.0)) * 2.0 - v;
        let r2 = dot(v, v);
        if (r2 < 0.5) { v = v * 2.0; dr = dr * 2.0; }
        else if (r2 < 1.0) { let f = 1.0 / r2; v = v * f; dr = dr * f; }
        v = v * scale + p;
        dr = dr * abs(scale) + 1.0;
    }
    return length(v) / abs(dr);
}

fn worldSDF(p_in: vec3<f32>) -> f32 {
    let floor_dist = sdPlane(p_in, vec3<f32>(0.0, 1.0, 0.0), 1.0);
    let p_rep = repeat(p_in, vec3<f32>(15.0, 0.0, 15.0));
    let d_bound = length(p_rep) - 5.0;
    if (d_bound > 0.1) { return min(d_bound, floor_dist); }
    let cell_id = floor(p_in.xz / 15.0 + 0.5);
    let h = fract(sin(dot(cell_id, vec2<f32>(12.9898, 78.233))) * 43758.5453);
    let morph = 0.5 + 0.5 * sin(u.time * 0.4 + h * 6.28);
    var q = p_rep;
    q = rotateY(q, u.time * 0.1 + h * 6.28);
    let m1 = menger(q / 2.0) * 2.0;
    let m2 = mandelbox(q / 2.0) * 2.0;
    let tower = mix(m1, m2, morph);
    return min(tower, floor_dist);
}

fn worldMaterial(p_in: vec3<f32>) -> i32 {
    let p_rep = repeat(p_in, vec3<f32>(15.0, 0.0, 15.0));
    let floor_dist = sdPlane(p_in, vec3<f32>(0.0, 1.0, 0.0), 1.0);
    let cell_id = floor(p_in.xz / 15.0 + 0.5);
    let h = fract(sin(dot(cell_id, vec2<f32>(12.9898, 78.233))) * 43758.5453);
    let morph = 0.5 + 0.5 * sin(u.time * 0.4 + h * 6.28);
    let m1 = menger(p_rep / 2.0) * 2.0;
    let m2 = mandelbox(p_rep / 2.0) * 2.0;
    let tower = mix(m1, m2, morph);
    if (tower < floor_dist) { return 0; }
    return 1;
}

// --- Fragment Shader Integrator ---

@fragment
fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {
    let aspect = u.width / u.height;
    let uv_orig = (in.uv * 2.0 - 1.0);
    let ro = u.cam_pos.xyz;
    let front = normalize(u.cam_dir.xyz);
    let right = normalize(cross(front, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, front);
    let rd = normalize(uv_orig.x * right + uv_orig.y * up + front * 1.5);
    let hit = march(ro, rd, 100u, 300.0, 0.01, 0.001, 0.01);
    let sun_dir = normalize(vec3<f32>(0.0, 0.1, -1.0));
    var background = vec3<f32>(0.01, 0.005, 0.02);
    if (hit.hit) {
        let n = hit.normal;
        let p = hit.p;
        let id = hit.material_id;
        var base_color = vec3<f32>(0.0);
        if (id == 0) {
            let local_p = repeat(p, vec3<f32>(15.0, 0.0, 15.0));
            let f_coord = local_p.xz * 0.5;
            let m_val = mandelbrot(f_coord);
            let n_val = newton_fractal(f_coord, u.time * 0.3);
            let metamorphosis = 0.5 + 0.5 * sin(u.time * 0.5 + p.y * 0.2);
            let final_f = mix(m_val, n_val, metamorphosis);
            base_color = palette(final_f + u.time * 0.05) * 1.5;
        } else {
            let grid = step(0.96, fract(p.x * 0.5)) + step(0.96, fract(p.z * 0.5));
            base_color = mix(vec3<f32>(0.01), vec3<f32>(0.0, 0.6, 1.0), grid);
        }
        let s = shadow(p + n * 0.1, sun_dir, 0.1, 30.0, 8.0, 16u, 0.01);
        let ao = ambientOcclusion(p, n, 0.2, 3u);
        let fog = 1.0 - exp(-hit.t * 0.02);
        return vec4<f32>(mix(base_color * s * ao, background, fog), 1.0);
    }
    return vec4<f32>(background, 1.0);
}
