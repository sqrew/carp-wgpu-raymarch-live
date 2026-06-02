# carp-wgpu-raymarch-live

A real-time, interactive showcase of the high-performance modular raymarching stack for the [Carp](https://github.com/carp-lang/Carp) programming language.

This project demonstrates the "Neon Infinite Grid" scene, featuring infinite procedural repetition, smooth-subtraction artifacts, mirrored floor reflections, and atmospheric fog, all running at 60+ FPS on the GPU.

## Features
- **Real-Time GPU Traversal**: Utilizes `carp-raymarch` WGSL kernels for stable, high-dist traversal.
- **Interactive Navigation**: Fly through the infinite field with WASD and the mouse.
- **Modular Integration**: Stitches together `carp-sdf`, `carp-raymarch`, and `carp-render` for a complete rendering pipeline.
- **PBR Signals**: Implements emission, soft shadows, and ambient occlusion in real-time.

## Prerequisites
- **[Carp-fork](https://github.com/sqrew/Carp)**: Requires the `wgpu-rendering-and-compute` branch.
- **WGPU Modules**: Assumes `carp-sdf`, `carp-raymarch`, and `carp-render` are cloned in the same parent directory.

## How to Run
Use the provided `run.sh` script to build and execute the showcase:
```bash
./run.sh
```

### Controls
- **WASD**: Move forward/backward/left/right.
- **Q / E**: Move up / down.
- **Mouse**: Look around.
- **ESC**: Quit.

## License
MIT
