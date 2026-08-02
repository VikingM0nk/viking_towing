--[[ Built-in bank charge + optional external billing resources (auto-detected). ]]

VTowBill = VTowBill or {}

local function account()
    return (Config.Documents and Config.Documents.ChargeAccount) or "bank"
end

function VTowBill.DetectSystem()
    local doc = Config and Config.Documents
    local mode = (doc and doc.BillingSystem) or "auto"
    if mode ~= "auto" then return mode end

    local candidates = {
        "okokBilling",
        "OkokBilling",
        "vivum-billing",
        "qs-billing",
        "codem-billing",
        "billing_ui",
        "pyh-billing",
        "fd_banking",
    }

    for _, name in ipairs(candidates) do
        if GetResourceState(name) == "started" then return name end
    end

    return "builtin"
end

--- Try external invoice APIs; returns true if handled.
local function tryExternalBill(targetSrc, amount, reason, issuerSrc, ownerCitizenId)
    local sys = VTowBill.DetectSystem()
    amount = tonumber(amount) or 0
    if amount <= 0 then return false end

    if sys == "okokBilling" or sys == "OkokBilling" then
        local ok = pcall(function()
            if exports["okokBilling"] and exports["okokBilling"].CreateInvoice then
                exports["okokBilling"]:CreateInvoice(targetSrc, amount, reason or "Tow document", issuerSrc)
                return true
            end
        end)
        if ok then return true end
        ok = pcall(function()
            TriggerEvent("okokBilling:server:CreateInvoice", targetSrc, amount, reason, issuerSrc)
        end)
        if ok then return true end
    end

    if sys == "qs-billing" then
        local ok = pcall(function()
            exports["qs-billing"]:CreateBill(targetSrc, amount, reason)
        end)
        if ok then return true end
    end

    if sys == "vivum-billing" then
        local ok = pcall(function()
            exports["vivum-billing"]:BillPlayer(targetSrc, amount, reason)
        end)
        if ok then return true end
    end

    if sys == "codem-billing" then
        local ok = pcall(function()
            exports["codem-billing"]:CreateInvoice(issuerSrc, targetSrc, amount, reason)
        end)
        if ok then return true end
    end

    TriggerEvent("viking_towing:server:ExternalBillAttempt", targetSrc, amount, reason, issuerSrc, ownerCitizenId)
    return false
end

--- @return success boolean, method string
function VTowBill.ChargeOwner(targetSrc, amount, reason, issuerSrc, ownerCitizenId)
    amount = tonumber(amount) or 0
    if amount <= 0 then return true, "none" end

    local doc = Config.Documents
    local maxB = tonumber(doc and doc.MaxBillAmount) or 250000
    local minB = tonumber(doc and doc.MinBillAmount) or 0
    if amount < minB or amount > maxB then return false, "invalid_range" end

    local mode = VTowBill.DetectSystem()
    if mode ~= "builtin" then
        if tryExternalBill(targetSrc, amount, reason, issuerSrc, ownerCitizenId) then
            return true, mode
        end
    end

    if not targetSrc then
        return false, "offline"
    end

    local ok = VTow.RemoveMoney(targetSrc, account(), amount)
    if ok then return true, "builtin" end
    return false, "payment_failed"
end
