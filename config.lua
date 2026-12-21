Config = {}
Globals = {}

Config.GarbageDepotRoute = true -- Garbage job: set a GPS route to the depot blip once every stop is done.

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
    {
        name = 'taxi',
        enabled = true,
        filepaths = {
            server = { 'jobs/taxi/server.lua' },
            client = { 'jobs/taxi/client.lua' },
            shared = { 'jobs/taxi/shared.lua' },
        },
    },
    {
        name = 'garbage',
        enabled = true,
        filepaths = {
            server = { 'jobs/garbage/server.lua' },
            client = { 'jobs/garbage/client.lua' },
            shared = { 'jobs/garbage/shared.lua' },
        },
    },
    {
        name = 'recycle',
        enabled = true,
        filepaths = {
            server = { 'jobs/recycle/server.lua' },
            client = { 'jobs/recycle/client.lua', 'jobs/recycle/sales.lua' },
            shared = { 'jobs/recycle/shared.lua' },
        },
    },
    {
        name = 'tow',
        enabled = true,
        filepaths = {
            server = { 'jobs/tow/server.lua' },
            client = { 'jobs/tow/client.lua' },
            shared = { 'jobs/tow/shared.lua' },
        },
    },
    {
        name = 'bus',
        enabled = true,
        filepaths = {
            server = { 'jobs/bus/server.lua' },
            client = { 'jobs/bus/client.lua' },
            shared = { 'jobs/bus/shared.lua' },
        },
    },
    {
        name = 'cctv',
        enabled = true,
        filepaths = {
            server = { 'jobs/cctv/server.lua' },
            client = { 'jobs/cctv/client.lua' },
            shared = { 'jobs/cctv/shared.lua' },
        },
    },
}

local function requireAll(list)
    if not list then
        return
    end
    for i = 1, #list do
        Kora.require.current(list[i])
    end
end

local isServer = IsDuplicityVersion()

for _, job in ipairs(Config.businesses) do
    if job.enabled then
        local paths = job.filepaths or {}
        requireAll(paths.shared)
        requireAll(isServer and paths.server or paths.client)
    else
        Kora.logging.info('jobs.disabled_skipped', 'Job is disabled, skipping', { job = job.name })
    end
end

Globals.Config = Config

Kora.require.current('init.lua')
