-- Civilian impound release desks (garage-style retrieval)

CreateThread(function()
    while true do
        local sleep = 1500
        if Config.ImpoundRelease and Config.ImpoundRelease.Enabled then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)

            for _, spot in pairs((Config.ImpoundRelease and Config.ImpoundRelease.Locations) or {}) do
                local c = spot.coords
                if c then
                    local dist = #(pos - c)
                    local r = tonumber(spot.radius) or 3.0
                    if dist < 18.0 then
                        sleep = 0
                        if dist < r then
                            VTow.ShowHelpNotification("Press ~INPUT_CONTEXT~ TO RELEASE FROM IMPOUND")
                            if IsControlJustReleased(0, 38) then
                                local plate = nil
                                local veh = GetVehiclePedIsIn(ped, false)
                                if veh ~= 0 then
                                    plate = GetVehicleNumberPlateText(veh)
                                else
                                    local nearVeh = GetClosestVehicle(pos.x, pos.y, pos.z, 6.0, 0, 70)
                                    if nearVeh and nearVeh ~= 0 then
                                        plate = GetVehicleNumberPlateText(nearVeh)
                                    end
                                end

                                if not plate or plate == "" then
                                    VTow.Notify("NO PLATE FOUND — ENTER A VEHICLE OR STAND CLOSER", "error")
                                else
                                    local clean = plate:gsub("%s+", "")
                                    TriggerServerEvent("viking_towing:server:ReleaseImpoundVehicle", clean)
                                end
                            end
                        end
                    end
                end
            end
        end

        Wait(sleep)
    end
end)
