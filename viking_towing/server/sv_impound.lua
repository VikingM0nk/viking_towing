--[[
  Impound lot ledger, evidence checks, owner release.
  Camera targets: Config.Camera (Discord webhook / FiveManage API — shared/camera_config.lua).
]]

local function dbReady()
    return GetResourceState("oxmysql") == "started"
end

function ImpoundGetLotSnapshot(limit)
    if not dbReady() then return {} end
    limit = tonumber(limit) or 40
    local rows = MySQL.query.await(
        [[SELECT id, plate, vehicle_hash, lot_key, reason, category, source_id, tow_operator,
                 fee_amount, photos_json, notes, status, created_at, released_at
            FROM viking_impound_lot
            ORDER BY id DESC
            LIMIT ?]],
        { limit }
    )
    return rows or {}
end

local function insertLotRow(data)
    if not dbReady() then return nil end
    local photosJson = data.photos_json or "[]"
    local id = MySQL.insert.await(
        [[INSERT INTO viking_impound_lot
            (plate, vehicle_hash, lot_key, reason, category, source_id, tow_operator, fee_amount, photos_json, notes, status)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'in_lot')]],
        {
            data.plate,
            data.vehicle_hash,
            data.lot_key,
            data.reason or "standard",
            data.category or "impound",
            data.source_id,
            data.tow_operator,
            tonumber(data.fee_amount) or 0,
            photosJson,
            data.notes,
        }
    )
    return id
end

local function lotHasOpenPlate(plate)
    if not dbReady() or not plate then return false end
    local clean = tostring(plate):gsub("%s+", "")
    local row = MySQL.single.await(
        [[SELECT id FROM viking_impound_lot WHERE plate = ? AND status = 'in_lot' LIMIT 1]],
        { clean }
    )
    return row ~= nil
end

function ImpoundAugmentSync(syncData)
    syncData = syncData or {}
    syncData.impoundLot = ImpoundGetLotSnapshot(35)
    return syncData
end

--- @return boolean ok
function ImpoundValidateEvidence(evidence)
    evidence = evidence or {}
    local wf = Config.ImpoundWorkflow
    if not wf or not wf.Enabled then return true end

    local minP = tonumber(wf.MinPhotos) or 0
    if minP <= 0 then return true end

    local photos = evidence.photos
    if type(photos) ~= "table" then photos = {} end

    local hasUploadTarget = VTowCameraEvidenceReady()
    local allowDev = Config.Camera and Config.Camera.AllowWithoutWebhook

    if #photos >= minP then return true end
    if allowDev and not hasUploadTarget then return true end

    return false
end

function ImpoundNotifyEvidenceFail(src)
    local wf = Config.ImpoundWorkflow
    local minP = (wf and tonumber(wf.MinPhotos)) or 0
    VTow.NotifyError(src, ("EVIDENCE REQUIRED: %s PHOTO(S) ON TABLET"):format(minP))
end

function ImpoundBuildPhotosJson(evidence)
    evidence = evidence or {}
    local photos = evidence.photos
    if type(photos) ~= "table" then photos = {} end
    return json.encode(photos)
end

function ImpoundLogEntry(opts)
    if not opts or not opts.plate then return end
    local clean = tostring(opts.plate):gsub("%s+", "")
    insertLotRow({
        plate = clean,
        vehicle_hash = opts.vehicle_hash,
        lot_key = opts.lot_key or "unknown",
        reason = opts.reason or ((Config.ImpoundWorkflow and Config.ImpoundWorkflow.DefaultReason) or "standard"),
        category = opts.category or "impound",
        source_id = opts.source_id,
        tow_operator = opts.tow_operator,
        fee_amount = opts.fee_amount or 0,
        photos_json = opts.photos_json or "[]",
        notes = opts.notes,
    })
end

RegisterNetEvent("viking_towing:server:ReleaseImpoundVehicle", function(plate)
    local src = source
    if not (Config.ImpoundRelease and Config.ImpoundRelease.Enabled) then return end
    if not plate or type(plate) ~= "string" then return end

    local clean = plate:gsub("%s+", "")
    if not VTow.PlayerOwnsPlate(src, clean) then
        VTow.NotifyError(src, "YOU DO NOT OWN THIS VEHICLE")
        return
    end

    if not lotHasOpenPlate(clean) then
        VTow.NotifyError(src, "NOT HELD IN THIS IMPOUND LOT")
        return
    end

    local fee = tonumber(Config.ImpoundRelease.ReleaseFee) or 500
    if fee > 0 then
        local ok = VTow.RemoveMoney(src, "bank", fee)
        if not ok then
            VTow.NotifyError(src, "INSUFFICIENT BANK FUNDS")
            return
        end
    end

    MySQL.update.await(
        [[UPDATE viking_impound_lot SET status = 'released', released_at = CURRENT_TIMESTAMP WHERE plate = ? AND status = 'in_lot']],
        { clean }
    )

    VTow.SetVehicleImpounded(clean, false)
    VTow.NotifySuccess(src, "VEHICLE RELEASED — $" .. tostring(fee) .. " PAID")
end)

exports("GetImpoundLotRecords", function(limit)
    return ImpoundGetLotSnapshot(limit or 50)
end)

exports("LogImpoundRow", function(data)
    return insertLotRow(data or {})
end)
