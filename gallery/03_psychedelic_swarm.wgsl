struct Uniforms { 
    time: f32, 
    width: f32, 
    height: f32, 
    _pad0: f32,
    cam_pos: vec4<f32>, 
    cam_dir: vec4<f32>
}
@group(0) @binding(0) var<uniform> u: Uniforms;

// --- SDF Primitives (from modular stack) ---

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

fn ssub(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 - 0.5 * (b + a) / k, 0.0, 1.0);
    return mix(b, -a, h) + k * h * (1.0 - h);
}

fn rotateX(p: vec3<f32>, a: f32) -> vec3<f32> {
    let c = cos(a); let s = sin(a);
    return vec3<f32>(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}

fn rotateY(p: vec3<f32>, a: f32) -> vec3<f32> {
    let c = cos(a); let s = sin(a);
    return vec3<f32>(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
}

fn rotateZ(p: vec3<f32>, a: f32) -> vec3<f32> {
    let c = cos(a); let s = sin(a);
    return vec3<f32>(c * p.x - s * p.y, s * p.x + c * p.y, p.z);
}

// --- Scene Logic ---

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn hash3(p: vec3<f32>) -> f32 {
    return fract(sin(dot(p, vec3<f32>(12.9898, 78.233, 45.164))) * 43758.5453);
}

fn palette(t: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.263, 0.416, 0.557);
    return a + b * cos(6.28318 * (c * t + d));
}

fn noise3(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    let a = hash(i.xy + i.z);
    let b = hash(i.xy + vec2<f32>(1.0, 0.0) + i.z);
    let c = hash(i.xy + vec2<f32>(0.0, 1.0) + i.z);
    let d = hash(i.xy + 1.0 + i.z);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y); 
}

fn worldSDF(p_in: vec3<f32>) -> f32 {
    // --- 1. WORLD WARP (Tunnel) ---
    let angle = atan2(p_in.x, p_in.y);
    let radius = length(p_in.xy);
    let p = vec3<f32>(angle * 10.0, radius - 10.0, p_in.z);
    
    let floor_dist = 1.0 - abs(radius - 10.0); 
    
    let p_rep = repeat(p, vec3<f32>(6.0, 0.0, 6.0));
    let cell_id = floor(p.xz / 6.0 + 0.5);
    let h = hash(cell_id);
    
    // --- 2. FRACTAL FOLD (KIFS) ---
    var q = p_rep;
    let growth = 0.5 + 0.5 * sin(u.time + h * 6.28);
    
    for (var i = 0; i < 3; i++) {
        q = abs(q) - (0.3 + 0.2 * growth);
        q = rotateX(q, u.time * 0.1 + h);
        q = rotateY(q, u.time * 0.2);
    }
    
    let box = sdBox(q, vec3<f32>(0.2 + 0.1 * growth));
    let sph = sdSphere(q, 0.25);
    let artifact = smin(box, sph, 0.05);
    
    return min(artifact, 10.0 - radius); // Stay inside tunnel
}

fn worldMaterial(p_in: vec3<f32>) -> i32 {
    let radius = length(p_in.xy);
    if (radius > 9.5) { return 0; } 
    return 1; 
}

// --- Solver and Pipelines ---

@vertex
fn vs_main(@builtin(vertex_index) vi: u32) -> VertexOutput {
    var pos = array<vec2<f32>, 3>(
        vec2<f32>(-1.0, -1.0),
        vec2<f32>( 3.0, -1.0),
        vec2<f32>(-1.0,  3.0)
    );
    var out: VertexOutput;
    out.position = vec4<f32>(pos[vi], 0.0, 1.0);
    out.uv = (pos[vi] + 1.0) * 0.5;
    return out;
}

@fragment
fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {
    let aspect = u.width / u.height;
    let uv_orig = (in.uv * 2.0 - 1.0);
    
    // --- 3. DIGITAL GLITCH (Chromatic Aberration) ---
    let shift = 0.005 * sin(u.time * 10.0);
    let uv_r = uv_orig * vec2<f32>(aspect, 1.0);
    let uv_g = (uv_orig + vec2<f32>(shift, 0.0)) * vec2<f32>(aspect, 1.0);
    let uv_b = (uv_orig - vec2<f32>(shift, 0.0)) * vec2<f32>(aspect, 1.0);
    
    let ro = u.cam_pos.xyz;
    let front = normalize(u.cam_dir.xyz);
    let right = normalize(cross(front, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, front);
    
    // Parallel traces
    let rd_r = normalize(uv_r.x * right + uv_r.y * up + front * 1.5);
    let hit_r = march(ro, rd_r, 80u, 100.0, 0.01, 0.01, 0.01);
    
    let rd_g = normalize(uv_g.x * right + uv_g.y * up + front * 1.5);
    let hit_g = march(ro, rd_g, 40u, 100.0, 0.02, 0.01, 0.01);
    
    let rd_b = normalize(uv_b.x * right + uv_b.y * up + front * 1.5);
    let hit_b = march(ro, rd_b, 40u, 100.0, 0.02, 0.01, 0.01);
    
    var final_color = vec3<f32>(0.01, 0.01, 0.02);
    
    if (hit_r.hit) {
        let n = hit_r.normal;
        let p = hit_r.p;
        
        let angle = atan2(p.x, p.y);
        let hue = fract(p.z * 0.05 + u.time * 0.1 + angle * 0.5);
        let emit_color = palette(hue);
        
        let light_pos = ro + vec3<f32>(0.0, 5.0, 0.0);
        let light_dir = normalize(light_pos - p);
        let s = shadow(p + n * 0.1, light_dir, 0.1, 10.0, 8.0, 16u, 0.01);
        let ao = ambientOcclusion(p, n, 0.2, 3u);
        
        let id = worldMaterial(p);
        if (id == 0) {
            final_color.r = emit_color.r * s * ao * 2.0;
        } else {
            final_color.r = 0.1 * s * ao;
        }
    }
    
    if (hit_g.hit) {
        let p = hit_g.p;
        let angle = atan2(p.x, p.y);
        let hue = fract(p.z * 0.05 + u.time * 0.1 + angle * 0.5);
        let emit_color = palette(hue);
        let id = worldMaterial(p);
        if (id == 0) { final_color.g = emit_color.g; } else { final_color.g = 0.05; }
    }
    
    if (hit_b.hit) {
        let p = hit_b.p;
        let angle = atan2(p.x, p.y);
        let hue = fract(p.z * 0.05 + u.time * 0.1 + angle * 0.5);
        let emit_color = palette(hue);
        let id = worldMaterial(p);
        if (id == 0) { final_color.b = emit_color.b; } else { final_color.b = 0.05; }
    }
    
    let scanline = sin(in.uv.y * 800.0) * 0.04;
    final_color -= scanline;
    
    let fog = 1.0 - exp(-hit_r.t * 0.04);
    final_color = mix(final_color, vec3<f32>(0.01, 0.01, 0.02), fog);
    
    return vec4<f32>(final_color, 1.0);
}
