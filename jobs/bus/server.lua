-- Bus driver job: server authority for routes, stops, pay and bus driving XP.
-- State lives in memory only (`onRoute`, keyed by player source).

local onRoute = {}

local function now()
    return GetGameTimer()
end

local function getRoute(id)
    if type(id) ~= 'string' then
        return nil
    end
    for i = 1, #Bus.Routes do
        if Bus.Routes[i].id == id then
            return Bus.Routes[i]
        end
    end
end

local function levelMultiplier(level)
    level = math.max(1, math.floor(tonumber(level) or 1))
    return 1 + math.min((level - 1) * Bus.LevelPayBonus, Bus.MaxLevelPayBonus)
end

-- kora_skills is optional at runtime: without it (or without the skill) every driver counts as level 1.
local function skillLevel(source)
    local ok, data = pcall(Kora.skills.get, source, Bus.Skill)
    if ok and type(data) == 'table' and tonumber(data.level) then
        return math.floor(data.level)
    end
    return 1
end

local function awardXp(source, amount)
    amount = math.floor(amount)
    if amount <= 0 then
        return 0
    end

    local ok, added, reason = pcall(Kora.skills.add, source, Bus.Skill, amount)
    if ok and added then
        return amount
    end

    Kora.logging.warn('bus.xp_failed', 'Bus driving XP award failed', {
        playerId = source,
        skill = Bus.Skill,
        reason = tostring(ok and reason or added),
    })
    return 0
end

local function pay(source, amount, reason)
    amount = math.floor(amount)
    if amount <= 0 then
        return 0
    end
    if not exports.kora_core:addMoney(source, 'bank', amount, reason) then
        return nil
    end
    return amount
end

local function isBusDriver(source)
    local player = exports.kora_core:getPlayerData(source)
    return player and player.job and player.job.name == Bus.Job
end

local function getBus(state)
    if not state or not state.vehicleNet then
        return 0
    end
    local vehicle = NetworkGetEntityFromNetworkId(state.vehicleNet)
    if vehicle == 0 or not DoesEntityExist(vehicle) then
        return 0
    end
    return vehicle
end

local function deleteBus(state)
    local vehicle = getBus(state)
    if vehicle ~= 0 then
        DeleteEntity(vehicle)
    end
end

local function isDriving(source, vehicle)
    local ped = GetPlayerPed(source)
    if ped == 0 or vehicle == 0 then
        return false
    end
    return GetVehiclePedIsIn(ped, false) == vehicle and GetPedInVehicleSeat(vehicle, -1) == ped
end

local function speedOf(vehicle)
    local velocity = GetEntityVelocity(vehicle)
    return #velocity
end

local function distance(a, b)
    return #(vector3(a.x, a.y, a.z) - vector3(b.x, b.y, b.z))
end

local function nearDepotPed(source)
    for _, ped in ipairs(Bus.Depot.peds) do
        if Kora.distance.player(source, ped.coords, Bus.StartDistance) then
            return true
        end
    end
    return false
end

-- A spawn is free when no vehicle sits within 4 m of it.
local function freeSpawn()
    local vehicles = GetAllVehicles()
    for _, spawn in ipairs(Bus.Depot.spawns) do
        local blocked = false
        for i = 1, #vehicles do
            if distance(GetEntityCoords(vehicles[i]), spawn) < 4.0 then
                blocked = true
                break
            end
        end
        if not blocked then
            return spawn
        end
    end
end

local function routeSummary(state)
    return {
        routeId = state.route.id,
        stopIndex = state.stopIndex,
        stopCount = #state.route.stops,
        onboard = state.onboard,
        level = state.level,
    }
end

---Starts a route: checks job, level and position, then spawns the bus server-side.
---Returns the route summary plus `vehicleNet` and `plate`, or `false, reason`.
Kora.callback.register('kora_businesses:bus:start', function(source, routeId)
    if onRoute[source] then
        return false, 'already_on_route'
    end
    if not isBusDriver(source) then
        return false, 'not_bus_driver'
    end

    local route = getRoute(routeId)
    if not route then
        return false, 'unknown_route'
    end

    local level = skillLevel(source)
    if level < route.level then
        return false, 'level_too_low', route.level
    end

    if not nearDepotPed(source) then
        return false, 'too_far'
    end

    local spawn = freeSpawn()
    if not spawn then
        return false, 'no_space'
    end

    local vehicleNet, err = Kora.entities.createVehicle(route.vehicle, spawn, 'automobile')
    if not vehicleNet then
        Kora.logging.warn('bus.spawn_failed', 'Bus spawn failed', { route = route.id, reason = tostring(err) })
        return false, 'spawn_failed'
    end

    local plate = ('BUS%05d'):format(source % 100000)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNet)
    SetVehicleNumberPlateText(vehicle, plate)

    onRoute[source] = {
        route = route,
        level = level,
        vehicleNet = vehicleNet,
        plate = plate,
        stopIndex = 1,
        onboard = 0,
        lastStopAt = now(),
        lastStopCoords = spawn,
        earned = 0,
        xp = 0,
    }

    pcall(Kora.bridge.giveKeys, source, plate)

    local summary = routeSummary(onRoute[source])
    summary.vehicleNet = vehicleNet
    summary.plate = plate
    return summary
end, { rateLimit = { max = 5, window = 10000 } })

---Called when the driver has stopped at the current stop. Rolls passengers and opens the doors.
---Returns `{ boarding, alighting, dwellMs }` or `false, reason`.
Kora.callback.register('kora_businesses:bus:arrive', function(source, stopIndex)
    local state = onRoute[source]
    if not state then
        return false, 'no_route'
    end
    if state.pending then
        return false, 'already_boarding'
    end
    if stopIndex ~= state.stopIndex then
        return false, 'wrong_stop'
    end
    if not isBusDriver(source) then
        return false, 'not_bus_driver'
    end

    local stop = state.route.stops[state.stopIndex]
    if not stop then
        return false, 'route_complete'
    end

    local vehicle = getBus(state)
    if vehicle == 0 then
        return false, 'no_bus'
    end
    if not isDriving(source, vehicle) then
        return false, 'not_driving'
    end
    if distance(GetEntityCoords(vehicle), stop) > Bus.StopRadius then
        return false, 'not_at_stop'
    end
    if speedOf(vehicle) > Bus.StopMaxSpeed then
        return false, 'moving'
    end

    -- Refuse impossible stop-to-stop times (teleporting or skipping the drive).
    local minimumMs = distance(state.lastStopCoords, stop) / Bus.MaxAverageSpeed * 1000
    if now() - state.lastStopAt < minimumMs then
        return false, 'too_fast'
    end

    local lastStop = state.stopIndex == #state.route.stops
    local alighting = lastStop and state.onboard or math.random(0, state.onboard)
    local seats = state.route.capacity - (state.onboard - alighting)
    local boarding = lastStop and 0 or math.random(0, math.min(state.route.maxBoarding, seats))
    local dwellMs = math.floor((Bus.MinDwellSeconds + (boarding + alighting) * Bus.SecondsPerPassenger) * 1000)

    state.pending = {
        boarding = boarding,
        alighting = alighting,
        readyAt = now() + dwellMs,
    }

    return { boarding = boarding, alighting = alighting, dwellMs = dwellMs }
end, { rateLimit = { max = 10, window = 10000 } })

---Closes the doors once the dwell time has passed. Pays the stop and awards XP.
---Returns `{ paid, xp, onboard, stopIndex, finished }` or `false, reason`. Leaving the
---stop early cancels the boarding so the driver can come back and stop again.
Kora.callback.register('kora_businesses:bus:depart', function(source, stopIndex)
    local state = onRoute[source]
    if not state or not state.pending then
        return false, 'not_boarding'
    end
    if stopIndex ~= state.stopIndex then
        return false, 'wrong_stop'
    end

    local stop = state.route.stops[state.stopIndex]
    local vehicle = getBus(state)
    if vehicle == 0 then
        return false, 'no_bus'
    end

    if distance(GetEntityCoords(vehicle), stop) > Bus.StopRadius then
        state.pending = nil
        return false, 'left_stop'
    end

    if now() < state.pending.readyAt then
        return false, 'still_boarding'
    end

    local pending = state.pending
    state.pending = nil

    local route = state.route
    local multiplier = levelMultiplier(state.level)
    local stopPay = (route.payPerStop + route.payPerPassenger * pending.boarding) * multiplier
    local paid = pay(source, stopPay, 'bus-route')
    if paid == nil then
        state.pending = pending
        return false, 'payment_failed'
    end

    local xp = awardXp(source, (route.xpPerStop + route.xpPerPassenger * pending.boarding) * multiplier)

    state.onboard = state.onboard - pending.alighting + pending.boarding
    state.earned = state.earned + paid
    state.xp = state.xp + xp
    state.lastStopAt = now()
    state.lastStopCoords = stop
    state.stopIndex = state.stopIndex + 1

    return {
        paid = paid,
        xp = xp,
        onboard = state.onboard,
        stopIndex = state.stopIndex,
        finished = state.stopIndex > #route.stops,
    }
end, { rateLimit = { max = 10, window = 10000 } })

---Returns the bus at the depot after the last stop. Pays the completion bonus and deletes the bus.
---Returns `{ paid, xp, earned, totalXp, level }` or `false, reason`.
Kora.callback.register('kora_businesses:bus:finish', function(source)
    local state = onRoute[source]
    if not state then
        return false, 'no_route'
    end
    if state.stopIndex <= #state.route.stops then
        return false, 'route_unfinished'
    end
    if state.finishing then
        return false, 'busy'
    end

    local vehicle = getBus(state)
    if vehicle == 0 then
        return false, 'no_bus'
    end
    if not isDriving(source, vehicle) then
        return false, 'not_driving'
    end
    if distance(GetEntityCoords(vehicle), Bus.Depot.coords) > Bus.ReturnDistance then
        return false, 'not_at_depot'
    end

    state.finishing = true
    local multiplier = levelMultiplier(state.level)
    local paid = pay(source, state.route.completionBonus * multiplier, 'bus-route-complete')
    if paid == nil then
        state.finishing = nil
        return false, 'payment_failed'
    end

    local xp = awardXp(source, state.route.completionXp * multiplier)

    deleteBus(state)
    onRoute[source] = nil

    return {
        paid = paid,
        xp = xp,
        earned = state.earned + paid,
        totalXp = state.xp + xp,
        level = skillLevel(source),
    }
end, { rateLimit = { max = 5, window = 10000 } })

---Abandons the route and deletes the bus. Money already paid per stop is kept.
Kora.callback.register('kora_businesses:bus:cancel', function(source)
    local state = onRoute[source]
    if state then
        deleteBus(state)
        onRoute[source] = nil
    end
    return true
end)

---Driver's current level, multiplier and route list with lock state (for the depot menu text).
Kora.callback.register('kora_businesses:bus:status', function(source)
    local level = skillLevel(source)
    local state = onRoute[source]
    return {
        level = level,
        multiplier = levelMultiplier(level),
        route = state and routeSummary(state) or nil,
    }
end, { rateLimit = { max = 10, window = 10000 } })

AddEventHandler('playerDropped', function()
    local state = onRoute[source]
    if state then
        deleteBus(state)
        onRoute[source] = nil
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then
        return
    end
    for _, state in pairs(onRoute) do
        deleteBus(state)
    end
    onRoute = {}
end)
