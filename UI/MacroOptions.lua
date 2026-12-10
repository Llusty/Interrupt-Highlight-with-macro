local _,IH=...
if not IH.client then return end
local panel,scroll,content,summary
local Theme = IH.UITheme
local retail = IH.client == "Retail"
local inCombat = IH.InCombat or InCombatLockdown
local rows={}
local L=function(key)return IH.L(key)end
local title,help,refreshList,backButton,closeButton
local function Text(parent,text,x,y,width,font)
    local label=parent:CreateFontString(nil,"ARTWORK")
    label:SetFontObject(Theme.Font(font or "GameFontHighlightSmall"))
    label:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);label:SetWidth(width);label:SetJustifyH("LEFT");label:SetText(text)
    return label
end
local function Button(parent,text,x,y,width,callback)
    local b=CreateFrame("Button",nil,parent)
    local font = Theme.Font("GameFontHighlightSmall")
    b:SetNormalFontObject(font);b:SetHighlightFontObject(font)
    b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);b:SetSize(width,25);b:SetText(text);b:SetScript("OnClick",callback);IH.StyleButton(b)
    return b
end
local function Tooltip(self,text)
    local tooltip = Theme.GetTooltip(self, "ANCHOR_RIGHT")
    if tooltip then
        tooltip:SetText(text, nil, nil, nil, nil, true)
        Theme.ShowTooltip(tooltip)
    end
end
local function TextHeight(label, minimum)
    local height = label:GetStringHeight()
    return type(height) == "number" and math.max(minimum, math.ceil(height)) or minimum
end

local function LayoutHeader()
    local summaryTop = 76 + TextHeight(help, 30) + 14
    summary:ClearAllPoints()
    summary:SetPoint("TOPLEFT", panel, "TOPLEFT", 84, -summaryTop)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 80, -(summaryTop + TextHeight(summary, 24) + 14))
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -102, 57)
end

local function LayoutRow(row)
    local statusTop = 11 + TextHeight(row.label, 14) + 4
    row.status:ClearAllPoints()
    row.status:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 56, -statusTop)
    local actionTop = math.max(52, statusTop + TextHeight(row.status, 14) + 10)
    row.action:ClearAllPoints()
    row.action:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 56, -actionTop)
    row.refresh:ClearAllPoints()
    row.refresh:SetPoint("LEFT", row.action, "RIGHT", 10, 0)
    local height = actionTop + 35
    row.frame:SetHeight(height)
    return height + 6
end

local function LayoutRows()
    local y = 0
    for _, row in ipairs(rows) do
        if row.frame:IsShown() then
            row.frame:ClearAllPoints()
            row.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
            y = y + LayoutRow(row)
        end
    end
    content:SetHeight(math.max(1, y))
end

local function MacroKind(ability)
    if ability.kind == "trueInterrupt" then return L("True Interrupt") end
    if retail or IH.macroOnlyCC[ability.spellID].stun then return L("Cast Stop") end
    return L("macro-only CC")
end

local function BlockedReason(reason)
    local spellID = reason:match("^localized name/rank does not resolve to actual ID (%d+)$")
    if spellID then return L("Localized name and rank do not resolve to spell %s."):format(spellID) end
    return L(reason)
end

function IH.RefreshMacroRows()
    if not panel or not panel:IsShown() then return end
    title:SetText("Interrupt Highlight  ·  "..L("Focus macro generator"))
    help:SetText(L("FocusHelp"))
    refreshList:SetText(L("Refresh list"))
    backButton:SetText(L("Back to settings"))
    closeButton:SetText(L("Close"))
    local combat = inCombat()
    Theme.SetButtonEnabled(backButton, not combat)
    if combat then
        summary:SetText(L("COMBAT: macro actions unavailable. Refresh outside combat."))
        for _,row in ipairs(rows) do
            Theme.SetButtonEnabled(row.action, false)
            Theme.SetButtonEnabled(row.refresh, false)
        end
        LayoutHeader()
        return
    end
    local compatible, why = true
    if not retail then compatible, why = IH.MacroCompatibility() end
    local abilities = retail and IH:BuildDetectedAbilities(true) or IH.MacroAbilities()
    local message = #abilities == 0 and L("No supported abilities found.")
        or L("Abilities: %d. Hover a row to preview its macro."):format(#abilities)
    if not compatible then
        local api = why:match("^(%w+) unavailable; no macro saved$")
        message = (api and L("%s is unavailable."):format(api) or L(why)) .. "\n" .. message
    end
    summary:SetText(message)
    LayoutHeader()
    for _,row in ipairs(rows) do row.frame:Hide() end
    local names, accountLimit = IH.IndexMacroNames()
    for i,a in ipairs(abilities) do
        local row=rows[i]
        if not row then
            row={};rows[i]=row
            row.frame=CreateFrame("Frame",nil,content);row.frame:SetWidth(638)
            local bg=row.frame:CreateTexture(nil,"BACKGROUND");bg:SetAllPoints(row.frame);bg:SetColorTexture(.07,.076,.083,.78)
            local rule=row.frame:CreateTexture(nil,"BORDER");rule:SetPoint("BOTTOMLEFT");rule:SetPoint("BOTTOMRIGHT");rule:SetHeight(1);rule:SetColorTexture(.25,.28,.31,1)
            row.label=Text(row.frame,"",56,-11,566,"GameFontHighlight")
            row.status=Text(row.frame,"",56,-28,566)
            row.icon=CreateFrame("Button",nil,row.frame);row.icon:SetPoint("TOPLEFT",10,-10);row.icon:SetSize(36,36)
            row.texture=row.icon:CreateTexture(nil,"ARTWORK");row.texture:SetAllPoints(row.icon)
            row.icon:RegisterForDrag("LeftButton")
            row.icon:SetScript("OnDragStart", function()
                if retail then IH.PickupFocusMacro(row.ability)
                else IH.MacroAction("DRAG",row.ability) end
            end)
            row.icon:SetScript("OnEnter",function(self)Tooltip(self,L("Drag a READY generated character macro onto an action bar. Creation does not pick up the icon."))end)
            row.icon:SetScript("OnLeave",Theme.HideTooltip)
            row.action=Button(row.frame,"Create",56,-52,190,function()
                if retail then IH:CreateGeneratedMacro(row.ability)
                else IH.MacroAction("SAVE",row.ability) end
                IH.RefreshMacroRows()
            end)
            row.refresh=Button(row.frame,"Refresh",256,-52,120,function()
                if inCombat() then return end
                if retail then IH:ScheduleMacroStateRefresh()
                else IH.MacroAction("REFRESH",row.ability) end
                IH.RefreshMacroRows()
            end)
            row.frame:EnableMouse(true)
            row.frame:SetScript("OnEnter",function(self)if row.ability then Tooltip(self,row.ability.body) end end)
            row.frame:SetScript("OnLeave",Theme.HideTooltip)
        end
        row.ability=a
        row.frame:Show();row.texture:SetTexture(a.icon)
        local state, macro = IH.FocusMacroState(a, names or false, accountLimit)
        row.label:SetText(a.name..(a.rank and a.rank ~= "" and " ("..a.rank..")" or "").."  ["..MacroKind(a).."]")
        local label = state == "READY" and "Ready" or state == "CREATE" and "Create" or "Unavailable"
        row.status:SetText(a.blocked and BlockedReason(a.blocked)
            or (state == "CREATE" and L("No macro yet") or L(label)..(state == "READY" and " — "..macro.name or "")))
        row.action:SetText(L(label))
        row.refresh:SetText(L("Refresh"))
        Theme.SetButtonEnabled(row.action, compatible and state == "CREATE")
        Theme.SetButtonEnabled(row.refresh, compatible and state == "READY")
    end
    LayoutRows()
end
if retail then IH.RefreshDetectedAbilities = IH.RefreshMacroRows end

function IH.ToggleMacroOptions(open)
    if inCombat() then return end
    if not panel then
        panel=CreateFrame("Frame","InterruptHighlightMacroPanel",UIParent)
        panel:Hide()
        if retail then IH.optionsPanel = panel end -- Retail's macro discovery refreshes the visible rows.
        panel:SetPoint("CENTER",UIParent,"CENTER");IH.DecoratePanel(panel,820,570)
        IH.UITheme.HeaderIcon(panel)
        panel.ihHeaderIcon:ClearAllPoints()
        panel.ihHeaderIcon:SetPoint("TOPLEFT",panel,"TOPLEFT",48,-33)
        panel.ihShell.line:ClearAllPoints()
        panel.ihShell.line:SetPoint("TOPLEFT",12,-64)
        panel.ihShell.line:SetPoint("TOPRIGHT",-12,-64)
        title=Text(panel,"",86,-42,594,"GameFontHighlightLarge")
        help=Text(panel,"",84,-76,652)
        Theme.CloseButton(panel)
        -- Keep the generator title below the central crest.
        summary=Text(panel,"",84,-150,652)
        summary:SetTextColor(.65, .75, .80)
        scroll=CreateFrame("ScrollFrame",nil,panel,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",80,-194)
        scroll:SetPoint("BOTTOMRIGHT",-102,57)
        content=CreateFrame("Frame",nil,scroll);content:SetWidth(638);content:SetHeight(1);scroll:SetScrollChild(content)
        refreshList=Button(panel,L("Refresh list"),80,-526,160,function()
            if inCombat() then return end
            if retail then IH:RefreshMacroCandidates() else IH.RefreshMacroRows() end
        end)
        backButton = Button(panel, L("Back to settings"), 350, -526, 160, function()
            if inCombat() then return end
            panel:Hide()
            IH.ToggleOptions(true)
        end)
        closeButton=Button(panel,L("Close"),620,-526,120,function()panel:Hide()end)
        panel:RegisterEvent("PLAYER_REGEN_DISABLED");panel:RegisterEvent("PLAYER_REGEN_ENABLED");panel:RegisterEvent("UPDATE_MACROS")
        if not retail then
            panel:RegisterEvent("SPELLS_CHANGED")
            panel:RegisterEvent("UNIT_PET")
        end
        local fit=panel:GetScript("OnEvent")
        panel:SetScript("OnEvent",function(self,event)if fit then fit(self,event) end;IH.RefreshMacroRows()end)
        if type(UISpecialFrames)=="table" then table.insert(UISpecialFrames,panel:GetName()) end
    end
    if open or not panel:IsShown() then panel:Show();IH.RefreshMacroRows() else panel:Hide() end
end
