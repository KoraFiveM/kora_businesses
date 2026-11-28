---
title: Bus
sidebar_position: 8
---

# Bus

A bus driver route job with levels: pick a route at the depot, drive it stop by stop, let passengers on and off, and earn pay and **Bus Driving** XP (kora_skills) at every stop. Higher levels unlock longer routes and raise pay and XP.

Files: `jobs/bus/shared.lua` (config), `jobs/bus/client.lua`, `jobs/bus/server.lua`. Enabled by the `bus` entry in `Config.businesses`. Requires the `bus` job (`Bus.Job`; kora_core ships it) and the `busdriving` skill in kora_skills (`Bus.Skill`, see [Skill and levels](#skill-and-levels)).

## Usage

1. Players with the `bus` job see the **Bus Depot** blip. It is added on player load and when the job changes to `bus`, and removed when the player leaves the job.
2. At the depot ped (`Bus.Depot.peds`), `kora_target` offers one **Start route (Lvl N)** option per entry in `Bus.Routes`, plus **Check Driver Level** and, while on a route, **Cancel Bus Route**.
3. Starting a route checks, on the server, that the player has the `bus` job, is not already on a route, is within `Bus.StartDistance` of a depot ped and has at least the route's `level` in the bus driving skill. The route's `vehicle` is spawned server-side at the first free bay in `Bus.Depot.spawns`, with plate `BUS` plus five digits. The driver gets keys through `Kora.bridge.giveKeys`, is seated in the bus, and its fuel is set to 100 through `Kora.bridge.setFuel` when a fuel bridge is configured.
4. Drive to the stop marked with a GPS route and a yellow ground marker. Stop within `Bus.StopRadius` of the stop. Once the bus has been still for a moment, the doors open: the server picks how many passengers get off and on. Local passenger peds walk to the bus or leave it. They are cosmetic, and the server keeps the real count.
5. Stay at the stop until boarding finishes (`Bus.MinDwellSeconds` plus `Bus.SecondsPerPassenger` per passenger). The stop then pays `payPerStop` plus `payPerPassenger` for each boarding passenger to the bank, and awards `xpPerStop` plus `xpPerPassenger` per boarding passenger, both times the level multiplier. Driving away early cancels that stop's boarding with no pay. Stop again to retry.
6. After the last stop (where everyone gets off and nobody boards), the depot blip gets a GPS route. Stop within `Bus.ReturnDistance` of `Bus.Depot.coords` and press **E** (**Return the bus**) to receive `completionBonus` and `completionXp` (both times the multiplier). The bus is deleted.

A HUD panel shows the route, the current stop, passengers on board and whether boarding is in progress. Leaving the `bus` job, cancelling at the depot ped, losing or destroying the bus, disconnecting, or stopping the resource ends the route and deletes the bus. Pay already received at earlier stops is kept.

## Skill and levels

Levels come from the kora_skills skill named by `Bus.Skill` (default `busdriving`, shown as **Bus Driving** in the skills panel). XP is awarded only by the server, through `Kora.skills.add`.

- **Route unlocks**: each route has a minimum `level`. The default routes unlock at 1, 5, 10, 20 and 35.
- **Pay and XP multiplier**: `1 + min((level - 1) * LevelPayBonus, MaxLevelPayBonus)`. With the defaults that is +1% per level above 1, capped at +50% (level 51 and up). The level is read once, when the route starts.
- If kora_skills is not running, or the skill is not configured there, every driver counts as level 1. Only level-1 routes can be started, and XP awards fail with a `bus.xp_failed` warning in the log.

Default routes:

| Route | `id` | Level | Vehicle | Stops | Pay per stop | Per passenger | Completion bonus | XP per stop | XP per passenger | Completion XP |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Downtown Loop | `downtown` | 1 | `bus` | 7 | 30 | 4 | 100 | 15 | 2 | 40 |
| Rockford & Del Perro | `westside` | 5 | `bus` | 7 | 40 | 5 | 150 | 20 | 3 | 60 |
| Airport Express | `airport` | 10 | `airbus` | 5 | 55 | 6 | 200 | 30 | 3 | 90 |
| Blaine County Coach | `blaine` | 20 | `coach` | 7 | 90 | 10 | 400 | 60 | 5 | 200 |
| Great Ocean Coach | `coastal` | 35 | `coach` | 6 | 110 | 12 | 600 | 80 | 6 | 300 |

Stop coordinates are public bus stop locations taken from the nox-busjobs and qb-busjob configs. Check them in game on your map build before going live.

## Configuration

`Bus` in `jobs/bus/shared.lua`.

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `Job` | string | `'bus'` | Job name required to drive. |
| `Skill` | string | `'busdriving'` | kora_skills skill id used for levels and XP. |
| `StopRadius` | number | `10.0` | Metres between the bus and a stop for it to count as at the stop. |
| `StopMaxSpeed` | number | `1.5` | Highest speed (m/s) at which the bus counts as stopped. |
| `MaxAverageSpeed` | number | `45.0` | Stop-to-stop times faster than straight-line distance at this speed (m/s) are refused. |
| `MinDwellSeconds` | number | `3` | Minimum time the doors stay open. |
| `SecondsPerPassenger` | number | `1.5` | Extra dwell time per boarding or alighting passenger. |
| `ReturnDistance` | number | `25.0` | Distance from `Depot.coords` within which the bus can be returned. |
| `StartDistance` | number | `5.0` | Distance from a depot ped within which a route can be started. |
| `LevelPayBonus` | number | `0.01` | Pay and XP bonus per level above 1. |
| `MaxLevelPayBonus` | number | `0.5` | Cap on the level bonus. |
| `PassengerModels` | list | 15 ambient ped models | Models used for cosmetic passengers. |
| `Depot.coords` | `vector3` | `vector3(445.59, -588.06, 28.51)` | Depot blip and return point. |
| `Depot.peds` | list | one `s_m_m_gentransport` | Depot peds with the route options (`model`, `coords` as `vector4`). |
| `Depot.spawns` | list | three bays | Bus spawn points (`vector4`). The first bay with no vehicle within 4 m is used. |
| `Depot.blip` | table | label `Bus Depot`, sprite 513, colour 38 | Depot blip (`label`, `sprite`, `color`, `scale`, `display`). |
| `StopBlip` | table | sprite 513, colour 5 | Blip for the current stop. |
| `Routes` | list | five routes, see above | Route definitions. |

Each `Routes` entry:

| Key | Type | Description |
| --- | --- | --- |
| `id` | string | Unique id sent to the server when starting. |
| `label` | string | Name shown at the depot ped and on the HUD. |
| `level` | integer | Minimum bus driving level. |
| `vehicle` | string | Vehicle model spawned for the route. |
| `capacity` | integer | Most passengers on board at once. |
| `maxBoarding` | integer | Most passengers boarding at one stop. |
| `payPerStop`, `payPerPassenger`, `completionBonus` | integer | Bank pay, before the level multiplier. |
| `xpPerStop`, `xpPerPassenger`, `completionXp` | integer | Skill XP, before the level multiplier. |
| `stops` | list of `vector4` | Stops in driving order. |

## Hard-coded values

- Bank reasons `bus-route` (per stop) and `bus-route-complete` (bonus). Pay and XP are rounded down to whole numbers.
- The bus must sit still for 0.75 s before the doors open. The return prompt uses **E** (control 38). Markers are drawn within 80 m.
- Passengers get off at random (0 to everyone on board), and boarding is random from 0 to `min(maxBoarding, free seats)`. At the last stop everyone gets off and nobody boards.
- Cosmetic passengers only use the seats the vehicle model really has. Seats in the HUD come from `capacity`.
