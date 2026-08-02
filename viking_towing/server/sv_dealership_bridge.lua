--[[ Detect common dealership / vehicle shop resources for report footers (no hard dependency). ]]

VTowDealer = VTowDealer or {}

local SHOP_RESOURCES = {
    "qb-vehicleshop",
    "qb-vehicledealership",
    "jg-dealerships",
    "jg-dealership",
    "cd_dealership",
    "okokVehicleShop",
    "qs-vehicleshop",
    "nn_restqb_vehicleshop",
    "pdcars",
    "esx_vehicleshop",
    "esx_vehicleshop-airport",
    "cs-vehicleshop",
    "mt-dealership",
}

function VTowDealer.DetectActive()
    local doc = Config and Config.Documents
    local mode = (doc and doc.DealershipMode) or "auto"
    if mode == "none" then return {} end

    local out = {}
    for _, name in ipairs(SHOP_RESOURCES) do
        if GetResourceState(name) == "started" then
            table.insert(out, name)
        end
    end
    return out
end

function VTowDealer.FooterNote()
    local active = VTowDealer.DetectActive()
    if #active == 0 then return "Dealership scripts: (none detected)" end
    return "Active vehicle shop resources: " .. table.concat(active, ", ")
end
