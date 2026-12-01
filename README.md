> [!WARNING]
> **Kora Framework is in alpha and actively being developed.**
>
> This resource is a work in progress. Features may be incomplete or unstable,
> and APIs, configuration, and behavior may change. It is not ready for production use.
>
> **Help shape Kora:** try it out, share feedback, report bugs through this
> repository’s Issues, and contribute improvements through pull requests.

# kora_businesses

Several small civilian jobs for the Kora framework in one resource: mechanic, taxi, garbage, recycling, tow, a levelled bus driver and a CCTV engineer. Each job lives under `jobs/` and can be switched on or off in `config.lua`.

## Features

- **Mechanic**: server-authorised repairs (garage bays), roadside stabilisation, resprays, bumper changes via `kora_target`, plus passive vehicle wear.
- **Taxi**, **Garbage**, **Recycle**, **Tow**: depot-based jobs paid in cash or bank.
- **Bus**: routes unlocked by `kora_skills` levels, with bank pay and XP per stop.
- **CCTV**: engineer laptop (AppShell), paid call-outs, hacking and repair checks.
- A hotdog stand job exists in `jobs/hotdog/` but is not loaded by default.

Details per job: [.workspace/docs/](.workspace/docs/index.md).

## Requirements

`kora_lib`, `kora_sql`, `kora_core`, `kora_inventory`, `kora_banking`, `kora_skills`, `kora_target`, `kora_vehiclekeys` (optional `kora_voice`).

## Installation

1. Install with the [Kora installer](https://github.com/KoraFiveM/kora-installer) or the [txAdmin recipe](https://github.com/KoraFiveM/txAdminRecipe) (the normal path), or copy this folder into your `resources` directory.
2. Start the requirements first, then `ensure kora_businesses`. Database tables for CCTV are created on start.

## Configuration

Job toggles are in `config.lua`; local overrides go in `businesses.config.local.lua`. Each job's settings live in its own `jobs/<name>/` folder. See [.workspace/docs/configuration.md](.workspace/docs/configuration.md).

## Commands and exports

`/cctvhack`, `/cctvrepair`, `/removestand`; server export `getCctvCallouts`. See [.workspace/docs/commands.md](.workspace/docs/commands.md) and [.workspace/docs/exports.md](.workspace/docs/exports.md).

## Licence

GPL-3.0, see [LICENSE](LICENSE).
