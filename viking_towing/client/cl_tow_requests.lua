-- Engine failure tow requests + /command + export for phone UIs

local function GetStreetLabel(coords)
    local s1, s2 = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    local a = GetStreetNameFromHashKey(s1)
    local b = GetStreetNameFromHashKey(s2)
    if b and b ~= "" and b ~= a then
        return a .. " / " .. b
    end
    return a or "Unknown"
end

local function GetTargetVehicleForRequest()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 then
        local p = GetEntityCoords(ped)
        veh = GetClosestVehicle(p.x, p.y, p.z, 10.0, 0, 70)
    end
    if veh == 0 or not DoesEntityExist(veh) then
        return nil
    end
    return veh
end

local function SendTowRequest(sourceType)
    local veh = GetTargetVehicleForRequest()
    if not veh then
        VTow.Notify("NO VEHICLE NEARBY", "error")
        return
    end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    local plate = GetVehicleNumberPlateText(veh)
    local coords = GetEntityCoords(veh)
    local street = GetStreetLabel(coords)

    TriggerServerEvent("viking_towing:server:PlayerTowRequest", {
        netId = netId,
        plate = plate,
        coords = { x = coords.x, y = coords.y, z = coords.z },
        street = street,
        sourceType = sourceType or "manual",
        vehicle = GetEntityModel(veh),
    })
end

-- Engine health monitor (driver only)
CreateThread(function()
    local warned = {}
    while true do
        Wait(2000)

        if not (Config.TowEngine and Config.TowEngine.Enabled) then
            goto continue
        end

        local ped = PlayerPedId()
        if not IsPedInAnyVehicle(ped, false) then
            goto continue
        end

        local veh = GetVehiclePedIsIn(ped, false)
        if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then
            goto continue
        end

        local threshold = (Config.TowEngine and Config.TowEngine.EngineHealthThreshold) or 350
        local health = GetVehicleEngineHealth(veh)
        local netId = NetworkGetNetworkIdFromEntity(veh)
        local key = tostring(netId)

        if health >= threshold then
            warned[key] = nil
            goto continue
        end

        if warned[key] then
            goto continue
        end

        warned[key] = true

        local plate = GetVehicleNumberPlateText(veh)
        local coords = GetEntityCoords(veh)
        local street = GetStreetLabel(coords)

        TriggerServerEvent("viking_towing:server:PlayerTowRequest", {
            netId = netId,
            plate = plate,
            coords = { x = coords.x, y = coords.y, z = coords.z },
            street = street,
            sourceType = "engine",
            vehicle = GetEntityModel(veh),
        })

        ::continue::
    end
end)

local cmd = (Config.TowManual and Config.TowManual.Command) or "requesttow"
RegisterCommand(cmd, function()
    SendTowRequest("manual")
end, false)

exports("RequestTowFromPhone", function()
    SendTowRequest("manual")
end)
