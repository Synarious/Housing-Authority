-- Housing Authority: Events Module
-- Event handling and data processing

local HA = HousingAuthority

-- Request roster data from server
function HA:RefreshRoster()
    self:DebugPrint("RefreshRoster called")
    
    if not C_HousingNeighborhood then
        self:ErrorPrint("Housing Neighborhood API not available")
        return
    end
    
    self:DebugPrint("Requesting neighborhood info...")
    
    local success1, err1 = pcall(function()
        C_HousingNeighborhood.RequestNeighborhoodInfo()
    end)
    self:DebugPrint("RequestNeighborhoodInfo:", success1 and "OK" or ("FAILED: " .. tostring(err1)))
    
    local success2, err2 = pcall(function()
        C_HousingNeighborhood.RequestNeighborhoodRoster()
    end)
    self:DebugPrint("RequestNeighborhoodRoster:", success2 and "OK" or ("FAILED: " .. tostring(err2)))
    
    C_Timer.After(0.5, function()
        self:DebugPrint("Timer fired, calling ProcessRosterData")
        self:ProcessRosterData()
    end)
end

-- Process roster data from event
function HA:ProcessRosterData()
    self:DebugPrint("ProcessRosterData called")
    self.rosterData = {}
    self.allPlotData = {}
    
    if not C_HousingNeighborhood then
        self:ErrorPrint("C_HousingNeighborhood API not available")
        return
    end
    
    local neighborhoodGUID = nil
    local neighborhoodName = nil
    
    if C_HousingNeighborhood.GetCornerstoneNeighborhoodInfo then
        local success, info = pcall(function()
            return C_HousingNeighborhood.GetCornerstoneNeighborhoodInfo()
        end)
        self:DebugPrint("GetCornerstoneNeighborhoodInfo success:", success, "info:", info and "yes" or "nil")
        if success and info then
            neighborhoodGUID = info.neighborhoodGUID or info.guid or info.GUID or info.id or info.neighborhoodID
            neighborhoodName = info.neighborhoodName or info.name
            
            if neighborhoodGUID then
                self:DebugPrint("Found neighborhoodGUID:", neighborhoodGUID)
                self.currentNeighborhoodID = neighborhoodGUID
            else
                if neighborhoodName then
                    self:DebugPrint("No GUID found, using name as key:", neighborhoodName)
                    neighborhoodGUID = "name:" .. neighborhoodName
                    self.currentNeighborhoodID = neighborhoodGUID
                end
            end
        elseif not success then
            self:ErrorPrint("GetCornerstoneNeighborhoodInfo failed:", info)
        end
    else
        self:ErrorPrint("GetCornerstoneNeighborhoodInfo function not available")
    end
    
    if not neighborhoodGUID then
        self:DebugPrint("No neighborhoodGUID available - this is normal if not in a neighborhood")
        self:UpdateRosterDisplay()
        return
    end
    
    self:DebugPrint("Processing neighborhood:", neighborhoodGUID)
    
    local savedPlotsData = self:GetSavedPlots(neighborhoodGUID)
    
    local cachedResidents = {}
    local cachedCount = 0
    if HousingAuthorityDB.cachedRoster and HousingAuthorityDB.cachedRoster[neighborhoodGUID] then
        local cached = HousingAuthorityDB.cachedRoster[neighborhoodGUID]
        if cached.residents then
            for playerGUID, data in pairs(cached.residents) do
                if data.plotID then
                    cachedResidents[data.plotID] = data
                    cachedCount = cachedCount + 1
                end
            end
            self:DebugPrint("Loaded", cachedCount, "cached residents")
        end
    end
    
    local plotResidentInfo = {}
    local subdivisionLookup = {}
    
    if self.bulletinBoardRoster and #self.bulletinBoardRoster > 0 then
        self:DebugPrint("bulletinBoardRoster has", #self.bulletinBoardRoster, "entries")
        for _, entry in ipairs(self.bulletinBoardRoster) do
            if type(entry) == "table" then
                local subdivision = entry.subdivision or entry.subdivisionName or entry.subdivisionID
                if subdivision ~= nil then
                    subdivision = tostring(subdivision)
                end
                
                if entry.plotID then
                    subdivisionLookup[entry.plotID] = subdivision
                    plotResidentInfo[entry.plotID] = entry
                end
                if entry.residentName then
                    subdivisionLookup["name:" .. entry.residentName] = subdivision
                end
            end
        end
    end
    
    if #self.bulletinBoardRoster == 0 and next(cachedResidents) then
        self:DebugPrint("Using cached roster as fallback")
        for plotID, data in pairs(cachedResidents) do
            if data.subdivision ~= nil then
                subdivisionLookup[plotID] = tostring(data.subdivision)
            end
            if data.residentName then
                subdivisionLookup["name:" .. data.residentName] = data.subdivision and tostring(data.subdivision) or ""
                plotResidentInfo[plotID] = data
            end
        end
    end
    
    if C_HousingNeighborhood and C_HousingNeighborhood.GetNeighborhoodMapData then
        local success, mapData = pcall(function()
            return C_HousingNeighborhood.GetNeighborhoodMapData()
        end)
        
        if success and mapData then
            self:DebugPrint("GetNeighborhoodMapData: count=", #mapData)
            
            for i, plot in ipairs(mapData) do
                local plotName = ""
                local ownerName = nil
                local classID = nil
                local subdivision = nil
                
                if C_HousingNeighborhood.GetNeighborhoodPlotName and plot.plotID then
                    local nameSuccess, name = pcall(function()
                        return C_HousingNeighborhood.GetNeighborhoodPlotName(plot.plotID)
                    end)
                    if nameSuccess and name then
                        plotName = name
                    end
                end
                plotName = plot.plotName or plotName or ""
                
                local residentInfo = plotResidentInfo[plot.plotID]
                if residentInfo and residentInfo.residentName then
                    ownerName = residentInfo.residentName
                    classID = residentInfo.classID or residentInfo.classId
                    subdivision = residentInfo.subdivision or residentInfo.subdivisionName
                    self:DebugPrint("Using roster data for plot", plot.plotID, ":", ownerName)
                else
                    ownerName = plot.ownerName or plot.residentName or plot.playerName
                    classID = plot.classID or plot.classId
                end
                
                if subdivision == nil then
                    if plot.subdivision ~= nil then
                        subdivision = tostring(plot.subdivision)
                    elseif plot.subdivisionName ~= nil then
                        subdivision = tostring(plot.subdivisionName)
                    elseif plot.subdivisionID ~= nil then
                        subdivision = tostring(plot.subdivisionID)
                    elseif plot.subdivisionIndex ~= nil then
                        subdivision = tostring(plot.subdivisionIndex)
                    end
                end
                
                if subdivision == nil and plot.plotID and subdivisionLookup[plot.plotID] then
                    subdivision = subdivisionLookup[plot.plotID]
                end
                
                if subdivision == nil and ownerName and subdivisionLookup["name:" .. ownerName] then
                    subdivision = subdivisionLookup["name:" .. ownerName]
                end
                
                if (subdivision == nil or subdivision == "") and savedPlotsData then
                    for savedPlotKey, savedPlot in pairs(savedPlotsData) do
                        if savedPlot.plotID == plot.plotID and savedPlot.subdivision and savedPlot.subdivision ~= "" then
                            subdivision = savedPlot.subdivision
                            self:DebugPrint("Loaded subdivision from saved data for plot", plot.plotID, ":", subdivision)
                            break
                        end
                    end
                end
                
                subdivision = subdivision or ""
                
                local moveInDate = nil
                if savedPlotsData and ownerName then
                    local plotKey = self:GetPlotKey(plot.plotID or i, subdivision)
                    local savedPlot = savedPlotsData[plotKey]
                    if savedPlot and savedPlot.ownerName == ownerName then
                        moveInDate = savedPlot.moveInDate
                    end
                end
                
                local plotInfo = {
                    plotIndex = plot.plotID or i,
                    ownerName = ownerName,
                    classID = classID,
                    isAvailable = not ownerName,
                    subdivision = subdivision,
                    moveInDate = moveInDate
                }
                
                table.insert(self.allPlotData, plotInfo)
                
                if ownerName then
                    table.insert(self.rosterData, plotInfo)
                end
            end
        end
    end
    
    self:DebugPrint("=== MAP DATA LOOP COMPLETE === allPlotData:", #self.allPlotData)
    
    self:DebugPrint("About to sort...")
    local sortSuccess, sortErr = pcall(function()
        table.sort(self.allPlotData, function(a, b)
            if not a and not b then return false end
            if not a then return true end
            if not b then return false end
            
            local subA = tostring(a.subdivision or "")
            local subB = tostring(b.subdivision or "")
            if subA ~= subB then
                return subA < subB
            end
            return (tonumber(a.plotIndex) or 0) < (tonumber(b.plotIndex) or 0)
        end)
    end)
    if not sortSuccess then
        self:ErrorPrint("Sort failed:", sortErr)
    end
    self:DebugPrint("Sort complete")
    
    self:DebugPrint("Getting neighborhood name...")
    if C_HousingNeighborhood and C_HousingNeighborhood.GetNeighborhoodName then
        local success, name = pcall(function()
            return C_HousingNeighborhood.GetNeighborhoodName()
        end)
        if success and name then
            self.neighborhoodInfo.name = name
        end
    end
    self:DebugPrint("Got name:", self.neighborhoodInfo.name or "nil")
    
    self:DebugPrint("Getting cornerstone info...")
    if C_HousingNeighborhood and C_HousingNeighborhood.GetCornerstoneNeighborhoodInfo then
        local success, info = pcall(function()
            return C_HousingNeighborhood.GetCornerstoneNeighborhoodInfo()
        end)
        if success and info then
            self.neighborhoodInfo.name = info.neighborhoodName or self.neighborhoodInfo.name
            self.neighborhoodInfo.ownerName = info.ownerName
            self.neighborhoodInfo.locationName = info.locationName
        end
    end
    self:DebugPrint("Cornerstone info done")
    
    self.neighborhoodInfo.numMembers = #self.rosterData
    
    if self.mainFrame and self.mainFrame.neighborhoodDropdown and self.neighborhoodInfo.name then
        UIDropDownMenu_SetText(self.mainFrame.neighborhoodDropdown, self.neighborhoodInfo.name)
    end
    
    self:DebugPrint("Checking for changes. neighborhoodGUID:", neighborhoodGUID or "nil", "allPlotData count:", #self.allPlotData)
    
    if neighborhoodGUID and #self.allPlotData > 0 then
        local oldPlots = self:GetSavedPlots(neighborhoodGUID)
        self:DebugPrint("Old plots found:", oldPlots and "yes" or "nil")
        
        local newPlotsKeyed = {}
        for _, plot in ipairs(self.allPlotData) do
            local plotKey = self:GetPlotKey(plot.plotIndex, plot.subdivision)
            newPlotsKeyed[plotKey] = {
                plotID = plot.plotIndex,
                ownerName = plot.ownerName,
                subdivision = plot.subdivision
            }
        end
        
        if oldPlots then
            self:DebugPrint("Comparing plots...")
            self:ComparePlots(oldPlots, newPlotsKeyed, self.neighborhoodInfo.name, neighborhoodGUID)
        else
            self:DebugPrint("No old plots to compare - first time save")
        end
        
        self:DebugPrint("Saving plot data for:", neighborhoodGUID)
        self:SavePlotData(neighborhoodGUID, self.allPlotData, self.neighborhoodInfo.name)
        self:DebugPrint("Plot data saved")
    else
        self:DebugPrint("Skipping save/compare - neighborhoodGUID:", neighborhoodGUID or "nil", "plotCount:", #self.allPlotData)
    end
    
    self:UpdateRosterDisplay()
end

-- Process bulletin board roster data from event
function HA:ProcessBulletinBoardRoster(...)
    local args = {...}
    self:DebugPrint("ProcessBulletinBoardRoster called, arg count:", #args)
    
    local rosterArray = nil
    
    if #args >= 2 and type(args[2]) == "table" then
        rosterArray = args[2]
        self:DebugPrint("Using arg 2 as roster array")
    elseif #args >= 1 and type(args[1]) == "table" then
        if args[1][1] and type(args[1][1]) == "table" then
            rosterArray = args[1]
            self:DebugPrint("Using arg 1 as roster array (nested)")
        end
    end
    
    if rosterArray and #rosterArray > 0 then
        self.bulletinBoardRoster = rosterArray
        self:DebugPrint("Got roster with", #rosterArray, "entries")
        
        local neighborhoodGUID = nil
        local neighborhoodName = nil
        if C_HousingNeighborhood and C_HousingNeighborhood.GetCornerstoneNeighborhoodInfo then
            local success, info = pcall(function()
                return C_HousingNeighborhood.GetCornerstoneNeighborhoodInfo()
            end)
            if success and info then
                neighborhoodGUID = info.neighborhoodGUID or info.guid or info.GUID or info.id or info.neighborhoodID
                neighborhoodName = info.neighborhoodName or info.name
                
                if not neighborhoodGUID and neighborhoodName then
                    neighborhoodGUID = "name:" .. neighborhoodName
                end
            end
        end
        
        if neighborhoodGUID then
            self:DebugPrint("Caching roster for:", neighborhoodGUID)
            HousingAuthorityDB.cachedRoster = HousingAuthorityDB.cachedRoster or {}
            HousingAuthorityDB.cachedRoster[neighborhoodGUID] = {
                residents = {},
                lastUpdate = time()
            }
            
            for _, entry in ipairs(rosterArray) do
                if type(entry) == "table" then
                    local playerKey = entry.playerGUID or entry.guid or ("plot:" .. tostring(entry.plotID))
                    HousingAuthorityDB.cachedRoster[neighborhoodGUID].residents[playerKey] = {
                        residentName = entry.residentName or entry.name,
                        plotID = entry.plotID,
                        subdivision = entry.subdivision,
                        residentType = entry.residentType,
                        isOnline = entry.isOnline
                    }
                end
            end
            self:DebugPrint("Cached", #rosterArray, "residents to SavedVars for", neighborhoodGUID)
        else
            self:DebugPrint("WARNING: Could not determine neighborhoodGUID for caching")
        end
    end
    
    self:ProcessRosterData()
end

-- Event handler
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("NEIGHBORHOOD_LIST_UPDATED")
eventFrame:RegisterEvent("NEIGHBORHOOD_INFO_UPDATED")
eventFrame:RegisterEvent("NEIGHBORHOOD_MAP_DATA_UPDATED")
eventFrame:RegisterEvent("UPDATE_BULLETIN_BOARD_ROSTER")

eventFrame:SetScript("OnEvent", function(self, event, ...)
    HA:DebugPrint("Event fired:", event)
    
    if event == "ADDON_LOADED" then
        local addonName = ...
        if addonName == "HousingAuthority" then
            HA:DebugPrint("Housing Authority addon loading...")
            HA.mainFrame = HA:CreateMainFrame()
            HA:DebugPrint("Main frame created")
            print("|cff00ff00Housing Authority|r loaded. Type |cffffffff/ha|r to open the neighborhood roster.")
        end
    elseif event == "PLAYER_LOGIN" then
        HA:DebugPrint("Player login, scheduling refresh in 2 seconds")
        C_Timer.After(2, function()
            HA:DebugPrint("Post-login timer fired")
            if C_HousingNeighborhood then
                HA:DebugPrint("C_HousingNeighborhood is available")
                HA:RefreshRoster()
            else
                HA:ErrorPrint("C_HousingNeighborhood NOT available at login")
            end
        end)
    elseif event == "UPDATE_BULLETIN_BOARD_ROSTER" then
        HA:DebugPrint("Bulletin board roster event received")
        HA:ProcessBulletinBoardRoster(...)
    elseif event == "NEIGHBORHOOD_MAP_DATA_UPDATED" then
        HA:DebugPrint("Map data updated event")
        HA:ProcessRosterData()
    elseif event == "NEIGHBORHOOD_LIST_UPDATED" then
        HA:DebugPrint("Neighborhood list updated event")
        HA:ProcessRosterData()
    elseif event == "NEIGHBORHOOD_INFO_UPDATED" then
        HA:DebugPrint("Neighborhood info updated event")
        if C_HousingNeighborhood then
            HA:UpdateRosterDisplay()
        end
    end
end)
