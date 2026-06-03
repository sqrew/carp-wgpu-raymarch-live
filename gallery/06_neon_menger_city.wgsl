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

fn worldSDF(p_in: vec3<f32>) -> f32 {
    let floor_dist = sdPlane(p_in, vec3<f32>(0.0, 1.0, 0.0), 1.0);
    let p_rep = repeat(p_in, vec3<f32>(12.0, 0.0, 12.0));
    let cell_id = floor(p_in.xz / 12.0 + 0.5);
    let h = hash(cell_id);
    let d_bound = length(p_rep) - 3.0;
    if (d_bound > 0.1) { return min(d_bound, floor_dist); }
    var q = p_rep;
    q = rotateY(q, u.time * 0.1 + h * 6.28);
    let tower = menger(q / 2.0) * 2.0;
    return min(tower, floor_dist);
}

fn worldMaterial(p_in: vec3<f32>) -> i32 {
    let p_rep = repeat(p_in, vec3<f32>(12.0, 0.0, 12.0));
    let floor_dist = sdPlane(p_in, vec3<f32>(0.0, 1.0, 0.0), 1.0);
    let tower = menger(p_rep / 2.0) * 2.0;
    if (tower < floor_dist) { return 0; }
    return 1;
}

// --- Integration ---

@fragment
fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {
    let aspect = u.width / u.height;
    let uv_orig = (in.uv * 2.0 - 1.0);
    
    // --- CHROMATIC GLITCH ---
    let shift = 0.003 * sin(u.time * 5.0);
    let uv_r = uv_orig * vec2<f32>(aspect, 1.0);
    let uv_g = (uv_orig + vec2<f32>(shift, 0.0)) * vec2<f32>(aspect, 1.0);
    let uv_b = (uv_orig - vec2<f32>(shift, 0.0)) * vec2<f32>(aspect, 1.0);
    
    let ro = u.cam_pos.xyz;
    let front = normalize(u.cam_dir.xyz);
    let right = normalize(cross(front, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, front);
    
    let rd_r = normalize(uv_r.x * right + uv_r.y * up + front * 1.5);
    let hit_r = march(ro, rd_r, 100u, 300.0, 0.01, 0.001, 0.01);
    
    let rd_g = normalize(uv_g.x * right + uv_g.y * up + front * 1.5);
    let hit_g = march(ro, rd_g, 40u, 100.0, 0.02, 0.01, 0.01);
    
    let rd_b = normalize(uv_b.x * right + uv_b.y * up + front * 1.5);
    let hit_b = march(ro, rd_b, 40u, 100.0, 0.02, 0.01, 0.01);
    
    let sun_dir = normalize(vec3<f32>(0.0, 0.05, -1.0));
    var background = vec3<f32>(0.01, 0.005, 0.02);
    if (dot(rd_r, sun_dir) > 0.98) {
        let stripe = step(0.1, sin(in.uv.y * 60.0 + u.time * 2.0));
        background = mix(background, vec3<f32>(1.0, 0.2, 0.5), stripe);
    }
    
    var color = background;
    
    if (hit_r.hit) {
        let n = hit_r.normal;
        let p = hit_r.p;
        let id = hit_r.material_id;
        
        if (id == 0) {
            let h = hash(floor(p.xz / 12.0 + 0.5));
            color = palette(h + u.time * 0.1) * 1.5;
        } else {
            let grid = step(0.96, fract(p.x * 0.5)) + step(0.96, fract(p.z * 0.5));
            let grid_color = mix(vec3<f32>(0.01), vec3<f32>(0.0, 0.6, 1.0), grid);
            let ref_dir = reflect(rd_r, n);
            let ref_sun = step(0.99, dot(ref_dir, sun_dir));
            color = grid_color + vec3<f32>(1.0, 0.2, 0.5) * ref_sun;
        }
        
        let s = shadow(p + n * 0.1, sun_dir, 0.1, 30.0, 8.0, 16u, 0.01);
        let ao = ambientOcclusion(p, n, 0.2, 3u);
        color *= s * ao;
        let fog = 1.0 - exp(-hit_r.t * 0.02);
        color = mix(color, background, fog);
    }
    
    if (hit_g.hit) {
        let id = worldMaterial(hit_g.p);
        if (id == 0) { color.g += 0.1; }
    }
    if (hit_b.hit) {
        let id = worldMaterial(hit_b.p);
        if (id == 0) { color.b += 0.1; }
    }
    
    color -= sin(in.uv.y * 1000.0) * 0.03;
    return vec4<f32>(color, 1.0);
}
struct VertexOutput {
    @builtin(position) position: vec4<f32>,
    @location(0) uv: vec2<f32>,
}
