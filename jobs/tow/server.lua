local towDrivers = {}

-- Run checks (Tow.validateRuns): a run needs plausible travel time between stops and is capped.
-- Set Tow.validateRuns = false to disable.
local MAX_SPEED = 45.0 -- m/s, a generous ceiling for a flatbed

local function travelTimeElapsed(driver, from, to)
    local needed = #(vector3(from.x, from.y, from.z) - vector3(to.x, to.y, to.z)) / MAX_SPEED * 1000
    return GetGameTimer() - driver.lastStopAt >= needed
end

local function getNewLocation()
    return math.random(1, #Tow.Locations.towspots)
end

Kora.callback.register('qb-tow:server:TakeOutVehicle', function(source)
    assert(source, 'Source is nil')
    assert(
        Kora.distance.player(source, Tow.Locations.vehicle.coords, 10.0),
        'Player is too far from the vehicle location'
    )
    assert(not towDrivers[source], 'Player already has a tow vehicle out')

    local job = exports.kora_core:getPlayerData(source).job
    assert(job, 'Player job data is nil')

    if job.name ~= 'tow' then
        return
    end

    Kora.bridge.giveKeys(source, 'TOW', true)

    towDrivers[source] = {
        location = getNewLocation(),
        droppedOff = 0,
        hasPickedUp = false,
        lastStopAt = GetGameTimer(),
        lastStop = Tow.Locations.vehicle.coords,
    }

    return towDrivers[source]
end)

Kora.callback.register('qb-tow:server:pickUp', function(source)
    assert(towDrivers[source], 'Player does not have a tow vehicle out')

    local coords = Tow.Locations.towspots[towDrivers[source].location].coords

    if not Kora.distance.player(source, coords, 10.0) then
        return false
    end

    local driver = towDrivers[source]
    if Tow.validateRuns ~= false then
        if not Kora.guard.rate(source, 'tow:pickUp', 6, 10000) then
            return false
        end
        if not travelTimeElapsed(driver, driver.lastStop, coords) then
            Kora.guard.violation(source, 'tow.pickup_time')
            return false
        end
    end

    driver.hasPickedUp = true
    driver.lastStopAt = GetGameTimer()
    driver.lastStop = coords
    return true
end)

Kora.callback.register('qb-tow:server:DropOff', function(source)
    assert(source, 'Source is nil')
    assert(towDrivers[source], 'Player does not have a tow vehicle out')
    assert(towDrivers[source].hasPickedUp, 'Player has not picked up a vehicle')
    assert(Kora.distance.player(source, Tow.Locations.vehicle.coords, 10.0), 'Player is too far from the tow yard')

    local driver = towDrivers[source]
    if Tow.validateRuns ~= false then
        if not Kora.guard.rate(source, 'tow:dropOff', 6, 10000) then
            return false
        end
        if
            not travelTimeElapsed(driver, driver.lastStop, Tow.Locations.vehicle.coords)
            or driver.droppedOff >= Tow.maxPerRun
        then
            Kora.guard.violation(source, 'tow.dropoff')
            return false
        end
    end

    driver.hasPickedUp = false
    driver.lastStopAt = GetGameTimer()
    driver.lastStop = Tow.Locations.vehicle.coords
    towDrivers[source].droppedOff = towDrivers[source].droppedOff + 1
    towDrivers[source].location = getNewLocation()

    return towDrivers[source]
end)

Kora.callback.register('qb-tow:server:ReturnVehicle', function(source)
    assert(towDrivers[source], Kora.lang('tow.no_vehicle'))
    assert(Kora.distance.player(source, Tow.Locations.vehicle.coords, 10.0), Kora.lang('tow.vehicle_location'))

    if towDrivers[source].droppedOff > 0 then
        exports.kora_core:addMoney(source, 'bank', towDrivers[source].droppedOff * Tow.payPerVehicle)
        Kora.bridge.sendNotify(source, {
            title = Kora.lang('tow.title'),
            message = Kora.lang(
                'tow.payout',
                towDrivers[source].droppedOff * Tow.payPerVehicle,
                towDrivers[source].droppedOff
            ),
            type = 'success',
        })
    end

    towDrivers[source] = nil
    exports.kora_vehiclekeys:removeKeys(source, 'TOW')

    return true
end)

AddEventHandler('playerDropped', function()
    towDrivers[source] = nil
end)
