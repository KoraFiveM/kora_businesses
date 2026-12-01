-- Offline smoke test for jobs/bus/client.lua: depot options, client level gate and route start.
local root = debug.getinfo(1, 'S').source:sub(2):match('(.*/)') .. '../../'

local vectorMeta = {}
local function vector(x, y, z, w)
    return setmetatable({ x = x, y = y, z = z or 0.0, w = w }, vectorMeta)
end
vectorMeta.__sub = function(a, b) return vector(a.x - b.x, a.y - b.y, a.z - b.z) end
vectorMeta.__len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end

local function noop() end

local function setup(level)
    local state = { notes = {}, triggered = {}, threads = {}, blips = {}, warped = false, level = level or 1 }
    local env = setmetatable({
        Globals = {}, Config = {}, vector3 = vector, vector4 = vector,
        joaat = function(value) return value end,
        GetCurrentResourceName = function() return 'kora_businesses' end,
        AddEventHandler = noop,
        RegisterNetEvent = function(name, fn) state[name] = fn end,
        CreateThread = function(fn) state.threads[#state.threads + 1] = fn end,
        Wait = noop,
        GetGameTimer = function() return 0 end,
        PlayerPedId = function() return 1 end,
        NetworkDoesNetworkIdExist = function() return true end,
        NetToVeh = function() return 77 end,
        DoesEntityExist = function(entity) return entity == 77 end,
        TaskWarpPedIntoVehicle = function(_, vehicle, seat)
            state.warped = vehicle == 77 and seat == -1
        end,
        Kora = {
            lang = function(key, ...)
                local values = { ... }
                return #values > 0 and (key .. ':' .. table.concat(values, ',')) or key
            end,
            skills = { get = function() return { level = state.level } end },
            entities = { create = function() return 5 end },
            blips = {
                create = function(_, options)
                    state.blips[#state.blips + 1] = options
                    return #state.blips
                end,
                remove = noop,
            },
            bridge = {
                sendNotify = function(payload) state.notes[#state.notes + 1] = payload end,
                drawText = function(text)
                    state.hud = text
                    return 1
                end,
                updateText = function(_, text) state.hud = text end,
                hideText = function() state.hud = nil end,
                setFuel = function(vehicle, fuel) state.fuel = vehicle == 77 and fuel end,
            },
            callback = { trigger = function(name, ...)
                state.triggered[#state.triggered + 1] = name
                if name == 'kora_businesses:bus:start' then
                    return { vehicleNet = 900, plate = 'BUS00001', stopIndex = 1, stopCount = 7, onboard = 0 }
                end
                return true
            end },
        },
        exports = {
            kora_core = { getPlayerData = function() return { job = { name = 'bus' } } end },
            kora_target = { addEntity = function(_, entity, options)
                assert(entity == 5)
                state.options = options
            end },
        },
    }, { __index = _G })

    for _, path in ipairs({ 'jobs/bus/shared.lua', 'jobs/bus/client.lua' }) do
        local file = assert(io.open(root .. path))
        local code = file:read('*a')
        file:close()
        assert(load(code, '@' .. root .. path, 't', env))()
    end

    -- Run the startup thread (ped and depot blip) only.
    table.remove(state.threads, 1)()
    return env, state
end

local function optionByLabel(options, prefix)
    for _, option in ipairs(options) do
        if option.label:sub(1, #prefix) == prefix then return option end
    end
end

do
    local env, state = setup(1)
    assert(#state.options == #env.Bus.Routes + 2, 'one option per route plus level and cancel')
    assert(state.blips[1] and state.blips[1].label == 'Bus Depot', 'bus drivers get the depot blip')

    local airport = optionByLabel(state.options, 'bus.start_route:Airport Express,10')
    assert(airport and airport.canInteract(), 'route options show the level requirement')
    airport.onSelect()
    assert(#state.triggered == 0, 'the client does not ask the server for a locked route')
    assert(state.notes[#state.notes].message == 'bus.err_level_too_low:10,1')

    local cancel = optionByLabel(state.options, 'bus.cancel_route')
    assert(not cancel.canInteract(), 'cancel is hidden with no route')

    local downtown = optionByLabel(state.options, 'bus.start_route:Downtown Loop,1')
    downtown.onSelect()
    assert(state.triggered[1] == 'kora_businesses:bus:start')
    assert(state.warped and state.fuel == 100.0, 'the driver is seated in a fuelled bus')
    assert(state.hud and state.hud:find('bus.hud_stop:1,7', 1, true), 'the HUD shows the stop count')
    assert(state.blips[#state.blips].route == true, 'the first stop gets a GPS route')
    assert(not downtown.canInteract() and cancel.canInteract(), 'one route at a time; cancel is offered')
    assert(#state.threads == 1, 'the route loop is started')

    cancel.onSelect()
    assert(state.triggered[#state.triggered] == 'kora_businesses:bus:cancel')
    assert(state.hud == nil and downtown.canInteract(), 'cancelling clears the HUD and allows a new route')
end

print('bus-client: ok')
