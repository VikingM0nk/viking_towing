local ActiveBlips = {}
local RepoPlates = {}

-- Create static impound blips on startup
CreateThread(function()
    for name, zone in pairs(Config.ImpoundLocations) do
        local blip = AddBlipForCoord(zone.coords.x, zone.coords.y, zone.coords.z)
        SetBlipSprite(blip, 357) -- Tow truck icon
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, 0.8)
        SetBlipColour(blip, 5) -- Yellow/Gold
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName("STRING")
        AddTextComponentString((Config.Blips and Config.Blips.ImpoundPrefix or "Impound: ") .. name)
        EndTextCommandSetBlipName(blip)
    end
end)

-- Sync world blips with the tablet's active calls
RegisterNetEvent('viking_towing:client:UpdateTablet', function(data)
    RepoPlates = {}
    if data and data.bounties then
        for plate, _ in pairs(data.bounties) do
            if type(plate) == "string" then
                RepoPlates[plate:gsub("%s+", "")] = true
            end
        end
    end

    -- Remove old blips first
    for _, blip in pairs(ActiveBlips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    ActiveBlips = {}

    -- Only show blips for calls assigned to THIS player
    local myId = GetPlayerServerId(PlayerId())

    if data and data.calls then
        for id, call in pairs(data.calls) do
            if call.assignedTo == myId and call.coords then
                local blip = AddBlipForCoord(call.coords.x, call.coords.y, call.coords.z)
                SetBlipSprite(blip, 161) -- Hazard/Warning icon
                SetBlipScale(blip, 1.0)
                SetBlipColour(blip, 1) -- Red
                SetBlipRoute(blip, true) -- Draw GPS line
                BeginTextCommandSetBlipName("STRING")
                AddTextComponentString((Config.Blips and Config.Blips.ActiveCallPrefix or "TOW: ") .. call.id)
                EndTextCommandSetBlipName(blip)
                ActiveBlips[id] = blip
            end
        end
    end
end)

RegisterNetEvent("viking_towing:client:SpawnAccidentVehicle", function(call)
    if not call or not call.coords or not call.vehicle then return end

    local model = call.vehicle
    if type(model) == "string" then model = GetHashKey(model) end

    RequestModel(model)
    local timeout = GetGameTimer() + 10000
    while not HasModelLoaded(model) do
        if GetGameTimer() > timeout then
            VTow.Notify("FAILED TO LOAD ACCIDENT VEHICLE MODEL", "error")
            TriggerServerEvent("viking_towing:server:AccidentSpawnFailed", call.id)
            return
        end
        Wait(50)
    end

    local coords = call.coords
    local heading = math.random(0, 359) + 0.0
    local veh = CreateVehicle(model, coords.x, coords.y, coords.z, heading, true, false)
    if not veh or veh == 0 then
        TriggerServerEvent("viking_towing:server:AccidentSpawnFailed", call.id)
        return
    end

    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleOnGroundProperly(veh)
    SetVehicleEngineOn(veh, false, true, true)
    SetVehicleUndriveable(veh, true)
    SetVehicleHandbrake(veh, true)
    -- Must be unlocked so operators can get in if needed
    SetVehicleDoorsLocked(veh, 1)
    SetVehicleBodyHealth(veh, 650.0)
    SetVehicleEngineHealth(veh, 500.0)
    SetVehicleDirtLevel(veh, 15.0)

    -- minor "accident" vibe
    SetVehicleDoorOpen(veh, 0, false, true)
    SetVehicleDoorOpen(veh, 1, false, true)

    local plate = ("ACC%s"):format(math.random(1000, 9999))
    SetVehicleNumberPlateText(veh, plate)

    local netId = NetworkGetNetworkIdFromEntity(veh)
    SetNetworkIdExistsOnAllMachines(netId, true)
    SetNetworkIdCanMigrate(netId, true)

    TriggerServerEvent("viking_towing:server:AccidentSpawned", call.id, netId, plate)
end)

RegisterNetEvent("viking_towing:client:AccidentVehicleInfo", function(callId, netId, plate)
    -- placeholder for future UI linkage; kept for debug/extension
end)

-- Passive repo sighting scanner:
-- If you drive near a repo vehicle, we update last_seen so the tablet can TRACK it.
CreateThread(function()
    while true do
        Wait(5000)

        if not VTow.IsTowDriver() then
            goto continue
        end

        if not next(RepoPlates) then
            goto continue
        end

        local ped = PlayerPedId()
        local pCoords = GetEntityCoords(ped)
        local myVeh = GetVehiclePedIsIn(ped, false)

        local veh = GetClosestVehicle(pCoords.x, pCoords.y, pCoords.z, 60.0, 0, 70)
        if veh and veh ~= 0 and DoesEntityExist(veh) then
            if myVeh ~= 0 and veh == myVeh then
                goto continue
            end

            local plate = GetVehicleNumberPlateText(veh)
            if plate then
                local cleanPlate = plate:gsub("%s+", "")
                if RepoPlates[cleanPlate] then
                    local vCoords = GetEntityCoords(veh)
                    TriggerServerEvent("viking_towing:server:ReportRepoSighting", cleanPlate, { x = vCoords.x, y = vCoords.y, z = vCoords.z })
                end
            end
        end

        ::continue::
    end
end)

-- Simple 3D Text Draw for the Impound zones
function DrawText3D(coords, text)
    local onScreen, _x, _y = World3dToScreen2d(coords.x, coords.y, coords.z)
    if onScreen then
        SetTextScale(0.35, 0.35)
        SetTextFont(4)
        SetTextProportional(1)
        SetTextColour(212, 175, 55, 215)
        SetTextEntry("STRING")
        SetTextCentre(1)
        AddTextComponentString(text)
        DrawText(_x, _y)
    end
end