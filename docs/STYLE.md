# God of Rust: style guide (W0)

Read this and HANDOFF-FULL before touching art, scenes or UI. Owner rules in the handoff win over this file.

## Look
- Dark, realistic, firelit and hazy. Warm fire against cool river-side daylight. Close over-the-shoulder camera.
- Nothing blocky, nothing that reads as default Roblox: no default avatar, movement, camera, core GUI or stock parts in frame.
- No magic. Iron, rust, leather, cloth, wood, mud, moss.
- Original story and designs only.

## Palette (sRGB)
| Use | Hex |
|---|---|
| Fire key light | #FF9E58 |
| Cool sky fill (ColorShift_Top) | #D6E8FF |
| Shadow ambient | #343E40 |
| Outdoor ambient | #687A80 |
| Rusted iron (mid) | #7A5A3C |
| Bare iron (worn edges) | #8C9096 |
| Leather | #4A3226 |
| Tabard red | #7A2E2A |
| Old hair grey | #A9A7A2 |
| UI text | #E8E2D6 |
| UI accent (rust) | #B5532A |
Saturation stays low. The only strong colours on screen are fire, sparks and blood.

## Lighting (Studio)
- `Lighting.LightingStyle = Realistic`, `PrioritizeLightingQuality = true`. Never use or mention `Lighting.Technology`.
- Jungle clearing reference values live in `trailer/build/look.luau` (ClockTime 8.3, Brightness 3, Exposure 0.9, Atmosphere haze, Bloom, SunRays, DepthOfField per shot).
- Every scene has one warm practical (fire, torch) and cool ambient. No flat full-bright scenes.

## Scale and units
- 1 stud = 0.28 m. Blender works in metres.
- FBX from Blender imports 100x too big: scale the imported model by 0.035714 for life size.
- Crone is about 1.75 m. Grell is 7 to 8 ft. Vane is a giant: life size x 1.54 in the clearing.
- Ground in the trailer place sits at y = 2.0 (smooth terrain is about 2 studs above the voxel height).

## Naming
- Assets: `GOR_<Type>_<Name>_v##` (Type: Char, Env, Prop, Wpn, Fx, Snd, UI, Preview). Example: `GOR_Char_Vane_v02`.
- Blender files: `art/<area>/GOR_<Name>_v##.blend`. Never overwrite a version the owner has seen; make the next number.
- Studio: scene content under `workspace.GOR_Scene`, sounds under `SoundService.GOR_Audio`, post effects named `GOR_<Effect>`.
- Git: one branch per workstream, merged into `main` by the lead.

## Folders
| Path | Holds |
|---|---|
| `src/shared`, `src/server`, `src/client`, `src/character` | Game code (Rojo) |
| `art/characters`, `art/env`, `art/props`, `art/greybox` | Blender sources, FBX, textures |
| `art/tools` | Blender build scripts (reproducible assets) |
| `trailer/src`, `trailer/build`, `trailer/tools` | Cinematic code, scene/look/audio build scripts, capture tools |
| `trailer/preview`, `art/characters/previews` | Previews shown to the owner |
| `docs` | This guide and design notes |
| `backups`, `trailer/capture` | Local scratch, not in git |

## Characters
- Custom skinned rig (UE-style bone names, 53 body bones). Face bones where a face is seen close: `jaw`, `brow_l`, `brow_r`, `lid_l`, `lid_r`.
- Real heads (MPFB base), real hair cards, PBR materials. Armour plates need thickness, rolled rims and rivets; no bare subdivided blobs.
- Game budget is 10k triangles per character. Cinematic heroes may exceed it; each MeshPart stays under 15k triangles.
- Skin textures are uploaded head and neck only. Never upload a full-body skin map.
- Hair, brows and lashes use SurfaceAppearance with AlphaMode Transparency.

## Animation and impact
- Splined keys with overlap (hips lead, head trails). No linear joint tweens.
- Every hit has anticipation, a 0.1 to 0.15 s hitstop, sparks, a light flash, dust and a rebound.

## Audio
- Music bed, ambience, footsteps on every visible step, cloth or armour foley, whoosh before a swing, layered metal on impact.
- Sources are listed in `trailer/build/audio.luau`. Community uploads are placeholders and are replaced before release.

## Previews and capture
- In-engine means recorded in Roblox Studio. Blender renders are labelled as Blender previews and never passed off as in-engine.
- Studio must be the front window while recording. One real-time take, cut with ffmpeg.
- Previews go to `/mnt/project-files/previews/` and `trailer/preview/`.

## Not without the owner's yes
Publishing, anything paid, public asset uploads.
