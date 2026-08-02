-- viking_towing/client/cl_framework.lua
-- Standalone framework/notify helpers (no viking_bridge dependency)

VTow = VTow or {}

local function GetFrameworkRuntime()
    local cfg = Config and Config.Framework or "auto"
    if cfg and cfg ~= "auto" then return cfg end
    if GetResourceState("qbx_core") == "started" then return "qbox" end
    if GetResourceState("qb-core") == "started" then return "qb" end
    if GetResourceState("es_extended") == "started" then return "esx" end
    return "standalone"
end

function VTow.GetPlayerData()
    local fw = GetFrameworkRuntime()
    if fw == "qb" or fw == "qbox" then
        local ok, core = pcall(function()
            return exports["qb-core"]:GetCoreObject()
        end)
        if ok and core and core.Functions and core.Functions.GetPlayerData then
            return core.Functions.GetPlayerData()
        end
    elseif fw == "esx" then
        local ok, esx = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        if ok and esx and esx.GetPlayerData then
            return esx.GetPlayerData()
        end
    end
    return nil
end

function VTow.IsTowDriver()
    if Config and Config.Job and Config.Job.AllowTabletWithoutJob then
        return true
    end

    local data = VTow.GetPlayerData()
    local jobName = Config and Config.Job and Config.Job.Name or "tow"
    if not data or not data.job then return false end

    -- QB/QBox: job.name + optional onduty requirement
    if type(data.job) == "table" and data.job.name then
        if data.job.name ~= jobName then return false end
        if Config and Config.Job and Config.Job.RequireOnDuty == false then return true end
        return data.job.onduty == true
    end

    -- ESX: job.name without onduty
    if type(data.job) == "table" and data.job.name then
        return data.job.name == jobName
    end

    return false
end

function VTow.IsPolice()
    local pi = Config and Config.PoliceImpound
    if not pi or not pi.Enabled then return false end

    local data = VTow.GetPlayerData()
    local jobs = pi.PoliceJobs
    if (not jobs or #jobs == 0) and Config.DispatchIntegration then
        jobs = Config.DispatchIntegration.PoliceJobs
    end
    jobs = jobs or { "police" }

    if data and data.job and data.job.name then
        for _, name in ipairs(jobs) do
            if data.job.name == name then
                if pi.RequirePoliceOnDuty == false then return true end
                return data.job.onduty == true
            end
        end
    end

    return false
end

local function NativeNotify(msg)
    BeginTextCommandThefeedPost("STRING")
    AddTextComponentString(msg)
    EndTextCommandThefeedPostTicker(false, true)
end

function VTow.Notify(msg, ntype)
    if Config and Config.NotifyCustom and Config.NotifyCustom.Client then
        Config.NotifyCustom.Client(msg, ntype)
        return
    end

    local system = Config and Config.NotifySystem or "auto"
    if system == "auto" then
        if GetResourceState("qbx_core") == "started" or GetResourceState("qb-core") == "started" then system = "qb"
        elseif GetResourceState("ox_lib") == "started" then system = "ox"
        elseif GetResourceState("okokNotify") == "started" then system = "okok"
        elseif GetResourceState("mythic_notify") == "started" then system = "mythic"
        elseif GetResourceState("es_extended") == "started" then system = "esx"
        else system = "native" end
    end

    ntype = ntype or "inform"

    if system == "qb" then
        TriggerEvent("QBCore:Notify", msg, ntype)
    elseif system == "ox" then
        TriggerEvent("ox_lib:notify", { description = msg, type = (ntype == "error" and "error" or "success") })
    elseif system == "okok" then
        TriggerEvent("okokNotify:Alert", "Towing", msg, 5000, (ntype == "error" and "error" or "success"))
    elseif system == "mythic" then
        TriggerEvent("mythic_notify:client:SendAlert", { type = (ntype == "error" and "error" or "success"), text = msg })
    elseif system == "esx" then
        TriggerEvent("esx:showNotification", msg)
    else
        NativeNotify(msg)
    end
end

function VTow.ShowHelpNotification(msg)
    BeginTextCommandDisplayHelp("STRING")
    AddTextComponentScaleform(msg)
    EndTextCommandDisplayHelp(0, false, true, -1)
end

function VTow.PlayTabletOpenSound()
    local mode = Config and Config.TabletOpenSound or "native"
    if mode == "none" then return end
    PlaySoundFrontend(-1, "SELECT", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
end

RegisterNetEvent("viking_towing:client:Notify", function(msg, ntype)
    VTow.Notify(msg, ntype)
end)

