--[[ On-duty tow driver alerts for new accidents, tow requests, and repo targets. ]]

local repoNotifiedPlates = {}
local repoAlertsPrimed = false

local function enabled()
    return Config and Config.DriverAlerts and Config.DriverAlerts.Enabled
end

local function notifyOnDutyDrivers(message)
    if not enabled() or not message or message == "" then return end
    local jobName = (Config and Config.Job and Config.Job.Name) or "tow"
    local drivers = VTow.GetPlayersOnDuty(jobName)
    for _, src in ipairs(drivers) do
        TriggerClientEvent("viking_towing:client:DriverAlert", src, message)
    end
end

function VTowDriverAlert_Accident(call)
    if not enabled() or not call then return end
    local da = Config.DriverAlerts
    local short = call.street or call.description or call.id or "unknown"
    local template = da.NewAccident or "New accident callout: %s"
    notifyOnDutyDrivers(template:format(short))
end

function VTowDriverAlert_TowCall(call)
    if not enabled() or not call then return end
    local da = Config.DriverAlerts
    local short = call.street or call.description or call.id or "unknown"
    local template = da.NewTowCall or "New tow request: %s"
    notifyOnDutyDrivers(template:format(short))
end

--- Compare incoming repo rows to plates we have already alerted; returns list of new plates.
function VTowDriverAlert_CollectNewRepoPlates(repoRows)
    local newPlates = {}
    if not enabled() then
        repoAlertsPrimed = true
        if repoRows then
            for _, data in pairs(repoRows) do
                if data.plate then repoNotifiedPlates[data.plate] = true end
            end
        end
        return newPlates
    end

    if repoAlertsPrimed and repoRows then
        for _, data in pairs(repoRows) do
            local plate = data.plate
            if plate and not repoNotifiedPlates[plate] then
                newPlates[#newPlates + 1] = plate
            end
        end
    end

    if repoRows then
        for _, data in pairs(repoRows) do
            if data.plate then repoNotifiedPlates[data.plate] = true end
        end
    end
    repoAlertsPrimed = true

    return newPlates
end

function VTowDriverAlert_NewRepos(newPlates)
    if not enabled() or not newPlates or #newPlates == 0 then return end
    local da = Config.DriverAlerts
    local msg
    if #newPlates == 1 then
        local template = da.NewRepo or "New repo target: %s"
        msg = template:format(newPlates[1])
    else
        local template = da.NewReposMany or "%d new repo targets on tablet"
        msg = template:format(#newPlates)
    end
    notifyOnDutyDrivers(msg)
end
