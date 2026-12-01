#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
lua .workspace/test/no_raw_print.lua
lua .workspace/test/bus.lua
lua .workspace/test/bus-client.lua
lua .workspace/test/cctv.lua
lua .workspace/test/garbage.lua
lua .workspace/test/recycle.lua
lua .workspace/test/recycle-client.lua
lua .workspace/test/recycle-sales.lua
lua .workspace/test/hotdog.lua
lua .workspace/test/mechanic.lua
lua .workspace/test/taxi-authorization.lua
lua .workspace/test/taxi.lua
lua .workspace/test/tow.lua
