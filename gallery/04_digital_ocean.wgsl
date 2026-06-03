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

fn rotateY(p: vec3<f32>, a: f32) -> vec3<f32> {
    let c = cos(a); let s = sin(a);
    return vec3<f32>(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
}

// --- Scene Logic ---

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn worldSDF(p_in: vec3<f32>) -> f32 {
    // --- 1. OCEAN WAVES ---
    let wave = sin(p_in.x * 0.5 + u.time) * cos(p_in.z * 0.3 + u.time * 0.5) * 0.5;
    let floor_dist = sdPlane(p_in, vec3<f32>(0.0, 1.0, 0.0), 1.0 + wave);
    
    // --- 2. FLOATING ARTIFACTS ---
    let p_rep = repeat(p_in + vec3<f32>(0.0, wave * 0.5, 0.0), vec3<f32>(10.0, 0.0, 10.0));
    let cell_id = floor((p_in.xz + vec2<f32>(0.0, 0.0)) / 10.0 + 0.5);
    let h = hash(cell_id);
    
    var q = p_rep;
    q = rotateY(q, u.time * (0.5 + h) + h * 6.28);
    
    let artifact = sdBox(q, vec3<f32>(0.4)) - 0.05;
    
    return min(artifact, floor_dist);
}

fn worldMaterial(p: vec3<f32>) -> i32 {
    let wave = sin(p.x * 0.5 + u.time) * cos(p.z * 0.3 + u.time * 0.5) * 0.5;
    let artifact = sdBox(repeat(p + vec3<f32>(0.0, wave * 0.5, 0.0), vec3<f32>(10.0, 0.0, 10.0)), vec3<f32>(0.4)) - 0.05;
    let floor_dist = sdPlane(p, vec3<f32>(0.0, 1.0, 0.0), 1.0 + wave);
    
    if (artifact < floor_dist) { return 0; }
    return 1;
}

// --- Integration ---

@fragment
fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {
    let aspect = u.width / u.height;
    let uv = (in.uv * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
    
    let ro = u.cam_pos.xyz;
    let front = normalize(u.cam_dir.xyz);
    let right = normalize(cross(front, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, front);
    let rd = normalize(uv.x * right + uv.y * up + front * 1.5);
    
    let hit = march(ro, rd, 128u, 200.0, 0.01, 0.01, 0.01);
    
    // --- SUN BACKGROUND ---
    let sun_dir = normalize(vec3<f32>(0.0, 0.1, -1.0));
    let sun_dot = dot(rd, sun_dir);
    var background = vec3<f32>(0.02, 0.01, 0.05); 
    
    if (sun_dot > 0.98) {
        let stripe = step(0.1, sin(uv.y * 50.0 + u.time * 2.0));
        background = mix(background, vec3<f32>(1.0, 0.5, 0.1), stripe); 
    }
    
    if (hit.hit) {
        let n = hit.normal;
        let p = hit.p;
        let id = hit.material_id;
        
        var color = vec3<f32>(0.0);
        if (id == 0) {
            color = vec3<f32>(1.0, 0.4, 0.0) * (0.8 + 0.2 * sin(u.time * 5.0));
        } else {
            let reflect_dir = reflect(rd, n);
            let ref_sun = dot(reflect_dir, sun_dir);
            let ref_color = mix(vec3<f32>(0.1, 0.05, 0.2), vec3<f32>(1.0, 0.5, 0.1), step(0.99, ref_sun));
            color = ref_color;
        }
        
        let s = shadow(p + n * 0.1, sun_dir, 0.1, 50.0, 8.0, 16u, 0.01);
        let ao = ambientOcclusion(p, n, 0.2, 3u);
        
        color *= s * ao;
        
        let fog = 1.0 - exp(-hit.t * 0.01);
        return vec4<f32>(mix(color, background, fog), 1.0);
    }
    
    return vec4<f32>(background, 1.0);
}
