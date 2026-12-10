local _, IH = ...
if IH.client ~= "Retail" then return end

function IH:InitializeOptions()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame", nil, UIParent)
    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", 16, -24)
    button:SetSize(228, 24)
    local theme = IH.UITheme
    button:SetNormalFontObject(theme.Font("GameFontNormalOutline"))
    button:SetHighlightFontObject(theme.Font("GameFontHighlightOutline"))
    button:SetDisabledFontObject(theme.Font("GameFontDisable"))
    button:SetScript("OnClick", function()
        if not InCombatLockdown() and SettingsPanel and HideUIPanel then HideUIPanel(SettingsPanel) end
        IH.ToggleOptions(true)
    end)
    panel:SetScript("OnShow", function() button:SetText(IH.L("Open Interrupt Highlight")) end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "Interrupt Highlight")
    Settings.RegisterAddOnCategory(category)
end
