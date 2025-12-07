-- Housing Authority: Hooks Module
-- Slash commands and external integrations

local HA = HousingAuthority

-- Slash commands
SLASH_HOUSINGAUTHORITY1 = "/ha"
SLASH_HOUSINGAUTHORITY2 = "/housingauthority"
SLASH_HOUSINGAUTHORITY3 = "/neighborhood"

SlashCmdList["HOUSINGAUTHORITY"] = function(msg)
    local cmd = msg:lower():trim()
    
    if cmd == "debugon" then
        HA.DEBUG_MODE = true
        print("|cff00ff00[HA]|r Debug mode enabled")
        return
    end
    
    if cmd == "debugoff" then
        HA.DEBUG_MODE = false
        print("|cff00ff00[HA]|r Debug mode disabled")
        return
    end
    
    if cmd == "debug" then
        print("|cff00ff00[HA Debug]|r Dumping first plot from map data...")
        if C_HousingNeighborhood and C_HousingNeighborhood.GetNeighborhoodMapData then
            local success, mapData = pcall(function()
                return C_HousingNeighborhood.GetNeighborhoodMapData()
            end)
            if success and mapData and mapData[1] then
                print("Map data plot fields:")
                for k, v in pairs(mapData[1]) do
                    print(string.format("  %s = %s (%s)", tostring(k), tostring(v), type(v)))
                end
            else
                print("No map data available")
            end
        end
        
        print("|cff00ff00[HA Debug]|r Bulletin board roster entry...")
        if HA.bulletinBoardRoster and HA.bulletinBoardRoster[1] then
            print("Bulletin roster fields:")
            for k, v in pairs(HA.bulletinBoardRoster[1]) do
                print(string.format("  %s = %s (%s)", tostring(k), tostring(v), type(v)))
            end
        else
            print("No bulletin board roster data")
        end
        
        print("|cff00ff00[HA Debug]|r Saved data status:")
        print("  currentNeighborhoodID:", HA.currentNeighborhoodID or "nil")
        
        local savedCount = 0
        for guid, data in pairs(HousingAuthorityDB.savedPlots or {}) do
            savedCount = savedCount + 1
            print("  savedPlots[" .. guid .. "]:", data.name or "unnamed", "plots:", data.plots and "yes" or "nil")
        end
        print("  Total saved neighborhoods:", savedCount)
        
        local cachedCount = 0
        for guid, data in pairs(HousingAuthorityDB.cachedRoster or {}) do
            cachedCount = cachedCount + 1
            local resCount = 0
            if data.residents then
                for _ in pairs(data.residents) do resCount = resCount + 1 end
            end
            print("  cachedRoster[" .. guid .. "]:", resCount, "residents")
        end
        print("  Total cached neighborhoods:", cachedCount)
        
        return
    end
    
    if HA.mainFrame then
        if HA.mainFrame:IsShown() then
            HA.mainFrame:Hide()
        else
            HA.mainFrame:Show()
            HA:UpdateMessageFrame()
            HA:RefreshRoster()
        end
    end
end
