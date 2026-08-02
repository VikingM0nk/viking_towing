Config = {}

---------------------------------------------------------------------
-- CORE: auto = detect qb / qbox / esx / standalone at runtime
---------------------------------------------------------------------
Config.Framework = "auto"

--[[
  Notify: auto picks a common stack, or set explicitly:
  qb, ox, okok, mythic, esx, native (GTA feed), custom
]]
Config.NotifySystem = "auto"

--[[
  When Framework is standalone (no qb/esx):
  - If AllowTabletWithoutJob is true, anyone may open the tow tablet.
  - Otherwise the tablet stays locked unless you wire Config.Identity.CanUseTablet.
]]
Config.Job = {
    Name = "tow",
    -- QB/QBox: require job.onduty for dispatch sync; ESX: job name only
    RequireOnDuty = true,
    AllowTabletWithoutJob = false,
}

---------------------------------------------------------------------
-- IMPOUND / PAYOUTS
---------------------------------------------------------------------
-- Total active tow calls on the tablet (NPC + player + dispatch)
Config.MaxActiveCalls = 15
-- NPC scripted accidents only (subset of MaxActiveCalls)
Config.MaxActiveNPCAccidents = 5
Config.AccidentFrequency = 10 -- minutes between roll attempts (randomized +/- 30s server-side)
Config.MinReward = 800
Config.MaxReward = 1800
Config.DefaultImpoundFee = 300

--[[
  Impound documentation (tablet camera + evidence). When Enabled, dropping a vehicle
  at an impound zone requires photo evidence from the tablet/session — not a single keypress.
]]
Config.ImpoundWorkflow = {
    Enabled = true,
    -- Minimum still images required before the server accepts an impound / tow completion
    MinPhotos = 2,
    -- Optional: label shown in the impound log
    DefaultReason = "Lawful impound",
}

--[[
  Tablet camera uploads via screenshot-basic (client). Configure EITHER FiveManage OR Discord.

  Security: this file is shared with the client — API keys and webhook URLs are visible to players.
  For higher security, fork to a server-only config or proxy uploads through your own backend.

  FiveManage: POST https://api.fivemanage.com/api/image with Authorization header (see their docs).
  Some screenshot-basic builds only pass `encoding`/`quality` in options; for custom headers you may
  need a current screenshot-basic build or screencapture (compatible export).
]]
Config.Camera = {
    -- auto | fivemanage | discord — auto picks FiveManage if FiveManageApiKey is set, else Discord if webhook set
    Provider = "auto",
    -- Discord channel webhook (multipart upload; field name files[])
    DiscordWebhook = "",
    -- FiveManage media API key (Authorization header value — add "Bearer " prefix in-key if your dashboard requires it)
    FiveManageApiKey = "",
    -- Override if FiveManage changes endpoints (default matches public API image upload)
    FiveManageEndpoint = "https://api.fivemanage.com/api/image",
    -- multipart field name for FiveManage (default: file)
    FiveManageField = "file",
    -- image encoding passed to screenshot-basic: jpg | png | webp
    Encoding = "jpg",
    -- If true and no provider credentials are set, impound evidence checks may be bypassed (dev only).
    AllowWithoutWebhook = false,
}

--[[
  Civilian / owner release (garage-style): pay fee and mark vehicle released from the lot.
  Coordinates are impound office-style spots (on foot).
]]
--[[
  Police may impound vehicles when no tow operators are on duty (command + nearest vehicle).
]]
Config.PoliceImpound = {
    Enabled = true,
    Command = "policeimpound",
  -- When true, command only works if zero on-duty tow drivers are online.
    RequireNoTowOnDuty = true,
    PoliceJobs = { "police", "sheriff", "lspd", "sasp", "bcso", "trooper" },
    -- QB/QBox: police must be on duty to use the command.
    RequirePoliceOnDuty = true,
    -- Optional ACE fallback (e.g. standalone testing): add_ace group.police viking_towing.police allow
    PoliceAce = "viking_towing.police",
    MaxDistance = 8.0,
    DefaultLotKey = "City_Impound",
    DefaultReason = "Police impound — no tow on duty",
    -- If false, police can impound even when tow is on duty (not recommended).
    BlockWhenTowOnDuty = true,
}

Config.ImpoundRelease = {
    Enabled = true,
    -- Flat fee to retrieve a vehicle from the lot (added on top of any repo_fee still owed if you customize later)
    ReleaseFee = 500,
    Locations = {
        { name = "City Impound Desk", coords = vector3(440.2, -1026.4, 28.6), radius = 3.0 },
        { name = "Paleto Impound Desk", coords = vector3(-473.5, 6000.8, 31.3), radius = 3.0 },
    },
}

---------------------------------------------------------------------
-- DATABASE (repo / impound) — uses oxmysql when started
---------------------------------------------------------------------
Config.Database = {
    Enabled = true,
    -- QB / QBox
    QbTable = "player_vehicles",
    -- ESX
    EsxTable = "owned_vehicles",
    -- Rows use repossessed = 1 for repo list (see install/viking_towing.sql)
}

-- On resource start: add repossessed / repo_fee columns when missing.
Config.AutoDatabaseMigration = true

---------------------------------------------------------------------
-- NPC REPOS (server-side): keeps repo targets flowing even with 0 players online
---------------------------------------------------------------------
Config.NPCRepos = {
    Enabled = true,
    TargetCount = 8,        -- maintain up to this many repossessed vehicles in DB
    Frequency = 15,         -- minutes between attempts
    MinFee = 2000,
    MaxFee = 6000,
}

---------------------------------------------------------------------
-- ADMIN
---------------------------------------------------------------------
Config.AdminAce = "viking_towing.admin"
Config.RefreshReposCommand = "refreshrepos"

---------------------------------------------------------------------
-- CLIENT HELP / AUDIO
---------------------------------------------------------------------
Config.HelpNotification = "Press ~INPUT_CONTEXT~ to AUTHORIZE IMPOUND"

--[[
  Tablet open sound: "native" = AUDIO_* only, "none" = silent
]]
Config.TabletOpenSound = "native"

---------------------------------------------------------------------
-- BLIPS
---------------------------------------------------------------------
Config.Blips = {
    ImpoundPrefix = "Impound: ",
    ActiveCallPrefix = "TOW: ",
}

---------------------------------------------------------------------
-- LOCATIONS (edit for your map)
---------------------------------------------------------------------
Config.ImpoundLocations = {
    ["City_Impound"] = {
        coords = vector3(441.1, -1024.1, 28.6),
        radius = 5.0
    },
    ["Paleto_Impound"] = {
        coords = vector3(-474.1, 6001.5, 31.3),
        radius = 5.0
    }
}

Config.AccidentLocations = {
    { coords = vector3(145.2, -1500.1, 29.1), street = "Innocence Blvd", model = `panto` },
    { coords = vector3(-1200.5, -800.2, 17.5), street = "Del Perro Fwy", model = `comet2` },
}

---------------------------------------------------------------------
-- TOWTRUCK MODELS ALLOWED TO COMPLETE JOBS
---------------------------------------------------------------------
-- Use vehicle model names (strings). Default GTA tow trucks:
-- flatbed, towtruck, towtruck2
Config.AllowedTowTrucks = { "flatbed", "towtruck" }

---------------------------------------------------------------------
-- PLAYER / DISPATCH TOW REQUESTS
---------------------------------------------------------------------
--[[
  DispatchIntegration.System: auto | ps | cd | qs | core | linden | none | custom
  When a tow call is created (engine/manual/dispatch), police dispatch can be alerted
  in addition to the tow tablet list.
]]
Config.DispatchIntegration = {
    System = "auto",
    AlertPolice = true,
    PoliceJobs = { "police", "sheriff" },
    -- %s = short description (street / reason)
    PoliceMessage = "Tow assist requested: %s",
}

-- Vehicle engine below this (GTA health 0–1000) while driving → tow request + dispatch
Config.TowEngine = {
    Enabled = true,
    EngineHealthThreshold = 350,
    CooldownSeconds = 180,
}

-- /requesttow — player in a vehicle or standing near one
Config.TowManual = {
    Command = "requesttow",
    CooldownSeconds = 120,
}

-- Rewards for player/dispatch-origin calls (NPC accidents still use MinReward/MaxReward)
Config.TowPlayerRewards = {
    Min = 600,
    Max = 1400,
}

--[[
  Tablet dispatch: decline accident/tow calls you will not take, or release calls you accepted.
]]
Config.CallManagement = {
    AllowDecline = true,
    AllowReleaseAssignment = true,
    -- If true, DECLINE / CLEAR prompts for a short reason on the tablet before sending to server.
    DeclineRequiresReason = false,
}

--[[
  On-duty tow drivers get a screen notify (and optional sound) when new work appears.
  Repo alerts only fire for plates newly added since the last sync (not every 15m refresh).
]]
Config.DriverAlerts = {
    Enabled = true,
    PlaySound = true,
    NewAccident = "New accident callout: %s",
    NewTowCall = "New tow request: %s",
    NewRepo = "New repo target: %s",
    NewReposMany = "%d new repo targets on tablet",
}

--[[
  Phone / external UI: from another client resource:
    exports["viking_towing"]:RequestTowFromPhone()
  That runs the same flow as /requesttow (must be near/in a vehicle).
]]

---------------------------------------------------------------------
-- TABLET DOCUMENTS (printed impound/repo reports → inventory item)
---------------------------------------------------------------------
--[[
  Add the configured ItemName to your inventory definition (ox_items, qb shared/items, etc.).
  InventorySystem / BillingSystem / DealershipMode: "auto" probes common resources at runtime.
]]
Config.Documents = {
    Enabled = true,
    ItemName = "tow_impound_document",
    -- auto | ox_inventory | qb-inventory | qs-inventory | lj-inventory | ps-inventory | core_inventory | codem-inventory | esx
    InventorySystem = "auto",
    -- auto tries external billing scripts first, then builtin bank debit (ChargeAccount).
    BillingSystem = "auto",
    ChargeAccount = "bank",
    -- Safety caps for document billing line (charged to plate owner when billOwner true)
    MinBillAmount = 0,
    MaxBillAmount = 250000,
    -- Default document “print & file” service fee (tow operator may waive by entering 0)
    DefaultPrintFee = 150,
    -- auto | none | detect — detect lists active dealership / vehicle shop resources for the report footer
    DealershipMode = "auto",
}

---------------------------------------------------------------------
-- OPTIONAL: custom hooks (advanced)
---------------------------------------------------------------------
--[[
Config.NotifyCustom = {
    Client = nil, -- function(msg, ntype) end
}

Config.NotifyCustomServer = {
    Success = nil, -- function(src, msg)
    Error = nil,
}

Config.Identity = {
    -- function(src) return boolean end — override job check for tablet
    CanUseTablet = nil,
}
]]