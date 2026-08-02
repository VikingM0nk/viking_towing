VTow = VTow or {}

TowPhotoRoll = TowPhotoRoll or {}
PendingImpoundLot = PendingImpoundLot or nil

local function IsAllowedTowTruck(vehicle)
    if not vehicle or vehicle == 0 then return false end
    local model = GetEntityModel(vehicle)
    if not model then return false end

    local list = Config.AllowedTowTrucks or {}
    for _, name in ipairs(list) do
        if type(name) == "string" and GetHashKey(name) == model then
            return true
        end
    end
    return false
end

function GetVehicleToImpound(towTruck)
    local offset = GetOffsetFromEntityInWorldCoords(towTruck, 0.0, -5.0, 0.0)
    local rayHandle = StartShapeTestCapsule(offset.x, offset.y, offset.z, offset.x, offset.y, offset.z + 2.0, 2.0, 10, towTruck, 7)
    local _, hit, _, _, entity = GetShapeTestResult(rayHandle)

    if hit ~= 0 and IsEntityAVehicle(entity) then
        return entity
    end
    return nil
end

local function openTabletImpoundSession(lotKey, targetVehicle)
    local plate = GetVehicleNumberPlateText(targetVehicle)
    local netId = NetworkGetNetworkIdFromEntity(targetVehicle)
    local vhash = tostring(GetEntityModel(targetVehicle))

    PendingImpoundLot = {
        lotKey = lotKey,
        plate = plate and plate:gsub("%s+", "") or plate,
        netId = netId,
        vehicle_hash = vhash,
    }

    ToggleTablet(true)
    SendNUIMessage({
        type = "impoundSession",
        lotKey = lotKey,
        plate = plate,
        netId = netId,
        photos = TowPhotoRoll,
        minPhotos = (Config.ImpoundWorkflow and Config.ImpoundWorkflow.MinPhotos) or 0,
    })
end

function VTow.BeginImpoundFromZone(lotKey)
    local ped = PlayerPedId()
    local towTruck = GetVehiclePedIsIn(ped, false)
    if towTruck == 0 then return end

    if not IsAllowedTowTruck(towTruck) then
        VTow.Notify("UNAUTHORIZED VEHICLE: USE AN APPROVED TOWTRUCK", "error")
        return
    end

    local targetVehicle = GetVehicleToImpound(towTruck)
    if not targetVehicle then
        VTow.Notify("NO VEHICLE DETECTED IN LOAD ZONE", "error")
        return
    end

    openTabletImpoundSession(lotKey, targetVehicle)
end

exports("BeginImpoundFromZone", function(lotKey)
    VTow.BeginImpoundFromZone(lotKey)
end)

-- Impound interaction: open documentation tablet instead of a one-key impound.
CreateThread(function()
    while true do
        local sleep = 1500
        local ped = PlayerPedId()

        if IsPedInAnyVehicle(ped, false) then
            local pos = GetEntityCoords(ped)
            local towTruck = GetVehiclePedIsIn(ped, false)

            for name, zone in pairs(Config.ImpoundLocations or {}) do
                local dist = #(pos - zone.coords)

                if dist < 15.0 then
                    sleep = 0
                    DrawMarker(20, zone.coords.x, zone.coords.y, zone.coords.z + 0.5, 0, 0, 0, 180.0, 0, 0, 2.0, 2.0, 2.0, 212, 175, 55, 100, true, true, 2, false, nil, nil, false)

                    if dist < zone.radius then
                        local label = "Press ~INPUT_CONTEXT~ TO OPEN IMPOUND DOCUMENTATION"
                        VTow.ShowHelpNotification(label)

                        if IsControlJustReleased(0, 38) then
                            if VTow.IsTowDriver() then
                                VTow.BeginImpoundFromZone(name)
                            else
                                VTow.Notify("ACCESS DENIED", "error")
                            end
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)
