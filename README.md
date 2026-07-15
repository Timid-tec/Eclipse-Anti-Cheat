# Eclipse

`Eclipse` is a server-side SourceMod anti-cheat for CS:GO focused on low-false-positive detection.

It includes:

- invalid eye-angle detection for common anti-aim packets
- impossible fast-duck command detection that is independent of surf physics
- repeated backward user-command reuse detection with timeout-safe continuity resets
- sustained impossible command-rate detection with burst credit and latency suppression
- randomized invalid client-ConVar audit passes with repeated-response confirmation
- repeated anti-aim jitter detection
- sustained spin-bot detection based on repeated high-speed yaw rotation
- repeated aim-snap detection
- repeated aimlock-style low-error tracking detection
- repeated autoshoot-style one-tick shot detection
- repeated triggerbot-style reaction detection
- repeated high-lerp, no-lerp, and ratio exploit auditing using engine-reported lerp
- repeated perfect bhop macro detection with minimum-air-time validation
- combat-surf-aware movement handling that disables bhop-style movement checks on surf maps and high `sv_airaccelerate` servers
- automatic `tv_name` renaming so GOTV shows up as `eclipse-tv`
- configurable debug output for server console and online admins
- an in-game admin debug menu with server health, detector controls, and detailed player evidence
- opt-in live detection feeds for one player or everyone, without globally spamming admin chat
- a live two-panel spectator HUD that follows the suspected player and exposes every active detector chain
- an authorized spectator-forensics overlay with private outlines, aim rays, hitbox guides, bullet paths, impacts, damage, and hitgroups
- high-contrast HUD rendering with a black drop shadow and bright map-safe status colors

## Commands

- `sm_eclipse` or `sm_eclipse_menu`
  Opens the in-game Eclipse debug menu. Generic admins can inspect evidence and use live feeds; root admins can also change settings and clear evidence.
- `sm_eclipse_status [target]`
  Shows the current suspicion score, detection count, active chains, last detector evidence, and ruleset state.
- `sm_eclipse_reset <target>`
  Clears the target's score and tracking state.
- `sm_eclipse_reloadcfg`
  Re-executes `cfg/sourcemod/eclipse.cfg` without restarting the server.
- `sm_eclipse_spechud`
  Toggles the spectator debug HUD for the admin running the command. Global debug must be level 1 or 2.
- `sm_eclipse_forensics`
  Toggles client-only spectator forensics. The command requires the SourceMod ban flag by default and can be reassigned in `admin_overrides.cfg`.

## Debugging

The debug menu provides:

- a server overview with active ruleset, thresholds, player counts, and SourceBans++ status
- a player inspector with score, completed detection count, last evidence, and every active heuristic chain
- per-player or all-player live feeds for scored detections, with full evidence mirrored to the admin console
- a spectator HUD and an in-game detection guide that explains every heuristic using the current live settings
- root-only detector toggles, engine control, global debug-level control, config reload, and evidence reset

Menu changes update the live ConVars immediately. Permanent changes should still be made in `cfg/sourcemod/eclipse.cfg`, then applied with the menu's reload action or `sm_eclipse_reloadcfg`.

Set:

```cfg
sm_eclipse_debug "1"
```

for server-side detection logs, scored spectator alerts, and the live spectator HUD, or:

```cfg
sm_eclipse_debug "2"
```

to additionally mirror verbose detector candidates into admin chat.

## Spectator Debug HUD

With `sm_eclipse_debug` set to `1` or `2`, join spectators or die, then watch a human player in first-person or chase view. The HUD follows the current observer target automatically and clears when you stop spectating them.

The upper panel shows:

- current suspicion score, completed detection count, last detector, and evidence age
- notify, kick, and ban thresholds, with disabled actions shown as `off`
- aim snap, spinbot, jitter, aimlock, and fast-duck status against each configured requirement

The lower panel shows:

- autoshoot and triggerbot chains plus time since the last real `weapon_fire` event
- interpolation chain, engine-reported lerp, server-clamped ratio, and actual server tick rate
- backward user-command reuse and exhausted command-rate credit chains
- bhop streak, invalid client-ConVar chain, horizontal speed, and combat-surf protection state
- current hostile crosshair target, distance, pitch, yaw, and the latest evidence sentence

The compact HUD uses a short upper-left stack for risk, detector, network, movement, and evidence data. Its opaque black offset shadow keeps every line readable. Normal risk is rendered in a bright ice-white, the notify state turns amber, and kick/ban territory turns bright coral red. Secondary diagnostics stay neutral white, while the four-line forensic key sits separately below the main panels.

`sm_eclipse_hud_x` controls the horizontal start position and defaults to `0.018` on the left. The change takes effect immediately after the cvar is updated or the Eclipse config is reloaded.

The displayed lerp comes directly from the server player's `m_fLerpTime`, which is the value maintained by the Source engine for lag compensation. Queried client settings are kept for validation and detailed evidence. If that engine property is unavailable, Eclipse falls back to `max(cl_interp, cl_interp_ratio / cl_updaterate)` while mirroring the engine's updaterate and ratio clamp rules. The displayed Hertz always comes from the server's `GetTickInterval()`, not the client's requested updaterate.

When the watched player completes a detection chain, Eclipse sends a concise `SPEC` alert to your chat and the complete detector evidence to your console. Use `sm_eclipse_spechud` or the debug menu to disable the HUD for yourself.

## Spectator Forensics

With global debug enabled, an authorized dead spectator can use `sm_eclipse_forensics` or the debug menu while watching a human player. Eclipse renders the following only to that admin client:

- a bone-merged glow around the suspect's nearest hostile aim candidate
- green outlines for visible candidates and red outlines for candidates hidden by geometry
- a cyan ray showing the suspect's server-received view direction
- the candidate's collision hull plus head, chest, and pelvis hitbox guides
- recent orange bullet paths and impact crosses from `bullet_impact`
- green confirmed-hit paths and rings correlated with `player_hurt`
- exact event-reported victim, hitgroup, damage, aim error, distance, and visibility state in a compact forensic panel

The glow proxy is filtered with `SDKHook_SetTransmit`, and all beam effects use `TE_SendToClient`, so real players and unauthorized spectators never receive the overlay entities or effects. The admin must remain dead and spectating the suspect. Becoming alive, switching away, disabling debug, losing access, or toggling forensics off removes the private glow and HUD automatically.

The collision hull comes from the server entity. The smaller head, chest, and pelvis boxes are visual aiming guides derived from current server positions; they do not alter or claim to expose the model's exact studio hitbox geometry. Bullet hit confirmation and hitgroup labels come from server game events.

### Spectator Example

Suppose you are spectating `ExamplePlayer` and they repeatedly snap and fire on newly acquired targets. The HUD could show:

```text
eclipse | ExamplePlayer
risk 22.0 | flags 1
notice 40 | kick 120 | ban off
last aim_snap 0.4s ago
aim snap 0/3 | lock 1/3
anti spin 0/2 | jitter 1/4 | duck clear
fire auto 2/3 | trigger 1/4 | shot 0.08s
net 31.3 ms | ratio 2.00 | 64 hz
interp 0/2 | cvar 0/2
reuse 0/2 | rate 0/30
move 487 u | bhop 0/12 | surf on
view EnemyPlayer 734u | p -2.4 | y 91.7
evidence Repeated 42 degree snap...
```

The `aim_snap` chain reset to `0/3` because it just completed and added `22` suspicion. `auto 2/3` means two suspicious autoshoot samples have occurred inside the chain window but no autoshoot score has been added yet. Because the server is in surf-safe mode, the bhop detector is suppressed even though the player is moving faster than normal competitive speed.

## Config Loading

Eclipse now explicitly re-executes `cfg/sourcemod/eclipse.cfg` after server configs finish loading.
This helps ensure values you save in the plugin config still win even if another startup config temporarily overwrites the cvars earlier in the boot sequence.

## SourceBans++ Integration

If `sbpp_main.smx` is installed, Eclipse sends permanent bans through the official `SBPP_BanPlayer` native so they are handled by SourceBans++.
If SourceBans++ is not available, Eclipse falls back to SourceMod's normal `BanClient` path.

## Combat Surf Protection

When `sm_eclipse_ruleset` is `auto`, the plugin switches into combat-surf-safe handling if either of these is true:

- the current map starts with `surf_`
- `sv_airaccelerate` is at or above `sm_eclipse_auto_surf_airaccelerate`

In that mode, movement-based bhop macro checks are disabled so surf ramps, teleports, and high-speed movement do not create false positives. Fast-duck, user-command integrity, command-rate, invalid-ConVar, networking, aim, and anti-aim checks remain active because they do not classify legal surf acceleration as cheating.

The command-rate detector measures how quickly user commands consume server-tick credit, not how quickly the player moves. It allows two seconds of burst credit plus a five-percent refill margin for normal timing variance, records a latency baseline before testing, discards evidence when outgoing latency changes sharply, and never slows, blocks, or rewrites the player's commands. User-command reuse tracking also resets on spawn, death, invalid command numbers, and one-second command gaps.

The aiming and anti-aim checks stay active on combat surf servers, but the movement heuristics are intentionally conservative so Eclipse does not confuse surf routing for scripting.

## Design Reference

Eclipse's detector design was reviewed against [Little Anti-Cheat v1.7.4_3](https://github.com/J-Tanzanite/Little-Anti-Cheat/releases/tag/v1.7.4_3) by J_Tanzanite. The fast-duck signal, invalid client-ConVar auditing, no-lerp guard, and bhop air-time safeguard were informed by that project and independently integrated into Eclipse's evidence and scoring model.

Eclipse intentionally does not inherit Little Anti-Cheat's tick-count mutation, broad movement assumptions, immediate invalid-ConVar bans, or query-timeout punishment. Those choices reduce interference and false positives on high-speed CS:GO combat-surf servers. Little Anti-Cheat is archived and GPL-licensed; consult its repository for its original implementation and terms.

Eclipse was also reviewed against [SMAC](https://github.com/srcdslab/sm-plugin-SMAC) by the SMAC authors and srcdslab contributors. Eclipse independently adapts three architectural ideas: continuity-aware old user-command detection, tick-credit command-rate analysis, and shuffled client-ConVar audit order.

The integration deliberately differs from SMAC for combat-surf safety. Eclipse requires scored chains instead of acting on one command, does not mutate tick counts or random seeds, does not block excess commands, resets continuity after timeouts and life transitions, and does not import broad command blocking, wallhack entity suppression, or legacy cheat-ConVar signature lists. SMAC remains GPLv3; its repository contains the original modular implementation and license.

## Performance

Eclipse keeps full command-tick accuracy for target acquisition while minimizing work on the server hot path:

- score decay is deferred until a score is read or changed instead of recalculated every player command
- crosshair traces use SourceMod's reusable trace result instead of allocating and deleting a trace handle every tick
- command angles are reused directly instead of querying eye angles from the engine a second time
- target traces are skipped when every target-based detector is disabled and debug mode is off
- bhop velocity and server-bhop checks run only on a real grounded jump press
- invalid client-ConVar audits query one setting per player every ten seconds, shuffle each complete pass, ignore failed queries, and pause after server-side `sv_cheats` changes
- command-rate credit is replenished on demand from engine time with no additional repeating timer; latency is sampled once when the budget initializes and again only after credit is exhausted
- detector enable states are cached and refreshed through ConVar change hooks rather than queried repeatedly per tick
- the spectator HUD exits immediately when debug mode is off
- spectator forensics allocate at most one private glow entity per authorized viewer and retain only ten short-lived impact records per watched player
- watched-player network queries are throttled to one audit every five seconds

Debug level `0` is the lowest-overhead production mode. Levels `1` and `2` intentionally add spectator diagnostics and logging for investigations.

## Recommended Defaults

- leave `sm_eclipse_ban_threshold` at `0.0` until you review logs on your live server
- start with `sm_eclipse_debug "1"` for a few sessions
- if you run any mode that intentionally forces rapid continuous spins, relax `sm_eclipse_spinbot_min_yaw_rate` or disable `sm_eclipse_detect_spinbot`
- use `sm_eclipse_status` during testing to watch score buildup per player
