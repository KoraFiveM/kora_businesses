---
title: "Job toggles and boot"
sidebar_position: 2
---


# Job toggles and boot

`config.lua` is the only shared script the manifest lists directly. It holds the `Config.businesses` job list and `Kora.require.current`-loads every enabled job's shared/server/client files, then finally `init.lua` (which wires up the local config-override file).

Namespace: `Config / Globals` · Source: `config.lua, init.lua, fxmanifest.lua`

## Config.businesses entries

Each entry of `Config.businesses` in `config.lua` is a table with `name`, `enabled` and `filepaths = { server, client, shared }`.

| Job | Default `enabled` | Files required when enabled |
| --- | --- | --- |
| mechanic | true | jobs/mechanic/&#123;server,client,shared&#125;.lua |
| taxi | true | jobs/taxi/&#123;server,client,shared&#125;.lua |
| garbage | true | jobs/garbage/&#123;server,client,shared&#125;.lua |
| recycle | true | jobs/recycle/&#123;server,client,shared&#125;.lua, jobs/recycle/sales.lua (client) |
| tow | true | jobs/tow/&#123;server,client,shared&#125;.lua |
| bus | true | jobs/bus/&#123;server,client,shared&#125;.lua |
| cctv | true | jobs/cctv/&#123;server,client,shared&#125;.lua |
| hotdog | n/a (no entry) | jobs/hotdog/&#123;server,client,config&#125;.lua, present on disk, never required by config.lua |

## How it works

The boot loop in `config.lua` runs once at resource start, in the order `Config.businesses` lists its entries (mechanic, taxi, garbage, recycle, tow, bus, cctv). For each entry with `enabled = true` it requires the job's shared file(s) first, then server files on the server or client files on the client (`IsDuplicityVersion()` decides which). A disabled job logs `jobs.disabled_skipped` through `Kora.logging.info`, and none of its code, globals, callbacks or database schema exist for that boot.

## Options

| Option | Type | Description |
| --- | --- | --- |
| `Config.GarbageDepotRoute` | boolean | Default true. When true, the garbage client draws a GPS route to the depot blip once every stop on the current route is complete. Purely cosmetic; does not affect payout. |

## businesses.config.local.lua

`init.lua` runs after the per-job boot loop. It gathers every table currently held in the shared `Globals` table (`Globals.Config`, and one entry per job whose shared file ran: `Bus`, `Cctv`, `Garbage`, `Mechanic`, `Recycle`, `Tow`, `Taxi`; `Hotdog` is absent unless you wire that job up yourself) and, only if `Kora.config.adopt` exists (kora_lib's config system is present), passes all of them in one call to `Kora.config.adopt(businesses, { fileName = 'businesses.config.local.lua' })`. This is the same mechanism other Kora resources use to persist in-editor config changes to disk.

## Disabled job state

Disabling a job does not just hide its UI: the job's shared table (for example `Mechanic` or `Bus`) is never created, so any other resource reading those globals for a disabled job will get nil, not a disabled placeholder.

## Functions

Not an export: this is the resource's own internal bootstrap, documented because every job's availability depends on it.

## Limits and related APIs

Shared only in the sense that `config.lua` itself runs on both sides; the per-job tables it loads are each scoped to server or client as listed above. There is no export that reports which jobs are enabled; read the `enabled` field of the matching `Config.businesses` entry if another resource needs to know.

## Related guides

- [Bus driver](./bus.md)
- [CCTV engineer](./cctv.md)
- [Garbage collector](./garbage.md)
- [Hotdog vendor](./hotdog.md)
- [Mechanic / bodyshop](./mechanic.md)
- [Recycling centre](./recycle.md)
- [Tow truck driver](./tow.md)
- [Taxi driver](./taxi.md)
