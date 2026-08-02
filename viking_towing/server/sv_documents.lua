--[[ Tablet documents → printed inventory item + optional billing + DB log. ]]

function DocumentsAugmentSync(syncData)
    syncData = syncData or {}
    local doc = Config and Config.Documents
    if not doc or not doc.Enabled then
        syncData.documentsEnabled = false
        return syncData
    end

    syncData.documentsEnabled = true
    syncData.integrations = {
        inventory = VTowInv.DetectSystem(),
        billing = VTowBill.DetectSystem(),
        dealership = VTowDealer.FooterNote(),
    }
    syncData.defaultPrintFee = tonumber(doc.DefaultPrintFee) or 0
    return syncData
end

local function clampBill(n)
    local doc = Config.Documents or {}
    local maxB = tonumber(doc.MaxBillAmount) or 250000
    local minB = tonumber(doc.MinBillAmount) or 0
    n = tonumber(n) or 0
    if n < minB then n = minB end
    if n > maxB then n = maxB end
    return math.floor(n)
end

local function formatReport(payload, dealerLine, vehicleLine, billingLine)
    local lines = {
        "──────── VI TOW CASE DOCUMENT ────────",
        ("TYPE: %s"):format(payload.reportType or "impound"),
        ("TITLE: %s"):format(payload.title or "Report"),
        ("PLATE: %s"):format(payload.plate and payload.plate:upper() or "N/A"),
        vehicleLine or "",
        ("ISSUED (UTC): %s"):format(os.date("!%Y-%m-%d %H:%M:%S")),
        ("OFFICER: %s"):format(payload.officerId or "unknown"),
        "",
        payload.body or "",
        "",
        dealerLine or "",
        "",
        billingLine or "",
        "────────────────────────────────────────",
    }
    return table.concat(lines, "\n")
end

RegisterNetEvent("viking_towing:server:SubmitDocument", function(payload)
    local src = source
    if not (Config.Documents and Config.Documents.Enabled) then return end
    if not VTow.ServerIsTowDriver(src) then
        VTow.NotifyError(src, "ACCESS DENIED")
        return
    end

    if type(payload) ~= "table" then return end

    local reportType = tostring(payload.reportType or "impound"):sub(1, 24)
    local plate = payload.plate and tostring(payload.plate):gsub("%s+", "") or ""
    local title = payload.title and tostring(payload.title):sub(1, 128) or "Tow report"
    local body = payload.body and tostring(payload.body):sub(1, 12000) or ""
    local billAmount = clampBill(payload.billAmount)
    local billOwner = payload.billOwner == true

    local officerId = VTow.GetPlayerOwnerId(src) or ("src:" .. tostring(src))

    local vrow = nil
    if plate ~= "" then
        vrow = VTow.FetchVehicleRow(plate)
    end

    local vehicleLine = ""
    if vrow and vrow.model then
        vehicleLine = ("VEHICLE RECORD: hash/model key %s"):format(tostring(vrow.model))
    end

    local dealerLine = VTowDealer.FooterNote()

    local billingLine = "BILLING: none"
    local billingMethod = "none"
    local billedId = nil

    if billAmount > 0 and plate ~= "" then
        local ownerOid = VTow.GetRegisteredOwnerForPlate(plate)
        if billOwner and ownerOid then
            local targetSrc = VTow.GetSourceByOwnerId(ownerOid)
            local okB, method = VTowBill.ChargeOwner(targetSrc, billAmount, title, src, ownerOid)
            billedId = ownerOid
            if okB then
                billingMethod = method or "builtin"
                billingLine = ("BILLING: charged owner $%s via %s"):format(billAmount, billingMethod)
                if targetSrc then
                    VTow.NotifySuccess(targetSrc, ("Charge posted: $%s — %s"):format(billAmount, title))
                end
            elseif method == "offline" then
                billingMethod = method
                billingLine = ("BILLING: owner offline — $%s not debited (use invoice or revisit)"):format(billAmount)
                VTow.NotifyError(src, "OWNER OFFLINE — BILL NOT COLLECTED")
            else
                billingMethod = method or "failed"
                billingLine = ("BILLING: failed ($%s)"):format(billAmount)
                VTow.NotifyError(src, "BILLING FAILED — FUNDS OR EXTERNAL SCRIPT")
            end
        elseif billOwner then
            billingLine = "BILLING: no registered owner for plate"
            VTow.NotifyError(src, "NO DATABASE OWNER FOR THAT PLATE")
        else
            billingLine = ("BILLING: $%s recorded — not charged (bill owner unchecked)"):format(billAmount)
        end
    elseif billAmount > 0 then
        billingLine = ("BILLING: $%s indicated but no plate"):format(billAmount)
    end

    local fullText = formatReport({
        reportType = reportType,
        title = title,
        plate = plate,
        body = body,
        officerId = officerId,
    }, dealerLine, vehicleLine, billingLine)

    local itemName = Config.Documents.ItemName or "tow_impound_document"
    local meta = {
        description = fullText:sub(1, 4500),
        report = fullText,
        title = title,
        reportType = reportType,
        plate = plate,
        officer = officerId,
        bill_amount = billAmount,
        dealership = dealerLine,
        inventory_stack = VTowInv.DetectSystem(),
        billing_stack = VTowBill.DetectSystem(),
    }

    local given = VTowInv.GiveItem(src, itemName, meta)
    if not given then
        VTow.NotifyError(src, "INVENTORY HANDOFF FAILED — DEFINE ITEM: " .. itemName)
    else
        VTow.NotifySuccess(src, "DOCUMENT PRINTED TO INVENTORY")
    end

    if GetResourceState("oxmysql") == "started" then
        pcall(function()
            MySQL.insert.await(
                [[INSERT INTO viking_towing_reports
                    (author_identifier, report_type, plate, title, body, bill_amount, billed_owner_identifier, billing_method, inventory_method, dealership_note)
                  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]],
                {
                    officerId,
                    reportType,
                    plate ~= "" and plate or nil,
                    title,
                    body,
                    billAmount,
                    billedId,
                    billingMethod,
                    VTowInv.DetectSystem(),
                    dealerLine,
                }
            )
        end)
    end
end)
