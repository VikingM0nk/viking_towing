local isTabletOpen = false

--- Toggles the Tow Operator Tablet
--- @param bool boolean True to open, false to close
function ToggleTablet(bool)
    if isTabletOpen == bool then return end
    isTabletOpen = bool

    SetNuiFocus(bool, bool)
    SendNUIMessage({
        type = "toggleTablet",
        status = bool
    })

    if bool then
        TriggerServerEvent("viking_towing:server:RequestSync")
    end
    
    -- Do NOT run standing "phone" scenarios while in a vehicle — it breaks ped/vehicle
    -- state with NUI focus and can make the world, traffic, and lights disappear.
    local ped = PlayerPedId()
    if bool then
        VTow.PlayTabletOpenSound()
        if not IsPedInAnyVehicle(ped, false) then
            TaskStartScenarioInPlace(ped, "WORLD_HUMAN_TOURIST_MOBILE", 0, true)
        end
    else
        StopAnimTask(ped, "amb@world_human_tourist_mobile@male@base", "base", 3.0)
        ClearPedTasks(ped)
    end
end

-- Callback: Close UI (Triggered by ESC/Close button in NUI)
RegisterNUICallback('closeTablet', function(_, cb)
    ToggleTablet(false)
    cb('ok')
end)

RegisterNUICallback('captureTabletPhoto', function(_, cb)
    CreateThread(function()
        VTow.StartCameraMode(function(url)
            TowPhotoRoll[#TowPhotoRoll + 1] = url
            SendNUIMessage({ type = "photoRoll", photos = TowPhotoRoll })
        end)
        cb("ok")
    end)
end)

RegisterNUICallback('submitImpoundJob', function(data, cb)
    local pending = PendingImpoundLot
    if not pending then
        VTow.Notify("NO ACTIVE IMPOUND SESSION", "error")
        return cb("error")
    end

    local notes = (data and data.notes) and tostring(data.notes):sub(1, 500) or ""

    TriggerServerEvent("viking_towing:server:CompleteJob", pending.netId, pending.plate, {
        lotKey = pending.lotKey,
        photos = TowPhotoRoll,
        notes = notes,
        vehicle_hash = pending.vehicle_hash,
    })

    TowPhotoRoll = {}
    PendingImpoundLot = nil
    ToggleTablet(false)
    cb("ok")
end)

RegisterNUICallback('clearPhotoRoll', function(_, cb)
    TowPhotoRoll = {}
    SendNUIMessage({ type = "photoRoll", photos = TowPhotoRoll })
    cb("ok")
end)

RegisterNUICallback('submitDocument', function(data, cb)
    if not (Config.Documents and Config.Documents.Enabled) then
        return cb("error")
    end
    TriggerServerEvent("viking_towing:server:SubmitDocument", data or {})
    cb("ok")
end)

-- Callback: Accept a specific accident call
RegisterNUICallback('acceptCall', function(data, cb)
    if not data.id then return cb('error') end
    TriggerServerEvent('viking_towing:server:ClaimCall', data.id)
    cb('ok')
end)

RegisterNUICallback('declineCall', function(data, cb)
    if not data or not data.id then return cb('error') end
    TriggerServerEvent('viking_towing:server:DeclineCall', data.id, data.reason)
    cb('ok')
end)

RegisterNUICallback('releaseCall', function(data, cb)
    if not data or not data.id then return cb('error') end
    TriggerServerEvent('viking_towing:server:ReleaseCall', data.id)
    cb('ok')
end)

-- Callback: Set GPS to a Bounty or Accident location
RegisterNUICallback('setGPS', function(data, cb)
    -- JS passes an object: { x: 1.0, y: 1.0 }
    if data.coords and data.coords.x and data.coords.y then
        SetNewWaypoint(data.coords.x, data.coords.y)
        VTow.Notify("COORDINATES UPLOADED TO HUD", "success")
        
        -- Flash the waypoint on the map for visual feedback
        local blip = GetFirstBlipInfoId(8) -- Waypoint blip ID
        if DoesBlipExist(blip) then
            SetBlipFlashes(blip, true)
            SetTimeout(3000, function() SetBlipFlashes(blip, false) end)
        end
    end
    cb('ok')
end)

-- Callback: Toggle Duty via the Bridge
RegisterNUICallback('toggleDuty', function(_, cb)
    TriggerServerEvent('viking_towing:server:ToggleDuty')
    cb('ok')
end)

-- Listen for Server Syncs to update the UI
RegisterNetEvent('viking_towing:client:UpdateTablet', function(data)
    -- We only send data if the tablet is actually open to save NUI bandwidth
    if isTabletOpen then
        SendNUIMessage({
            type = "updateTabletData",
            calls = data.calls,
            bounties = data.bounties,
            impoundLot = data.impoundLot,
            documentsEnabled = data.documentsEnabled,
            integrations = data.integrations,
            defaultPrintFee = data.defaultPrintFee,
            callManagement = data.callManagement,
            myServerId = GetPlayerServerId(PlayerId()),
        })
    end

    -- Ensure accident vehicles exist in-world for pickup
    if data and data.calls and VTow.IsTowDriver() then
        for id, call in pairs(data.calls) do
            if call and call.type == "npc_accident" and not call.netId then
                TriggerServerEvent("viking_towing:server:RequestAccidentSpawn", id)
            end
        end
    end
end)

-- Command/Keybind to open the tablet
RegisterCommand('towtablet', function()
    if VTow.IsTowDriver() then
        ToggleTablet(not isTabletOpen)
        return
    end

    VTow.Notify("ACCESS DENIED", "error")
end)