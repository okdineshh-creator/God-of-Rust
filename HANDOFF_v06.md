# God of Rust • Part I • The Low Gate

14 December 2026 • Desktop-first local release candidate

[Open the saved Roblox Studio place](GOR_Part1_v06.rbxl). The owner’s play windows are separate. Do not stop them. Previous builds are preserved. Nothing was published or uploaded. No Robux was spent. The trailer is separate.

## Play the chapter

Choose **Begin Game** or press Enter. Hold E during the forge memory to skip. Release E and hold again to stand. Turning Cutscenes off in Settings also starts you on the cave floor. Grell waits for you. Walk toward him to trigger his challenge.

| Action | Desktop |
|---|---|
| Move and look | WASD and mouse |
| Focus | Q or middle mouse |
| Light chain | Tap left mouse |
| Heavy | Hold left mouse or press E |
| Guard or deflect | Hold right mouse or tap on contact |
| Evade or run | Space to evade, Shift to run while moving outside focus |
| Critical or rage | F |
| Flask | R |
| Interact at a landmark | E |
| Retry or continue after victory | Enter |

The ford opens after Grell. Rest by the fire, stand when ready, then find Orren and follow the lamps to Vane. Cross either side bridge for a detour. Bell Garden and Ember Mill lie to the west. Pilgrim Court and Fisher’s Watch lie to the east. Red crosses mark the sealed Ashen Pass and Salt Road. Vane has three phases. Return the brass key to Orren after the fight. The finale lets you explore the ford again, replay, or view optional supporter passes. Part II is still in development. The ford is a free-roam region connected to separate fight arenas.

## Release status

**Hold public release and paid promotion.** Desktop frame time and live-client compatibility remain open. Keep the game free. No publication, external sharing, new imports, account changes or paid actions without the owner's approval. Preserve the clothed local cast. No external animation packs were used.

1. Before any authorized private test, check rights and Roblox permissions for the cast, bundled art, animations and audio. Configure one player per server, R15, landscape mobile and the experience’s [Mesh / Image API permission](https://create.roblox.com/docs/reference/engine/classes/EditableMesh). Review the appropriate audience questionnaire. The local project has no account configuration.
2. Crone and Vane are generated once per server using [session content](https://create.roblox.com/docs/reference/engine/classes/AssetService). Grell uses Vane’s skeleton and armor with his own silhouette and livery. Orren uses Crone’s rig. The compressed source stays in ServerStorage. A failed build holds at the title with an explanation. A transient missing download offers retry. Verify all meshes, bones and eight texture maps per template after a cold join and reconnect in a private Roblox Player test. Confirm both characters remain visible with real network delay.
3. Recheck the final executable on a physical Windows PC, iPhone and Android phone. Test simultaneous movement, camera and guard, cancel on focus loss, held inputs and all prompts. Repeat the entire game unassisted. Check the eave at Orren's hut and the side routes, both sealed gates, rock collisions, bridges, death at each phase, replay and postgame exploration. Verify all audio loads in the published experience. Review the recurring Studio asset-type warning for 203785492. It does not match the pooled voice IDs.
4. Compare GPU frame time, draw calls and shadow triangles in isolation with only one Player window. Use the same camera path and high graphics for every comparison. Target 16.67 ms per frame. Keep the light shafts, contact shadows, foliage, textured models, effects and Realistic lighting. A Vane scene sample showed about 1.74 million shadow triangles, which warrants profiling. Multiple Studio windows were open during local tests. Their effect on frame time has not been isolated.
5. [Support setup](SUPPORT.md) covers the disabled pass configuration, real price retrieval and server verification. Pro and Ultra are separate one-time passes. A Pro purchase is not credited toward Ultra. Both IDs are zero. No sales or votes are live. The Ultra ballot uses fixed choices. Do not add email or off-platform links to the game. See [Roblox Community Standards](https://about.roblox.com/community-standards).

## Local verification

| Check | Observed |
|---|---|
| Source and packaging | Luau analysis clean. 98 of 98 source scripts matched the Studio-saved place. Realistic lighting, priority and global shadows verified in Edit. |
| Offline | 108 unit tests passed, including gate distance, expanded bounds and chapter replay logic. Separate mock tests passed for supporter access and vote persistence failure. Both animation harnesses passed. |
| Animation | 32 clips decoded. 1,193 gameplay frames sampled. Worst hand turn over a 30 Hz interval changed from 171.73° to 72.27°. This is a numeric scan. The transitions were not all visually reviewed. Variations preserve damage and hit windows. |
| Saved desktop build | Both templates passed 19 mesh, 58 bone and eight map checks on the Play client. All 31 pooled voices loaded. Tested title and skip to Stand. The session was left running when user play became apparent. |
| Desktop progression | Earlier v06 QA reached Grell’s challenge at 23 studs, rest, river crossing, Orren, shrine, all three Vane phases, victory, key return, finale and free-roam re-entry. Tests included forced transitions, QA button actions and scripted movement. The eave camera collision fix and removal of redundant mannequin geometry followed this run. |
| Mobile | Early builds used Studio’s iPhone 7 and Galaxy A06 presets. Verified the Android layout, retry, scripted combat actions, phase progression and return screen. The iPhone layout exposed the original overlap. The revised whole chapter still requires device testing. |
| Failure path | Injecting a simulated denied mesh API in the QA copy left the title unready with Status Failed. The fault was removed. Actual published permissions have not been tested. |

### Measured rendering

Game graphics were set to High. These are Mac Studio measurements. They do not establish native Windows, physical phone or production Player performance.

| Test | Frames | Average FPS | p95 | Worst |
|---|---:|---:|---:|---:|
| Early Galaxy A06 preset, Grell retry | 363 | 59.70 | 17.41 ms | 53.76 ms |
| Earlier Average Windows preset, Grell | 203 | 33.31 | 34.71 ms | 39.92 ms |
| Saved build, 958 × 449 Studio viewport, Grell | 297 | 37.09 | 35.78 ms | 44.68 ms |
| Saved build, same viewport, Vane | 339 | 42.24 | 31.98 ms | 36.11 ms |

Run `python3 tests/check-release.py GOR_Part1_v06.rbxl`, `lune run tests/run.luau` and `lune run tests/support-runtime.luau` from Part 1. For animation harnesses set GOR_TEST_OUT to an existing temporary directory, run `python3 tests/anim/make_test.py`, then run the generated _combined.luau and _driver.luau with Lune. The Studio client checks in tests/studio-cast.luau and tests/studio-render.luau read the runtime. Use tests/studio-motion.luau and tests/studio-touch.luau only in an isolated QA session. The input simulations do not exercise a physical keyboard or touch sensor.

The Studio-saved place SHA-256 is `be69046a78fa7db58f45764853e40e32aa5cd5a518c8a371bd54138edf095f95`. Reapply Realistic lighting, PrioritizeLightingQuality and GlobalShadows in Studio Edit after Rojo builds, save to a fresh local version and verify script parity before use.
