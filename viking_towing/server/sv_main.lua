-- Initialize the Dispatch System
CreateThread(function()
    print("^2[Viking Towing]^7 v1.1 initialized.")

    -- Wait for oxmysql + dispatch/alert modules before first repo sync.
    for _ = 1, 75 do
        if GetResourceState("oxmysql") == "started"
            and RefreshRepoList
            and VTowDriverAlert_CollectNewRepoPlates
            and CallManagementAugmentSync
        then
            break
        end
        Wait(200)
    end

    -- Initial Repo Refresh on script start
    if RefreshRepoList then
        RefreshRepoList()
    end

    -- Main Accident Dispatch Loop
    while true do
        -- Randomize the wait slightly so calls feel organic (Config value +/- 30 seconds)
        local waitTime = (Config.AccidentFrequency * 60000) + math.random(-30000, 30000)
        Wait(waitTime)
        
        GenerateNPCAccident()
    end
end)

-- Periodically refresh the Repo list from the Database
CreateThread(function()
    while true do
        Wait(15 * 60000) -- Refresh repo list every 15 minutes to catch new defaults
        RefreshRepoList()
    end
end)

-- NPC Repo generation loop (DB): keeps repo list populated even with 0 players online
CreateThread(function()
    while true do
        local minutes = (Config.NPCRepos and Config.NPCRepos.Frequency) or 15
        Wait(math.max(1, minutes) * 60000)

        if not (Config.NPCRepos and Config.NPCRepos.Enabled) then
            goto continue
        end

        if GetResourceState("oxmysql") ~= "started" then
            goto continue
        end

        local target = tonumber(Config.NPCRepos.TargetCount) or 0
        if target <= 0 then
            goto continue
        end

        local current = VTow.GetRepoCount()
        if current >= target then
            goto continue
        end

        local minFee = tonumber(Config.NPCRepos.MinFee) or 2000
        local maxFee = tonumber(Config.NPCRepos.MaxFee) or 6000
        if maxFee < minFee then maxFee = minFee end
        local fee = math.random(minFee, maxFee)

        local ok = VTow.MarkRandomVehicleRepossessed(fee)
        if ok then
            RefreshRepoList()
        end

        ::continue::
    end
end)

-- Handle player data requests when opening tablet
RegisterNetEvent('viking_towing:server:RequestSync', function()
    local src = source
    if not VTow.ServerIsTowDriver(src) then return end
    UpdateTabletData(src)
end)

-- Force a refresh command (Admin only via bridge)
RegisterCommand(Config.RefreshReposCommand or 'refreshrepos', function(source)
    local isAdmin = VTow.IsAdmin(source)
    if isAdmin then
        RefreshRepoList()
        VTow.NotifySuccess(source, "Repo list synchronized.")
    end
end, false)