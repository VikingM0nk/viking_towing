-- Screen notify (+ optional sound) when new dispatch work appears for on-duty tow drivers.

RegisterNetEvent("viking_towing:client:DriverAlert", function(message)
    if not message or message == "" then return end
    if not VTow.IsTowDriver() then return end

    local da = Config and Config.DriverAlerts
    if not da or not da.Enabled then return end

    VTow.Notify(message, "success")

    if da.PlaySound then
        PlaySoundFrontend(-1, "Event_Message_Purple", "GTAO_FM_Events_Soundset", true)
    end
end)
