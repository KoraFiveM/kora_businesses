-- Offline checks for jobs/bus/server.lua: level gating, stop rules, pay, XP and cleanup.
local root = debug.getinfo(1, 'S').source:sub(2):match('(.*/)') .. '../../'

local vectorMeta = {}
local function vector(x, y, z, w)
    return setmetatable({ x = x, y = y, z = z or 0.0, w = w }, vectorMeta)
end
vectorMeta.__sub = function(a, b) return vector(a.x - b.x, a.y - b.y, a.z - b.z) end
vectorMeta.__len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end

local function loadResource(path, env)
    local file = assert(io.open(root .. path))
    local code = file:read('*a')
    file:close()
    assert(load(code, '@' .. root .. path, 't', env))()
end

local function setup(options)
    options = options or {}
    local callbacks, events = {}, {}
    local entities = {}
    local state = {
        clock = 0, paid = {}, xp = {}, keys = {}, deleted = 0, nextNet = 500,
        job = options.job or 'bus', level = options.level or 1,
        player = vector(445.56, -594.92, 28.5), random = 'max',
    }

    local fakeMath = setmetatable({
        random = function(a, b)
            if state.random == 'min' then return a end
            return b
        end,
    }, { __index = math })

    local env = setmetatable({
        Globals = {}, Config = {}, math = fakeMath,
        vector3 = vector, vector4 = vector,
        GetGameTimer = function() return state.clock end,
        GetCurrentResourceName = function() return 'kora_businesses' end,
        AddEventHandler = function(name, fn) events[name] = fn end,
        GetPlayerPed = function() return 1 end,
        NetworkGetEntityFromNetworkId = function(net) return entities[net] and net or 0 end,
        DoesEntityExist = function(entity) return entities[entity] ~= nil end,
        GetEntityCoords = function(entity)
            if entity == 1 then return state.player end
            return entities[entity].coords
        end,
        GetEntityVelocity = function(entity) return entities[entity].velocity or vector(0, 0, 0) end,
        GetVehiclePedIsIn = function() return state.seatedIn or 0 end,
        GetPedInVehicleSeat = function(vehicle, seat)
            return (seat == -1 and state.seatedIn == vehicle) and 1 or 0
        end,
        GetAllVehicles = function()
            local list = {}
            for net in pairs(entities) do list[#list + 1] = net end
            return list
        end,
        SetVehicleNumberPlateText = function(vehicle, plate) entities[vehicle].plate = plate end,
        DeleteEntity = function(entity)
            entities[entity] = nil
            state.deleted = state.deleted + 1
        end,
        Kora = {
            callback = { register = function(name, fn) callbacks[name] = fn end },
            distance = { player = function(_, coords, distance) return #(state.player - coords) <= distance end },
            entities = { createVehicle = function(model, coords)
                state.nextNet = state.nextNet + 1
                entities[state.nextNet] = { model = model, coords = vector(coords.x, coords.y, coords.z) }
                return state.nextNet
            end },
            skills = {
                get = function(_, skill)
                    assert(skill == 'busdriving')
                    if options.noSkills then return nil end
                    return { level = state.level }
                end,
                add = function(_, skill, amount)
                    assert(skill == 'busdriving')
                    assert(math.type(amount) == 'integer' and amount > 0, 'xp must be a positive integer')
                    state.xp[#state.xp + 1] = amount
                    return true
                end,
            },
            bridge = { giveKeys = function(_, plate) state.keys[#state.keys + 1] = plate end },
            logging = { warn = function() end },
        },
        exports = { kora_core = {
            getPlayerData = function() return { job = { name = state.job } } end,
            addMoney = function(_, src, account, amount, reason)
                assert(src == 1 and account == 'bank')
                assert(math.type(amount) == 'integer', 'pay must be an integer')
                if state.rejectPayment then return false end
                state.paid[#state.paid + 1] = { amount = amount, reason = reason }
                return true
            end,
        } },
    }, { __index = _G })

    loadResource('jobs/bus/shared.lua', env)
    loadResource('jobs/bus/server.lua', env)

    local function call(name, ...)
        return callbacks['kora_businesses:bus:' .. name](1, ...)
    end

    local function busAt(coords, speed)
        local net = state.bus
        entities[net].coords = vector(coords.x, coords.y, coords.z)
        entities[net].velocity = vector(speed or 0, 0, 0)
        state.seatedIn = net
    end

    return env, state, call, busAt, events, entities
end

local function sum(list, field)
    local total = 0
    for _, entry in ipairs(list) do total = total + (field and entry[field] or entry) end
    return total
end

-- Start is gated by job, level, distance and a free bay.
do
    local _, state, call = setup({ job = 'garbage' })
    local ok, reason = call('start', 'downtown')
    assert(ok == false and reason == 'not_bus_driver', 'only bus drivers can start a route')
    state.job = 'bus'

    ok, reason = call('start', 'nope')
    assert(ok == false and reason == 'unknown_route')

    local required
    ok, reason, required = call('start', 'airport')
    assert(ok == false and reason == 'level_too_low' and required == 10, 'level 1 cannot drive the airport route')

    state.player = vector(0, 0, 0)
    ok, reason = call('start', 'downtown')
    assert(ok == false and reason == 'too_far', 'routes start at the depot ped')
end

-- kora_skills missing: drivers count as level 1, so only level-1 routes start.
do
    local _, _, call = setup({ noSkills = true })
    local ok, reason = call('start', 'westside')
    assert(ok == false and reason == 'level_too_low')
    assert(call('start', 'downtown'), 'level-1 routes still work without skill data')
end

-- Full downtown route at level 1.
do
    local env, state, call, busAt, _, entities = setup()
    local route = env.Bus.Routes[1]

    local started = call('start', 'downtown')
    assert(type(started) == 'table' and started.stopCount == #route.stops and started.stopIndex == 1)
    state.bus = started.vehicleNet
    assert(entities[state.bus].model == 'bus', 'route vehicle model is used')
    assert(state.keys[1] == started.plate and #started.plate <= 8, 'keys are given for the bus plate')

    local ok, reason = call('start', 'downtown')
    assert(ok == false and reason == 'already_on_route')

    for index, stop in ipairs(route.stops) do
        state.clock = state.clock + 600000

        assert(select(2, call('arrive', index + 1)) == 'wrong_stop')

        busAt(vector(stop.x + 50, stop.y, stop.z))
        assert(select(2, call('arrive', index)) == 'not_at_stop')

        busAt(stop, 5.0)
        assert(select(2, call('arrive', index)) == 'moving')

        state.seatedIn = nil
        assert(select(2, call('arrive', index)) == 'not_driving')

        busAt(stop)
        local arrival = call('arrive', index)
        assert(type(arrival) == 'table', 'arrive succeeds when stopped at the stop')
        assert(select(2, call('arrive', index)) == 'already_boarding')

        if index == #route.stops then
            assert(arrival.boarding == 0, 'nobody boards at the last stop')
        else
            assert(arrival.boarding == route.maxBoarding, 'boarding is capped at maxBoarding')
        end

        assert(select(2, call('depart', index)) == 'still_boarding', 'doors stay open for the dwell time')
        state.clock = state.clock + arrival.dwellMs

        local paidBefore = #state.paid
        local departed = call('depart', index)
        assert(type(departed) == 'table' and departed.stopIndex == index + 1)
        assert(#state.paid == paidBefore + 1 and state.paid[#state.paid].reason == 'bus-route')
        assert(departed.paid == route.payPerStop + route.payPerPassenger * arrival.boarding,
            'level 1 is paid the base rate')
        assert(departed.finished == (index == #route.stops))
    end

    assert(select(2, call('arrive', #route.stops + 1)) == 'route_complete')

    busAt(vector(0, 0, 0))
    assert(select(2, call('finish')) == 'not_at_depot')

    busAt(env.Bus.Depot.coords)
    local deletedBefore = state.deleted
    local finished = call('finish')
    assert(type(finished) == 'table' and finished.paid == route.completionBonus)
    assert(state.paid[#state.paid].reason == 'bus-route-complete')
    assert(finished.earned == sum(state.paid, 'amount'), 'earned covers every stop and the bonus')
    assert(finished.totalXp == sum(state.xp), 'totalXp matches the awards made')
    assert(state.deleted == deletedBefore + 1 and next(entities) == nil, 'finishing deletes the bus')
    assert(select(2, call('finish')) == 'no_route')
end

-- Stop-to-stop speed check and leaving a stop early.
do
    local env, state, call, busAt = setup()
    state.bus = call('start', 'downtown').vehicleNet
    local stop = env.Bus.Routes[1].stops[1]

    busAt(stop)
    assert(select(2, call('arrive', 1)) == 'too_fast', 'arriving instantly is refused')

    state.clock = 600000
    local arrival = call('arrive', 1)
    assert(arrival)
    state.clock = state.clock + arrival.dwellMs
    busAt(vector(stop.x + 30, stop.y, stop.z))
    assert(select(2, call('depart', 1)) == 'left_stop')
    assert(#state.paid == 0, 'leaving early pays nothing')

    busAt(stop)
    assert(call('arrive', 1), 'the driver can stop again after leaving early')
end

-- Higher levels earn more and can start locked routes.
do
    local env, state, call, busAt = setup({ level = 21 })
    local route = env.Bus.Routes[4]
    state.random = 'min'
    state.bus = call('start', 'blaine').vehicleNet
    state.clock = 600000

    busAt(route.stops[1])
    local arrival = call('arrive', 1)
    state.clock = state.clock + arrival.dwellMs
    local departed = call('depart', 1)
    assert(departed.paid == math.floor(route.payPerStop * 1.2), 'level 21 earns +20%')
    assert(state.xp[1] == math.floor(route.xpPerStop * 1.2), 'level 21 earns +20% XP')
end

-- Bonus is capped by MaxLevelPayBonus.
do
    local env, state, call, busAt = setup({ level = 99 })
    local route = env.Bus.Routes[1]
    state.random = 'min'
    state.bus = call('start', 'downtown').vehicleNet
    state.clock = 600000
    busAt(route.stops[1])
    state.clock = state.clock + call('arrive', 1).dwellMs
    assert(call('depart', 1).paid == math.floor(route.payPerStop * 1.5), 'bonus caps at +50%')
end

-- Failed payment keeps the stop pending; cancel and drop delete the bus.
do
    local env, state, call, busAt, events, entities = setup()
    state.bus = call('start', 'downtown').vehicleNet
    state.clock = 600000
    busAt(env.Bus.Routes[1].stops[1])
    state.clock = state.clock + call('arrive', 1).dwellMs
    state.rejectPayment = true
    assert(select(2, call('depart', 1)) == 'payment_failed')
    assert(#state.xp == 0, 'no XP without pay')
    state.rejectPayment = false
    assert(call('depart', 1), 'the stop can be retried after a failed payment')

    assert(call('cancel') == true and next(entities) == nil, 'cancel deletes the bus')
    assert(call('cancel') == true, 'cancel is idempotent')

    state.bus = call('start', 'downtown').vehicleNet
    env.source = 1
    events.playerDropped()
    assert(next(entities) == nil, 'dropping deletes the bus')
end

-- Every route is well formed.
do
    local env = setup()
    local seen = {}
    for _, route in ipairs(env.Bus.Routes) do
        assert(not seen[route.id], 'route ids are unique')
        seen[route.id] = true
        assert(route.level >= 1 and #route.stops >= 2 and route.capacity >= route.maxBoarding)
    end
end

print('bus: ok')
