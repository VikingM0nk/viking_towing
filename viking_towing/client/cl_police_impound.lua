-- Police command: impound nearest vehicle when no tow operators are on duty.

local function getTargetVehicle()
    local ped = PlayerPedId()
    local p = GetEntityCoords(ped)
    local maxDist = (Config.PoliceImpound and Config.PoliceImpound.MaxDistance) or 8.0

    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and DoesEntityExist(veh) then
        return veh
    end

    veh = GetClosestVehicle(p.x, p.y, p.z, maxDist + 0.0, 0, 70)
    if veh and veh ~= 0 and DoesEntityExist(veh) then
        local vCoords = GetEntityCoords(veh)
        if #(p - vCoords) <= maxDist then
            return veh
        end
    end

    return nil
end

local function runPoliceImpound(reasonText)
    if not (Config.PoliceImpound and Config.PoliceImpound.Enabled) then
        VTow.Notify("POLICE IMPOUND IS DISABLED", "error")
        return
    end

    if not VTow.IsPolice() then
        VTow.Notify("NOT AUTHORIZED", "error")
        return
    end

    local veh = getTargetVehicle()
    if not veh then
        VTow.Notify("NO VEHICLE IN RANGE", "error")
        return
    end

    local plate = GetVehicleNumberPlateText(veh)
    local netId = NetworkGetNetworkIdFromEntity(veh)
    local pi = Config.PoliceImpound

    TriggerServerEvent("viking_towing:server:PoliceImpound", {
        netId = netId,
        plate = plate,
        vehicle_hash = tostring(GetEntityModel(veh)),
        lotKey = pi.DefaultLotKey or "City_Impound",
        reason = pi.DefaultReason,
        notes = reasonText or "",
    })
end

CreateThread(function()
    local pi = Config.PoliceImpound
    if not pi or not pi.Enabled then return end

    local cmd = pi.Command or "policeimpound"
    RegisterCommand(cmd, function(_, args)
        local reason = table.concat(args or {}, " ")
        runPoliceImpound(reason)
    end, false)

    TriggerEvent("chat:addSuggestion", "/" .. cmd, "Impound nearest vehicle (when no tow on duty)", {
        { name = "notes", help = "Optional case notes" },
    })
end)

exports("PoliceImpoundNearest", function(notes)
    runPoliceImpound(notes)
end)
