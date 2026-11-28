---
title: Configuration
sidebar_position: 6
---

# Configuration

Configuration is split into a global file (`config.lua`) that decides which jobs load, and one configuration table per job. Each job page documents its own options in full; this page covers the global options and how overrides work.

## Global options (`config.lua`)

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `Config.GarbageDepotRoute` | boolean | `true` | Garbage job: set a GPS route to the depot blip once every stop is done. |
| `Config.businesses` | list | see below | Job list and loader table. Each entry has `name`, `enabled` and `filepaths` with `server`, `client` and `shared` file lists. |

`Config.businesses` is evaluated when `config.lua` runs. For every entry with `enabled = true`, the shared files are loaded, then the server files on the server and the client files on clients (via `Kora.require.current`). Disabled jobs are logged as `jobs.disabled_skipped` through `Kora.logging.info`. Every shipped entry is enabled; set `enabled = false` on an entry to turn that job off.

| Entry `name` | Files loaded |
| --- | --- |
| `mechanic` | `jobs/mechanic/*` |
| `taxi` | `jobs/taxi/*` |
| `garbage` | `jobs/garbage/*` |
| `recycle` | `jobs/recycle/*`, including the client-side `sales.lua` |
| `tow` | `jobs/tow/*` |
| `bus` | `jobs/bus/*` |
| `cctv` | `jobs/cctv/*` |

```lua
Config.businesses = {
    {
        name = 'mechanic',
        enabled = true,
        filepaths = {
            server = { 'jobs/mechanic/server.lua' },
            client = { 'jobs/mechanic/client.lua' },
            shared = { 'jobs/mechanic/shared.lua' },
        },
    },
    -- taxi, garbage, recycle, tow, bus, cctv ...
}
```

There is no hotdog entry in `Config.businesses`, so the hotdog job is never loaded. See [Hotdog](./features/hotdog.md).

Client files must also be listed under `files` in `fxmanifest.lua`, because clients can only load files that are shipped to them. Server files must never be listed there.

## Per-job configuration

| Job | Table | File | Page |
| --- | --- | --- | --- |
| Mechanic | `Mechanic` | `jobs/mechanic/shared.lua` | [Mechanic configuration](./features/mechanic.md#configuration) |
| Taxi | `Taxi` | `jobs/taxi/shared.lua` | [Taxi configuration](./features/taxi.md#configuration) |
| Garbage | `Garbage` | `jobs/garbage/shared.lua` | [Garbage configuration](./features/garbage.md#configuration) |
| Recycle | `Recycle` | `jobs/recycle/shared.lua` | [Recycle configuration](./features/recycle.md#configuration) |
| Tow | `Tow` | `jobs/tow/shared.lua` | [Tow configuration](./features/tow.md#configuration) |
| Bus | `Bus` | `jobs/bus/shared.lua` | [Bus configuration](./features/bus.md#configuration) |
| CCTV | `Cctv` | `jobs/cctv/shared.lua` | [CCTV configuration](./features/cctv.md#configuration) |
| Hotdog | `Hotdog` | `jobs/hotdog/config.lua` | [Hotdog configuration](./features/hotdog.md#configuration) |

Some values are hard-coded in server files rather than configurable (for example garbage pay per stop, taxi fare rate, recycle rewards and sell prices). Each job page lists these under "Hard-coded values".

## Overrides

Each loaded job stores its table in the global `Globals` table (`Globals.Config`, `Globals.Mechanic`, `Globals.Taxi`, `Globals.Garbage`, `Globals.Recycle`, `Globals.Tow`, `Globals.Bus`, `Globals.Cctv`). After all jobs have loaded, `init.lua` passes every table in `Globals` to `Kora.config.adopt` with `fileName = 'businesses.config.local.lua'`. This registers the values with the kora_lib configuration system, which reads overrides from that file on the server and writes to it when settings are saved.

The override file returns a table keyed by the same names:

```lua
return {
    ["Config"] = {
        ["GarbageDepotRoute"] = true,
    },
    ["Garbage"] = {
        ["MinStops"] = 3,
    },
}
```

Notes:

- Adoption mutates the job tables in place, so overrides of job values (for example `Garbage.MinStops`) are seen by code that reads them at runtime.
- Jobs are loaded from `Config.businesses` before `init.lua` runs. Changing an entry through the override file therefore does not change which jobs were loaded; edit `enabled` in `config.lua` to turn a job on or off.
- The taxi job also calls `Kora.config.adopt` on its own `Taxi` table (with field labels and descriptions) before the resource-wide adoption runs. See [Taxi](./features/taxi.md#configuration).

## Locales

`locales/en.lua` holds each job's strings under its own key (for example `bus`, `garbage` and `recycle`), read with `Kora.lang('recycle.text.sell')`-style keys. Other locale files fall back to English for any missing key.
