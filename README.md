# Eclipse Anti-Cheat

`Eclipse` is a server-side SourceMod anti-cheat for CS:GO focused on low-false-positive detection.

It includes:

- invalid eye-angle detection for common anti-aim packets
- impossible fast-duck command detection that is independent of surf physics
- repeated backward user-command reuse detection with timeout-safe continuity resets
- repeated shot-command tick rewind detection for server-visible backtrack behavior
- exact alternating anti-aim micro-movement detection for common Legacy desync code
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
- automatic `tv_name` enforcement so GOTV remains named `eclipse-tv`
- configurable debug output for server console and online admins
- an in-game admin debug menu with server health, detector controls, and detailed player evidence
- opt-in live detection feeds for one player or everyone, without globally spamming admin chat
- a live single-panel spectator HUD that follows the suspected player and exposes every active detector chain
- an authorized spectator-forensics overlay with private outlines, aim rays, hitbox guides, bullet paths, impacts, damage, and hitgroups
- high-contrast spectator HUD rendering with bright map-safe status colors
- silent client startup with no anti-cheat title, announcement, or branding animation

## Installation

Copy the contents of `build/package/csgo` into the server's `csgo` directory. The package contains:

- `addons/sourcemod/plugins/eclipse_anticheat.smx`
- `cfg/sourcemod/eclipse.cfg`

To build it yourself, compile `scripting/eclipse_anticheat.sp` with SourceMod 1.12 or newer and place the resulting `eclipse_anticheat.smx` in `addons/sourcemod/plugins`.

## Commands

- `sm_eclipse` or `sm_eclipse_menu`
  Opens the in-game Eclipse debug menu. Generic admins can inspect evidence and use live feeds; root admins can also change settings and clear evidence.
- `sm_eclipse_status [target]`
  Shows the current suspicion score, detection count, active chains, last detector evidence, and ruleset state.
- `sm_eclipse_reset <target>`
  Clears the target's score and tracking state.
- `sm_eclipse_test [target]`
  Records a harmless zero-score `self_test` detection. It always bypasses automatic punishment, so it cannot contribute to a later kick or ban even if action thresholds are enabled.
- `sm_eclipse_reloadcfg`
  Re-executes `cfg/sourcemod/eclipse.cfg` without restarting the server.
- `sm_eclipse_spechud`
  Toggles the spectator debug HUD for the admin running the command. Global debug must be level 1 or 2.
- `sm_eclipse_forensics`
  Toggles client-only spectator forensics. The command requires the SourceMod ban flag by default and can be reassigned in `admin_overrides.cfg`.

The plugin metadata lists `Timid` as the author. Eclipse does not display an anti-cheat title or announcement when ordinary clients connect. The server's GOTV identity remains configurable and defaults to `eclipse-tv`.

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

The compact spectator panel shows:

- current suspicion score, completed detection count, last detector, and evidence age
- notify, kick, and ban thresholds, with disabled actions shown as `off`
- aim snap, spinbot, jitter, aimlock, and fast-duck status against each configured requirement
- autoshoot and triggerbot chains plus time since the last real `weapon_fire` event
- interpolation chain, engine-reported lerp, server-clamped ratio, and actual server tick rate
- backward user-command reuse, attack tick-rewind, micro-movement anti-aim, and exhausted command-rate chains
- bhop streak, invalid client-ConVar chain, horizontal speed, and combat-surf protection state
- current hostile crosshair target, distance, pitch, yaw, and the latest evidence sentence

The compact HUD uses one atomic upper-left message for risk, detector, network, movement, and evidence data. Normal risk is rendered in a bright ice-white, the notify state turns amber, and kick/ban territory turns bright coral red. It refreshes once per second and remains held for three seconds, preventing separate sections from being redrawn out of phase. The forensic key uses its own channel below the main panel.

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
notice 40 | kick off | ban off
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

## Research and Originality

Eclipse is an original SourcePawn implementation authored as `Timid`. No third-party anti-cheat or cheat implementation code is included.

The following public repositories were used only to understand server-visible CS:GO Legacy behavior:

- [2018 CS:GO engine source tree](https://github.com/lua9520/source-engine-2018-cstrike15_src): confirms normal user-command delta behavior, `tick_count` use in lag compensation, the 200 ms lag-correction guard, interpolation handling, and the engine's internal reuse of `IN_BULLRUSH` after command receipt.
- [qo0-csgo](https://github.com/rollraw/qo0-csgo): exposes public examples of anti-duck-delay input, exact alternating anti-aim micro-movement, trigger automation, fake lag, and humanized bunnyhop behavior.
- [Bartis1313/csgo](https://github.com/Bartis1313/csgo): exposes public examples of shot-time `tick_count` rewriting for backtrack, configurable trigger delay, fake latency, and chance-based bunnyhop behavior.

Those references influenced what Eclipse deliberately does and does not score. It requires repeated adjacent-command evidence for tick rewind, an uninterrupted exact-value sequence for micro-movement anti-aim, repeated client-sent fast-duck samples, and real `weapon_fire` correlation for firing heuristics. Human-range trigger delays, generic small movement, ping alone, failed client-ConVar queries, and broad networking anomalies are not treated as proof.

## Performance

Eclipse keeps attack-time command accuracy while minimizing work on the server hot path, including on a 102.4-tick server:

- score decay is deferred until a score is read or changed instead of recalculated every player command
- routine crosshair traces are capped by `sm_eclipse_target_trace_interval` (50 Hz at the recommended `0.020`), while new attack presses and large aim changes still trace immediately
- crosshair traces use SourceMod's reusable trace result instead of allocating and deleting a trace handle
- command angles are reused directly instead of querying eye angles from the engine a second time
- target traces are skipped entirely when every target-based detector is disabled
- bhop velocity and server-bhop checks run only on a real grounded jump press
- invalid client-ConVar audits query one setting per player every ten seconds, shuffle each complete pass, ignore failed queries, and pause after server-side `sv_cheats` changes
- command-rate credit is replenished on demand from engine time with no additional repeating timer; latency is sampled once when the budget initializes and again only after credit is exhausted
- detector enable states are cached and refreshed through ConVar change hooks rather than queried repeatedly per tick
- the spectator HUD timer does not exist while debug mode is off and is recreated only when diagnostics are enabled
- spectator forensics are opt-in per admin rather than enabled for every admin by default
- spectator diagnostics use only two synchronized HUD channels total: one atomic debug panel and one optional forensic panel
- spectator forensics allocate at most one private glow entity per authorized viewer and retain only ten short-lived impact records per watched player
- watched-player network queries are throttled to one audit every five seconds

Debug level `0` is the lowest-overhead production mode. Levels `1` and `2` intentionally add spectator diagnostics and logging for investigations.

## Recommended Defaults

- The packaged config is detection-only: keep both `sm_eclipse_kick_threshold` and `sm_eclipse_ban_threshold` at `0.0`.
- For the 102.4-tick server, keep `sm_eclipse_target_trace_interval "0.020"`.
- For fewer false positives on CS:GO Legacy, keep these uncertain checks at `0`:
  - `sm_eclipse_detect_usercmd_reuse`
  - `sm_eclipse_detect_command_rate`
  - `sm_eclipse_detect_interp_exploit`
  - `sm_eclipse_detect_client_cvars`
- start with `sm_eclipse_debug "1"` for a few sessions
- use `sm_eclipse_status` during testing to watch score buildup per player
- run `sm_eclipse_test` once after installation to confirm logging and admin alerts without installing cheats
- if you run any mode that intentionally forces rapid continuous spins, relax `sm_eclipse_spinbot_min_yaw_rate` or disable `sm_eclipse_detect_spinbot`
