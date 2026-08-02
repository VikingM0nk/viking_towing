--[[ viking_towing - Auto-run minimal DB migrations (oxmysql) ]]

local function firstInt(rows)
    if not rows or not rows[1] then return 0 end
    local r = rows[1]
    for _, v in pairs(r) do
        local n = tonumber(v)
        if n then return n end
    end
    return 0
end

local function colExists(tbl, col)
    local rows = MySQL.query.await(
        [[SELECT COUNT(*) AS cnt FROM INFORMATION_SCHEMA.COLUMNS
          WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?]],
        { tbl, col }
    )
    return firstInt(rows) > 0
end

local function tableExists(tbl)
    local rows = MySQL.query.await(
        [[SELECT COUNT(*) AS cnt FROM INFORMATION_SCHEMA.TABLES
          WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?]],
        { tbl }
    )
    return firstInt(rows) > 0
end

CreateThread(function()
    if not (Config and Config.Database and Config.Database.Enabled) then return end
    if not (Config and Config.AutoDatabaseMigration) then return end

    Wait(1000)

    if GetResourceState("oxmysql") ~= "started" then
        print("^3[Viking Towing]^7 oxmysql not started; skipping migrations.")
        return
    end

    local function ensure(tbl)
        if not tableExists(tbl) then
            print("^3[Viking Towing]^7 " .. tbl .. " not found; skipping.")
            return
        end

        if not colExists(tbl, "repossessed") then
            MySQL.query.await(("ALTER TABLE `%s` ADD COLUMN `repossessed` TINYINT(1) DEFAULT 0"):format(tbl))
            print("^2[Viking Towing]^7 Database: added " .. tbl .. ".repossessed")
        end

        if not colExists(tbl, "repo_fee") then
            MySQL.query.await(("ALTER TABLE `%s` ADD COLUMN `repo_fee` INT(11) DEFAULT 2500"):format(tbl))
            print("^2[Viking Towing]^7 Database: added " .. tbl .. ".repo_fee")
        end

        -- last known vehicle location for towing tablet tracking
        if not colExists(tbl, "last_x") then
            MySQL.query.await(("ALTER TABLE `%s` ADD COLUMN `last_x` DOUBLE DEFAULT NULL"):format(tbl))
            print("^2[Viking Towing]^7 Database: added " .. tbl .. ".last_x")
        end
        if not colExists(tbl, "last_y") then
            MySQL.query.await(("ALTER TABLE `%s` ADD COLUMN `last_y` DOUBLE DEFAULT NULL"):format(tbl))
            print("^2[Viking Towing]^7 Database: added " .. tbl .. ".last_y")
        end
        if not colExists(tbl, "last_z") then
            MySQL.query.await(("ALTER TABLE `%s` ADD COLUMN `last_z` DOUBLE DEFAULT NULL"):format(tbl))
            print("^2[Viking Towing]^7 Database: added " .. tbl .. ".last_z")
        end
    end

    ensure((Config.Database and Config.Database.QbTable) or "player_vehicles")
    ensure((Config.Database and Config.Database.EsxTable) or "owned_vehicles")

    -- Persistent impound / repo lot log (garage-style in/out tracking)
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `viking_impound_lot` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `plate` VARCHAR(12) NOT NULL,
        `vehicle_hash` VARCHAR(32) NULL,
        `lot_key` VARCHAR(64) NOT NULL,
        `reason` VARCHAR(64) NOT NULL DEFAULT 'standard',
        `category` VARCHAR(24) NOT NULL DEFAULT 'impound',
        `source_id` VARCHAR(64) NULL,
        `tow_operator` VARCHAR(72) NULL,
        `fee_amount` INT NOT NULL DEFAULT 0,
        `photos_json` LONGTEXT NULL,
        `notes` VARCHAR(512) NULL,
        `status` VARCHAR(16) NOT NULL DEFAULT 'in_lot',
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `released_at` TIMESTAMP NULL DEFAULT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_plate` (`plate`),
        KEY `idx_status` (`status`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    print("^2[Viking Towing]^7 Database: ensured viking_impound_lot")

    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `viking_towing_reports` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `author_identifier` VARCHAR(72) NULL,
        `report_type` VARCHAR(24) NOT NULL DEFAULT 'impound',
        `plate` VARCHAR(12) NULL,
        `title` VARCHAR(128) NULL,
        `body` LONGTEXT NOT NULL,
        `bill_amount` INT NOT NULL DEFAULT 0,
        `billed_owner_identifier` VARCHAR(72) NULL,
        `billing_method` VARCHAR(48) NULL,
        `inventory_method` VARCHAR(48) NULL,
        `dealership_note` VARCHAR(255) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_plate_r` (`plate`),
        KEY `idx_created` (`created_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;]])
    print("^2[Viking Towing]^7 Database: ensured viking_towing_reports")
end)

