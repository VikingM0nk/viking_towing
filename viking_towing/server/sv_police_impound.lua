--[[ Police impound when no tow personnel are on duty. ]]

local function policeCfg()
    return Config and Config.PoliceImpound or {}
end

local function towBlocksPolice()
    local pi = policeCfg()
    if pi.BlockWhenTowOnDuty == false then return false end
    if pi.RequireNoTowOnDuty == false then return false end
    return VTow.CountTowOnDuty() > 0
end

local function clearCallsForPlate(cleanPlate)
    if not cleanPlate or cleanPlate == "" or not ActiveCalls then return end
    for id, call in pairs(ActiveCalls) do
        if call.plate and call.plate == cleanPlate then
            ActiveCalls[id] = nil
        end
    end
end

function ProcessPoliceImpound(src, payload)
    local pi = policeCfg()
    if not pi.Enabled then
        return false, "disabled"
    end

    if not VTow.ServerIsPolice(src) then
        return false, "not_police"
    end

    if towBlocksPolice() then
        return false, "tow_on_duty"
    end

    if type(payload) ~= "table" then
        return false, "invalid"
    end

    local netId = tonumber(payload.netId)
    local plate = payload.plate and tostring(payload.plate):gsub("%s+", "") or ""
    if not netId or netId == 0 or plate == "" then
        return false, "no_vehicle"
    end

    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then
        return false, "no_entity"
    end

    local lotKey = payload.lotKey or pi.DefaultLotKey or "City_Impound"
    local reason = payload.reason or pi.DefaultReason or "Police impound"
    local notes = payload.notes and tostring(payload.notes):sub(1, 500) or ""
    local vhash = payload.vehicle_hash and tostring(payload.vehicle_hash) or nil
    local officerId = VTow.GetPlayerOwnerId(src) or ("src:" .. tostring(src))

    local dbUpdated = VTow.SetVehicleImpounded(plate, true)
    if not dbUpdated and Config.Database and Config.Database.Enabled then
        -- Vehicle may not be in player_vehicles; still remove from world and log.
    end

    if ImpoundLogEntry then
        ImpoundLogEntry({
            plate = plate,
            vehicle_hash = vhash,
            lot_key = lotKey,
            reason = reason,
            category = "police",
            source_id = officerId,
            tow_operator = officerId,
            fee_amount = 0,
            photos_json = "[]",
            notes = notes,
        })
    end

    clearCallsForPlate(plate)

    if DeleteEntity then
        DeleteEntity(vehicle)
    end

    if UpdateTabletData then
        UpdateTabletData(-1)
    end

    return true
end

RegisterNetEvent("viking_towing:server:PoliceImpound", function(payload)
    local src = source
    local ok, err = ProcessPoliceImpound(src, payload)
    if ok then
        VTow.NotifySuccess(src, "VEHICLE IMPOUNDED — TOW NOTIFIED VIA LOT LOG")
        return
    end

    if err == "tow_on_duty" then
        VTow.NotifyError(src, "TOW PERSONNEL ON DUTY — USE TOW DISPATCH")
    elseif err == "not_police" then
        VTow.NotifyError(src, "NOT AUTHORIZED")
    elseif err == "no_vehicle" or err == "no_entity" then
        VTow.NotifyError(src, "NO VALID VEHICLE")
    elseif err == "disabled" then
        VTow.NotifyError(src, "POLICE IMPOUND DISABLED")
    else
        VTow.NotifyError(src, "IMPOUND FAILED")
    end
end)

exports("PoliceImpoundVehicle", function(src, payload)
    return ProcessPoliceImpound(src, payload)
end)
