# Olympia 1.0.3 — Vanilmirth Homunculus AI for RO 樂園

## Installation and upgrades

Olympia is a standalone custom AI for Vanilmirth and its evolved form in Ragnarok: Zero (Taiwan's RO 樂園). It runs through the game's built-in custom Homunculus AI interface.

1. **[Download the v1.0.3 release ZIP](https://github.com/Olympia-ROZ/Olympia/releases/download/v1.0.3/Olympia-1.0.3-ROZ-20261224.zip)**.
   Earlier releases remain available for comparison and rollback. [v1.0.2](https://github.com/Olympia-ROZ/Olympia/releases/tag/v1.0.2) · [v1.0.1](https://github.com/Olympia-ROZ/Olympia/releases/tag/v1.0.1) · [v1.0.0](https://github.com/Olympia-ROZ/Olympia/releases/tag/v1.0.0)
2. Close the game and any other clients using the same installation directory. Back up the entire `AI\USER_AI` folder in your game installation.
3. Extract the release ZIP into the game installation, merging its `AI` folder and replacing the three included Lua files. Create the `USER_AI` folder if it does not already exist.

   ```text
   Game installation/
     AI/
       USER_AI/
         AI.lua
         AI_EarlyCombat.lua
         AI_ResummonLog.lua
   ```

   No separate RNAI installation is required. You may keep an existing `AI_M.lua`. Place the three Olympia files directly in `USER_AI`.

4. Open the game and use `/hoai` in the chat box to select the user-customized AI. This command toggles AI mode, so if custom AI is already enabled, you do not need to toggle it again.
5. Reload the AI by returning to character selection and logging back in, or by using the game's Homunculus resummoning function. Test following, normal attacks and skills in a safe area first.

### Rollback

- To return temporarily to the official AI, use `/hoai` to toggle back and log in again.
- To restore your previous custom AI, close all game clients and restore your original `USER_AI` backup. You can also replace the three Olympia Lua files with the v1.0.1 or v1.0.0 release files and reload the custom AI.

## Default settings

| Feature | Setting |
| --- | --- |
| Combat mode | Owner bodyguard by default, two Follow commands less than 500 ms apart switch modes |
| Bodyguard targets | Visible eligible monsters whose current attack or skill target is the owner, with no numeric target cap |
| Bodyguard rotation | After about 3 seconds of cumulative ordinary melee engagement without target transfer, rotate if another eligible target is available |
| Automatic Caprice | Lv.5, shared cooldown of at least 2.85 seconds between manual and automatic attempts |
| Automatic Caprice SP | SP ≥ 200, with both HP conditions normal |
| Emergency healing for owner | HP < 80%, Chaotic Blessings Lv.3 |
| Emergency healing for Vanilmirth | HP < 25%, Chaotic Blessings Lv.4 takes priority |
| Chaotic Blessings SP and interval | SP ≥ 40, shared 3-second automatic attempt interval for both levels |
| Field bodyguard, active targeting and owner's field target | Up to 12 cells from the owner |
| Standard return, ordinary counterattacks and dungeons | 8 cells |
| Explicit valid manual target | Up to 14 cells |
| Visible-monster scan refresh | Approximately 334 ms |

Actual skill execution depends on the game. The 200 SP setting is the threshold for starting an automatic Caprice attempt. Chaotic Blessings can still use available SP below 200, provided it meets its own threshold. The game randomly determines the recipient of Chaotic Blessings.

## Controls and behavior

### Normal attacks, Caprice and Chaotic Blessings

- Normal combat starts by approaching melee range and submitting a normal attack. Automatic Caprice Lv.5 is considered after a normal attack has been submitted to that target, subject to the SP, HP and cooldown settings. Normal combat resumes after skill attempts and continues when SP is low or a skill fails.
- A manual Caprice order reserves the next available skill opportunity at the player's requested level. While waiting, automatic Caprice is suspended and movement, normal attacks and emergency healing can continue. The automatic 200 SP threshold does not apply to manual Caprice. An explicit API rejection allows at most one retry, with at least 2.85 seconds between attempts. A `nil` Caprice API result is treated as a submitted command.
- A freshly clicked manual target receives a short grace period until the next usable visibility update. It must subsequently remain a visible, living monster within the permitted range. If melee positioning is unavailable while the requested skill remains usable, the AI preserves the manual Caprice request and responds to reachable nearby threats. Other valid manual commands can supersede the request. An Attack click on the same target may be treated as part of its reserved skill command, leaving the pending Caprice intact.
- Automatic Caprice skips red, blue, green, yellow, white and shining plants (1078–1083), black and red mushrooms (1084, 1085), Pupa, Peco Peco Egg, Thief Bug Egg and Ant Egg (1008, 1047, 1048, 1097). These targets can still be selected, approached and attacked normally. Manual Caprice remains available.
- If the owner's or Vanilmirth's HP falls below the configured threshold and SP is sufficient, Olympia attempts Chaotic Blessings, then resumes normal attacks and movement. Lv.4 takes priority when Vanilmirth's own HP is below 25%. When already completed short-distance follow or standstill commands are repeated, a due emergency heal can take one action slot, with the control command resumed on the next usable callback. Fresh manual movement commands retain immediate control priority.

### Bodyguard, active and manual control

- **The default is owner bodyguard mode.** Send two Follow commands using the game's shortcut (normally `Alt+T`), with less than 500 ms between the commands, to switch to active mode. Send another pair to return to bodyguard. A single Follow command still performs normal following, and each pair toggles once. Reloading Olympia restores bodyguard as the default.
- Bodyguard prioritizes visible monsters whose reported attack or skill target is the owner. Vanilmirth approaches and attacks the selected monster. An observed change of the monster's target to Vanilmirth confirms target transfer. A change to another actor or to no current target also allows a switch to the next monster targeting the owner. If the monster subsequently targets the owner again, it becomes eligible again. The AI reads the current target ID from the client. The interface provides no numerical aggro table or forced-transfer command. Hit outcomes and actual target transfer are controlled by the game.
- There is no numeric cap on bodyguard candidates. Eligible, reachable monsters are prioritized. If a monster still targets the owner after around 3 seconds of cumulative ordinary melee engagement, another eligible monster can take a turn, with unserved and least recently served targets receiving priority. If there is only one eligible threat, Vanilmirth can continue fighting it. Caprice, healing, manual orders and other interruptions pause the ordinary melee rotation time. Existing range limits apply, including 12 cells from the owner for field bodyguard and 8 cells in dungeons.
- Bodyguard and active mode are mutually exclusive. Active mode follows the v1.0.1 field-targeting policy: it prioritizes the owner's eligible selected monster and may independently choose visible monsters when the owner has no valid target and roaming is permitted. Bodyguard mode returns to normal following, assisting the owner's selected monster and responding to threats when no bodyguard target is eligible. Manual controls, emergency healing and configured dungeon priorities, including the flower and dangerous egg, retain priority.
- Both modes share normal-attack-first combat, the same Caprice and Chaotic Blessings rules, the 2.85-second Caprice interval and the 3-second Chaotic Blessings interval. Switching modes clears the old bodyguard target and rotation state, preserves shared skill cooldowns and already consumed failed-route attempts, and uses standard return behavior when Vanilmirth is farther away from the owner.
- A ground-move command walks toward the selected position. Reaching it or making no progress for 1 second resumes normal behavior. Explicit Stop/Hold remains in effect. Follow, a valid manual attack or a valid manual skill can supersede a ground-move command.
- When the owner stops moving away, Olympia can reuse its current visible-monster list immediately. If the owner moves away, a target disappears or the target exceeds the permitted range, the AI can abandon the pursuit and return to the owner or defend against nearby monsters.

### Pathfinding and stall recovery

- Olympia prefers valid client-provided melee positions. An eligible owner-selected or bodyguard field target can be pursued within 12 cells of the owner, and active mode can select an eligible reachable monster within that range.
- If a visible owner's target, an eligible field bodyguard target or an eligible active-mode field target has no valid melee position and no higher-priority reachable target is available, Olympia can attempt a bounded alternative approach. A usable native skill-adjacent position is preferred. If the native melee destination is exactly the monster's tile, Olympia immediately uses that tile as a movement goal. It switches to normal attacks as soon as it enters melee range.
- If that native monster-tile walk makes no progress for about 1.05 seconds and has not used the native Attack probe, Olympia submits one direct `Attack` command for the monster. If no movement or progress is observed for about 350 ms, the probe ends. With observed movement, it lets the native route continue until melee range or about 1.05 seconds without further closing progress, then resumes normal behavior.
- For other invalid native destinations, Olympia first submits one direct Attack probe. If that makes no progress, it tries one valid client-provided adjacent position or a single adjacent tile on the Vanilmirth's side of the monster. The game client performs the actual navigation.
- Active mode first seeks a normally reachable monster. Only when no such candidate is available can the nearest eligible monster receive an alternative approach. Failed encounters have attempt limits so Olympia does not continually resend the same coordinates or cycle through rejected nearby targets.
- Owner-focused and bodyguard pursuit keep a separate elapsed progress timer for each target. Changing targets, manual commands or a submitted skill that interrupts normal pursuit does not transfer the old target's active pursuit time to the new target. During a prolonged stall, nearby actual threats can be defended against first.
- After a genuine failed pursuit of the owner-selected monster or bodyguard target, when Vanilmirth is 1–2 cells from its stationary owner, the AI can issue one native Follow command. If that fails to close the distance for about 1 second, it can request one Move to the owner's current tile. Returning to the owner resumes normal target selection, and actual melee arrival immediately resumes normal attacks. This recovery can also handle a normally valid melee route that times out.
- Failed movement and native Attack attempts remain consumed for the same target, target position and owner-position context. Entering actual melee range and submitting a normal attack, a target disappearing or changing position, or a significant change in the owner's position can reopen an encounter. A newly available or different valid melee position can also allow normal pursuit again. A previously failed position that becomes unavailable and then consistently valid again has a bounded additional retry.
- Manual commands, emergency healing, actual nearby threats and dungeon priorities can interrupt the alternative approaches as appropriate.

### Dungeons and player safety

- Dedicated target priorities cover Poring Village, Orc Hero and Ancient Golden Bug. The Orc Hero's summoned flower and the Ancient Golden Bug's designated dangerous egg are prioritized for normal attacks before returning to their boss. Configured dungeon mobs receive normal attacks; eligible bosses can still receive Caprice.
- A dungeon boss outside melee range needs a valid normal melee landing before automatic pursuit. If the boss is temporarily unreachable, Olympia can defend against reachable nearby monsters and resume the boss when its position becomes usable. The alternative field-only routes and native probes do not extend to dungeon targets.
- Automatic targeting restricts attacks to valid objects that the game identifies as monsters. That filter applies to field targeting and alternative pursuit, reducing the risk of unintended proactive attacks on other players in Hidden World maps. Test the actual map mechanics as needed.

## What's new in v1.0.3

Fixes Vanilmirth skipping the Orc Hero's Shaman Flower when the client supplies no valid adjacent tile. Vanilmirth prioritizes reachable flowers and uses normal attacks. When no valid tile is available, it makes one native movement or attack attempt, then resumes combat if the approach stalls. The fix applies in bodyguard and active hunting modes. All 11 focused offline checks passed. In-game dungeon validation is pending. [v1.0.3 release notes](RELEASE-v1.0.3.md)

## What's new in v1.0.2

- Owner bodyguard is the default. Current monster targets and fair rotation allow Vanilmirth to protect an owner targeted by multiple monsters.
- Two Follow commands less than 500 ms apart switch between bodyguard and active mode. Active uses the v1.0.1 field-targeting policy, with skill cooldowns shared across switches.
- Bodyguard retains normal attacks, automatic Caprice and Chaotic Blessings, manual controls, dungeon priorities, player filtering and bounded path recovery.
- Resolved premature interruption and repeated dispatch of the same alternative route during guard rotation. Optional logs gain a `mode_switch` event.

## What's new in v1.0.1

- Per-target pursuit time prevents a newly selected target from immediately inheriting a previous target's stall timeout.
- Failed pursuit near the owner can use one native Follow and one exact-owner-tile return. The return state can release when Vanilmirth settles two cells from a stationary owner with a valid visible target.
- A failed native monster-tile walk now allows a single deferred native Attack probe. Successful initial acquisition remains immediate.
- Improved visibility validation for manual skill targets, paired Follow toggling, and emergency healing arbitration for repeated short-distance follow or hold commands.
- Normal actor scan frequency, the 2.85-second Caprice interval, the 3-second Chaotic Blessings interval, and the existing HP and SP settings remain unchanged.

## Known limitations and testing

v1.0.2 passed all 86 targeted offline checks in this update and has been installed on test machine A. In-game behavior and actual aggro transfer are still awaiting runtime validation. The offline checks simulated visible targets, target transfer, rotation, mode switching, shared skill cooldowns, dungeon priorities and manual controls.

v1.0.1 was confirmed usable in the game by a player. Independent offline regression testing passed 631 of 664 cases. The same 33 historical differences remain, of which 30 reflect earlier intentionally revised normal-attack/pathing expectations and three are existing discrepancies. There were no newly failing regression cases relative to that update's offline baseline. Additional choke-point, recovery and safety checks also passed.

- Trees, choke points, walls and map edges can still prevent movement to a target. Actual navigation and attack results depend on the game, and failed routes have bounded retries to prevent repeated movement commands.
- Submission of a normal attack or a direct Attack probe does not establish a successful hit or client movement. A skill API result or an on-screen emoticon alone also does not establish the final combat or healing outcome.
- Continuously sending new manual ground-move destinations can delay emergency healing because fresh player movement retains priority. A pending manual Caprice can remain reserved after a same-target Attack click.
- Olympia implements the Vanilmirth combat policy. Other Homunculus types use basic following and can be switched back to the official AI.

## Optional diagnostic logs and issue reporting

Logging is disabled by default. Upgrading an existing installation may preserve a previously enabled `ro-resummon-log.on` marker.

1. Close the game and copy `LOG-optional\ro-resummon-log.on` from the release ZIP into the game's `AI\USER_AI` folder, or create an empty file with exactly that name. Check that Windows has not appended a hidden `.txt` extension.
2. Reload the game with custom AI enabled. The following files are created in `USER_AI` as the AI runs. Rolling log files are created as their time windows are reached.

   - `ro-resummon-log.tsv`
   - `ro-resummon-tail-0.tsv` through `ro-resummon-tail-3.tsv`

3. When an issue occurs, note the Olympia version, date, local time and time zone, map, action, bodyguard/active mode and observed symptoms. Save copies of all existing `.tsv` log files promptly before rotation overwrites the relevant period; a screenshot can also help. Describe the issue in GitHub Issues. Provide logs privately to the maintainer or review their contents before posting them publicly.
4. To disable logging, close the game and rename `ro-resummon-log.on` to `ro-resummon-log.off` or remove the `.on` marker. Logging stops when the AI next loads. The original logs can be retained for troubleshooting.

With logging enabled, a successful mode change records a `mode_switch` event with `mode=bodyguard` or `mode=active`. Combat summaries are written approximately every 5 seconds. Four rolling files rotate in 15-minute buckets, with a maximum of 128 KB per log file. Timestamps use UTC. The logs may contain in-game numeric IDs, coordinates, status, commands and skill-attempt information. Review the contents before sharing. They help investigate target selection, movement, recovery and attempted skill dispatch, but cannot capture every game event.

**Other languages and version history** — [繁體中文](README.zh-TW.md) · [CHANGELOG](CHANGELOG.md)
