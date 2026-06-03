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

fn rotateX(p: vec3<f32>, a: f32) -> vec3<f32> {
    let c = cos(a); let s = sin(a);
    return vec3<f32>(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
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

fn worldSDF(p_in: vec3<f32>) -> f32 {
    let floor_dist = sdPlane(p_in, vec3<f32>(0.0, 1.0, 0.0), 2.0);
    
    // --- 1. THE HYPER-GRID ---
    let p_rep = repeat(p_in, vec3<f32>(8.0, 0.0, 8.0));
    let cell_id = floor(p_in.xz / 8.0 + 0.5);
    let h = hash(cell_id);
    
    // --- 2. THE TWIST ---
    var q = p_rep;
    q = rotateY(q, p_in.y * 0.5 + u.time * (0.5 + h)); 
    
    let box = sdBox(q, vec3<f32>(0.2, 5.0, 0.2));
    let inner = sdBox(q, vec3<f32>(0.1, 5.1, 0.1));
    let conduit = smin(box, inner, 0.1);
    
    return min(conduit, floor_dist);
}

fn worldMaterial(p_in: vec3<f32>) -> i32 {
    let p_rep = repeat(p_in, vec3<f32>(8.0, 0.0, 8.0));
    let floor_dist = sdPlane(p_in, vec3<f32>(0.0, 1.0, 0.0), 2.0);
    
    var q = p_rep;
    q = rotateY(q, p_in.y * 0.5 + u.time);
    let conduit = sdBox(q, vec3<f32>(0.2, 5.0, 0.2));
    
    if (conduit < floor_dist) { return 0; }
    return 1;
}

// --- Rendering ---

@fragment
fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {
    let aspect = u.width / u.height;
    let uv = (in.uv * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
    
    let ro = u.cam_pos.xyz;
    let front = normalize(u.cam_dir.xyz);
    let right = normalize(cross(front, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, front);
    let rd = normalize(uv.x * right + uv.y * up + front * 1.5);
    
    let hit = march(ro, rd, 100u, 300.0, 0.01, 0.01, 0.01);
    
    var background = vec3<f32>(0.005, 0.005, 0.01);
    
    if (hit.hit) {
        let n = hit.normal;
        let p = hit.p;
        let id = hit.material_id;
        
        var color = vec3<f32>(0.0);
        if (id == 0) {
            let hue = fract(p.y * 0.1 + u.time * 0.2);
            color = palette(hue) * 2.0;
            color *= (0.8 + 0.2 * sin(p.y * 5.0 - u.time * 10.0));
        } else {
            let grid = step(0.95, fract(p.x * 0.5)) + step(0.95, fract(p.z * 0.5));
            color = mix(vec3<f32>(0.05), vec3<f32>(0.2, 0.4, 1.0), grid * 0.5);
        }
        
        let s = shadow(p + n * 0.1, normalize(vec3<f32>(1.0, 1.0, 0.0)), 0.1, 20.0, 8.0, 16u, 0.01);
        let ao = ambientOcclusion(p, n, 0.2, 3u);
        
        color *= s * ao;
        
        let fog = 1.0 - exp(-hit.t * 0.02);
        return vec4<f32>(mix(color, background, fog), 1.0);
    }
    
    return vec4<f32>(background, 1.0);
}
