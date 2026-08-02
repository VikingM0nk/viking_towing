--[[ Shared: camera upload targets (Discord webhook / FiveManage API). Loaded after config.lua. ]]

--- Evidence / impound photos can upload when at least one target is configured for the active provider.
function VTowCameraEvidenceReady()
    local c = Config and Config.Camera
    if not c then return false end

    local provider = string.lower(tostring(c.Provider or "auto"))
    if provider == "auto" then
        local fm = c.FiveManageApiKey and tostring(c.FiveManageApiKey):gsub("%s+", "") ~= ""
        local wh = c.DiscordWebhook and tostring(c.DiscordWebhook):gsub("%s+", "") ~= ""
        return fm or wh
    end
    if provider == "fivemanage" then
        return c.FiveManageApiKey and tostring(c.FiveManageApiKey):gsub("%s+", "") ~= ""
    end
    if provider == "discord" then
        return c.DiscordWebhook and tostring(c.DiscordWebhook):gsub("%s+", "") ~= ""
    end
    return false
end

--- Resolve which backend wins for capture (same rules as VTowCameraEvidenceReady).
function VTowCameraActiveProvider()
    local c = Config and Config.Camera
    if not c then return "none" end
    local provider = string.lower(tostring(c.Provider or "auto"))
    if provider == "auto" then
        if c.FiveManageApiKey and tostring(c.FiveManageApiKey):gsub("%s+", "") ~= "" then
            return "fivemanage"
        end
        if c.DiscordWebhook and tostring(c.DiscordWebhook):gsub("%s+", "") ~= "" then
            return "discord"
        end
        return "none"
    end
    return provider
end
