ActiveCalls = ActiveCalls or {}
ActiveBounties = ActiveBounties or {}

local lastPlayerTowRequest = {} -- [src] = os.time()
local lastPlateTowRequest = {}   -- [plate] = os.time()

local function CountAllCalls()
    local n = 0
    for _ in pairs(ActiveCalls) do n = n + 1 end
    return n
end

local function CountNpcAccidents()
    local n = 0
    for _, c in pairs(ActiveCalls) do
        if c.type == "npc_accident" then n = n + 1 end
    end
    return n
end

local function PlateHasOpenCall(cleanPlate)
    if not cleanPlate then return false end
    for _, c in pairs(ActiveCalls) do
        if c.plate and c.plate == cleanPlate then return true end
    end
    return false
end

--- Tablet sync flags for decline / release buttons (decline handlers live in this file).
function CallManagementAugmentSync(syncData)
    syncData = syncData or {}
    local cm = Config and Config.CallManagement or {}
    syncData.callManagement = {
        allowDecline = cm.AllowDecline ~= false,
        allowRelease = cm.AllowReleaseAssignment ~= false,
        requireReason = cm.DeclineRequiresReason == true,
    }
    return syncData
end

--- Updates the tablet for a specific player or everyone on duty
function UpdateTabletData(target)
    local jobName = (Config and Config.Job and Config.Job.Name) or 'tow'
    local onDutyPlayers = VTow.GetPlayersOnDuty(jobName)
    local syncData = { calls = ActiveCalls, bounties = ActiveBounties }
    if ImpoundAugmentSync then
        syncData = ImpoundAugmentSync(syncData)
    end
    if DocumentsAugmentSync then
        syncData = DocumentsAugmentSync(syncData)
    end
    syncData = CallManagementAugmentSync(syncData)
    
    if target == -1 then
        for _, playerId in ipairs(onDutyPlayers) do
            TriggerClientEvent('viking_towing:client:UpdateTablet', playerId, syncData)
        end
    else
        TriggerClientEvent('viking_towing:client:UpdateTablet', target, syncData)
    end
end

-- Function to finalize payments and cleanup active lists
function FinishJob(source, id, type, amount)
    VTow.AddMoney(source, 'bank', amount)
    VTow.NotifySuccess(source, "JOB COMPLETE: RECEIVED $" .. amount)
    
    if type == 'accident' or type == 'tow_call' then
        ActiveCalls[id] = nil
    elseif type == 'repo' then
        ActiveBounties[id] = nil
    end
    
    UpdateTabletData(-1) -- Global sync
end

-- Function to generate a random NPC accident (Called by sv_main.lua)
function GenerateNPCAccident()
    if CountAllCalls() >= (Config.MaxActiveCalls or 15) then return end
    if CountNpcAccidents() >= (Config.MaxActiveNPCAccidents or 5) then return end

    local location = Config.AccidentLocations[math.random(#Config.AccidentLocations)]
    local callId = "ACC-" .. math.random(1111, 9999)

    ActiveCalls[callId] = {
        id = callId,
        type = 'npc_accident',
        coords = location.coords,
        vehicle = location.model,
        street = location.street,
        description = "Collision reported near " .. location.street,
        status = 'available',
        assignedTo = nil,
        reward = math.random(Config.MinReward or 500, Config.MaxReward or 1500),
        netId = nil,
        plate = nil,
        spawning = false,
    }

    if VTowDriverAlert_Accident then
        VTowDriverAlert_Accident(ActiveCalls[callId])
    end
    UpdateTabletData(-1)
end

--- Player / 911 / external: real vehicle already in world (no NPC spawn)
function CreateTowCall(src, data, opts)
    opts = opts or {}
    if type(data) ~= "table" then return false, "invalid_data" end

    local coords = data.coords
    if coords and coords.x ~= nil and coords.y ~= nil then
        if type(coords) ~= "vector3" then
            coords = vector3(coords.x + 0.0, coords.y + 0.0, (coords.z or 0.0) + 0.0)
        end
    else
        return false, "no_coords"
    end

    local netId = tonumber(data.netId)
    local plate = data.plate
    if type(plate) == "string" then plate = plate:gsub("%s+", "") end

    if not netId or netId == 0 then return false, "no_netid" end
    if not plate or plate == "" then return false, "no_plate" end

    if PlateHasOpenCall(plate) then return false, "duplicate" end
    if CountAllCalls() >= (Config.MaxActiveCalls or 15) then return false, "max_calls" end

    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false, "no_entity" end

    if not opts.skipCooldown and src then
        local now = os.time()
        local pc = (Config.TowManual and Config.TowManual.CooldownSeconds) or 120
        local ec = (Config.TowEngine and Config.TowEngine.CooldownSeconds) or 180
        local cooldown = math.max(pc, ec)
        if lastPlayerTowRequest[src] and (now - lastPlayerTowRequest[src]) < cooldown then
            return false, "player_cooldown"
        end
        if lastPlateTowRequest[plate] and (now - lastPlateTowRequest[plate]) < cooldown then
            return false, "vehicle_cooldown"
        end
    end

    local callId = "TOW-" .. math.random(10000, 99999)
    local street = data.street or "Unknown"
    local srcType = data.sourceType or "manual"
    local desc = data.description
    if not desc or desc == "" then
        if srcType == "engine" then
            desc = ("Disabled vehicle reported (%s)"):format(street)
        elseif srcType == "911" or srcType == "dispatch" then
            desc = ("Dispatch tow request: %s"):format(street)
        else
            desc = ("Tow requested (%s)"):format(street)
        end
    end

    local pr = Config.TowPlayerRewards or {}
    local reward = tonumber(data.reward) or math.random(tonumber(pr.Min) or 600, tonumber(pr.Max) or 1400)

    ActiveCalls[callId] = {
        id = callId,
        type = "tow_call",
        sourceType = srcType,
        coords = coords,
        vehicle = data.vehicle,
        street = street,
        description = desc,
        status = "available",
        assignedTo = nil,
        reward = reward,
        netId = netId,
        plate = plate,
        spawning = false,
    }

    if src then
        lastPlayerTowRequest[src] = os.time()
    end
    lastPlateTowRequest[plate] = os.time()

    local di = Config.DispatchIntegration
    if not opts.skipDispatch and di and di.AlertPolice ~= false then
        local template = di.PoliceMessage or "Tow assist requested: %s"
        local short = street .. " — " .. plate
        VTow.SendPoliceTowAlert(coords, template:format(short))
    end

    if VTowDriverAlert_TowCall then
        VTowDriverAlert_TowCall(ActiveCalls[callId])
    end
    UpdateTabletData(-1)
    return true, callId
end

exports("CreateTowCall", function(src, data, opts)
    return CreateTowCall(src, data, opts)
end)

-- Function to refresh Repos (Called by sv_main.lua)
function RefreshRepoList()
    local repoPlates = VTow.GetRepoVehicles()
    local newPlates = {}
    if VTowDriverAlert_CollectNewRepoPlates then
        newPlates = VTowDriverAlert_CollectNewRepoPlates(repoPlates) or {}
    end

    ActiveBounties = {}
    if repoPlates then
        for _, data in pairs(repoPlates) do
            local cleanPlate = data.plate and tostring(data.plate):gsub("%s+", "") or nil
            if cleanPlate and cleanPlate ~= "" then
                ActiveBounties[cleanPlate] = {
                    plate = cleanPlate,
                    model = data.model or "Unknown",
                    owner = data.owner_name or "Anonymous",
                    last_seen = data.last_coords or nil,
                    payout = data.repo_fee or 2500,
                    status = 'wanted'
                }
            end
        end
    end

    if VTowDriverAlert_NewRepos then
        VTowDriverAlert_NewRepos(newPlates)
    end
    UpdateTabletData(-1)
end

local lastSighting = {}

RegisterNetEvent("viking_towing:server:ReportRepoSighting", function(plate, coords)
    local src = source
    if type(plate) ~= "string" or type(coords) ~= "table" then return end
    local cleanPlate = plate:gsub("%s+", "")
    if not ActiveBounties[cleanPlate] then return end
    if not coords.x or not coords.y or not coords.z then return end

    -- throttle per-plate to avoid spam
    local now = os.time()
    if lastSighting[cleanPlate] and (now - lastSighting[cleanPlate]) < 20 then
        return
    end
    lastSighting[cleanPlate] = now

    ActiveBounties[cleanPlate].last_seen = { x = coords.x, y = coords.y, z = coords.z }
    VTow.SetVehicleLastCoords(cleanPlate, coords)

    UpdateTabletData(-1)
end)

-- Main Impound Action Handler (Triggered by client; evidence = photos / lot metadata)
RegisterNetEvent('viking_towing:server:CompleteJob', function(netId, plate, evidence)
    local src = source
    if not VTow.ServerIsTowDriver(src) then return end

    evidence = evidence or {}
    if not ImpoundValidateEvidence(evidence) then
        ImpoundNotifyEvidenceFail(src)
        return
    end

    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(vehicle) then return end

    local cleanPlate = tostring(plate or ""):gsub("%s+", "")
    local lotKey = evidence.lotKey or "unknown"
    local notes = evidence.notes and tostring(evidence.notes):sub(1, 500) or ""
    local photosJson = ImpoundBuildPhotosJson(evidence)
    local towOid = VTow.GetPlayerOwnerId(src)
    local vhash = evidence.vehicle_hash and tostring(evidence.vehicle_hash) or nil

    -- 1. Active tow calls (NPC spawn + real player/dispatch vehicles)
    for id, call in pairs(ActiveCalls) do
        if call.assignedTo == src then
            if call.type == "npc_accident" and not call.netId then
                VTow.NotifyError(src, "ACCIDENT VEHICLE NOT READY")
                return
            end
            if call.plate and cleanPlate ~= call.plate then
                VTow.NotifyError(src, "WRONG VEHICLE FOR THIS CALLOUT")
                return
            end
            if call.netId and tonumber(netId) ~= tonumber(call.netId) then
                VTow.NotifyError(src, "WRONG VEHICLE FOR THIS CALLOUT")
                return
            end

            local cat = (call.type == "tow_call") and "tow_call" or "accident"
            ImpoundLogEntry({
                plate = cleanPlate,
                vehicle_hash = vhash,
                lot_key = lotKey,
                reason = (Config.ImpoundWorkflow and Config.ImpoundWorkflow.DefaultReason) or (call.description or "tow"),
                category = cat,
                source_id = id,
                tow_operator = towOid,
                fee_amount = call.reward,
                photos_json = photosJson,
                notes = notes,
            })

            local finishType = (call.type == "tow_call") and "tow_call" or "accident"
            FinishJob(src, id, finishType, call.reward)
            DeleteEntity(vehicle)
            return
        end
    end

    -- 2. Check Repo Bounties
    if ActiveBounties[cleanPlate] then
        local reward = ActiveBounties[cleanPlate].payout
        local success = VTow.SetVehicleImpounded(cleanPlate, true)
        if success then
            ImpoundLogEntry({
                plate = cleanPlate,
                vehicle_hash = vhash,
                lot_key = lotKey,
                reason = "Repossession",
                category = "repo",
                source_id = cleanPlate,
                tow_operator = towOid,
                fee_amount = reward,
                photos_json = photosJson,
                notes = notes,
            })
            FinishJob(src, cleanPlate, 'repo', reward)
            DeleteEntity(vehicle)
        else
            VTow.NotifyError(src, "DATABASE UPDATE FAILED (REPO)")
        end
        return
    end

    -- 3. Default/Standard Impound
    local defaultReward = Config.DefaultImpoundFee or 250
    ImpoundLogEntry({
        plate = cleanPlate,
        vehicle_hash = vhash,
        lot_key = lotKey,
        reason = (Config.ImpoundWorkflow and Config.ImpoundWorkflow.DefaultReason) or "standard",
        category = "standard",
        source_id = nil,
        tow_operator = towOid,
        fee_amount = defaultReward,
        photos_json = photosJson,
        notes = notes,
    })
    FinishJob(src, nil, 'standard', defaultReward)
    DeleteEntity(vehicle)
end)

-- Accident spawn handshake:
-- Server authorizes ONE client to spawn the vehicle and report back netId/plate.
RegisterNetEvent("viking_towing:server:RequestAccidentSpawn", function(callId)
    local src = source
    if not callId or not ActiveCalls[callId] then return end

    local call = ActiveCalls[callId]
    if call.type ~= "npc_accident" then return end
    if call.netId then
        TriggerClientEvent("viking_towing:client:AccidentVehicleInfo", src, callId, call.netId, call.plate)
        return
    end

    if call.spawning then return end
    call.spawning = true
    ActiveCalls[callId] = call

    TriggerClientEvent("viking_towing:client:SpawnAccidentVehicle", src, {
        id = call.id,
        coords = call.coords,
        vehicle = call.vehicle,
    })

    -- If client fails to spawn, reset so another driver can retry
    SetTimeout(45000, function()
        local c = ActiveCalls[callId]
        if c and c.spawning and not c.netId then
            c.spawning = false
            ActiveCalls[callId] = c
        end
    end)
end)

RegisterNetEvent("viking_towing:server:AccidentSpawnFailed", function(callId)
    if not callId or not ActiveCalls[callId] then return end
    local call = ActiveCalls[callId]
    if call.netId then return end
    call.spawning = false
    ActiveCalls[callId] = call
end)

RegisterNetEvent("viking_towing:server:AccidentSpawned", function(callId, netId, plate)
    local src = source
    if not callId or not ActiveCalls[callId] then return end

    local call = ActiveCalls[callId]
    if call.netId then return end -- already set

    call.netId = netId
    call.plate = (plate and tostring(plate):gsub("%s+", "")) or nil
    call.spawning = false
    ActiveCalls[callId] = call

    UpdateTabletData(-1)
end)

-- Claim an accident call (tablet)
RegisterNetEvent('viking_towing:server:ClaimCall', function(callId)
    local src = source
    if not VTow.ServerIsTowDriver(src) then
        return VTow.NotifyError(src, "TOW JOB REQUIRED")
    end
    if not callId or not ActiveCalls[callId] then
        return VTow.NotifyError(src, "CALL NOT FOUND")
    end

    local call = ActiveCalls[callId]
    if call.status == "assigned" and call.assignedTo and call.assignedTo ~= src then
        return VTow.NotifyError(src, "CALL ALREADY ASSIGNED")
    end

    call.status = "assigned"
    call.assignedTo = src
    ActiveCalls[callId] = call

    VTow.NotifySuccess(src, "CALL ACCEPTED: " .. callId)
    UpdateTabletData(-1)
end)

local function cleanupNpcAccidentVehicle(call)
    if not call or not call.netId or call.type ~= "npc_accident" then return end
    local veh = NetworkGetEntityFromNetworkId(call.netId)
    if veh and veh ~= 0 and DoesEntityExist(veh) then
        DeleteEntity(veh)
    end
end

function DeclineActiveCall(src, callId, reason)
    if not callId or not ActiveCalls[callId] then
        return false, "not_found"
    end

    local call = ActiveCalls[callId]
    local cm = Config and Config.CallManagement or {}
    if cm.AllowDecline == false then
        return false, "disabled"
    end

    if not VTow.ServerIsTowDriver(src) then
        return false, "not_tow"
    end

    if call.assignedTo and call.assignedTo ~= src and not VTow.IsAdmin(src) then
        return false, "not_assigned"
    end

    if cm.DeclineRequiresReason == true then
        reason = reason and tostring(reason):gsub("^%s+", ""):gsub("%s+$", "") or ""
        if reason == "" then
            return false, "reason_required"
        end
    end

    cleanupNpcAccidentVehicle(call)
    ActiveCalls[callId] = nil
    UpdateTabletData(-1)
    VTow.NotifySuccess(src, "CALLOUT CLEARED: " .. tostring(callId))
    return true
end

function ReleaseActiveCall(src, callId)
    if not callId or not ActiveCalls[callId] then
        return false, "not_found"
    end

    local call = ActiveCalls[callId]
    local cm = Config and Config.CallManagement or {}
    if cm.AllowReleaseAssignment == false then
        return false, "disabled"
    end

    if not VTow.ServerIsTowDriver(src) then
        return false, "not_tow"
    end

    if call.assignedTo ~= src and not VTow.IsAdmin(src) then
        return false, "not_assigned"
    end

    call.status = "available"
    call.assignedTo = nil
    ActiveCalls[callId] = call
    UpdateTabletData(-1)
    VTow.NotifySuccess(src, "CALLOUT RETURNED TO DISPATCH: " .. tostring(callId))
    return true
end

RegisterNetEvent("viking_towing:server:DeclineCall", function(callId, reason)
    local src = source
    local ok, err = DeclineActiveCall(src, callId, reason)
    if ok then return end
    if err == "reason_required" then
        VTow.NotifyError(src, "DECLINE REQUIRES A REASON")
    elseif err == "not_assigned" then
        VTow.NotifyError(src, "YOU CANNOT CLEAR ANOTHER OPERATOR'S CALLOUT")
    elseif err == "disabled" then
        VTow.NotifyError(src, "DECLINE IS DISABLED")
    elseif err == "not_found" then
        VTow.NotifyError(src, "CALLOUT NOT FOUND")
    elseif err == "not_tow" then
        VTow.NotifyError(src, "TOW JOB REQUIRED")
    else
        VTow.NotifyError(src, "UNABLE TO CLEAR CALLOUT")
    end
end)

RegisterNetEvent("viking_towing:server:ReleaseCall", function(callId)
    local src = source
    local ok, err = ReleaseActiveCall(src, callId)
    if ok then return end
    if err == "not_assigned" then
        VTow.NotifyError(src, "NOT YOUR CALLOUT")
    elseif err == "disabled" then
        VTow.NotifyError(src, "RELEASE IS DISABLED")
    elseif err == "not_found" then
        VTow.NotifyError(src, "CALLOUT NOT FOUND")
    elseif err == "not_tow" then
        VTow.NotifyError(src, "TOW JOB REQUIRED")
    else
        VTow.NotifyError(src, "UNABLE TO RELEASE CALLOUT")
    end
end)

exports("DeclineCall", function(src, callId, reason)
    return DeclineActiveCall(src, callId, reason)
end)

exports("ReleaseCall", function(src, callId)
    return ReleaseActiveCall(src, callId)
end)

-- Optional duty toggle hook (resource stays standalone)
RegisterNetEvent('viking_towing:server:ToggleDuty', function()
    local src = source
    VTow.NotifySuccess(src, "DUTY TOGGLE IS NOT CONFIGURED FOR THIS FRAMEWORK.")
end)

-- Client: engine failure / manual tow / phone export
RegisterNetEvent("viking_towing:server:PlayerTowRequest", function(payload)
    local src = source
    if type(payload) ~= "table" then return end

    local c = payload.coords
    if not c or c.x == nil then return end
    local coords = vector3(c.x + 0.0, c.y + 0.0, (c.z or 0.0) + 0.0)

    local ok, reason = CreateTowCall(src, {
        netId = payload.netId,
        plate = payload.plate,
        coords = coords,
        street = payload.street or "Unknown",
        sourceType = payload.sourceType or "manual",
        description = payload.description,
        vehicle = payload.vehicle,
    }, {})

    if ok then
        VTow.NotifySuccess(src, "Tow request sent to dispatch and tablet.")
    else
        if reason == "duplicate" then
            VTow.NotifyError(src, "A tow call is already open for this vehicle.")
        elseif reason == "max_calls" then
            VTow.NotifyError(src, "Too many active tow calls.")
        elseif reason == "player_cooldown" or reason == "vehicle_cooldown" then
            VTow.NotifyError(src, "Wait before requesting another tow.")
        elseif reason == "no_entity" then
            VTow.NotifyError(src, "Vehicle not found.")
        else
            VTow.NotifyError(src, "Unable to create tow call.")
        end
    end
end)

--[[
  Server-only hook for 911 / phone / dispatch resources (call from SERVER):
    TriggerEvent("viking_towing:server:DispatchTowFromServer", playerSrc, {
      coords = vector3(...),
      netId = ...,
      plate = "...",
      street = "...",
      sourceType = "911",
      description = "optional",
      reward = optional,
    }, { skipCooldown = true, skipDispatch = false })
]]
AddEventHandler("viking_towing:server:DispatchTowFromServer", function(src, data, opts)
    if type(src) ~= "number" or type(data) ~= "table" then return end
    local ok, reason = CreateTowCall(src, data, opts or { skipCooldown = true })
    if not ok and src then
        VTow.NotifyError(src, "Dispatch tow call failed: " .. tostring(reason))
    end
end)