local _, IH = ...
if IH.client ~= "Forever" then return end

function IH.CreateMinimapButton()
    if IH.minimapButton or not Minimap then return end
    local button = CreateFrame("Button", "InterruptHighlightForeverTestMinimapButton", Minimap)
    button:SetSize(28, 28)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 4)
    button:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -5, 1)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    icon:SetTexture("Interface\\AddOns\\InterruptHighlight\\Media\\icon-forever")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.icon = icon

    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            IH.Status()
        else
            IH.ToggleOptions()
        end
    end)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Interrupt Highlight", 1, 0.82, 0.1)
        GameTooltip:AddLine(IH.L("Left-click: Open settings"), 1, 1, 1)
        GameTooltip:AddLine(IH.L("Right-click: Print status"), 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    IH.minimapButton = button
    if IH.db and IH.db.showMinimap == false then button:Hide() end
end
