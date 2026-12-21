local currentTaxis = {}

local function taxiPlayer(source)
    local player = exports.kora_core:getPlayer(source)
    if not player or not player.job or player.job.name ~= Taxi.jobRequired then
        return nil
    end
    return player
end

Kora.callback.register('qb-taxi:getPickupLocation', function(source)
    if not taxiPlayer(source) then
        return nil
    end
    if not currentTaxis[source] then
        currentTaxis[source] = {}
    end
    local pickup, dropoff = Taxi.PickUp[math.random(1, #Taxi.PickUp)], Taxi.DropOffs[math.random(1, #Taxi.DropOffs)]
    currentTaxis[source].pickup = pickup
    currentTaxis[source].dropoff = dropoff
    currentTaxis[source].distance = Kora.util.vecDistance(pickup, dropoff)
    currentTaxis[source].pickupComplete = false
    return { pickup = pickup, dropoff = dropoff }
end)

-- Trip checks (Taxi.validateTrips): the driver must be in a vehicle, the trip needs plausible
-- travel time between pickup and drop-off, and requests are rate limited. Set Taxi.validateTrips = false to disable.
local MAX_SPEED = 45.0 -- m/s

local function inVehicle(source)
    return GetVehiclePedIsIn(GetPlayerPed(source), false) ~= 0
end

RegisterNetEvent('qb-taxi:pickup', function()
    local src = source
    if not taxiPlayer(src) or not currentTaxis[src] then
        return
    end
    if Taxi.validateTrips ~= false and not Kora.guard.rate(src, 'taxi:trip', 6, 10000) then
        return
    end
    if not Kora.guard.near(src, currentTaxis[src].pickup, 5.0) then
        return
    end
    if Taxi.validateTrips ~= false and not inVehicle(src) then
        Kora.guard.violation(src, 'taxi.pickup_vehicle')
        return
    end
    currentTaxis[src].pickupComplete = true
    currentTaxis[src].pickedUpAt = GetGameTimer()
end)
RegisterNetEvent('qb-taxi:dropOff', function()
    local src = source
    local trip = currentTaxis[src]
    if not taxiPlayer(src) or not trip then
        return
    end
    if Taxi.validateTrips ~= false and not Kora.guard.rate(src, 'taxi:trip', 6, 10000) then
        return
    end
    if not Kora.guard.near(src, trip.dropoff, 5.0) or not trip.pickupComplete then
        return
    end
    if Taxi.validateTrips ~= false then
        if not inVehicle(src) or GetGameTimer() - trip.pickedUpAt < trip.distance / MAX_SPEED * 1000 then
            Kora.guard.violation(src, 'taxi.dropoff')
            return
        end
    end
    local pay = math.floor(trip.distance * 0.2)
    exports.kora_core:addMoney(src, 'cash', pay)
    currentTaxis[src] = nil
    TriggerClientEvent('qb-taxi:client:spawnPickup', src)
end)

AddEventHandler('playerDropped', function()
    currentTaxis[source] = nil
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(source)
    currentTaxis[source] = nil
end)
