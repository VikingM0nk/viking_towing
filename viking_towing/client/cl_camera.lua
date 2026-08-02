-- Optional: screenshot-basic — Discord webhook or FiveManage image API (see Config.Camera)

VTow = VTow or {}

local cameraActive = false
local prevNuiFocus = false

local function extractUrlFromUploadResponse(raw)
    if not raw or raw == "" then return nil end
    local ok, decoded = pcall(json.decode, raw)
    if ok and type(decoded) == "table" then
        if decoded.attachments and decoded.attachments[1] and decoded.attachments[1].url then
            return decoded.attachments[1].url
        end
        if decoded.url then return decoded.url end
        if decoded.data and type(decoded.data) == "table" and decoded.data.url then
            return decoded.data.url
        end
    end
    return nil
end

local function buildUploadParams()
    local c = Config.Camera
    if not c then return nil end

    local provider = VTowCameraActiveProvider()
    if provider == "fivemanage" then
        local key = tostring(c.FiveManageApiKey or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if key == "" then return nil end
        local url = c.FiveManageEndpoint or "https://api.fivemanage.com/api/image"
        local field = c.FiveManageField or "file"
        local opts = {
            encoding = c.Encoding or "jpg",
            headers = {
                ["Authorization"] = key,
            },
        }
        return url, field, opts
    end

    if provider == "discord" then
        local wh = tostring(c.DiscordWebhook or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if wh == "" then return nil end
        local opts = { encoding = c.Encoding or "jpg" }
        return wh, "files[]", opts
    end

    return nil
end

--- Captures a still and returns an optional public URL string.
function VTow.CaptureTowPhoto()
    if not VTowCameraEvidenceReady() then
        if Config.Camera and Config.Camera.AllowWithoutWebhook then
            return nil
        end
        VTow.Notify("CAMERA NOT CONFIGURED (SET DISCORD OR FIVEMANAGE IN CONFIG)", "error")
        return nil
    end

    if GetResourceState("screenshot-basic") ~= "started" then
        VTow.Notify("INSTALL SCREENSHOT-BASIC FOR TABLET CAMERA", "error")
        return nil
    end

    local uploadUrl, field, options = buildUploadParams()
    if not uploadUrl then
        VTow.Notify("CAMERA UPLOAD TARGET MISSING", "error")
        return nil
    end

    local done = false
    local shotUrl = nil
    exports["screenshot-basic"]:requestScreenshotUpload(uploadUrl, field, options, function(data)
        shotUrl = extractUrlFromUploadResponse(data)
        done = true
    end)

    local deadline = GetGameTimer() + 15000
    while not done and GetGameTimer() < deadline do
        Wait(0)
    end
    return shotUrl
end

local function setTabletFocus(enabled)
    -- Our tablet UI uses SetNuiFocus(true,true) while open; camera needs controls.
    -- We temporarily drop NUI focus while in camera mode.
    SetNuiFocus(enabled, enabled)
end

local function beginCellCam()
    CreateMobilePhone(1)
    CellCamActivate(true, true)
    SetMobilePhoneRotation(0.0, 0.0, 0.0, 0)
end

local function endCellCam()
    CellCamActivate(false, false)
    DestroyMobilePhone()
end

--- Opens an in-world camera mode (phone/tablet style) allowing multiple snaps.
--- Controls: ENTER / LEFT CLICK = snap, BACKSPACE = exit.
--- @param onCaptured fun(url: string) called after each successful upload
function VTow.StartCameraMode(onCaptured)
    if cameraActive then return end

    if not VTowCameraEvidenceReady() then
        if Config.Camera and Config.Camera.AllowWithoutWebhook then
            VTow.Notify("NO CAMERA TARGET CONFIGURED (DEV MODE)", "error")
        else
            VTow.Notify("CAMERA NOT CONFIGURED (SET DISCORD OR FIVEMANAGE IN CONFIG)", "error")
            return
        end
    end

    if GetResourceState("screenshot-basic") ~= "started" then
        VTow.Notify("INSTALL SCREENSHOT-BASIC FOR TABLET CAMERA", "error")
        return
    end

    cameraActive = true
    prevNuiFocus = true
    setTabletFocus(false)

    beginCellCam()
    DisplayHud(false)
    DisplayRadar(false)

    VTow.Notify("CAMERA MODE: ENTER/CLICK=SNAP  BACKSPACE=EXIT", "success")

    CreateThread(function()
        local uploadUrl, field, options = buildUploadParams()
        if not uploadUrl then
            VTow.Notify("CAMERA UPLOAD TARGET MISSING", "error")
            cameraActive = false
            endCellCam()
            DisplayHud(true)
            DisplayRadar(true)
            setTabletFocus(prevNuiFocus)
            return
        end

        while cameraActive do
            Wait(0)

            -- exit
            if IsControlJustReleased(0, 194) or IsControlJustReleased(0, 177) then -- BACKSPACE / ESC
                break
            end

            -- snap: ENTER or left click
            if IsControlJustReleased(0, 191) or IsControlJustReleased(0, 24) then
                local done = false
                local shotUrl = nil

                exports["screenshot-basic"]:requestScreenshotUpload(uploadUrl, field, options, function(data)
                    shotUrl = extractUrlFromUploadResponse(data)
                    done = true
                end)

                local deadline = GetGameTimer() + 15000
                while not done and GetGameTimer() < deadline do
                    Wait(0)
                end

                if shotUrl and shotUrl ~= "" then
                    if onCaptured then
                        pcall(onCaptured, shotUrl)
                    end
                    VTow.Notify("PHOTO CAPTURED", "success")
                else
                    VTow.Notify("PHOTO UPLOAD FAILED", "error")
                end
            end
        end

        cameraActive = false
        endCellCam()
        DisplayHud(true)
        DisplayRadar(true)
        setTabletFocus(prevNuiFocus)
    end)
end
