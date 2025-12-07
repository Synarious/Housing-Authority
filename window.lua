-- Housing Authority: Window Module
-- UI frames, roster display, and export windows

local HA = HousingAuthority

-- Right-click menu
local playerDropdown

local function CreatePlayerDropdown()
    playerDropdown = CreateFrame("Frame", "HousingAuthorityPlayerDropdown", UIParent, "UIDropDownMenuTemplate")
end

local function ShowPlayerDropdown(playerName, plotIndex)
    if not playerDropdown then
        CreatePlayerDropdown()
    end
    
    local menu = {
        { text = playerName, isTitle = true, notCheckable = true },
        { text = "Whisper", notCheckable = true, func = function()
            ChatFrame_OpenChat("/w " .. playerName .. " ")
        end },
        { text = "Invite", notCheckable = true, func = function()
            InviteUnit(playerName)
        end },
        { text = "Who", notCheckable = true, func = function()
            SendWho(playerName)
        end },
    }
    
    if IsInGuild() then
        table.insert(menu, { text = "View Guild Profile", notCheckable = true, func = function()
            GuildRoster()
        end })
    end
    
    table.insert(menu, { text = "Copy Name", notCheckable = true, func = function()
        local editBox = ChatFrame1EditBox
        if editBox then
            editBox:SetText(playerName)
            editBox:HighlightText()
            editBox:Show()
            editBox:SetFocus()
        end
    end })
    
    table.insert(menu, { text = "Cancel", notCheckable = true, func = function() end })
    
    EasyMenu(menu, playerDropdown, "cursor", 0, 0, "MENU")
end

-- Update message frame display
function HA:UpdateMessageFrame()
    if not self.mainFrame or not self.mainFrame.messageEditBox then return end
    
    local text = ""
    for _, msg in ipairs(HousingAuthorityDB.messageLog) do
        text = text .. msg .. "\n"
    end
    
    self.mainFrame.messageEditBox:SetText(text)
    C_Timer.After(0.05, function()
        if self.mainFrame and self.mainFrame.messageScrollFrame then
            self.mainFrame.messageScrollFrame:SetVerticalScroll(
                self.mainFrame.messageScrollFrame:GetVerticalScrollRange()
            )
        end
    end)
end

-- Create the main frame
function HA:CreateMainFrame()
    local frame = CreateFrame("Frame", "HousingAuthorityFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(HousingAuthorityDB.frameSize.width, HousingAuthorityDB.frameSize.height)
    frame:SetPoint("CENTER", UIParent, "CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        HousingAuthorityDB.framePosition = {point = point, x = x, y = y}
    end)
    frame:SetClampedToScreen(true)
    frame:Hide()
    
    -- Title
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.title:SetPoint("TOP", frame.TitleBg, "TOP", 0, -3)
    frame.title:SetText("Neighborhood Roster")
    
    -- Neighborhood dropdown
    frame.neighborhoodDropdown = CreateFrame("Frame", "HousingAuthorityNeighborhoodDropdown", frame, "UIDropDownMenuTemplate")
    frame.neighborhoodDropdown:SetPoint("TOPLEFT", frame, "TOPLEFT", -5, -25)
    UIDropDownMenu_SetWidth(frame.neighborhoodDropdown, 200)
    UIDropDownMenu_SetText(frame.neighborhoodDropdown, "Select Neighborhood")
    
    UIDropDownMenu_Initialize(frame.neighborhoodDropdown, function(self, level)
        local info = UIDropDownMenu_CreateInfo()
        
        if #HA.neighborhoodList == 0 then
            info.text = "No neighborhoods available"
            info.disabled = true
            info.notCheckable = true
            UIDropDownMenu_AddButton(info)
            return
        end
        
        for _, neighborhood in ipairs(HA.neighborhoodList) do
            info.text = neighborhood.name or ("Neighborhood " .. (neighborhood.neighborhoodID or "?"))
            info.value = neighborhood.neighborhoodID
            info.checked = (HA.currentNeighborhoodID == neighborhood.neighborhoodID)
            info.func = function(self)
                HA.currentNeighborhoodID = self.value
                HousingAuthorityDB.selectedNeighborhood = self.value
                UIDropDownMenu_SetText(frame.neighborhoodDropdown, self:GetText())
                HA:RefreshRoster()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)
    
    -- Neighborhood info display
    frame.infoText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.infoText:SetPoint("TOPLEFT", frame, "TOPLEFT", 15, -55)
    frame.infoText:SetJustifyH("LEFT")
    frame.infoText:SetText("Loading neighborhood info...")
    
    -- Show Empty Plots checkbox
    frame.showEmptyCheckbox = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    frame.showEmptyCheckbox:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -80, -51)
    frame.showEmptyCheckbox:SetSize(24, 24)
    frame.showEmptyCheckbox:SetChecked(HousingAuthorityDB.showEmptyPlots)
    frame.showEmptyCheckbox:SetScript("OnClick", function(self)
        HousingAuthorityDB.showEmptyPlots = self:GetChecked()
        HA:UpdateRosterDisplay()
    end)
    
    frame.showEmptyLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    frame.showEmptyLabel:SetPoint("LEFT", frame.showEmptyCheckbox, "RIGHT", 2, 0)
    frame.showEmptyLabel:SetText("Show Empty")
    
    -- Column headers
    local headerY = -75
    frame.headers = {}
    
    local headers = {"Plot", "Name", "Scanned"}
    local xOffset = 15
    for i, headerText in ipairs(headers) do
        local header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header:SetPoint("TOPLEFT", frame, "TOPLEFT", xOffset, headerY)
        header:SetText(headerText)
        header:SetTextColor(1, 0.82, 0)
        frame.headers[i] = header
        xOffset = xOffset + HA.COLUMN_WIDTHS[i]
    end
    
    -- Header separator line
    local headerLine = frame:CreateTexture(nil, "ARTWORK")
    headerLine:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, headerY - 12)
    headerLine:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, headerY - 12)
    headerLine:SetHeight(1)
    headerLine:SetColorTexture(0.5, 0.5, 0.5, 0.5)
    
    -- Scroll frame for roster
    local scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, headerY - 15)
    scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 45 + HA.MESSAGE_FRAME_HEIGHT + 10)
    
    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(scrollFrame:GetWidth(), 1)
    scrollFrame:SetScrollChild(scrollChild)
    frame.scrollChild = scrollChild
    frame.scrollFrame = scrollFrame
    
    -- Separator before message frame
    local msgSeparator = frame:CreateTexture(nil, "ARTWORK")
    msgSeparator:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, 45 + HA.MESSAGE_FRAME_HEIGHT + 5)
    msgSeparator:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 45 + HA.MESSAGE_FRAME_HEIGHT + 5)
    msgSeparator:SetHeight(1)
    msgSeparator:SetColorTexture(0.5, 0.5, 0.5, 0.5)
    
    -- Message log label
    local msgLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    msgLabel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 15, 45 + HA.MESSAGE_FRAME_HEIGHT - 5)
    msgLabel:SetText("Change Log:")
    msgLabel:SetTextColor(1, 0.82, 0)
    
    -- Message frame (scrolling log)
    local messageScrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    messageScrollFrame:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, 45)
    messageScrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 45)
    messageScrollFrame:SetHeight(HA.MESSAGE_FRAME_HEIGHT - 20)
    
    local messageEditBox = CreateFrame("EditBox", nil, messageScrollFrame)
    messageEditBox:SetMultiLine(true)
    messageEditBox:SetFontObject(GameFontHighlightSmall)
    messageEditBox:SetWidth(messageScrollFrame:GetWidth() - 20)
    messageEditBox:SetAutoFocus(false)
    messageEditBox:EnableMouse(false)
    messageEditBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    messageScrollFrame:SetScrollChild(messageEditBox)
    
    local msgBg = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
    msgBg:SetPoint("TOPLEFT", messageScrollFrame, "TOPLEFT", -2, 2)
    msgBg:SetPoint("BOTTOMRIGHT", messageScrollFrame, "BOTTOMRIGHT", 20, -2)
    msgBg:SetColorTexture(0, 0, 0, 0.3)
    
    frame.messageScrollFrame = messageScrollFrame
    frame.messageEditBox = messageEditBox
    
    -- Button row at bottom
    local buttonY = 10
    
    local refreshButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    refreshButton:SetSize(80, 25)
    refreshButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 15, buttonY)
    refreshButton:SetText("Refresh")
    refreshButton:SetScript("OnClick", function()
        HA:RefreshRoster()
    end)
    frame.refreshButton = refreshButton
    
    local exportButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    exportButton:SetSize(80, 25)
    exportButton:SetPoint("LEFT", refreshButton, "RIGHT", 10, 0)
    exportButton:SetText("Export")
    exportButton:SetScript("OnClick", function()
        HA:ShowExportWindow()
    end)
    frame.exportButton = exportButton
    
    local exportLogButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    exportLogButton:SetSize(80, 25)
    exportLogButton:SetPoint("LEFT", exportButton, "RIGHT", 10, 0)
    exportLogButton:SetText("Export Log")
    exportLogButton:SetScript("OnClick", function()
        HA:ShowExportLogWindow()
    end)
    frame.exportLogButton = exportLogButton
    
    local clearLogButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    clearLogButton:SetSize(80, 25)
    clearLogButton:SetPoint("LEFT", exportLogButton, "RIGHT", 10, 0)
    clearLogButton:SetText("Clear Log")
    clearLogButton:SetScript("OnClick", function()
        HousingAuthorityDB.messageLog = {}
        HA:UpdateMessageFrame()
    end)
    frame.clearLogButton = clearLogButton
    
    frame.CloseButton:SetScript("OnClick", function()
        frame:Hide()
    end)
    
    -- Restore saved position
    if HousingAuthorityDB.framePosition.point then
        frame:ClearAllPoints()
        frame:SetPoint(
            HousingAuthorityDB.framePosition.point,
            UIParent,
            HousingAuthorityDB.framePosition.point,
            HousingAuthorityDB.framePosition.x,
            HousingAuthorityDB.framePosition.y
        )
    end
    
    return frame
end

-- Create export window
function HA:ShowExportWindow()
    if not self.exportFrame then
        local frame = CreateFrame("Frame", "HousingAuthorityExportFrame", UIParent, "BasicFrameTemplateWithInset")
        frame:SetSize(400, 350)
        frame:SetPoint("CENTER", UIParent, "CENTER")
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        frame:SetFrameStrata("DIALOG")
        
        frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        frame.title:SetPoint("TOP", frame.TitleBg, "TOP", 0, -3)
        frame.title:SetText("Export Roster")
        
        local instructions = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        instructions:SetPoint("TOPLEFT", frame, "TOPLEFT", 15, -30)
        instructions:SetText("Press Ctrl+C to copy:")
        
        local scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
        scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 15, -50)
        scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -35, 45)
        
        local editBox = CreateFrame("EditBox", nil, scrollFrame)
        editBox:SetMultiLine(true)
        editBox:SetFontObject(GameFontHighlightSmall)
        editBox:SetWidth(scrollFrame:GetWidth() - 20)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        scrollFrame:SetScrollChild(editBox)
        frame.editBox = editBox
        
        local closeBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        closeBtn:SetSize(80, 25)
        closeBtn:SetPoint("BOTTOM", frame, "BOTTOM", 0, 10)
        closeBtn:SetText("Close")
        closeBtn:SetScript("OnClick", function() frame:Hide() end)
        
        self.exportFrame = frame
    end
    
    local exportText = ""
    for _, plot in ipairs(self.allPlotData) do
        local plotNum = tostring(plot.plotIndex or "?")
        local subdivision = tostring(plot.subdivision or "0")
        if plot.ownerName then
            local scanDate = plot.moveInDate and date("%Y-%m-%d", plot.moveInDate) or ""
            exportText = exportText .. string.format("#%s/%s-%s=%s\n", plotNum, subdivision, plot.ownerName, scanDate)
        elseif HousingAuthorityDB.showEmptyPlots then
            exportText = exportText .. string.format("#%s/%s-[Empty]=\n", plotNum, subdivision)
        end
    end
    
    self.exportFrame.editBox:SetText(exportText)
    self.exportFrame.editBox:HighlightText()
    self.exportFrame.editBox:SetFocus()
    self.exportFrame:Show()
end

-- Create export log window
function HA:ShowExportLogWindow()
    if not self.exportLogFrame then
        local frame = CreateFrame("Frame", "HousingAuthorityExportLogFrame", UIParent, "BasicFrameTemplateWithInset")
        frame:SetSize(500, 400)
        frame:SetPoint("CENTER", UIParent, "CENTER")
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        frame:SetFrameStrata("DIALOG")
        
        frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        frame.title:SetPoint("TOP", frame.TitleBg, "TOP", 0, -3)
        frame.title:SetText("Export Change Log")
        
        local instructions = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        instructions:SetPoint("TOPLEFT", frame, "TOPLEFT", 15, -30)
        instructions:SetText("Press Ctrl+C to copy:")
        
        local scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
        scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 15, -50)
        scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -35, 45)
        
        local editBox = CreateFrame("EditBox", nil, scrollFrame)
        editBox:SetMultiLine(true)
        editBox:SetFontObject(GameFontHighlightSmall)
        editBox:SetWidth(scrollFrame:GetWidth() - 20)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        scrollFrame:SetScrollChild(editBox)
        frame.editBox = editBox
        
        local closeBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        closeBtn:SetSize(80, 25)
        closeBtn:SetPoint("BOTTOM", frame, "BOTTOM", 0, 10)
        closeBtn:SetText("Close")
        closeBtn:SetScript("OnClick", function() frame:Hide() end)
        
        self.exportLogFrame = frame
    end
    
    local exportText = ""
    for _, msg in ipairs(HousingAuthorityDB.messageLog) do
        local cleanMsg = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        exportText = exportText .. cleanMsg .. "\n"
    end
    
    if exportText == "" then
        exportText = "(No changes logged yet)"
    end
    
    self.exportLogFrame.editBox:SetText(exportText)
    self.exportLogFrame.editBox:HighlightText()
    self.exportLogFrame.editBox:SetFocus()
    self.exportLogFrame:Show()
end

-- Roster entry widgets
local rosterEntries = {}

local function ClearRosterEntries()
    for _, entry in ipairs(rosterEntries) do
        entry:Hide()
    end
end

local function FormatMoveInDate(timestamp)
    if not timestamp then return "" end
    return date("%Y-%m-%d", timestamp)
end

local function CreateRosterEntry(index, data, yOffset)
    local entry = rosterEntries[index]
    
    if not entry then
        entry = CreateFrame("Button", nil, HA.mainFrame.scrollChild)
        entry:SetSize(HA.mainFrame.scrollChild:GetWidth() - 10, HA.ROW_HEIGHT)
        entry:EnableMouse(true)
        entry:RegisterForClicks("AnyUp")
        
        entry.bg = entry:CreateTexture(nil, "BACKGROUND")
        entry.bg:SetAllPoints()
        
        entry.plotInfo = entry:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        entry.plotInfo:SetPoint("LEFT", entry, "LEFT", 5, 0)
        entry.plotInfo:SetWidth(HA.COLUMN_WIDTHS[1] - 5)
        entry.plotInfo:SetJustifyH("LEFT")
        
        entry.name = entry:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        entry.name:SetPoint("LEFT", entry, "LEFT", HA.COLUMN_WIDTHS[1], 0)
        entry.name:SetWidth(HA.COLUMN_WIDTHS[2] - 5)
        entry.name:SetJustifyH("LEFT")
        
        entry.moveDate = entry:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        entry.moveDate:SetPoint("LEFT", entry, "LEFT", HA.COLUMN_WIDTHS[1] + HA.COLUMN_WIDTHS[2], 0)
        entry.moveDate:SetWidth(HA.COLUMN_WIDTHS[3] - 5)
        entry.moveDate:SetJustifyH("LEFT")
        
        entry:SetScript("OnEnter", function(self)
            if self.data and self.data.ownerName then
                self.bg:SetColorTexture(0.3, 0.3, 0.5, 0.5)
            end
        end)
        entry:SetScript("OnLeave", function(self)
            local alpha = (self.rowIndex % 2 == 0) and 0.1 or 0.2
            if self.data and not self.data.ownerName then
                self.bg:SetColorTexture(0.2, 0.2, 0.2, alpha)
            else
                self.bg:SetColorTexture(0.1, 0.1, 0.1, alpha)
            end
        end)
        
        rosterEntries[index] = entry
    end
    
    entry:SetPoint("TOPLEFT", HA.mainFrame.scrollChild, "TOPLEFT", 0, -yOffset)
    entry.rowIndex = index
    entry.data = data
    entry:Show()
    
    local alpha = (index % 2 == 0) and 0.1 or 0.2
    
    if data then
        local plotText = tostring(data.plotIndex or "?")
        if data.subdivision and data.subdivision ~= "" then
            plotText = plotText .. " / " .. data.subdivision
        end
        entry.plotInfo:SetText(plotText)
        
        if data.ownerName then
            local nameText = data.ownerName
            
            if data.classID then
                local classInfo = C_CreatureInfo.GetClassInfo(data.classID)
                if classInfo then
                    local classColor = RAID_CLASS_COLORS[classInfo.classFile]
                    if classColor then
                        nameText = classColor:WrapTextInColorCode(nameText)
                    end
                end
            end
            entry.name:SetText(nameText)
            entry.moveDate:SetText(FormatMoveInDate(data.moveInDate))
            entry.bg:SetColorTexture(0.1, 0.1, 0.1, alpha)
            
            entry:SetScript("OnClick", function(self, button)
                if button == "RightButton" and self.data and self.data.ownerName then
                    ShowPlayerDropdown(self.data.ownerName, self.data.plotIndex)
                end
            end)
        else
            entry.name:SetText("|cff666666[Empty]|r")
            entry.moveDate:SetText("")
            entry.bg:SetColorTexture(0.2, 0.2, 0.2, alpha)
            entry:SetScript("OnClick", nil)
        end
    end
    
    return entry
end

-- Update the roster display
function HA:UpdateRosterDisplay()
    ClearRosterEntries()
    
    local displayData = {}
    
    if HousingAuthorityDB.showEmptyPlots then
        displayData = self.allPlotData
    else
        for _, plot in ipairs(self.allPlotData) do
            if plot.ownerName then
                table.insert(displayData, plot)
            end
        end
    end
    
    if #displayData == 0 then
        if self.mainFrame then
            self.mainFrame.infoText:SetText("No neighborhood roster data available.\nJoin a guild neighborhood to see roster.")
        end
        return
    end
    
    local occupiedCount = 0
    for _, plot in ipairs(self.allPlotData) do
        if plot.ownerName then
            occupiedCount = occupiedCount + 1
        end
    end
    
    local infoText = ""
    if self.neighborhoodInfo.name then
        infoText = string.format("|cffffd100%s|r", self.neighborhoodInfo.name)
    end
    if self.neighborhoodInfo.locationName then
        infoText = infoText .. string.format(" - %s", self.neighborhoodInfo.locationName)
    end
    infoText = infoText .. string.format("  |cff888888(%d/%d plots)|r", occupiedCount, #self.allPlotData)
    
    if self.mainFrame then
        self.mainFrame.infoText:SetText(infoText)
    end
    
    local yOffset = 0
    for i, data in ipairs(displayData) do
        CreateRosterEntry(i, data, yOffset)
        yOffset = yOffset + self.ROW_HEIGHT
    end
    
    local totalHeight = #displayData * self.ROW_HEIGHT
    self.mainFrame.scrollChild:SetHeight(math.max(totalHeight, self.mainFrame.scrollFrame:GetHeight()))
end
