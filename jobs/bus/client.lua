-- Bus driver job client: depot ped, stop detection, cosmetic passengers and the route HUD.
-- Every decision that pays or awards XP is made by jobs/bus/server.lua.

local INTERACT_KEY = 38 -- E
local ARRIVE_HOLD_MS = 750 -- the bus has to sit still this long before the doors open
local MARKER_DISTANCE = 80.0

local blips = {}
local depotPeds = {}
local hud = nil
local state = nil -- active route: { route, stopIndex, stopCount, onboard, vehicle, vehicleNet, passengers, boarding }
local busy = false

local function notify(message, kind)
    Kora.bridge.sendNotify({ title = Kora.lang('bus.title'), message = message, type = kind or 'inform' })
end

local function isBusJob()
    local playerData = exports.kora_core:getPlayerData()
    return playerData and playerData.job and playerData.job.name == Bus.Job
end

local function currentLevel()
    local skill = Kora.skills.get(Bus.Skill)
    return skill and skill.level or 1
end

local function errorMessage(reason, extra)
    if reason == 'level_too_low' then
        return Kora.lang('bus.err_level_too_low', extra or '?', currentLevel())
    end
    local key = 'bus.err_' .. tostring(reason or 'unknown')
    local text = Kora.lang(key)
    if text == key then
        text = Kora.lang('bus.err_unknown')
    end
    return text
end

-- HUD ----------------------------------------------------------------------

local function hudText()
    local lines = {
        Kora.lang('bus.hud_route', state.route.label),
        state.stopIndex > state.stopCount and Kora.lang('bus.hud_return')
            or Kora.lang('bus.hud_stop', state.stopIndex, state.stopCount),
        Kora.lang('bus.hud_passengers', state.onboard, state.route.capacity),
    }
    if state.boarding then
        lines[#lines + 1] = Kora.lang('bus.hud_boarding')
    end
    return table.concat(lines, '\n')
end

local function refreshHud()
    if not state then
        if hud then
            Kora.bridge.hideText(hud)
        end
        hud = nil
        return
    end
    if hud then
        Kora.bridge.updateText(hud, hudText(), { icon = 'bus', position = 'right-center' })
    else
        hud = Kora.bridge.drawText(hudText(), { icon = 'bus', position = 'right-center' })
    end
end

-- Blips --------------------------------------------------------------------

local function removeBlip(name)
    if blips[name] then
        Kora.blips.remove(blips[name])
        blips[name] = nil
    end
end

local function setDepotBlip(route)
    removeBlip('depot')
    local data = Bus.Depot.blip
    blips.depot = Kora.blips.create(Bus.Depot.coords, {
        label = data.label,
        sprite = data.sprite,
        color = data.color,
        scale = data.scale,
        display = data.display,
        route = route == true,
    })
end

local function setStopBlip()
    removeBlip('stop')
    if not state then
        return
    end
    local stop = state.route.stops[state.stopIndex]
    if not stop then
        setDepotBlip(true)
        return
    end
    blips.stop = Kora.blips.create(vector3(stop.x, stop.y, stop.z), {
        label = Kora.lang('bus.stop_label', state.stopIndex, state.stopCount),
        sprite = Bus.StopBlip.sprite,
        color = Bus.StopBlip.color,
        scale = Bus.StopBlip.scale,
        shortRange = false,
        route = true,
    })
end

local function clearBlips()
    for name in pairs(blips) do
        removeBlip(name)
    end
end

-- Cosmetic passengers ---------------------------------------------------------
-- Local, non-networked peds. The server tracks the real passenger count.

local function deletePed(ped)
    if ped and DoesEntityExist(ped) then
        DeleteEntity(ped)
    end
end

local function freeSeat(vehicle)
    for seat = 0, GetVehicleMaxNumberOfPassengers(vehicle) - 1 do
        if IsVehicleSeatFree(vehicle, seat) then
            return seat
        end
    end
end

local function alightPassengers(count)
    for _ = 1, count do
        local ped = table.remove(state.passengers)
        if not ped then
            break
        end
        if DoesEntityExist(ped) then
            TaskLeaveVehicle(ped, state.vehicle, 0)
            SetTimeout(4000, function()
                if DoesEntityExist(ped) then
                    TaskWanderStandard(ped, 10.0, 10)
                end
            end)
            SetTimeout(20000, function()
                deletePed(ped)
            end)
        end
    end
end

local function boardPassengers(count, stop)
    local boarding = {}
    for i = 1, count do
        local seat = freeSeat(state.vehicle)
        if not seat then
            break
        end

        local model = Bus.PassengerModels[math.random(1, #Bus.PassengerModels)]
        if Kora.stream.loadModel(model) then
            local hash = joaat(model)
            local ped = CreatePed(4, hash, stop.x + (i - 1) * 0.8, stop.y, stop.z - 0.98, stop.w, false, true)
            SetModelAsNoLongerNeeded(hash)
            SetBlockingOfNonTemporaryEvents(ped, true)
            TaskEnterVehicle(ped, state.vehicle, 15000, seat, 1.0, 1, 0)
            boarding[#boarding + 1] = { ped = ped, seat = seat }
        end
    end
    return boarding
end

-- Peds that did not reach the bus in time are seated directly, or removed if their seat was taken.
local function settleBoarders(boarding)
    for _, entry in ipairs(boarding) do
        if DoesEntityExist(entry.ped) and not IsPedInVehicle(entry.ped, state.vehicle, false) then
            if IsVehicleSeatFree(state.vehicle, entry.seat) then
                SetPedIntoVehicle(entry.ped, state.vehicle, entry.seat)
            else
                deletePed(entry.ped)
            end
        end
        if DoesEntityExist(entry.ped) then
            state.passengers[#state.passengers + 1] = entry.ped
        end
    end
end

local function clearPassengers()
    if not state then
        return
    end
    for _, ped in ipairs(state.passengers) do
        deletePed(ped)
    end
    state.passengers = {}
end

-- Route lifecycle -------------------------------------------------------------

local function endRoute()
    if not state then
        return
    end
    clearPassengers()
    state = nil
    busy = false
    removeBlip('stop')
    refreshHud()
    if isBusJob() then
        setDepotBlip(false)
    else
        clearBlips()
    end
end

local function cancelRoute(message)
    if not state then
        return
    end
    Kora.callback.trigger('kora_businesses:bus:cancel')
    endRoute()
    if message then
        notify(message, 'error')
    end
end

local function isStoppedNear(coords, radius)
    if not state or not DoesEntityExist(state.vehicle) then
        return false
    end
    local ped = PlayerPedId()
    if GetVehiclePedIsIn(ped, false) ~= state.vehicle or GetPedInVehicleSeat(state.vehicle, -1) ~= ped then
        return false
    end
    if #(GetEntityCoords(state.vehicle) - vector3(coords.x, coords.y, coords.z)) > radius then
        return false
    end
    return GetEntitySpeed(state.vehicle) <= Bus.StopMaxSpeed
end

local function handleStop(stop)
    local index = state.stopIndex
    local result, reason = Kora.callback.trigger('kora_businesses:bus:arrive', index)
    if not state then
        return
    end
    if not result then
        -- 'moving'/'not_at_stop' just mean the server saw the bus a moment later; retry quietly.
        if reason ~= 'moving' and reason ~= 'not_at_stop' then
            notify(errorMessage(reason), 'error')
        end
        Wait(2000)
        busy = false
        return
    end

    state.boarding = true
    refreshHud()
    notify(Kora.lang('bus.doors_open', result.boarding, result.alighting), 'inform')

    alightPassengers(result.alighting)
    local boarders = boardPassengers(result.boarding, stop)

    local deadline = GetGameTimer() + result.dwellMs + 250
    local left = false
    while state and GetGameTimer() < deadline do
        if
            not DoesEntityExist(state.vehicle)
            or #(GetEntityCoords(state.vehicle) - vector3(stop.x, stop.y, stop.z)) > Bus.StopRadius
        then
            left = true
            break
        end
        Wait(200)
    end
    if not state then
        return
    end

    local departed, departReason = Kora.callback.trigger('kora_businesses:bus:depart', index)
    if not state then
        return
    end
    state.boarding = false

    if not departed then
        for _, entry in ipairs(boarders) do
            deletePed(entry.ped)
        end
        busy = false
        refreshHud()
        notify(errorMessage(left and 'left_stop' or departReason), 'error')
        return
    end

    settleBoarders(boarders)
    state.onboard = departed.onboard
    state.stopIndex = departed.stopIndex
    setStopBlip()
    refreshHud()

    if departed.finished then
        notify(Kora.lang('bus.last_stop', departed.paid, departed.xp), 'success')
    else
        notify(Kora.lang('bus.stop_paid', departed.paid, departed.xp), 'success')
    end
    busy = false
end

local function finishRoute()
    busy = true
    local result, reason = Kora.callback.trigger('kora_businesses:bus:finish')
    if not result then
        busy = false
        notify(errorMessage(reason), 'error')
        return
    end
    endRoute()
    notify(Kora.lang('bus.route_paid', result.earned, result.totalXp, result.level), 'success')
end

local function drawStopMarker(stop)
    local size = Bus.StopRadius * 2.0
    DrawMarker(
        1,
        stop.x,
        stop.y,
        stop.z - 1.0,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        size,
        size,
        1.0,
        255,
        200,
        0,
        80,
        false,
        false,
        2,
        false,
        nil,
        nil,
        false
    )
end

local function routeLoop()
    local stillSince = nil
    local prompt = nil

    local function hidePrompt()
        if prompt then
            Kora.bridge.hideText(prompt)
        end
        prompt = nil
    end

    while state do
        local sleep = 500

        if not DoesEntityExist(state.vehicle) or IsEntityDead(state.vehicle) then
            hidePrompt()
            cancelRoute(Kora.lang('bus.bus_lost'))
            break
        end

        local stop = state.route.stops[state.stopIndex]
        local target = stop or Bus.Depot.coords
        local radius = stop and Bus.StopRadius or Bus.ReturnDistance
        local near = #(GetEntityCoords(PlayerPedId()) - vector3(target.x, target.y, target.z)) < MARKER_DISTANCE
        local stopped = false

        if near and not busy then
            sleep = 0
            if stop then
                drawStopMarker(stop)
            end
            stopped = isStoppedNear(target, radius)

            if stopped and stop then
                stillSince = stillSince or GetGameTimer()
                if GetGameTimer() - stillSince >= ARRIVE_HOLD_MS then
                    stillSince = nil
                    busy = true
                    CreateThread(function()
                        handleStop(stop)
                    end)
                end
            elseif stopped then
                prompt = prompt or Kora.bridge.drawText(Kora.lang('bus.return_prompt'), { key = 'E', icon = 'bus' })
                if IsControlJustPressed(0, INTERACT_KEY) then
                    hidePrompt()
                    CreateThread(finishRoute)
                end
            end
        end

        if not stopped then
            stillSince = nil
        end
        if prompt and (stop or busy or not stopped) then
            hidePrompt()
        end

        Wait(sleep)
    end

    hidePrompt()
end

local function waitForVehicle(netId)
    local deadline = GetGameTimer() + 5000
    while GetGameTimer() < deadline do
        if NetworkDoesNetworkIdExist(netId) then
            local vehicle = NetToVeh(netId)
            if vehicle ~= 0 and DoesEntityExist(vehicle) then
                return vehicle
            end
        end
        Wait(100)
    end
    return 0
end

local function startRoute(route)
    if state or busy or not isBusJob() then
        return
    end

    -- Advisory only; the server re-checks the level from kora_skills.
    local level = currentLevel()
    if level < route.level then
        notify(Kora.lang('bus.err_level_too_low', route.level, level), 'error')
        return
    end

    busy = true
    local result, reason, extra = Kora.callback.trigger('kora_businesses:bus:start', route.id)
    if not result then
        busy = false
        notify(errorMessage(reason, extra), 'error')
        return
    end

    local vehicle = waitForVehicle(result.vehicleNet)
    if vehicle == 0 then
        Kora.callback.trigger('kora_businesses:bus:cancel')
        busy = false
        notify(Kora.lang('bus.err_spawn_failed'), 'error')
        return
    end

    pcall(Kora.bridge.setFuel, vehicle, 100.0)
    TaskWarpPedIntoVehicle(PlayerPedId(), vehicle, -1)

    state = {
        route = route,
        stopIndex = result.stopIndex,
        stopCount = result.stopCount,
        onboard = result.onboard,
        vehicle = vehicle,
        vehicleNet = result.vehicleNet,
        passengers = {},
        boarding = false,
    }
    busy = false

    setDepotBlip(false)
    setStopBlip()
    refreshHud()
    notify(Kora.lang('bus.route_started', route.label, result.stopCount), 'success')
    CreateThread(routeLoop)
end

local function showLevel()
    local status = Kora.callback.trigger('kora_businesses:bus:status')
    if not status then
        return
    end
    local bonus = math.floor((status.multiplier - 1) * 100 + 0.5)
    notify(Kora.lang('bus.level_info', status.level, bonus), 'inform')
end

-- Depot ped -------------------------------------------------------------------

local function depotOptions()
    local options = {}
    for _, route in ipairs(Bus.Routes) do
        options[#options + 1] = {
            icon = 'fas fa-bus',
            label = Kora.lang('bus.start_route', route.label, route.level),
            onSelect = function()
                startRoute(route)
            end,
            canInteract = function()
                return state == nil and not busy and isBusJob()
            end,
        }
    end
    options[#options + 1] = {
        icon = 'fas fa-id-card',
        label = Kora.lang('bus.check_level'),
        onSelect = showLevel,
        canInteract = isBusJob,
    }
    options[#options + 1] = {
        icon = 'fas fa-ban',
        label = Kora.lang('bus.cancel_route'),
        onSelect = function()
            cancelRoute(Kora.lang('bus.route_cancelled'))
        end,
        canInteract = function()
            return state ~= nil and not busy
        end,
    }
    return options
end

local function setUpPeds()
    for _, pedData in ipairs(Bus.Depot.peds) do
        local ped = Kora.entities.create(pedData.model, pedData.coords, { preset = 'static' })
        if ped then
            depotPeds[#depotPeds + 1] = ped
            exports.kora_target:addEntity(ped, depotOptions())
        end
    end
end

-- Events ----------------------------------------------------------------------

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    if job and job.name == Bus.Job then
        if not blips.depot then
            setDepotBlip(false)
        end
        return
    end
    cancelRoute(nil)
    clearBlips()
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    if isBusJob() then
        setDepotBlip(false)
    else
        clearBlips()
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then
        return
    end
    clearPassengers()
    clearBlips()
    if hud then
        Kora.bridge.hideText(hud)
    end
    for _, ped in ipairs(depotPeds) do
        deletePed(ped)
    end
end)

CreateThread(function()
    setUpPeds()
    if isBusJob() then
        setDepotBlip(false)
    end
end)
