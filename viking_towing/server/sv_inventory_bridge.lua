--[[ Auto-detect inventory stack and give metadata-bearing items (printed documents). ]]

VTowInv = VTowInv or {}

local function fw()
    local cfg = Config and Config.Framework or "auto"
    if cfg and cfg ~= "auto" then return cfg end
    if GetResourceState("qbx_core") == "started" then return "qbox" end
    if GetResourceState("qb-core") == "started" then return "qb" end
    if GetResourceState("es_extended") == "started" then return "esx" end
    return "standalone"
end

function VTowInv.DetectSystem()
    local doc = Config and Config.Documents
    local mode = (doc and doc.InventorySystem) or "auto"
    if mode ~= "auto" then return mode end

    local candidates = {
        "ox_inventory",
        "qb-inventory",
        "qs-inventory",
        "lj-inventory",
        "ps-inventory",
        "codem-inventory",
        "core_inventory",
        "tgiann-inventory",
        "inventory",
    }

    for _, name in ipairs(candidates) do
        if GetResourceState(name) == "started" then return name end
    end

    if fw() == "esx" then return "esx" end
    return "qb-inventory"
end

local function qbAddItem(src, item, amount, meta)
    local ok, core = pcall(function()
        return exports["qb-core"]:GetCoreObject()
    end)
    if ok and core and core.Functions and core.Functions.GetPlayer then
        local Player = core.Functions.GetPlayer(src)
        if Player and Player.Functions.AddItem then
            return Player.Functions.AddItem(item, amount or 1, false, meta or {})
        end
    end
    return false
end

--- @return boolean success
function VTowInv.GiveItem(src, itemName, metadata)
    if not src or not itemName then return false end
    metadata = metadata or {}
    local sys = VTowInv.DetectSystem()

    if sys == "ox_inventory" then
        local ok, res = pcall(function()
            return exports.ox_inventory:AddItem(src, itemName, 1, metadata)
        end)
        return ok and res ~= nil
    end

    if sys == "qb-inventory" then
        local ok, res = pcall(function()
            return exports["qb-inventory"]:AddItem(src, itemName, 1, false, metadata)
        end)
        if ok and res then return true end
        return qbAddItem(src, itemName, 1, metadata)
    end

    if sys == "qs-inventory" then
        local ok, res = pcall(function()
            return exports["qs-inventory"]:AddItem(src, itemName, 1, nil, metadata)
        end)
        if ok and res then return true end
        local ok2, res2 = pcall(function()
            return exports["qs-inventory"]:AddItem(src, itemName, 1, false, metadata)
        end)
        return ok2 and res2 ~= nil
    end

    if sys == "lj-inventory" then
        local ok, res = pcall(function()
            return exports["lj-inventory"]:AddItem(src, itemName, 1, false, metadata)
        end)
        if ok and res then return true end
        return qbAddItem(src, itemName, 1, metadata)
    end

    if sys == "ps-inventory" then
        local ok, res = pcall(function()
            return exports["ps-inventory"]:AddItem(src, itemName, 1, false, metadata)
        end)
        if ok and res then return true end
        return qbAddItem(src, itemName, 1, metadata)
    end

    if sys == "codem-inventory" then
        local ok, res = pcall(function()
            return exports["codem-inventory"]:AddItem(src, itemName, 1, metadata)
        end)
        return ok and res ~= nil
    end

    if sys == "core_inventory" then
        local ok, res = pcall(function()
            return exports.core_inventory:AddItem(src, itemName, 1, metadata)
        end)
        return ok and res ~= nil
    end

    if sys == "tgiann-inventory" then
        local ok, res = pcall(function()
            return exports["tgiann-inventory"]:AddItem(src, itemName, 1, metadata)
        end)
        return ok and res ~= nil
    end

    if sys == "inventory" then
        local ok, res = pcall(function()
            return exports.inventory:AddItem(src, itemName, 1, metadata)
        end)
        if ok and res then return true end
    end

    if sys == "esx" or fw() == "esx" then
        local ok, esx = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        if ok and esx then
            local xPlayer = esx.GetPlayerFromId(src)
            if xPlayer and xPlayer.addInventoryItem then
                xPlayer.addInventoryItem(itemName, 1)
                return true
            end
        end
    end

    return qbAddItem(src, itemName, 1, metadata)
end
