local _,IH=...
if not IH.client then return end
local panel,controls,resetPanel
local Theme = IH.UITheme
local retail = IH.client == "Retail"
local inCombat = IH.InCombat or InCombatLockdown
local cdmField = retail and "highlightCooldownManager" or "highlightCDM"
local modeField = retail and "mode" or "detectionMode"
local targetMode, allMode = retail and "TARGET" or "target", retail and "ALL" or "all"
local castCDMField = "highlightCastStopInCooldownManager"
local syncing=false
local L=function(key)return IH.L(key)end
local function Text(parent,text,x,y,width,font)
    local t=parent:CreateFontString(nil,"ARTWORK")
    t:SetFontObject(Theme.Font(font or "GameFontHighlightSmall"))
    t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);t:SetWidth(width);t:SetJustifyH("LEFT");t:SetJustifyV("TOP");t:SetText(text)
    return t
end
local function Button(parent,key,x,y,width,callback)
    local b=CreateFrame("Button",nil,parent)
    local font = Theme.Font("GameFontHighlightSmall")
    b:SetNormalFontObject(font);b:SetHighlightFontObject(font)
    b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);b:SetSize(width,26);b:SetText(L(key));b:SetScript("OnClick",callback);b.localeKey=key;IH.StyleButton(b)
    return b
end
local function Radio(parent,key,x,y,width,callback)
    local b=Button(parent,key,x,y,width,callback)
    b.ring=b:CreateTexture(nil,"OVERLAY");b.ring:SetSize(16,16);b.ring:SetPoint("LEFT",b,"LEFT",6,0)
    b.ring:SetTexture("Interface\\AddOns\\InterruptHighlight\\Media\\RadioRing")
    b.dot=b:CreateTexture(nil,"OVERLAY");b.dot:SetSize(8,8);b.dot:SetPoint("CENTER",b.ring,"CENTER")
    b.dot:SetTexture("Interface\\AddOns\\InterruptHighlight\\Media\\RadioDot");b.dot:SetVertexColor(.1,.85,1)
    b:SetText("");b.label=Text(b,L(key),30,-6,width-34)
    return b
end
local function Tip(self,key)
    local tooltip = Theme.GetTooltip(self, "ANCHOR_RIGHT")
    if tooltip then
        tooltip:SetText(L(key), nil, nil, nil, nil, true)
        Theme.ShowTooltip(tooltip)
    end
end
local function Tooltip(frame,key)
    frame:HookScript("OnEnter",function(self)Tip(self,key)end)
    frame:HookScript("OnLeave", Theme.HideTooltip)
end
local function Section(key,x,y,width,height)
    local f=CreateFrame("Frame",nil,panel);f:SetPoint("TOPLEFT",panel,"TOPLEFT",x,y);f:SetSize(width,height)
    Theme.PanelArt(f)
    local bg=f:CreateTexture(nil,"BACKGROUND");bg:SetAllPoints(f);bg:SetColorTexture(.04,.046,.052,.45)
    local line=f:CreateTexture(nil,"BORDER");line:SetPoint("TOPLEFT");line:SetPoint("TOPRIGHT");line:SetHeight(1);line:SetColorTexture(.23,.26,.29,1)
    f.heading=Text(f,L(key),20,-16,width-40,"GameFontHighlight");f.localeKey=key;f.heading:SetTextColor(.88,.91,.94)
    return f
end
local function InCombatMessage()
    if retail then IH:Print(L("Changes unavailable in combat"))
    else IH.Chat(L("Changes unavailable in combat")) end
end

local function SetGlowValue(field, value)
    if not retail then IH.SetGlowSetting(field, value); return end
    if field == "style" then IH:SetStyle(value)
    elseif field == "glowScale" then IH:SetGlowScale(value)
    elseif field == "color" then IH:SetColor(value.r, value.g, value.b)
    elseif field == "castStopColor" then IH:SetCastStopColor(value.r, value.g, value.b) end
    IH.UpdateOptions()
end

local retailToggles = retail and {
    enabled = IH.SetEnabled,
    onlyInRange = IH.SetOnlyInRange,
    highlightCooldownManager = IH.SetHighlightCooldownManager,
    enableCastStopHighlight = IH.SetCastStopHighlight,
    highlightPotentialCastStops = IH.SetHighlightPotentialCastStops,
    highlightCastStopInCooldownManager = IH.SetCastStopInCooldownManager,
}

local function Safe(callback)
    return function(...)
        if inCombat() then InCombatMessage();return end
        callback(...)
    end
end
local function Toggle(parent, key, x, y, width, field)
    local button = Button(parent, "", x, y, width, Safe(function()
        local value = not IH.db[field]
        if retail then
            retailToggles[field](IH, value)
        else
            IH.db[field] = value
            if field == cdmField or field == castCDMField then IH.RebuildCooldownManagerCache() end
            IH.UpdateRuntime()
        end
        IH.UpdateOptions()
    end))
    button.label = Text(button, L(key), 8, 0, width - 76)
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", button, "LEFT", 8, 0)
    button.label:SetJustifyV("MIDDLE")
    button.track = button:CreateTexture(nil, "ARTWORK")
    button.track:SetPoint("RIGHT", -7, 0)
    button.track:SetSize(54, 18)
    button.knob = button:CreateTexture(nil, "OVERLAY")
    button.knob:SetSize(10, 10)
    button.stateText = button:CreateFontString(nil, "OVERLAY")
    button.stateText:SetFontObject(Theme.Font("GameFontHighlightSmall"))
    button.stateText:SetPoint("CENTER", button.track, "CENTER", 0, 0)
    button.localeKey, button.field = key, field
    return button
end

local function PaintToggle(button, enabled)
    button.label:SetText(L(button.localeKey))
    button.knob:ClearAllPoints()
    local side = enabled and "RIGHT" or "LEFT"
    button.knob:SetPoint(side, button.track, side, enabled and -4 or 4, 0)
    button.stateText:ClearAllPoints()
    button.stateText:SetPoint("CENTER", button.track, "CENTER", enabled and -6 or 6, 0)
    button.stateText:SetText(L(enabled and "ON" or "OFF"))
    if enabled then
        button.track:SetColorTexture(.09, .32, .41, 1)
        button.knob:SetColorTexture(.62, .9, 1, 1)
    else
        button.track:SetColorTexture(.16, .17, .18, 1)
        button.knob:SetColorTexture(.55, .57, .59, 1)
    end
end

local function Slider(parent,key,field,y,low,high,step,percent)
    local title=Text(parent,"",20,y,280,"GameFontNormal")
    local s=CreateFrame("Slider",nil,parent)
    s:SetOrientation("HORIZONTAL")
    s:EnableMouse(true)
    s:SetPoint("TOPLEFT",parent,"TOPLEFT",26,y-27);s:SetSize(264,16);s:SetMinMaxValues(low,high);s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(3)
    track:SetColorTexture(.27, .30, .32, 1)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(.68, .88, .93, 1)
    thumb:SetSize(10, 14)
    s:SetThumbTexture(thumb)
    s:SetScript("OnValueChanged",function(_,value)
        if syncing or inCombat() then return end
        value=math.floor(value/step+.5)*step
        SetGlowValue(field,percent and value/100 or value)
    end)
    s.fill=s:CreateTexture(nil,"ARTWORK");s.fill:SetColorTexture(.1,.65,.85,1);s.fill:SetPoint("LEFT",s,"LEFT",0,0);s.fill:SetHeight(3)
    return {slider=s,title=title,key=key,field=field,percent=percent}
end
local pickerSession, hookedPicker, pendingColor

local function OwnsPicker(session)
    return session and pickerSession == session and session.frame.swatchFunc == session.swatch
end

local function RestorePickerLayer(session)
    if not session.layerRaised then return end
    session.layerRaised = nil
    if session.frame:GetFrameStrata() == "FULLSCREEN_DIALOG"
        and session.frame:GetFrameLevel() == session.raisedLevel then
        session.frame:SetFrameStrata(session.strata)
        session.frame:SetFrameLevel(session.level)
    end
end

local function RestoreColor(session)
    if IH.db ~= session.db then return end
    if inCombat() then
        IH.db[session.field] = session.old
        pendingColor = session
        IH.UpdateOptions()
    else
        SetGlowValue(session.field, session.old)
    end
end

function IH.CloseOptionsPicker(rollback)
    local session = pickerSession
    local owns = OwnsPicker(session)
    local shown = owns and session.frame:IsShown()
    pickerSession = nil
    if not session then return end
    RestorePickerLayer(session)
    if shown then
        if HideUIPanel then HideUIPanel(session.frame) else session.frame:Hide() end
        if rollback then RestoreColor(session) end
    end
end

local function OpenColorPicker(field)
    if inCombat() or not panel or not panel:IsShown() then return end
    local picker = ColorPickerFrame
    if picker and picker:IsShown() then return end
    if not picker or type(picker.SetupColorPickerAndShow) ~= "function" then
        if retail then IH:Print(L("Color picker unavailable")) else IH.Chat(L("Color picker unavailable")) end
        return
    end
    local color = IH.db[field]
    local session = {frame = picker, db = IH.db, field = field, old = {r = color.r, g = color.g, b = color.b}}
    pickerSession = session
    local function Valid()
        return OwnsPicker(session) and IH.db == session.db and panel:IsShown()
    end
    session.swatch = function()
        if not Valid() or inCombat() then return end
        local r, g, b = IH.CallMacroAPI(picker.GetColorRGB, picker)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            SetGlowValue(field, {r = r, g = g, b = b})
        end
    end
    if hookedPicker ~= picker then
        picker:HookScript("OnHide", function(self)
            if pickerSession and pickerSession.frame == self then
                -- Classic runs the native OK/Cancel callback after hiding.
                RestorePickerLayer(pickerSession)
            end
        end)
        hookedPicker = picker
    end
    session.strata, session.level = picker:GetFrameStrata(), picker:GetFrameLevel()
    picker:SetupColorPickerAndShow({
        r = color.r, g = color.g, b = color.b, hasOpacity = false,
        swatchFunc = session.swatch,
        cancelFunc = function()
            if not Valid() then return end
            RestorePickerLayer(session)
            pickerSession = nil
            RestoreColor(session)
        end,
    })
    if OwnsPicker(session) and picker:IsShown() and type(session.strata) == "string" then
        session.layerRaised = true
        picker:SetFrameStrata("FULLSCREEN_DIALOG")
        session.raisedLevel = math.max(session.level, panel:GetFrameLevel() + 40)
        picker:SetFrameLevel(session.raisedLevel)
    end
end
local function ConfirmReset()
    if inCombat() then return end
    if not resetPanel then
        resetPanel=CreateFrame("Frame","InterruptHighlightResetPanel",panel)
        resetPanel:SetPoint("CENTER",panel,"CENTER");IH.DecoratePanel(resetPanel,340,145);resetPanel:SetFrameLevel(panel:GetFrameLevel()+20)
        resetPanel.title=Text(resetPanel,"",18,-20,304,"GameFontNormal")
        resetPanel.note=Text(resetPanel,"",18,-58,304)
        resetPanel.yes=Button(resetPanel,"Confirm reset",18,-99,145,Safe(function()
            local command = retail and SlashCmdList.INTERRUPTHIGHLIGHT or SlashCmdList.INTERRUPTHIGHLIGHTFOREVER
            command("reset");resetPanel:Hide()
        end))
        resetPanel.no=Button(resetPanel,"Cancel",177,-99,145,function()resetPanel:Hide()end)
        if type(UISpecialFrames)=="table" then table.insert(UISpecialFrames,"InterruptHighlightResetPanel") end
    end
    resetPanel.title:SetText(L("Reset all preferences?"));resetPanel.note:SetText(L("Your macros are kept."))
    resetPanel.yes:SetText(L("Confirm reset"));resetPanel.no:SetText(L("Cancel"));resetPanel:Show()
end
local function UpdateSwatches()
    if not controls then return end
    for field, swatch in pairs(controls.swatches) do
        local color = IH.db[field]
        swatch:SetColorTexture(color.r, color.g, color.b, 1)
    end
end
if retail then
    IH.UpdateColorSwatch = UpdateSwatches
    IH.UpdateCastStopColorSwatch = UpdateSwatches
end

function IH.UpdateOptions()
    if not panel or not IH.db then return end
    if not retail and IH.minimapButton then
        if IH.db.showMinimap then IH.minimapButton:Show() else IH.minimapButton:Hide() end
    end
    if not panel:IsVisible() then return end
    if pickerSession and IH.db ~= pickerSession.db then IH.CloseOptionsPicker(false) end
    syncing=true
    Theme.Apply(panel)
    local requested = Theme.Requested()
    for _, button in ipairs(controls.themes) do
        button:SetText(L(button.localeKey))
        IH.MarkSelection(button, button.theme == requested)
    end
    for _,section in ipairs(controls.sections) do section.heading:SetText(L(section.localeKey)) end
    for _,c in ipairs(controls.checks) do PaintToggle(c, IH.db[c.field]) end
    for _,b in ipairs(controls.buttons) do b:SetText(L(b.localeKey)) end
    controls.styleHeading:SetText(L("Glow style"))
    controls.description:SetText(L("Create focus-first macros and drag them to your action bar."))
    for _,c in ipairs(controls.sliders) do
        local value=IH.db[c.field];local shown=c.percent and math.floor(value*100+.5) or value
        c.slider:SetValue(shown);local low,high=c.percent and 0 or 1,c.percent and 150 or 8;c.slider.fill:SetWidth(math.max(1,264*(shown-low)/(high-low)));c.title:SetText(L(c.key)..": "..shown..(c.percent and "%" or " px"))
    end
    local c = controls.sliders[2]
    if c then
        local _, thick = IH.GlowCapabilities()
        c.slider:SetShown(thick)
        c.title:SetShown(thick)
    end
    for _, slider in ipairs(controls.sliders) do
        if inCombat() then slider.slider:Disable() else slider.slider:Enable() end
    end

    for _, b in ipairs(controls.styleChoices) do
        b.label:SetText(L(b.shortLabel))
        IH.MarkSelection(b, b.style == IH.db.style)
    end
    for _, b in ipairs(controls.modes) do
        b.label:SetText(L(b.localeKey))
        IH.MarkSelection(b, IH.db[modeField] == b.mode)
    end
    local language = IH.db.language or "enUS"
    for _, b in ipairs(controls.languages) do IH.MarkSelection(b, language == b.language) end
    if panel:IsVisible() then IH.RefreshStyleSamples(controls.samples) end
    UpdateSwatches()
    syncing=false
end
if retail then IH.RefreshPanel = IH.UpdateOptions end

local function ColorControl(parent, key, x, y, width, field)
    local function Open() OpenColorPicker(field) end
    local button = Button(parent, key, x, y, width, Open)
    controls.buttons[#controls.buttons + 1] = button
    local swatchButton = Button(parent, "", x + width + 6, y, 26, Open)
    local swatch = swatchButton:CreateTexture(nil, "ARTWORK")
    swatch:SetPoint("TOPLEFT", 3, -3)
    swatch:SetPoint("BOTTOMRIGHT", -3, 3)
    controls.swatches[field] = swatch
    Tooltip(swatchButton, key)
end

function IH.CreateOptions()
    if panel then return end
    panel=CreateFrame("Frame","InterruptHighlightOptionsPanel",UIParent)
    panel:Hide()
    panel:SetPoint("CENTER",UIParent,"CENTER");IH.DecoratePanel(panel,820,594)
    controls={buttons={},modes={},styleChoices={},themes={},swatches={}}
    Theme.HeaderIcon(panel)
    Text(panel,"Interrupt Highlight",86,-13,185,"GameFontHighlightLarge")
    Text(panel,IH.version,273,-16,108)
    Theme.CloseButton(panel)
    for i, choice in ipairs({
        {"AUTOMATIC", "Automatic"}, {"STANDARD", "Standard"}, {"FOREVER", "Forever"},
    }) do
        local button = Button(panel, choice[2], 455+(i-1)*97, -8, 92, Safe(function()
            Theme.Set(choice[1])
            IH.UpdateOptions()
        end))
        button.theme = choice[1]
        controls.themes[i] = button
        if choice[1] == "AUTOMATIC" then Tooltip(button, "Automatic uses Standard on Retail and the Forever theme on Forever.") end
    end
    local left = Section("Detection",80,-65,320,286)
    local right = Section("Glow appearance",420,-65,320,286)
    local cast = Section("Cast Stop (stuns)",80,-359,660,88)
    local focus = Section("Focus macros",80,-455,660,77)
    controls.sections={left,right,cast,focus}
    controls.checks={
        Toggle(left,"Enable highlighting",20,-43,280,"enabled"),
        Toggle(left,"Only in range",20,-78,280,"onlyInRange"),
        Toggle(left,"Highlight Cooldown Manager",20,-113,280,cdmField),
        Toggle(cast,"Enable Cast Stop",20,-45,198,"enableCastStopHighlight"),
        Toggle(cast,"Potential Cast Stops",231,-45,198,"highlightPotentialCastStops"),
        Toggle(cast,"Cast Stop in CDM",442,-45,198,castCDMField),
    }
    Tooltip(controls.checks[5], "Highlight casts when stun susceptibility is unknown.")
    Tooltip(controls.checks[6], "Requires Highlight Cooldown Manager.")
    for i, mode in ipairs({targetMode, allMode}) do
        local key = mode == targetMode and "Target only" or "All visible enemies"
        local button = Radio(left,key,20,-160-(i-1)*35,280,Safe(function()
            if retail then IH:SetMode(mode)
            else IH.db[modeField] = mode; IH.UpdateRuntime() end
            IH.UpdateOptions()
        end))
        button.mode = mode
        controls.modes[i] = button
    end
    controls.languages={}
    for i,language in ipairs({"plPL","enUS"}) do
        local b=Button(left,"",20+(i-1)*144,-245,136,Safe(function()IH.SetLanguage(language)end))
        b:SetText(language=="plPL" and "PL · Polski" or "EN · English");b.language=language;controls.languages[i]=b
    end
    controls.samples={}
    for i,style in ipairs({"CLASSIC","MODERN","ASSISTED"}) do
        local b=Radio(right,"",20+(i-1)*96,-59,88,Safe(function()SetGlowValue("style",style)end))
        b:SetHeight(81);b.style=style;b.shortLabel=({"Classic","Modern","Assisted"})[i]
        b.ring:ClearAllPoints();b.ring:SetPoint("TOPLEFT",b,"TOPLEFT",4,-4)
        b.label:ClearAllPoints();b.label:SetPoint("TOPLEFT",b,"TOPLEFT",4,-59);b.label:SetWidth(80);b.label:SetJustifyH("CENTER")
        controls.styleChoices[i]=b
        local sample=CreateFrame("Frame",nil,b);sample:SetSize(30,30);sample:SetPoint("TOP",b,"TOP",0,-19)
        sample:EnableMouse(false)
        local icon=sample:CreateTexture(nil,"ARTWORK");icon:SetAllPoints(sample);icon:SetTexture("Interface\\Icons\\Spell_Nature_EarthShock")
        sample.sampleStyle=style;controls.samples[i]=sample
    end
    controls.styleHeading=Text(right,L("Glow style"),20,-40,280)
    controls.sliders={Slider(right,"Size","glowScale",-147,0,150,1,true)}
    if IH.GlowCapabilities then
        controls.sliders[2]=Slider(right,"Thickness","glowThickness",-195,1,8,1,false)
        Tooltip(controls.sliders[2].slider,"Fixed texture thickness; adjustable only for border fallback.")
    end
    ColorControl(right,"Choose color",20,-247,141,"color")
    ColorControl(cast,"Cast Stop color",434,-9,174,"castStopColor")
    local preview = Button(right,"Preview",202,-247,98,Safe(function()
        if retail then IH:TestGlow() else IH.PreviewGlow() end
    end))
    controls.buttons[#controls.buttons + 1] = preview
    Tooltip(preview, "Preview glow")
    controls.description=Text(focus,"",14,-38,436)
    controls.buttons[#controls.buttons + 1]=Button(focus,"Open generator",464,-35,181,Safe(function()
        panel:Hide();IH.ToggleMacroOptions(true)
    end))
    controls.buttons[#controls.buttons + 1]=Button(panel,"Scan action bars",80,-550,240,Safe(function()
        if retail then IH:RequestFullButtonScan(true) else IH.ScanActionSlots("GUI") end
    end))
    controls.buttons[#controls.buttons + 1]=Button(panel,"Reset preferences",500,-550,240,ConfirmReset)
    local fitShow=panel:GetScript("OnShow")
    panel:SetScript("OnShow",function(self)if fitShow then fitShow(self) end;IH.UpdateOptions() end)
    panel:SetScript("OnHide",function()
        IH.HideStyleSamples(controls.samples)
        if resetPanel then resetPanel:Hide() end
        IH.CloseOptionsPicker(true)
    end)
    panel:RegisterEvent("PLAYER_REGEN_DISABLED");panel:RegisterEvent("PLAYER_REGEN_ENABLED")
    local fit=panel:GetScript("OnEvent")
    panel:SetScript("OnEvent",function(self,event)
        if fit then fit(self,event) end
        if event=="PLAYER_REGEN_DISABLED" then
            if resetPanel then resetPanel:Hide() end
            IH.CloseOptionsPicker(true)
        elseif event=="PLAYER_REGEN_ENABLED" and pendingColor then
            local session = pendingColor
            pendingColor = nil
            if IH.db == session.db then SetGlowValue(session.field, IH.db[session.field]) end
        end
        if panel:IsShown() then IH.UpdateOptions() end
    end)
    if type(UISpecialFrames)=="table" then table.insert(UISpecialFrames,panel:GetName()) end
    IH.UpdateOptions()
end

function IH.ToggleOptions(open)
    if inCombat() then InCombatMessage();return end
    if not panel then IH.CreateOptions() end
    if open then panel:Show() else panel:SetShown(not panel:IsShown()) end
end
