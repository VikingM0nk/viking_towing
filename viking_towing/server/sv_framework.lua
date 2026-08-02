-- viking_towing/server/sv_framework.lua
-- Standalone framework/db helpers (no viking_bridge dependency)

VTow = VTow or {}

local function GetFrameworkRuntime()
    local cfg = Config and Config.Framework or "auto"
    if cfg and cfg ~= "auto" then return cfg end
    if GetResourceState("qbx_core") == "started" then return "qbox" end
    if GetResourceState("qb-core") == "started" then return "qb" end
    if GetResourceState("es_extended") == "started" then return "esx" end
    return "standalone"
end

local function NotifyClient(src, msg, ntype)
    TriggerClientEvent("viking_towing:client:Notify", src, msg, ntype)
end

function VTow.NotifySuccess(src, msg)
    if Config and Config.NotifyCustomServer and Config.NotifyCustomServer.Success then
        Config.NotifyCustomServer.Success(src, msg)
        return
    end
    NotifyClient(src, msg, "success")
end

function VTow.NotifyError(src, msg)
    if Config and Config.NotifyCustomServer and Config.NotifyCustomServer.Error then
        Config.NotifyCustomServer.Error(src, msg)
        return
    end
    NotifyClient(src, msg, "error")
end

function VTow.IsAdmin(src)
    if src == 0 then return true end
    local ace = Config and Config.AdminAce or "viking_towing.admin"
    return IsPlayerAceAllowed(src, ace) == true
end

--- Tow job gate for server-side actions (tablet, camera URL, impound completion).
function VTow.ServerIsTowDriver(src)
    if not src or src <= 0 then return false end
    if Config and Config.Job and Config.Job.AllowTabletWithoutJob then
        return true
    end

    local fw = GetFrameworkRuntime()
    local jobName = (Config and Config.Job and Config.Job.Name) or "tow"

    if fw == "qb" or fw == "qbox" then
        local ok, core = pcall(function()
            return exports["qb-core"]:GetCoreObject()
        end)
        if ok and core then
            local Player = core.Functions.GetPlayer(src)
            if Player and Player.PlayerData and Player.PlayerData.job then
                local job = Player.PlayerData.job
                if job.name ~= jobName then return false end
                if Config and Config.Job and Config.Job.RequireOnDuty == false then return true end
                return job.onduty == true
            end
        end
    elseif fw == "esx" then
        local ok, esx = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        if ok and esx then
            local xPlayer = esx.GetPlayerFromId(src)
            if xPlayer and xPlayer.job and xPlayer.job.name == jobName then return true end
        end
    else
        return true
    end

    return false
end

--- Number of on-duty players with the configured tow job.
function VTow.CountTowOnDuty()
    local jobName = (Config and Config.Job and Config.Job.Name) or "tow"
    return #(VTow.GetPlayersOnDuty(jobName) or {})
end

--- Police / LEO check for emergency impound when tow is unavailable.
function VTow.ServerIsPolice(src)
    if not src or src <= 0 then return false end

    local pi = Config and Config.PoliceImpound
    if not pi or pi.Enabled == false then return false end

    local ace = pi.PoliceAce or "viking_towing.police"
    if IsPlayerAceAllowed(src, ace) then return true end

    local jobs = pi.PoliceJobs
    if (not jobs or #jobs == 0) and Config.DispatchIntegration then
        jobs = Config.DispatchIntegration.PoliceJobs
    end
    jobs = jobs or { "police" }

    local fw = GetFrameworkRuntime()
    local requireDuty = pi.RequirePoliceOnDuty ~= false

    if fw == "qb" or fw == "qbox" then
        local ok, core = pcall(function()
            return exports["qb-core"]:GetCoreObject()
        end)
        if ok and core then
            local Player = core.Functions.GetPlayer(src)
            if Player and Player.PlayerData and Player.PlayerData.job then
                local job = Player.PlayerData.job
                for _, name in ipairs(jobs) do
                    if job.name == name then
                        if not requireDuty then return true end
                        return job.onduty == true
                    end
                end
            end
        end
    elseif fw == "esx" then
        local ok, esx = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        if ok and esx then
            local xPlayer = esx.GetPlayerFromId(src)
            if xPlayer and xPlayer.job then
                for _, name in ipairs(jobs) do
                    if xPlayer.job.name == name then return true end
                end
            end
        end
    end

    return false
end

function VTow.RemoveMoney(src, account, amount)
    local fw = GetFrameworkRuntime()
    amount = tonumber(amount) or 0
    if amount <= 0 then return false end

    if fw == "qb" or fw == "qbox" then
        local ok, core = pcall(function()
            return exports["qb-core"]:GetCoreObject()
        end)
        if ok and core then
            local Player = core.Functions.GetPlayer(src)
            if Player then
                return Player.Functions.RemoveMoney(account, amount)
            end
        end
    elseif fw == "esx" then
        local ok, esx = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        if ok and esx then
            local xPlayer = esx.GetPlayerFromId(src)
            if xPlayer then
                xPlayer.removeAccountMoney(account, amount)
                return true
            end
        end
    end

    return false
end

--- Returns framework owner id string for a plate (QB citizenid / ESX identifier), or nil.
function VTow.GetRegisteredOwnerForPlate(plate)
    if not plate or not CanUseDatabase() then return nil end
    local clean = tostring(plate):gsub("%s+", "")
    local schema = GetVehicleSchema()

    local row = MySQL.single.await(
        ("SELECT `%s` AS oid FROM `%s` WHERE `%s` = ? LIMIT 1"):format(schema.owner, schema.table, schema.plate),
        { clean }
    )
    if row and row.oid then return tostring(row.oid) end
    return nil
end

function VTow.GetPlayerOwnerId(src)
    local fw = GetFrameworkRuntime()
    if fw == "qb" or fw == "qbox" then
        local ok, core = pcall(function()
            return exports["qb-core"]:GetCoreObject()
        end)
        if ok and core then
            local Player = core.Functions.GetPlayer(src)
            if Player and Player.PlayerData and Player.PlayerData.citizenid then
                return Player.PlayerData.citizenid
            end
        end
    elseif fw == "esx" then
        local ok, esx = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        if ok and esx then
            local xPlayer = esx.GetPlayerFromId(src)
            if xPlayer then return xPlayer.identifier end
        end
    end
    return nil
end

function VTow.PlayerOwnsPlate(src, plate)
    local oid = VTow.GetPlayerOwnerId(src)
    local owner = VTow.GetRegisteredOwnerForPlate(plate)
    if not oid or not owner then return false end
    return oid == owner
end

--- Resolve online player source from framework owner id (citizenid / ESX identifier).
function VTow.GetSourceByOwnerId(oid)
    if not oid then return nil end
    local fw = GetFrameworkRuntime()

    if fw == "qb" or fw == "qbox" then
        local ok, core = pcall(function()
            return exports["qb-core"]:GetCoreObject()
        end)
        if ok and core and core.Functions and core.Functions.GetPlayerByCitizenId then
            local Player = core.Functions.GetPlayerByCitizenId(oid)
            if Player and Player.PlayerData and Player.PlayerData.source then
                return tonumber(Player.PlayerData.source)
            end
        end
    elseif fw == "esx" then
        local ok, esx = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        if ok and esx then
            if esx.GetPlayerFromIdentifier then
                local xPlayer = esx.GetPlayerFromIdentifier(oid)
                if xPlayer and xPlayer.source then return tonumber(xPlayer.source) end
            end
        end
    end

    return nil
end

function VTow.AddMoney(src, account, amount)
    local fw = GetFrameworkRuntime()
    if fw == "qb" or fw == "qbox" then
        local ok, core = pcall(function()
            return exports["qb-core"]:GetCoreObject()
        end)
        if ok and core then
            local Player = core.Functions.GetPlayer(src)
            if Player then
                Player.Functions.AddMoney(account, amount)
                return true
            end
        end
    elseif fw == "esx" then
        local ok, esx = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        if ok and esx then
            local xPlayer = esx.GetPlayerFromId(src)
            if xPlayer then
                xPlayer.addAccountMoney(account, amount)
                return true
            end
        end
    end

    print(("[viking_towing] AddMoney fallback src=%s %s +%s"):format(src, tostring(account), tostring(amount)))
    return false
end

function VTow.GetPlayersOnDuty(jobName)
    local fw = GetFrameworkRuntime()
    local list = {}

    if fw == "qb" or fw == "qbox" then
        local ok, core = pcall(function()
            return exports["qb-core"]:GetCoreObject()
        end)
        if ok and core and core.Functions and core.Functions.GetPlayers then
            local players = core.Functions.GetPlayers()
            for _, src in pairs(players) do
                local Player = core.Functions.GetPlayer(src)
                if Player and Player.PlayerData and Player.PlayerData.job then
                    local job = Player.PlayerData.job
                    if job.name == jobName then
                        if Config and Config.Job and Config.Job.RequireOnDuty == false then
                            table.insert(list, src)
                        elseif job.onduty then
                            table.insert(list, src)
                        end
                    end
                end
            end
        end
    elseif fw == "esx" then
        local ok, esx = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        if ok and esx and esx.GetExtendedPlayers then
            local xPlayers = esx.GetExtendedPlayers("job", jobName)
            for _, xPlayer in pairs(xPlayers) do
                table.insert(list, xPlayer.source)
            end
        end
    else
        -- standalone: treat everyone as on-duty
        for _, src in ipairs(GetPlayers()) do
            table.insert(list, tonumber(src))
        end
    end

    return list
end

local function CanUseDatabase()
    if not (Config and Config.Database and Config.Database.Enabled) then return false end
    return GetResourceState("oxmysql") == "started"
end

local function GetVehicleSchema()
    local fw = GetFrameworkRuntime()
    if fw == "qb" or fw == "qbox" then
        return {
            table = (Config.Database and Config.Database.QbTable) or "player_vehicles",
            plate = "plate",
            model = "hash",
            owner = "citizenid",
            state = "state",
            impVal = 2,
        }
    end
    return {
        table = (Config.Database and Config.Database.EsxTable) or "owned_vehicles",
        plate = "plate",
        model = "vehicle",
        owner = "owner",
        state = "stored",
        impVal = 0,
    }
end

function VTow.GetRepoCount()
    if not CanUseDatabase() then return 0 end
    local schema = GetVehicleSchema()
    local row = MySQL.single.await(("SELECT COUNT(*) AS cnt FROM %s WHERE repossessed = 1"):format(schema.table))
    if not row then return 0 end
    for _, v in pairs(row) do
        local n = tonumber(v)
        if n then return n end
    end
    return 0
end

function VTow.MarkRandomVehicleRepossessed(repoFee)
    if not CanUseDatabase() then return false end

    local schema = GetVehicleSchema()
    -- Pick a random non-repo row; keep it generic across schemas
    local pick = MySQL.single.await(
        ("SELECT %s AS plate FROM %s WHERE (repossessed = 0 OR repossessed IS NULL) ORDER BY RAND() LIMIT 1")
            :format(schema.plate, schema.table)
    )
    if not pick or not pick.plate then return false end

    local plate = tostring(pick.plate):gsub("%s+", "")
    local fee = tonumber(repoFee) or 2500

    local affected = MySQL.update.await(
        ("UPDATE %s SET repossessed = 1, repo_fee = ? WHERE %s = ?")
            :format(schema.table, schema.plate),
        { fee, plate }
    )
    return affected and affected > 0
end

function VTow.GetRepoVehicles()
    if not CanUseDatabase() then return {} end

    local schema = GetVehicleSchema()
    local query = string.format(
        "SELECT %s, %s, %s, repo_fee, last_x, last_y, last_z FROM %s WHERE repossessed = 1",
        schema.plate, schema.model, schema.owner, schema.table
    )

    local results = MySQL.query.await(query)
    local out = {}
    if results then
        for _, row in pairs(results) do
            table.insert(out, {
                plate = tostring(row[schema.plate] or ""):gsub("%s+", ""),
                model = row[schema.model] or "Unknown",
                owner_name = row[schema.owner] or "Unknown",
                repo_fee = row.repo_fee or 2500,
                last_coords = (row.last_x and row.last_y and row.last_z) and { x = row.last_x, y = row.last_y, z = row.last_z } or nil,
            })
        end
    end
    return out
end

function VTow.SetVehicleImpounded(plate, status)
    if not CanUseDatabase() then return false end

    local schema = GetVehicleSchema()
    local targetState = status and schema.impVal or 1

    local query = string.format(
        "UPDATE %s SET %s = ?, repossessed = 0 WHERE %s = ?",
        schema.table, schema.state, schema.plate
    )
    local affectedRows = MySQL.update.await(query, { targetState, plate })
    return affectedRows and affectedRows > 0
end

function VTow.SetVehicleLastCoords(plate, coords)
    if not CanUseDatabase() then return false end
    if not plate or not coords or coords.x == nil or coords.y == nil or coords.z == nil then return false end

    local schema = GetVehicleSchema()
    local query = string.format(
        "UPDATE %s SET last_x = ?, last_y = ?, last_z = ? WHERE %s = ?",
        schema.table, schema.plate
    )
    local affectedRows = MySQL.update.await(query, { coords.x, coords.y, coords.z, plate })
    return affectedRows and affectedRows > 0
end

--- Model hash / owner id row for paperwork (QB hash column / ESX vehicle JSON string).
function VTow.FetchVehicleRow(plate)
    if not CanUseDatabase() or not plate then return nil end
    local clean = tostring(plate):gsub("%s+", "")
    local schema = GetVehicleSchema()
    local row = MySQL.single.await(
        ("SELECT `%s` AS model, `%s` AS owner FROM `%s` WHERE `%s` = ? LIMIT 1"):format(
            schema.model,
            schema.owner,
            schema.table,
            schema.plate
        ),
        { clean }
    )
    return row
end

--- Police / dispatch alert (ps-dispatch, cd_dispatch, etc.) — towing assist calls
function VTow.SendPoliceTowAlert(coords, message)
    if not coords or coords.x == nil then return end
    local di = Config and Config.DispatchIntegration
    if not di or di.AlertPolice == false then return end

    local system = di.System or "auto"
    if system == "auto" then
        if GetResourceState("ps-dispatch") == "started" then system = "ps"
        elseif GetResourceState("cd_dispatch") == "started" then system = "cd"
        elseif GetResourceState("qs-dispatch") == "started" then system = "qs"
        elseif GetResourceState("core_dispatch") == "started" then system = "core"
        elseif GetResourceState("linden_outlawalert") == "started" then system = "linden"
        else system = "none" end
    end

    if system == "none" then return end

    local jobs = di.PoliceJobs or { "police" }
    local msg = message or "Tow assist requested"

    if system == "ps" then
        local ok = pcall(function()
            exports["ps-dispatch"]:CustomAlert({
                coords = coords,
                message = msg,
                dispatchCode = "10-50",
                radius = 0,
                job = jobs,
            })
        end)
        if not ok then print("^1[viking_towing]^7 ps-dispatch CustomAlert failed") end
    elseif system == "cd" then
        TriggerEvent("cd_dispatch:AddNotification", {
            job_table = jobs,
            coords = coords,
            title = "Tow Assist",
            message = msg,
            flash = 0,
            unique_id = tostring(math.random(11111, 99999)),
            sound = 1,
        })
    elseif system == "qs" then
        local ok = pcall(function()
            exports["qs-dispatch"]:CreateAlert({
                coords = coords,
                message = msg,
                jobs = jobs,
            })
        end)
        if not ok then print("^1[viking_towing]^7 qs-dispatch CreateAlert failed") end
    elseif system == "core" then
        TriggerEvent("core_dispatch:addCall", "Tow Assist", msg, coords, jobs, false)
    elseif system == "linden" then
        TriggerEvent("linden_outlawalert:notify", msg, coords)
    elseif system == "custom" and di.CustomAlert then
        di.CustomAlert(coords, msg)
    end
end
