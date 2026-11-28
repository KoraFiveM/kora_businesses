---
title: "Bus driver"
sidebar_position: 10
---


# Bus driver

## Server

A levelled bus route job. The server owns the route state, spawns the bus, rolls passengers, pays every stop and awards bus driving XP through `Kora.skills`. State is in memory (`onRoute`, keyed by player source) and is lost on restart or disconnect, along with the bus.

Namespace: `Bus / kora_businesses:bus:*` · Source: `jobs/bus/server.lua, jobs/bus/shared.lua`

### How it works

The client only decides when to try each step and draws the markers, HUD and cosmetic passengers. Every callback re-checks the route state, and the stop and finish steps re-check that the player is driving their own bus, where the bus is and how fast it is moving. Callbacks return a result table on success, or `false, reason` on failure. The `reason` strings are listed with each callback.

### Route lifecycle

1. **Start**: `start` checks job, level and position, spawns the route vehicle and returns its network id.
2. **Each stop**: `arrive` when stopped at the stop opens the doors and rolls passengers. `depart` after the dwell time pays the stop and moves to the next one.
3. **Return**: after the last stop, `finish` at the depot pays the completion bonus and deletes the bus. `cancel` ends the route at any time.

### Functions

Six callbacks.

#### `Kora.callback.register('kora_businesses:bus:start', fn)`

Starts a route.

**Parameters**

| Name | Type | Description |
| --- | --- | --- |
| `routeId` | string | `id` of an entry in `Bus.Routes`. |

**Returns**

- **`table`**: `{ routeId, stopIndex, stopCount, onboard, level, vehicleNet, plate }`.
- **`false, reason`**: `already_on_route`, `not_bus_driver`, `unknown_route`, `level_too_low` (third return value: the required level), `too_far`, `no_space` or `spawn_failed`.

**Example**

```lua
local route, reason, required = Kora.callback.trigger('kora_businesses:bus:start', 'downtown')
```

**Representative console output**

```text
The vehicle is created with Kora.entities.createVehicle at the first Bus.Depot.spawns bay with no vehicle within 4 m, its plate is set to BUS plus five digits, and Kora.bridge.giveKeys is called in pcall. Rate limit: 5 calls per 10 s.
```

#### `Kora.callback.register('kora_businesses:bus:arrive', fn)`

Opens the doors at the current stop.

**Parameters**

| Name | Type | Description |
| --- | --- | --- |
| `stopIndex` | integer | Must equal the route's current stop index. |

**Returns**

- **`table`**: `{ boarding, alighting, dwellMs }`.
- **`false, reason`**: `no_route`, `already_boarding`, `wrong_stop`, `not_bus_driver`, `route_complete`, `no_bus`, `not_driving`, `not_at_stop`, `moving` or `too_fast`.

**Example**

```lua
local doors = Kora.callback.trigger('kora_businesses:bus:arrive', 1)
```

**Representative console output**

```text
Requires the player in the driver seat of their bus, the bus within Bus.StopRadius of the stop and moving no faster than Bus.StopMaxSpeed, and at least distance / Bus.MaxAverageSpeed seconds since the previous stop (or the route start). Rate limit: 10 calls per 10 s.
```

#### `Kora.callback.register('kora_businesses:bus:depart', fn)`

Closes the doors after the dwell time, pays the stop and awards XP.

**Parameters**

| Name | Type | Description |
| --- | --- | --- |
| `stopIndex` | integer | Must equal the route's current stop index. |

**Returns**

- **`table`**: `{ paid, xp, onboard, stopIndex, finished }`. `stopIndex` is the next stop. `finished` is true after the last stop.
- **`false, reason`**: `not_boarding`, `wrong_stop`, `no_bus`, `left_stop` (the bus moved out of `Bus.StopRadius`, boarding is dropped and `arrive` can be called again), `still_boarding` or `payment_failed` (boarding stays open, so `depart` can be retried).

**Example**

```lua
local result = Kora.callback.trigger('kora_businesses:bus:depart', 1)
```

**Representative console output**

```text
Pays floor((payPerStop + payPerPassenger * boarding) * multiplier) to the bank with reason bus-route, then awards floor((xpPerStop + xpPerPassenger * boarding) * multiplier) XP with Kora.skills.add. A failed XP award is logged as bus.xp_failed and does not undo the payment.
```

#### `Kora.callback.register('kora_businesses:bus:finish', fn)`

Returns the bus after the last stop.

**Parameters**



**Returns**

- **`table`**: `{ paid, xp, earned, totalXp, level }`. `earned` and `totalXp` cover the whole route. `level` is the driver's level after the award.
- **`false, reason`**: `no_route`, `route_unfinished`, `busy`, `no_bus`, `not_driving`, `not_at_depot` or `payment_failed`.

**Example**

```lua
local summary = Kora.callback.trigger('kora_businesses:bus:finish')
```

**Representative console output**

```text
Requires the player driving the bus within Bus.ReturnDistance of Bus.Depot.coords. Pays floor(completionBonus * multiplier) with reason bus-route-complete, awards floor(completionXp * multiplier) XP, then deletes the bus and clears the route.
```

#### `Kora.callback.register('kora_businesses:bus:cancel', fn)`

Ends the route and deletes the bus. Pay from earlier stops is kept.

**Parameters**



**Returns**

- **`true`**, also when there is no route.

**Example**

```lua
Kora.callback.trigger('kora_businesses:bus:cancel')
```

**Representative console output**

```text
Also run for the player on playerDropped, and for every route on resource stop.
```

#### `Kora.callback.register('kora_businesses:bus:status', fn)`

Reports the driver's level and current route.

**Parameters**



**Returns**

- **`table`**: `{ level, multiplier, route }`. `route` is `{ routeId, stopIndex, stopCount, onboard, level }` or nil.

**Example**

```lua
local status = Kora.callback.trigger('kora_businesses:bus:status')
```

**Representative console output**

```text
Used by the depot ped's Check Driver Level option. Rate limit: 10 calls per 10 s.
```

### Limits and related APIs

- The level and multiplier are read once at `start` and kept for the whole route.
- Without kora_skills, or without the `Bus.Skill` skill configured there, every driver is level 1.
- There are no exports and no net events. The client receives no pushes; it polls through these callbacks.

## Client

Depot ped, blips, stop detection, HUD and cosmetic passengers.

Namespace: `Bus` · Source: `jobs/bus/client.lua`

### How it works

- Depot peds are local `Kora.entities` peds with `kora_target` options. Locked routes are refused on the client first, using `Kora.skills.get`, and the server checks again.
- While on a route, a loop draws the stop marker within 80 m. It calls `arrive` once the driver has been stopped in range for 0.75 s, waits out `dwellMs` and calls `depart`. If the bus leaves the stop first, it calls `depart` straight away so the server drops the boarding.
- After the last stop, a text prompt appears when the bus is stopped at the depot, and **E** calls `finish`.
- Passengers are local, non-networked peds that use `TaskEnterVehicle`/`TaskLeaveVehicle` on the real seats. Boarders who are late are seated directly when the doors close.
- The HUD uses `Kora.bridge.drawText`/`updateText`/`hideText`. Notifications use `Kora.bridge.sendNotify`.

### Limits and related APIs

- Leaving the `bus` job (`QBCore:Client:OnJobUpdate`) or losing the bus calls `cancel`.
- No exports.

## Related guides

- [Bus feature page](../features/bus.md)
- [Job toggles and boot](./job-toggles.md)
