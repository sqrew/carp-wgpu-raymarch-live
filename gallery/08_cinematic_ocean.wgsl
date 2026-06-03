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

fn sdPlane(p: vec3<f32>, n: vec3<f32>, h: f32) -> f32 { return dot(p, n) + h; }

// --- WATER ENGINE (Extreme FBM) ---

fn waves(p: vec2<f32>) -> f32 {
    var d = 0.0;
    var amp = 1.0;
    var freq = 0.2;
    let t = u.time;
    for (var i = 0; i < 4; i++) {
        let n = sin(p.x * freq + t) * cos(p.y * freq + t * 0.5);
        d += pow(abs(n), 1.5) * amp; 
        amp *= 0.5;
        freq *= 2.1;
    }
    return d * 2.0;
}

fn worldSDF(p_in: vec3<f32>) -> f32 {
    let w = waves(p_in.xz);
    return sdPlane(p_in, vec3<f32>(0.0, 1.0, 0.0), 1.5 + w);
}

fn worldMaterial(p_in: vec3<f32>) -> i32 {
    return 1;
}

// --- Integrator ---

@fragment
fn fs_main(frag_in: VertexOutput) -> @location(0) vec4<f32> {
    let aspect = u.width / u.height;
    let uv_orig = (frag_in.uv * 2.0 - 1.0);
    
    // --- 1. CHROMATIC ABERRATION (Triple Trace) ---
    let shift = 0.004 * length(uv_orig); 
    let uv_r = uv_orig * vec2<f32>(aspect, 1.0);
    let uv_g = (uv_orig + vec2<f32>(shift, 0.0)) * vec2<f32>(aspect, 1.0);
    let uv_b = (uv_orig - vec2<f32>(shift, 0.0)) * vec2<f32>(aspect, 1.0);
    
    let ro = u.cam_pos.xyz;
    let front = normalize(u.cam_dir.xyz);
    let right = normalize(cross(front, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, front);
    
    let rd_r = normalize(uv_r.x * right + uv_r.y * up + front * 1.5);
    let hit_r = march(ro, rd_r, 80u, 250.0, 0.01, 0.01, 0.01);
    
    let rd_g = normalize(uv_g.x * right + uv_g.y * up + front * 1.5);
    let hit_g = march(ro, rd_g, 40u, 250.0, 0.02, 0.01, 0.01);
    
    let rd_b = normalize(uv_b.x * right + uv_b.y * up + front * 1.5);
    let hit_b = march(ro, rd_b, 40u, 250.0, 0.02, 0.01, 0.01);
    
    let sun_dir = normalize(vec3<f32>(0.0, 0.05, -1.0));
    let sun_dot = dot(rd_r, sun_dir);
    var background_color = vec3<f32>(0.01, 0.005, 0.03);
    
    if (rd_r.y > 0.01) {
        let dist = 50.0 / rd_r.y; 
        let sky_p = ro + rd_r * dist;
        let grid = step(0.98, fract(sky_p.x * 0.1)) + step(0.98, fract(sky_p.z * 0.1));
        let fade = smoothstep(300.0, 50.0, dist); 
        background_color = mix(background_color, vec3<f32>(0.3, 0.1, 0.6), grid * 0.5 * fade);
    }
    if (sun_dot > 0.85) {
        background_color += vec3<f32>(1.0, 0.2, 0.5) * pow(sun_dot, 80.0) * 0.6;
        if (sun_dot > 0.985) {
            let stripe = step(0.1, sin(frag_in.uv.y * 60.0 + u.time * 2.0));
            background_color = mix(background_color, vec3<f32>(1.0, 0.3, 0.6), stripe);
        }
    }
    
    var color = background_color;
    
    if (hit_r.hit) {
        var n = hit_r.normal;
        let p = hit_r.p;
        n.x += sin(p.x * 30.0 + u.time * 8.0) * 0.05;
        n.z += cos(p.z * 25.0 + u.time * 7.0) * 0.05;
        n = normalize(n);
        
        let fresnel = pow(1.0 - max(0.0, dot(n, -rd_r)), 5.0);
        let ref_dir = reflect(rd_r, n);
        let ref_sun = pow(max(0.0, dot(ref_dir, sun_dir)), 128.0);
        let reflection_color = mix(vec3<f32>(0.02, 0.01, 0.05), vec3<f32>(1.0, 0.2, 0.6), ref_sun);
        
        let murky_blue = vec3<f32>(0.0, 0.05, 0.3);
        var surf_color = mix(murky_blue, reflection_color, fresnel);
        
        let crest = smoothstep(0.8, 1.5, waves(p.xz)); 
        surf_color += vec3<f32>(0.0, 1.0, 1.0) * crest * 0.8;
        surf_color += vec3<f32>(1.0, 0.9, 0.7) * ref_sun * 3.0;
        
        let s = shadow(p + n * 0.1, sun_dir, 0.1, 50.0, 12.0, 16u, 0.01);
        let fog_val = 1.0 - exp(-hit_r.t * 0.01);
        color = mix(surf_color * s, background_color, fog_val);
    }
    
    if (hit_g.hit) { color.g += 0.05; }
    if (hit_b.hit) { color.b += 0.05; }
    
    let vignette = smoothstep(1.5, 0.5, length(uv_orig));
    color *= vignette;
    color -= sin(frag_in.uv.y * 1000.0) * 0.02; 
    
    return vec4<f32>(color, 1.0);
}
