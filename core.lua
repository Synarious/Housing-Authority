-- Housing Authority: Core Module
-- Shared variables, utilities, and data management

local ADDON_NAME = "HousingAuthority"
local HA = {}
_G[ADDON_NAME] = HA

-- Debug mode
HA.DEBUG_MODE = false  -- Set to true for troubleshooting

function HA:DebugPrint(...)
    if self.DEBUG_MODE then
        print("|cffff9900[HA Debug]|r", ...)
    end
end

function HA:ErrorPrint(...)
    print("|cffff0000[HA ERROR]|r", ...)
end

-- Initialize saved variables
HousingAuthorityDB = HousingAuthorityDB or {
    framePosition = {},
    frameSize = { width = 520, height = 550 },
    showEmptyPlots = false,
    savedPlots = {},
    selectedNeighborhood = nil,
    messageLog = {},
    maxLogMessages = 100,
    hiddenNeighborhoods = {},
    logToChat = true,
    cachedRoster = {}
}

-- Shared state
HA.rosterData = {}
HA.allPlotData = {}
HA.neighborhoodInfo = {}
HA.neighborhoodList = {}
HA.currentNeighborhoodID = nil
HA.bulletinBoardRoster = {}

-- Constants
HA.ROW_HEIGHT = 20
HA.COLUMN_WIDTHS = { 80, 200, 100 }
HA.MESSAGE_FRAME_HEIGHT = 100

-- Helper function to create a unique key for a plot (plotID + subdivision)
function HA:GetPlotKey(plotID, subdivision)
    local subKey = "0"
    if subdivision ~= nil and subdivision ~= "" then
        subKey = tostring(subdivision)
    end
    return string.format("%d|%s", plotID or 0, subKey)
end

-- Log a message and optionally show in chat
function HA:LogMessage(message, showInChat)
    local timestamp = date("%H:%M:%S")
    local fullMessage = string.format("[%s] %s", timestamp, message)
    
    table.insert(HousingAuthorityDB.messageLog, fullMessage)
    
    while #HousingAuthorityDB.messageLog > HousingAuthorityDB.maxLogMessages do
        table.remove(HousingAuthorityDB.messageLog, 1)
    end
    
    if self.mainFrame and self.mainFrame.messageEditBox then
        self:UpdateMessageFrame()
    end
    
    if showInChat then
        print("|cff00ff00[HA]|r " .. message)
    end
end

-- Compare plots and detect changes
function HA:ComparePlots(oldPlots, newPlots, neighborhoodName, neighborhoodID)
    self:DebugPrint("ComparePlots called, neighborhoodName:", neighborhoodName or "nil")
    
    if not oldPlots or not next(oldPlots) then
        self:DebugPrint("ComparePlots: No old plots, skipping comparison")
        return
    end
    
    if neighborhoodID and HousingAuthorityDB.hiddenNeighborhoods[neighborhoodID] then
        self:DebugPrint("ComparePlots: Neighborhood hidden from logging")
        return
    end
    
    local changes = {}
    
    for plotKey, newPlot in pairs(newPlots) do
        local oldPlot = oldPlots[plotKey]
        
        if newPlot.ownerName then
            if not oldPlot or not oldPlot.ownerName then
                table.insert(changes, {
                    type = "new",
                    plotID = newPlot.plotID,
                    subdivision = newPlot.subdivision,
                    ownerName = newPlot.ownerName,
                    neighborhoodName = neighborhoodName
                })
                self:DebugPrint("CHANGE DETECTED: New occupant on plot", newPlot.plotID, ":", newPlot.ownerName)
            elseif oldPlot.ownerName ~= newPlot.ownerName then
                table.insert(changes, {
                    type = "changed",
                    plotID = newPlot.plotID,
                    subdivision = newPlot.subdivision,
                    oldOwner = oldPlot.ownerName,
                    newOwner = newPlot.ownerName,
                    neighborhoodName = neighborhoodName
                })
                self:DebugPrint("CHANGE DETECTED: Owner changed on plot", newPlot.plotID, "from", oldPlot.ownerName, "to", newPlot.ownerName)
            end
        end
    end
    
    for plotKey, oldPlot in pairs(oldPlots) do
        if oldPlot.ownerName then
            local newPlot = newPlots[plotKey]
            if not newPlot or not newPlot.ownerName then
                table.insert(changes, {
                    type = "vacated",
                    plotID = oldPlot.plotID,
                    subdivision = oldPlot.subdivision,
                    oldOwner = oldPlot.ownerName,
                    neighborhoodName = neighborhoodName
                })
                self:DebugPrint("CHANGE DETECTED: Plot vacated", oldPlot.plotID, "by", oldPlot.ownerName)
            end
        end
    end
    
    self:DebugPrint("ComparePlots: Found", #changes, "changes")
    
    local showInChat = HousingAuthorityDB.logToChat
    for _, change in ipairs(changes) do
        local msg
        local neighborhoodText = change.neighborhoodName or "Unknown"
        local plotText = string.format("Plot #%d", change.plotID or 0)
        if change.subdivision and change.subdivision ~= "" then
            plotText = plotText .. " / " .. tostring(change.subdivision)
        end
        
        if change.type == "new" then
            msg = string.format("|cffffd100[%s]|r | |cff00ff00%s|r has built home | |cffffffff%s|r", 
                neighborhoodText, change.ownerName, plotText)
        elseif change.type == "changed" then
            msg = string.format("|cffffd100[%s]|r | |cffff6600%s|r left, |cff00ff00%s|r moved in | |cffffffff%s|r",
                neighborhoodText, change.oldOwner, change.newOwner, plotText)
        elseif change.type == "vacated" then
            msg = string.format("|cffffd100[%s]|r | |cffff0000%s|r removed their home | |cffffffff%s|r",
                neighborhoodText, change.oldOwner, plotText)
        end
        
        if msg then
            self:LogMessage(msg, showInChat)
        end
    end
end

-- Save current plot data
function HA:SavePlotData(neighborhoodID, plots, neighborhoodName)
    if not neighborhoodID then return end
    
    local existingSaved = HousingAuthorityDB.savedPlots[neighborhoodID]
    local existingPlots = existingSaved and existingSaved.plots or {}
    
    local savedPlots = {}
    for _, plot in ipairs(plots) do
        local plotID = plot.plotIndex or plot.plotID
        local plotKey = self:GetPlotKey(plotID, plot.subdivision)
        local existingPlot = existingPlots[plotKey]
        
        local moveInDate = nil
        if plot.ownerName then
            if existingPlot and existingPlot.ownerName == plot.ownerName then
                moveInDate = existingPlot.moveInDate
            else
                moveInDate = time()
            end
        end
        
        savedPlots[plotKey] = {
            plotID = plotID,
            ownerName = plot.ownerName,
            subdivision = plot.subdivision,
            moveInDate = moveInDate
        }
    end
    
    HousingAuthorityDB.savedPlots[neighborhoodID] = {
        plots = savedPlots,
        lastUpdate = time(),
        name = neighborhoodName or "Unknown"
    }
end

-- Get saved plots (handles migration)
function HA:GetSavedPlots(neighborhoodID)
    if not neighborhoodID then return nil end
    
    local saved = HousingAuthorityDB.savedPlots[neighborhoodID]
    if not saved or not saved.plots then return nil end
    
    if saved.plots[1] ~= nil then
        local newPlots = {}
        for _, plot in ipairs(saved.plots) do
            local plotKey = self:GetPlotKey(plot.plotID, plot.subdivision)
            newPlots[plotKey] = plot
        end
        saved.plots = newPlots
        HousingAuthorityDB.savedPlots[neighborhoodID] = saved
    end
    
    local needsMigration = false
    local migratedPlots = {}
    for plotKey, plotData in pairs(saved.plots) do
        if plotKey:match("|$") then
            needsMigration = true
            local newKey = self:GetPlotKey(plotData.plotID, plotData.subdivision)
            migratedPlots[newKey] = plotData
        else
            migratedPlots[plotKey] = plotData
        end
    end
    
    if needsMigration then
        self:DebugPrint("Migrating old plot keys to new format")
        saved.plots = migratedPlots
        HousingAuthorityDB.savedPlots[neighborhoodID] = saved
    end
    
    return saved.plots
end

-- Public API functions
function HA:ToggleFrame()
    if self.mainFrame then
        if self.mainFrame:IsShown() then
            self.mainFrame:Hide()
        else
            self.mainFrame:Show()
            self:UpdateMessageFrame()
            self:RefreshRoster()
        end
    end
end

function HA:IsFrameShown()
    return self.mainFrame and self.mainFrame:IsShown()
end

function HA:HideNeighborhoodFromLog(neighborhoodID)
    if neighborhoodID then
        HousingAuthorityDB.hiddenNeighborhoods[neighborhoodID] = true
        print("|cff00ff00Housing Authority:|r Neighborhood hidden from logging.")
    end
end

function HA:ShowNeighborhoodInLog(neighborhoodID)
    if neighborhoodID then
        HousingAuthorityDB.hiddenNeighborhoods[neighborhoodID] = nil
        print("|cff00ff00Housing Authority:|r Neighborhood will now be logged.")
    end
end

function HA:IsNeighborhoodHidden(neighborhoodID)
    return neighborhoodID and HousingAuthorityDB.hiddenNeighborhoods[neighborhoodID] or false
end

function HA:ToggleCurrentNeighborhoodLogging()
    if self.currentNeighborhoodID then
        if HousingAuthorityDB.hiddenNeighborhoods[self.currentNeighborhoodID] then
            self:ShowNeighborhoodInLog(self.currentNeighborhoodID)
        else
            self:HideNeighborhoodFromLog(self.currentNeighborhoodID)
        end
    else
        print("|cffff0000Housing Authority:|r No neighborhood currently selected.")
    end
end

function HA:SetLogToChat(enabled)
    HousingAuthorityDB.logToChat = enabled
    print("|cff00ff00Housing Authority:|r Chat logging " .. (enabled and "enabled" or "disabled") .. ".")
end

function HA:GetChangeLog()
    return HousingAuthorityDB.messageLog
end

function HA:ClearChangeLog()
    HousingAuthorityDB.messageLog = {}
    self:UpdateMessageFrame()
end

function HA:GetSavedNeighborhoods()
    local neighborhoods = {}
    for id, data in pairs(HousingAuthorityDB.savedPlots) do
        table.insert(neighborhoods, {
            id = id,
            name = data.name or "Unknown",
            lastUpdate = data.lastUpdate,
            isHidden = HousingAuthorityDB.hiddenNeighborhoods[id] or false
        })
    end
    return neighborhoods
end
