---
name: honda-oem-blueprint-to-roblox
description: >-
  Fetches Honda motorcycle OEM exploded blueprints and reference diagrams from
  https://oem-bike-parts.com/en/parts/honda and converts them into detailed,
  articulated, drivable Roblox Studio 3D vehicle models. Use when the user asks
  to model, rebuild, or upgrade a Honda motorbike or scooter (e.g. Dream, Wave,
  Vision, Vario, SH) from factory blueprints or parts diagrams.
---

# Honda OEM Blueprint to Roblox Model

Use this workflow whenever building or upgrading a Honda motorbike/scooter in Roblox Studio from factory reference diagrams.

## 1. Source Blueprints & Parts Diagrams
- Primary reference catalog: `https://oem-bike-parts.com/en/parts/honda`
- Browse by **model, year, and regional variant** to locate exploded microfiche assemblies:
  - **Frame & Fairing / Bodywork** (leg shield, aprons, fenders, seat, grab rail)
  - **Handlebar / Steering Stem / Mirrors** (neck pivot angle, grip spacing)
  - **Front & Rear Wheels** (hub centers, tire outer radius, spoked vs alloy rim, brake disc/drum)
  - **Meter / Speedometer Cluster** (analog vs hybrid vs negative-LCD/TFT layout, gear boxes, warning LEDs)
  - **Exhaust, Engine Block & Kickstand** (right-side muffler profile, left-side kickstand hinge)
- **Access rule:** If the site presents a CAPTCHA, anti-bot gate, login wall, or blocks fetching, stop and ask the user to open it directly and save the needed diagram images into `Pic/`. Never attempt to bypass gates or anti-bot checks.

## 2. Reference Image Preparation
- Store reference sheets in `Pic/` with clean lowercase ASCII filenames (e.g., `Pic/xe_dream_nau.png`, `Pic/xe_wave_do.png`, `Pic/xe_vision_trang.png`, `Pic/xe_vario_den.png`, `Pic/xe_sh_trang.png`).
- `store_image` enforces a **5 MB max file size**. For multi-panel turnaround sheets, crop the clean **3/4 perspective view** (and trim any corner watermark) into a scratch `.jpg` before passing to `store_image`. Never send a 4-panel collage straight into 3D generation.

## 3. Generate Detailed Segmented 3D Model in Roblox Studio
1. Upload the cropped reference with `store_image` → returns `IMAGEID_<id>`.
2. Call `generate_mesh` (`async: true` to avoid timeouts) with:
   - `hintImage`: `IMAGEID_<id>`
   - `segmentation`: `"explicit"`
   - `partNames`: `"body, front wheel, rear wheel, handlebar"` (comma-separated string, NOT a JSON array string, to avoid bracketed part names)
   - `maxTriangles`: `10000`–`12000`
   - `size`: approximate motorbike proportions in studs (`x: 2.9–3.0`, `y: 4.6–5.0`, `z: 6.1–7.1`).
3. Wait with `wait_job_finished` (`timeout: 45`, retry if still `Running`).
4. Locate the inserted model via `CollectionService:GetTagged(<tag>)`, normalize its 4 `MeshPart`s to `Body`, `FrontWheel`, `RearWheel`, `Handlebar`, set `PrimaryPart = Body`, rotate so `RearWheel → FrontWheel` points straight along **`-Z`**, and ground the bounding-box bottom at the road top (`y = 0.20`).
   - *Note:* Always inspect part sizes with `GetDescendants()` (meshes can be nested inside a child container). If `Handlebar` includes the front fork (as occurred on `XeDreamNau_Replica`), set `frontWheelSteers = true/false` appropriately in `BikeCatalog.luau` and verify visually when steering.

## 4. Articulated Drivable Rig & Dashboard Integration
- **Showroom & Templates:**
  - Keep display replicas lined up in `Workspace.BikeShowroom` with `ProximityPrompt` (`BikeId` attribute) so players can pick any bike with `E`.
  - Store flat un-nested clones (`Body`, `FrontWheel`, `RearWheel`, `Handlebar`, `CanCollide = false`, `Massless = true`, `Anchored = true` in ground-centered local space facing `-Z`) under `ReplicatedStorage.BikeTemplates.<BIKE_ID>`.
- **Active Vehicle (`Workspace.DeliveryBike`):**
  - Hide legacy blocky visual parts (`Transparency = 1`) while keeping `Chassis`, `DriverSeat`, `PassengerSeat`, `TrayPivot`/food props, `KickstandArm/Foot`, and physics constraints intact.
  - Attach `ActiveBikeVisuals` using `Weld` pivots driven in `VehicleServer.server.luau`:
    - `VisBodyWeld` fixed to `Chassis` at ground offset (`y = -1.80`).
    - `VisHandlebarWeld` rotating yaw (`±28°`) around `steerNeckLocalPos` following steering (`A`/`D`).
    - `VisFrontWheelWeld` rotating yaw with the steering neck (when `frontWheelSteers`) + spinning pitch around its hub X-axis.
    - `VisRearWheelWeld` spinning pitch around its hub X-axis (locked when braking straight with `Space`).
- **Unique Engine Specs & Dashboards:**
  - Register each bike in `src/ReplicatedStorage/Shared/BikeCatalog.luau` with distinct `maxSpeed`, `accel`, `brakeDecel`, `handbrakeDecel`, `lateralGrip`, `driftGrip`, `boostSpeedMult`, `boostAccelMult`, `sloshScale`, `wheelRadius`, and `dashOffsetFromHandlebar`.
  - Build and mount its matching cluster (`SurfaceGui`, `Face = Enum.NormalId.Back`, `PixelsPerStud = 420`) on the `Handlebar` via `src/ReplicatedStorage/Shared/DashboardFactory.luau` so it turns physically with the handlebars and displays live speed, needle/digits, gear (`N-1-2-3-4` for semi-auto), blinkers (`◄ ►`), `CHỐNG`, `DRIFT!`, `BOOST!`.

## 5. Verification Checklist
1. Check `loadstring` compiles for every edited script and save with `save_place` **before** launching Play Solo on TeamCreate cloud places (so the running test loads the latest script revisions, not stale drafts).
2. Capture `screen_capture` from front 3/4, rear, side, and Driver First-Person (`DriverFP`) behind the handlebar/dashboard. Confirm zero clipping, zero floating parts, clear sightlines to the dashboard, and hands aligned to the grips.
3. In Play Solo, hold `W + D` and confirm:
   - `VisHandlebarWeld.C0` yaws and `SteerAngleDeg` updates (`±28°`).
   - `VisFrontWheelWeld.C0` and `VisRearWheelWeld.C0` spin continuously.
   - `KickstandDown` retracts automatically on throttle (`W`).
   - `Space` straight brakes to `0` without ejecting the driver; `Space + A/D` triggers `IsDrifting`.
   - `get_console_output` shows `0` script errors.
4. Sync source files under `src/`, update `README.md`, and run `save_place`.
