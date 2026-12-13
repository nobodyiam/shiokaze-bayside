# Shiokaze Bayside Run / 潮风湾岸 · v0.16.0

[简体中文](README.md) · **English**

[Game website and gameplay footage](https://race.nobodyiam.com/?lang=en) · [Download v0.16.0](https://race.nobodyiam.com/?lang=en#downloads) · [Playtest feedback](https://github.com/nobodyiam/shiokaze-bayside/issues)

Shiokaze Bayside Run is an arcade racer set in a working harbor. Pick one of five cars and race the other four through the Wind Gallery, or take the long way around the breakwater as a shower rolls across the bridge.

The harbor now adjusts color and paint reflections to the time of day, with soft shadows along dashboard seams. Press **3** in the garage to pick the R32, select dusk and press **Enter** for Free Drive. Watch the light move across the car as you cross the bridge. Press **C** twice for the view from the driver’s seat as you enter the tunnel. These changes are on by default and work offline.

Press **T** in the garage for Drift Practice. Hold left and tap **Shift** at the tunnel exit. To race together over LAN, install **v0.16.0** on every computer.

## Download and take your first drive

| Your computer | Download v0.16.0 | Open after extracting |
| --- | --- | --- |
| Apple silicon Mac | [macOS Metal build](https://race.nobodyiam.com/mac-install?build=metal&source=mirror&lang=en) | `Shiokaze-Bayside-Metal.app` |
| Intel Mac or Apple silicon Mac needing the compatibility renderer | [Universal macOS build](https://race.nobodyiam.com/mac-install?build=universal&source=mirror&lang=en) | `Shiokaze-Bayside.app` |
| Windows x64 | [Windows build](https://atomgit.com/nobodyiam/shiokaze-bayside/releases/download/v0.16.0/Shiokaze-Bayside-Windows-x64.zip) | `Shiokaze-Bayside.exe` |

The website uses AtomGit by default and also offers GitHub downloads and SHA-256 checksums for all three builds. [Website downloads](https://race.nobodyiam.com/?lang=en#downloads)

The game uses Simplified Chinese on Chinese-language systems and English elsewhere. Choose **Full Screen** in the garage or press **F11** at any time, including during a race. Your display choice is saved for the next launch.

Extract the entire ZIP before starting. On Windows, keep `Shiokaze-Bayside.exe` and `Shiokaze-Bayside.pck` in the same folder. The macOS apps are ad hoc signed and have not been notarized by Apple. Follow the [illustrated Mac installation guide](https://race.nobodyiam.com/mac-install?lang=en) on first launch. [All releases](https://github.com/nobodyiam/shiokaze-bayside/releases)

For a first slide, press **1** in the garage to pick the Z, then **T** for Drift Practice. You start inside the tunnel at 130 km/h. Coast to the exit, hold **← / A** and tap **Shift**. Release the handbrake right away. As the rear steps out, let go of the steering key to straighten up. On a controller, steer with the left stick and tap **A**. A short dab of opposite lock catches the rear faster.

The panel at the lower left shows your inputs, slip angle and when to feed in power. Repeat the move to the right for the second bend. Press **R / Start** to retry from the same approach or **Esc / B** to return to the garage. Practice clears traffic and ghosts and leaves your records alone.

Press **Enter** for Free Drive or **H** for a chase. Use **W / ↑ / RT** for throttle and **S / ↓ / Space / LT** to brake. Press **C** twice for the driver’s seat. The arrow shows the direction, distance to turn-in and suggested corner speed. Amber suggests a lift, red a brake application and green a brake release or a suitable pace. You control the throttle, brakes and steering throughout.

To back up, keep holding **S / ↓ / Space / LT** for about 0.3 seconds after stopping. The camera looks behind you in **R** and reverse speed tops out at 45 km/h. Hold **W / ↑ / RT** to brake, restore your previous view and drive forward. Hold the handbrake to stay parked.

In Free Drive, slow to 30 km/h or less and press **U / controller X** with room around you for a U-turn. Accelerate to drive the course in the opposite direction. The map and corner arrows turn with you. Traffic keeps its original direction. Turn around again to rejoin the flow. Reversing or turning around cancels the current solo split. Cross the start line in the original direction to begin a new one. You can also back up in a chase. The finish requires the full race distance in the original direction.

Each lap is 9.136 km. Beyond the dock sector, crest the seawall and follow the bends into the Wind Gallery. Two right turns bring you back to the Harbor Bridge. To try one lap against the field, select 1 lap with **O** and Beginner with **L** in the garage, then press **H** or **F** for Harbor Chase.

The visual, sound and driving reference for development is *Forza Horizon 6*. The first test for this harbor is the left bend out of the tunnel. From the seat of the Devil Z, can you feel the tires start to slide and tell when you've caught the car?

## Local network play

On Macs or Windows PCs connected to the same home network, open the same game version on each device, or run the same project revision. In the garage select **Local Network → Create room**. Other drivers can join by selecting the room name from the list. A room seats up to four people, one per computer. You can pick the same model and recognize one another by the colors on the map and above the cars.

In the room, each driver can change cars and cycle the paint, rims and tune. Each model shares its saved setup with that driver's garage. In Harbor Chase, ready up again if you change your car or setup.

Start Free Drive alone and the others can drop in near you. For Harbor Chase, gather at least two drivers, ready up and let the host start. The grid waits for everyone to load. Player cars make contact in both modes. A rear-end hit pushes the leading car forward, and a sideswipe can move or turn both cars. Finished drivers can follow the remaining places. The host can return everyone to the room for a rematch. Press **Esc / controller Start** for the room menu.

The room list refreshes automatically. If it stays empty, check that the computers are on the same home network and can reach one another. Allow local network access when prompted. On Windows, allow the game on your private network. Discovery uses UDP 39271 and the game uses UDP 39270. Guest Wi-Fi must allow connections between devices. LAN results are shown for the round and solo records are saved separately.

## Cars and rivals

Use **1–5** in the garage to choose the Devil Z, Blackbird, R32, Akashio MR or Umitsubame R. Under **Tune**, the **Top Speed** kit adds power and taller gearing. In garage order, the tuned cars top out at 380, 420, 365, 405 and 340 km/h. The other four cars join the chase automatically. Click **Laps** or press **O** to cycle through one, two or three laps. Two is the default. Click **Level** or press **L** to change the difficulty. Click **Weather** to cycle through dusk, moonlight and a clear, dry day in either mode. Each local driver profile keeps its own settings.

- Rivals run your tuning tier and keep their own acceleration, top speed and grip. Before changing lanes, they judge the space ahead and check for cars closing from behind. Beginner drivers wait longer behind traffic. Advanced drivers act sooner.
- The standings show the gap to the car ahead, or your lead over second. Orange dots on the minimap mark all four rivals. Numbers above nearby cars show their positions. Arrows at either edge of the screen warn you of a car by your side. A double arrow means a rival is closing quickly from behind.
- In a solo chase, when **Slipstream** appears, look past your rival for slower traffic and pick a way out. After you pass a rival, let them regain a full car length and overtake them cleanly to score a retake. Swapping the lead by a bumper is too close to count.
- Press **Enter / R** on the results screen or click **Race Again** to keep the same cars and difficulty. Each profile's first win unlocks Midnight Purple paint.
- On a controller, steer with the left stick, accelerate with **RT** and brake with **LT**. **Y** changes camera, **Start** restarts and **B** returns to the garage. Use the D-pad and **A** in menus. The six-speed automatic shifts according to road speed and gear ratios. During a close pass, you can hear which side the other car is on.

## Harbor Chase

On your first visit, the game prepares the lights, wet-road reflections and cockpits for your cars and time of day. The sunny loading screen shows the bridge from the starting grid. Five cars line up behind the checkered stripe on the bridge. One red lamp lights up on each of three short tones. Green releases the field and starts the clock. You can hold the throttle through the countdown. A retry with the same cars and weather goes straight to the grid. Run `godot --path . --script res://tests/port_launch.gd` with a graphical display to check the transition.

Press **H** or select **Harbor Chase**. Cross the Harbor Bridge, enter the dock tunnel and take the left-right combination, tightening exit ramp and container straight. There are 44 road vehicles moving around the circuit. You’ll meet them in groups with shifting gaps.

At 4.29 km, turn right onto the east seawall. A left-right-left sequence crosses a crest 6.2 m above the deck. Look for a clear lane out of the last bend. At 6.08 km, 25 lit steel arches mark the Wind Gallery alongside eight turbines. There are 64 m to change lines between West Seawall Bend and Lighthouse Turn before the sprint to the line.

A railway arch crosses the exit ramp at 3.19 km. The right-hander tightens once the nose of the car crosses the bridge shadow. A shunting locomotive and ten flatcars travel back and forth along the harbor line. Their position follows elapsed time in the run. You can hear the wheels clatter over the rail joints, muffled in the cockpit. Free Drive follows the same road. Run `python3 tools/record_harbor.py freight-bridge.mp4 --freight --cockpit` for a continuous 20-second recording of the approach, the crossing and the turn.

The left bend out of the tunnel climbs 6.8 m up the quay viaduct. Set the car up on the climb, before all four tires unload at the crest. When the edge of the downhill right comes into view, start tightening your line. Carry too much speed and you'll hear the tires scrub as the nose runs wide. Briefly lift off **W** or ease back on **RT**.

In the rain, look for a deep rut where the reflections join up on the right of the tunnel exit. Hit it at speed and standing water takes some of the load off the right front. Turn under braking and the car briefly pushes wide. An inside line or a slower entry leaves more grip up front. The rear tire follows water the front has just swept aside.

If you arrive too fast, lift or use the foot brake before you steer and tap the handbrake. A brief tap gives a small slide. A longer pull adds angle and costs more speed. How long you steer determines how far you cut across the lane. You can also take a gentle bend with steering alone. If you scrape a barrier, release the steering key or steer away to clear it.

A thicker film of water increases braking distance. All five cars calculate brake force from the load on each tire. Brake late in the Devil Z and the inside front can lock while the outside tire still holds the turn. As you release the brake, the tire rolls again and the turning radius changes. Cars with ABS modulate pressure at each wheel. The driver's seat pitches forward under braking. If the wheels cross a bridge joint at an angle, each side transmits the impact separately and the car's own damping settles it again.

At the finish, click **Replay My Corner** or press **X** on the keyboard or controller. Two roadside cameras replay your line out of the tunnel, the way the body moved and the traffic that was there. Press **X** to return to the results. Replays live in memory for the session.

Run the following command from the project directory for an automated Devil Z run with game audio. It uses a separate save, takes about 11 seconds to reach the middle of the bridge and defaults to the chase camera. Use `--cockpit` for the right-hand driving seat and cabin mix, `--low-camera` to follow the left rear wheel, or `--walkaround` for a shot that moves from the nose to the tail. With `--pursuit`, the Z passes Blackbird on the left, brakes in the tunnel and catches up on the exit. The camera follows both cars, and the same line works with `--cockpit`. Use `--passenger` for a fixed passenger-seat view of the driver's head under braking and hands at turn-in. Add `--night` to any view for moonlight.

```sh
godot --path . --script res://tests/capture_dock.gd -- --no-hud --no-music
```

Record an MP4 with sound using `python3 tools/record_harbor.py harbor.mp4 --cockpit --drift`. Add `--car 2` for Blackbird. The numbers follow garage order. Use `--night` for moonlight or `--replay` to export the roadside replay of the run. The script uses Godot and FFmpeg and cleans up its temporary compressed recording on completion or error.

All five cars have driving seats. Blackbird has a central tachometer ahead of its left-hand steering wheel. The right-hand-drive R32 has twin main dials. The Akashio MR has a lower roof and instruments, and the Umitsubame R gives you a higher seat. The rear-view and side mirrors reflect traffic from the driver's eye position. The instruments read the current speed, rpm, gear and throttle. Early sound reflections depend on the distances from the front-, mid- or rear-mounted engine to the driver and both side windows. The Devil Z has its own cabin mix. Each car's wipers follow its windshield, including Blackbird's main blade on the driver's left.

The R32's three center gauges show voltage, oil temperature and boost. Accelerate across the bridge, then lift. The boost needle drops into vacuum, while oil temperature rises slowly under sustained load. The dash reflects in the windshield and shifts with your eye position. Focus down the road and reflections of the nearby instrument markings blur, especially when your pupils open up at night. [1989 Skyline GT-R factory brochure, page 8](https://www.nengun.com/oem/nissan/skyline-gt-r-bnr32/skyline-gt-r-august-1989-brochure)

Hold **Q / E** in the driver's seat to look left or right, or use the controller's **right stick** to set the angle. Release to look down the driving line again. With headphones, you can place both passing traffic and your own engine as you turn your head. Blackbird's engine is behind you. In the Devil Z and R32 it's up front.

Pull alongside a truck to see the protruding front hubs and recessed steel wheels on the rear duals. At low speed you can pick out vents, lug nuts and molded sidewall lettering. At speed they trace arcs as the wheels turn. Each of the ten tires meets the road independently. Water carried into the tunnel drains away as the truck travels.

Look at the side windows in a shower. Drops collect on the windward side first. Large drops run toward the sill at low speed and streak toward the rear under acceleration. Passing headlights and bodywork refract through them. New rain stops in the tunnel while the remaining drops keep moving. You can hear which window a large raindrop hits.

## Local drivers and ghost challenges

Select **Driver** in the garage or press **P**, enter a name and choose **Create and Sign In** to create a profile and sign in. Existing drivers can sign in from the list or rename their current profile. Each driver's car, paint, wheels, tuning, first-win reward and finish records are saved on this computer. The game returns to the last driver at startup.

Click **Chase Ghost** or press **G** to toggle the ghost. You chase the fastest finish on this computer for the current route across drivers, cars, tunes and difficulties. The cyan ghost displays the record holder’s name. Finish once to set a time. Turning the ghost off still records your run. Each profile remembers this preference.

Chase results and ghosts are separate for each route and lap count. This update changes the second half of the circuit. Previous results stay in their profiles, and the new course starts with your first finish. Free Drive keeps the original dock sector and its times.

For a two-player challenge, take turns running a one-lap chase in the same car on separate profiles. The live gap compares your time with the fastest ghost at the same point on the course. Check it before the tunnel and after the S-bends to see whether braking earlier saved time.

To delete a driver, select the profile, click **Delete Selected Profile…**, check the name and confirm. This removes that driver's garage, rewards and ghost records for this version. Deleting the last profile creates a new, empty driver.

Version 0.9 carried over local drivers, settings and original-course ghosts from 0.8. The game imports older saves on the first upgrade from 0.6 or 0.7.

## Garage

| Slot | Car | Spotting details |
| --- | --- | --- |
| 1 · Devil Z | Nissan Fairlady Z (S30) | Midnight blue, long hood, recessed round headlights, fender mirrors and deep-dish eight-spoke wheels |
| 2 · Blackbird | Porsche 911 Turbo 3.6 (964) | Black widebody, gold wheel centers, full-width red taillights and a fixed Turbo wing |
| 3 · Reina's white R32 | Nissan Skyline GT-R (BNR32) | White two-door body, rectangular headlights, four round taillights and a twin-post rear wing |
| 4 · Akashio MR | Akashio MR / MR-24 | Red mid-engine coupe, pop-up headlights and a vented rear deck |
| 5 · Umitsubame R | Umitsubame R / Club 16 | Golden short-wheelbase hatchback, square lights and an overhanging tailgate spoiler |

Any of the five cars can be yours or your rival's. Press **V** in the garage for the front or rear view, and **C** on the road to change camera.

## Building desktop releases

Publishing a GitHub Release triggers the **Desktop release** workflow. It exports the universal macOS and Windows x64 packages from the tagged source, checks that the game starts on each platform and attaches the ZIPs to the release. You can rebuild an existing release by selecting its tag in the manual Actions workflow.

### Local builds for Apple silicon

A custom export template reduces time spent waiting for GPU timer results in the macOS OpenGL driver. It retains the official Intel and debug binaries. The Apple silicon release binary builds only the compatibility renderer and modules used by this project. By default it records CPU time and returns zero for GPU time. Launch with `SHIOKAZE_GPU_TIMERS=1` to measure GPU time. Game timing and audio are independent of this setting.

The main harbor camera, mirrors and wet-road reflections share sky reflections. The Apple silicon release template captures all six faces of the sky in one frame, then computes successive roughness levels across later display frames. The complete set switches over together. Each view applies its own exposure and tone mapping for display. Run `godot --path . --script res://tests/sky_capture.gd` to compare dusk with moonlight and check the result after repeated weather changes.

A curved raindrop gathers light from a small region of the driver's field of view. The Apple silicon release template averages that region in linear light, so a narrow light strip stays bright behind the drop. The wiper-cleared glass preserves the edge of the strip. To test its brightness before and after a drop passes in front, apply `tools/macos/screen_color.patch` to the editor and run `godot --path . --script res://tests/windscreen.gd -- --check-aperture`.

For the Metal build, install the official Godot 4.7.2 macOS export templates on an Apple silicon Mac, then run `godot --path . --rendering-method mobile --rendering-driver metal --export-release "macOS Metal" /tmp/Shiokaze-Bayside-Metal.app`. Building with a graphics device lets Godot bake shaders for paint, rain, mirrors and harbor lighting into the package. With the Xcode Metal toolchain available it also produces Metal libraries. From the project root, run `godot --headless --main-pack /tmp/Shiokaze-Bayside-Metal.app/Contents/Resources/*.pck --script "$PWD/tests/metal_export.gd"` to check exported materials and the shader cache.

The main harbor camera handles exposure in a floating-point buffer. Mirrors and wet-road reflections retain linear intensity. Run `godot --path . --rendering-method mobile --rendering-driver metal --script res://tests/port_optics.gd` to check grayscale levels in the cockpit, lamp highlights and reflected vehicle distances.

To build the custom compatibility template, use a Mac with Apple's Command Line Tools and uv. Download the [Godot 4.7.2 source](https://github.com/godotengine/godot/archive/refs/tags/4.7.2-stable.tar.gz) and [official export templates](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable). Extract `templates/macos.zip` from the templates. Place the source archive and that ZIP outside the project directory and run the command below. The script verifies both inputs and compiles in a temporary directory. Choose a new path for the output ZIP.

```sh
bash tools/macos/template.sh /tmp/godot-4.7.2-stable.tar.gz /tmp/templates/macos.zip /tmp/bayside-template.zip
```

In Godot's macOS export preset, select the resulting ZIP as the custom release template and export a release build. This applies to local builds. The repository's release workflow uses the official templates.

## Running in the Godot editor

1. Extract the project and open the [standard Godot 4 editor for macOS](https://godotengine.org/download/osx/). The project uses the standard build and has been tested with Godot 4.7.2.
2. Select **Import** in the Project Manager and open `project.godot` at the root of the extracted project.
3. Click **Run Project ▶** or press **F5**. From the garage, press **H / F** for the Harbor Chase or **Enter** for Free Drive.

| Action | Control |
| --- | --- |
| Select car / start Free Drive | 1–5, then Enter, or click the menu |
| Accelerate / brake | W / S or ↑ / ↓. Space also brakes. |
| Reverse / drive forward again | Keep holding S, ↓, Space or LT after stopping / hold W, ↑ or RT |
| Free Drive U-turn | U or controller X at 30 km/h or less |
| Steer | A / D or ← / → |
| Start Drift Practice in the garage | T |
| Handbrake / drift | Shift / controller A. Tap while steering to start a slide. |
| Cycle chase, hood and cockpit views | C / controller Y |
| Switch garage front / rear view | V |
| Toggle music / next track | M / N |
| Restart the same route | R |
| Return to the garage | Esc |
| Quit the game | Select **Quit Game** at the bottom left of the garage with the mouse or the D-pad and A. |

## Harbor Free Drive

- Start with the **Devil Z**. Hold **W** on the bridge straight and move over a lane early when you catch traffic. Watch for the left-turn braking cue inside the tunnel. Try Blackbird on your second run. In stock trim it reaches 306 km/h.
- In Free Drive, speed, transmission and traffic carry over across the line. The minimap shows the whole circuit. The instruments show lap count and total distance. Practice corners or top speed with regular traffic only. Complete a pass to have it counted. Pass close without touching to earn a close pass.
- Around kilometer seven, pass the long headland on your left, then the rocky ridge on your right to enter the inner bay. Look right from the driver's seat just beyond the rocks. The boathouses stand over the water, and an ice chute extends from the ice plant toward the fishing boats. Past the boathouses, climb onto the red arch bridge on the West Dike.
- Look right from the outer breakwater to see the towers, stay cables and underside of the deck reflected in the swell. The water traces the bridge mesh along your line of sight, with separate bridge lighting at dusk and under moonlight.
- Restart with **R** in the same car to reset the same traffic pattern. The results show your time, this profile's best with the same car and tune, clean passes, near misses and collisions. Personal bests stay with the local profile.

## Music and development

The radio opens with two original tracks, **Afterglow Run**, a 146 BPM melodic trance piece, and **Night Current**, a 172 BPM drum and bass track. A second part builds as you accelerate, battle a rival or enter the final lap of a multi-lap race. Both parts share a playback clock, and the extra part fades gradually when you lift.

MintoDog’s **Darkness Road** and **Pure Raceway** follow, both released under CC0. Each has a faster arrangement for the final lap of a multi-lap race. **N** skips tracks. **M** mutes the radio while leaving engine, tire and passing sounds on.

- `track.gd` and `harbor.gd` define the route, guardrails, harbor facilities, tunnel and night scenery.
- `traffic.gd` handles traffic spawning, following, passes and collisions.
- `driver_sim.gd` and `axle_slip.gd` handle steering, grip and sideslip. `corner_guide.gd` displays corner cues. `drift_guide.gd` displays inputs and drift angles. `game.gd` handles input, cameras, timing and results.
- The Ogg tracks are in `music/`. Install `numpy scipy 'soundfile>=0.13' pyloudnorm` in a Python environment, then run `python3 tools/audio/render_bayside.py --out music` to render the main and `-drive` parts of both original tracks. See the [asset credits](assets/ATTRIBUTION.md#music) for other songs.
- Vehicle asset sources and licenses are listed in the [asset credits](assets/ATTRIBUTION.md).
- The game uses a route-based arcade driving model. Real highway physics and road rules are outside its scope.

Before running headless tests for the first time, import the models with `godot --headless --path . --import`, then run `godot --headless --path . --script res://tests/smoke.gd`. Run `godot --headless --path . --script res://tests/duel.gd` to check closing on a rival in tunnel traffic, final-corner lines and race outcomes, restarts, controller inputs, cross-profile ghosts and save reloads. Harbor routing, throttle lifts, rival passes and ghost nameplates are covered in `res://tests/harbor.gd`. Profile migration, sign-in and cross-car challenges are covered in `res://tests/profiles.gd`.

Run `godot --headless --path . --script res://tests/drift.gd` to check keyboard and controller slides, recovery, both turns in all five cars, handling across modes and LAN reconciliation. `res://tests/driving_feel.gd` checks that corner cues leave the controls alone and covers wet braking, the chase camera, passing air and ghost splits. `res://tests/race_flow.gd` covers the new route, lane changes, retakes, blind spots and music transitions. See the [playtest notes and future systems (Chinese)](docs/design/driving-and-rivals.md).

Run `godot --headless --path . --script res://tests/reverse_drive.gd` to check reverse, U-turns, backing across the lap seam, traffic contact, ghost timing and network prediction.

### Harbor scenery and sound

The harbor is fictional. Its distant ridgelines come from elevation data around Suruga Bay. The driving view and water reflections each intersect the terrain along their own sightlines. Terrain occlusion shades the slopes, and humid air along the view path sets their contrast. Waves and wet road surfaces sample the scenery along their respective reflection directions. The bridge towers and cables are scene geometry. The Devil Z's paint and glass use the tower positions to calculate their reflections.

The Devil Z's interior mirror reflects the rear scene from the driver's eye position. Each convex fender mirror combines its own reflection direction with rear-scene depth to place lane markings, with the shoulder of the car visible on the inside edge. When a vehicle draws alongside, the corresponding mirror renders the close bodywork from its own position. Switching to an exterior view stops rendering the rear scene and returns the mirrors to environment reflections. Street lamps, guardrail posts and reflectors use the distance the car travels in 1/120 of a second for exposure. Their original silhouettes cast static shadows. Run `godot --path . --script res://tests/port_optics.gd` with a GPU to compare reflected and actual lane positions and check reflector trails against a 32-sample reference.

Saloons, vans and trucks choose their corner-entry speed from the upcoming radius, road crossfall and standing water in their lane. Follow a car on the East Dike and watch its brake lights and nose dip. Its body continues leaning outward as the brakes release. Following traffic slows early to leave a gap behind a slower vehicle and can keep following across laps. Use `tests/traffic_pace.gd` to compare a van's dry and wet corner-entry speeds and check following behavior across the line.

Traffic bodywork and windows render separately. Under direct low beams, the body material compresses incoming light intensity before calculating reflections from the color of each part. Road lighting follows each vehicle's position, direction and braking state in the current view. The cockpit and mirrors each calculate their own wet-road reflections. The headlights of a following car also sweep across the Devil Z's paint, chrome and plate.

Standing water and white lane markings share a water surface. The reflection camera captures both color and distance for the harbor, vehicles and lamps. Reflections are filtered by wave slope and viewing angle. Each street lamp illuminates the road from a fixed fixture. The occlusion shapes for six vehicle bodies are sampled from their meshes, including the truck's cargo box. Run `godot --path . --script res://tests/wet_optics.gd` with a GPU to check near and distant reflections, bright-edge filtering and vehicle shadows. After a body shape changes, run `godot --path . --disable-vsync --script res://tools/harbor/bake_car_silhouettes.gd -- EXISTING_DIRECTORY`, then `python3 tools/harbor/car_silhouettes.py EXISTING_DIRECTORY assets/harbor/mast-silhouettes.png` to rebuild the occlusion map.

Overtake traffic from the cockpit and you can hear the other vehicle's front-mounted engine and exhaust outlet pass the window in sequence. The van's exhaust is at the right rear. The truck's outlet is on the left behind the cab. Gear changes and throttle lifts before a bend change the rpm and exhaust note. Each wheel produces sound according to the water film and puddle depth underneath it. When a vehicle enters the tunnel, its front axle loses the water sound first.

In the harbor, `tools/coupe_import.gd` imports the bodies, helmets and gloves of Blackbird, the R32, the Akashio MR and the Umitsubame R. Windows render separately. The driver sits in each car's own driving position, with arms and head responding to steering and body roll. Paint responds to lighting along the route, and brake lamps fade on and off. The road can reflect lights from the 12 nearest traffic vehicles and up to five race cars at once. Each race car uses its own front and rear light positions. The R32's pair of round lights on one side merge into a wider reflection on the road. Ghost cars are excluded from lighting and occlusion.

To rebuild `span-water.res`, create an output directory and run `godot --path . --rendering-method mobile --rendering-driver metal --script res://tools/bake_port_reflections.gd -- OUTPUT_DIRECTORY --bridge-water` with the game renderer.

Both portals of the dock tunnel sample harbor lighting at dusk and under moonlight. Tunnel walls receive direct illumination entering past the retaining walls and bounced skylight. A car body reflects the crown of the tunnel, a side wall or the outside according to reflection direction. The low-beam lamps, halos and beams on the road share a cutoff line. Run `godot --path . --script res://tests/portal_light.gd` to check illuminance at both ends, lamp brightness above and below cutoff and occlusion. After changing portal geometry or the sun direction, run `godot --path . --script res://tools/bake_port_reflections.gd -- SAMPLE_DIRECTORY --portal-light` followed by `python3 tools/harbor/portal_light.py SAMPLE_DIRECTORY assets/harbor` to rebuild the light maps.

Traffic vehicles calculate occlusion for their left and right lamps independently, using rounded vehicle footprints and an approximation of the guardrail curve. These shapes omit light passing under vehicles or through windows. The player car's low beams use two depth maps at the chosen model's headlight positions. Updates pause while the road ahead is unobstructed. Run `godot --path . --script res://tests/fleet_optics.gd` with a GPU to check tire exposure, moving spokes, brake lights, glass transmission, wet-road reflections and illumination from following cars. Use `tests/headlamps.gd` to check the low-beam cutoff, pitch under braking and the return of a shadow after an occluder leaves and comes back.

Regenerate the three traffic models with `uv run --with numpy --with scipy python tools/garage/fleet.py`. After changing track width or tire radius, check the wheel tracks in `traffic.gd`, the spokes in `shaders/fleet.gdshader` and the light positions. Generate passenger-car plates with `uv run --with pillow python tools/garage/registrations.py`. The command accepts a Japanese font path as its final argument.

At the start, two bands of rain move across the bridge and docks with the wind. On longer drives, low clouds and showers gradually move into the bay. Standing water depends on earlier rain at that point in the road. Tires and reflections read the new water level as the car moves along. Run `tools/harbor/showers.py` with NumPy, SciPy and Pillow to rebuild the rain region, road-water and low-cloud lighting maps. Offshore clouds are precomputed by `tools/harbor/clouds.cpp`. Its build command is at the top of the file.

Rain mist depends on the distance the view travels through open air. Headlights illuminate nearby sea mist and a vehicle ahead casts a shadow through the beam. In graphical mode, run `godot --path . --script res://tests/headlamp_mist.gd` to check headlight occlusion and portal transitions. Run `godot --path . --script res://tests/harbor_showers.gd` to check showers, cloud shadows and standing water after rain.

Black pines, shrubs, silver grass and vines follow the triangles of the embankment at each portal. Run `uv run --with pillow python tools/harbor/shore_plants.py` to generate their foliage textures. After moving plants, update the environment maps described below and check visibility through the corner. The visible sky renders every frame. Blurred environment lighting for materials refreshes with distance traveled and changing rainfall. The sky shader uses screen width to distinguish the main view from low-resolution reflections. After changing reflection resolution, check the coastline at grazing angles.

Each car collects rain within the bounds of its own windshield mesh. Follow another vehicle on wet pavement and the side of your windshield in its tire spray picks up more water. Larger drops merge and move upward with speed. The wipers collect small drops along their rubber edges, leaving streaks at the tips and at each reversal. In the driver's view, refraction samples the actual road scene and uses the depth of nearby bodywork and distant lamps separately. Left and right channels use the same impact point when a raindrop strikes the laminated glass. Water already on the glass keeps moving inside the tunnel. Run `godot --path . --script res://tests/windscreen.gd` to check water volume, blade position, arrival times at each ear and refraction targets. Rebuild the fine-droplet distribution map with `uv run --with numpy --with pillow python tools/garage/windscreen_beads.py`.

Tunnel equipment is positioned in meters from the entrance. After moving lamps, fans or emergency doors in `tunnel_service.gd`, check the lighting in `dock_lamps.gdshaderinc`, shadows in `dock_lining.gdshader` and reflections in `dock_probes.gdshaderinc`. The left-turn sign and its reflection in the rear window share a texture. Run `tests/harbor.gd` to check the sign's mipmapped appearance and clearance over all three lanes.

To change the distant scenery, run `tools/harbor/ridges.py` and `tools/harbor/bay.py`. Both files list their inputs and commands at the top. After changing harbor lighting or buildings, import the new resources, then run `godot --path . --script res://tools/bake_port_reflections.gd -- /absolute/path/to/empty-directory` to regenerate the water and paint environment maps, sky visibility and mist shadows. Add `--open-sky` or `--air-shadows` after the directory to generate only the sky occlusion or mist shadow map. Inspect the results, copy them into `assets/harbor/` and retain the original `.import` files. Both occlusion maps store independent data in their alpha channels, so disable transparent-edge repair on import. The shipped game includes the assets needed to play.

Near top speed in the Devil Z, ease back to 40% throttle in sixth and roll back on. The cabin exhaust note changes with load even before rpm drops. The partial-throttle recording comes from a 280Z holding steady revs. At full throttle you can hear the changing strength of adjacent exhaust pulses under acceleration.

The Akashio MR's V6 samples an Alfa Romeo GTV6. The Umitsubame R's inline-four samples a Peugeot 106 Rallye. These two original cars mix low-rpm acceleration, high-rpm acceleration and overrun according to current rpm and throttle. Rival cars and roadside replay cameras use the same sources. All five cars share the available tire grip between cornering and acceleration. At top speed the exhaust pulses continue at the cadence of the current gear. [Recording credits, original sources and adaptations](assets/ATTRIBUTION.md)

Coming off the West Dike, the Harbor Bridge's main span rises and falls over 1.2 km. The crest stands 18 m above the banks, with about 20.4 m between the box girder and the water. Three upright towers carry the stay cables at their respective anchor heights. At the crest the car unloads according to the actual curvature, then descends toward the tunnel.

The resin edges, steel plates and interlocking fingers of the bridge expansion joints use the same dimensions for road shading and suspension contact. Tire speed over the plate and wheel load set the pulses in the controller's two vibration motors. In the driver's seat, you can hear airborne sound from each of the four wheels and low frequencies conducted through the body.

During live driving, `engine.gd` publishes vehicle state and `engine_mix.gd` synthesizes exhaust, tire noise, expansion joints and tunnel echoes on a separate thread. In the harbor, lateral slip on each axle, driven-wheel spin and individual brake slip excite tire sounds at their respective positions. Each tire's vertical load and water contact shape the level. Turn your head in the cockpit and the paths from all four wheels to both ears change. As grip returns, the squeal fades and rolling noise continues. Run `godot --path . --script res://tests/audio_stall.gd` with a local audio device to check audio continuity and the front-to-rear wheel interval during a 180 ms main-thread stall. Godot's offline movie mode produces audio per output frame.

### Editing the cars in Blender

Open a car's `.blend` file from `tools/garage/` to edit its body parts. Export in Blender's background mode and Godot will reimport the updated GLB. The example uses the Devil Z. The corresponding filenames for the other two Blender projects are `blackbird` and `reina-r32`.

```sh
blender -b tools/garage/devil-z.blend -P tools/garage/export.py -- assets/garage/devil-z.glb
```

The nose points toward +Y in Blender. Four wheel empties control the axles, and the brake lights use the `BrakeLens` material. To regenerate the entire garage from its parametric source, run `blender -b -P tools/garage/build.py` at the repository root. This rebuilds all five GLBs and updates the Blender projects for the Devil Z, Blackbird and R32. Body cross-sections for the Akashio MR and Umitsubame R are in `tools/garage/profiles.py`.
