local _, IH = ...
if not IH.client then return end
local unpack = unpack or table.unpack
local Theme = {}
IH.UITheme = Theme

local media = "Interface\\AddOns\\InterruptHighlight\\Media\\"
local windows = {}
local panels, buttons = {}, {}
local choices = { STANDARD = true, FOREVER = true, AUTOMATIC = true }
local border = {.25, .28, .31, 1}
local accent = {.20, .48, .57, 1}
local hoverBorder = {.39, .42, .45, 1}

local retail = IH.client == "Retail"
local fonts = {}
local polishTooltip

local function UsePolishFont()
    return retail and IH.db and IH.db.language == "plPL"
end

local function UpdateFont(font, base)
    font:CopyFontObject(base)
    if UsePolishFont() then
        local _, size, flags = base:GetFont()
        local outlineFlags = {}
        for flag in (flags or ""):gmatch("[^,%s]+") do
            if flag ~= "SLUG" then outlineFlags[#outlineFlags + 1] = flag end
        end
        font:SetFont(media .. "SourceSansPro-Regular.ttf", size, table.concat(outlineFlags, ", "))
    end
end

function Theme.Font(name)
    local base = _G[name]
    if not retail then return base end
    local font = fonts[name]
    if not font then
        font = CreateFont("InterruptHighlight" .. name)
        fonts[name] = font
        UpdateFont(font, base)
    end
    return font
end

function Theme.RefreshFonts()
    for name, font in pairs(fonts) do UpdateFont(font, _G[name]) end
end

function Theme.GetTooltip(owner, anchor)
    local tooltip = GameTooltip
    if UsePolishFont() then
        if not polishTooltip then
            polishTooltip = CreateFrame("GameTooltip", "InterruptHighlightTooltip", UIParent, "GameTooltipTemplate")
        end
        tooltip = polishTooltip
    end
    if tooltip then tooltip:SetOwner(owner, anchor) end
    return tooltip
end

function Theme.ShowTooltip(tooltip)
    if tooltip == polishTooltip then
        for i = 1, tooltip:NumLines() do
            local line = _G[tooltip:GetName() .. "TextLeft" .. i]
            if line then line:SetFontObject(Theme.Font(i == 1 and "GameTooltipHeaderText" or "GameTooltipText")) end
        end
    end
    tooltip:Show()
end

function Theme.HideTooltip(owner)
    if polishTooltip and polishTooltip:IsOwned(owner) then polishTooltip:Hide() end
    if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

function Theme.Requested()
    local value = IH.db and IH.db.uiTheme
    return type(value) == "string" and choices[value] and value or "STANDARD"
end

function Theme.Apply(window)
    local shell = window.ihShell
    local requested = Theme.Requested()
    local forever = requested == "FOREVER" or (requested == "AUTOMATIC" and IH.client == "Forever")
    if forever and not shell.loaded then
        local body = shell.art[1]:SetTexture(media .. "IHForeverShell")
        local left = shell.art[2]:SetTexture(media .. "IHForeverCorner")
        local right = shell.art[3]:SetTexture(media .. "IHForeverCorner")
        local crest = shell.crest:SetTexture(media .. "IHForeverCrest")
        local shade = shell.shade:SetTexture(media .. "IHHeaderShade")
        shell.loaded = body ~= false and left ~= false and right ~= false and shade ~= false and crest ~= false
    end
    forever = forever and shell.loaded == true
    shell.effective = forever and "FOREVER" or "STANDARD"
    for _, region in ipairs(shell.art) do
        if forever then region:Show() else region:Hide() end
    end
    shell.line:SetColorTexture(.20, .39, .45, forever and .55 or .55)
    for _, edge in ipairs(shell.edges) do
        if forever then edge:SetColorTexture(.39, .33, .23, .8)
        else edge:SetColorTexture(unpack(border)) end
    end
end

function Theme.Refresh()
    for _, window in ipairs(windows) do Theme.Apply(window) end
    for _, entry in ipairs(panels) do
        local root = entry.root
        if type(root.ihShell) == "table" and root.ihShell.effective == "FOREVER" and entry.loaded then entry.art:Show() else entry.art:Hide() end
    end
    for _, button in ipairs(buttons) do
        local root = button.ihRoot
        if type(root.ihShell) == "table" and root.ihShell.effective == "FOREVER" and button.ihArtLoaded then button.ihArt:Show() else button.ihArt:Hide() end
    end
end

local function Root(frame)
    local root = frame
    while root and type(root.ihShell) ~= "table" do root = root:GetParent() end
    return root or windows[#windows] or frame
end
function Theme.HeaderIcon(frame)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30,30);icon:SetPoint("TOPLEFT",frame,"TOPLEFT",48,-6)
    icon:SetTexture(media .. "icon-forever")
    frame.ihHeaderIcon = icon
end
function Theme.PanelArt(frame)
    local art = frame:CreateTexture(nil,"BACKGROUND",nil,1)
    art:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    art:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)
    local loaded = art:SetTexture(media .. "IHForeverPanel") ~= false
    panels[#panels+1] = {root=Root(frame),art=art,loaded=loaded}
    frame.ihPanelArt = art
    frame.ihContentInset = 20
    art:Hide()
end

function Theme.Set(value)
    if not IH.db or type(value) ~= "string" or not choices[value] then return end
    IH.db.uiTheme = value
    Theme.Refresh()
end

local function Edges(frame, layer)
    local edges = {}
    for i, points in ipairs({
        {"TOPLEFT", "TOPRIGHT"}, {"BOTTOMLEFT", "BOTTOMRIGHT"},
        {"TOPLEFT", "BOTTOMLEFT"}, {"TOPRIGHT", "BOTTOMRIGHT"},
    }) do
        local line = frame:CreateTexture(nil, layer)
        line:SetPoint(points[1])
        line:SetPoint(points[2])
        if i <= 2 then line:SetHeight(1) else line:SetWidth(1) end
        edges[i] = line
    end
    return edges
end

local function PaintButton(button)
    local fill = button.ihFill
    local color = button.selected and accent or border
    local alpha = 1
    if button.ihDisabled then
        fill:SetColorTexture(.08, .09, .10, .8)
        color = border
        alpha = .48
    elseif button.ihPressed then
        fill:SetColorTexture(.045, .05, .055, .98)
    elseif button.ihHover then
        fill:SetColorTexture(.15, .16, .17, .96)
        if not button.selected then color = hoverBorder end
    else
        fill:SetColorTexture(.085, .093, .10, .9)
    end
    for _, edge in ipairs(button.foreverEdges) do edge:SetColorTexture(unpack(color)) end
    button:SetAlpha(alpha)
end

function IH.StyleButton(button)
    button.selected, button.ihDisabled, button.ihHover, button.ihPressed = false, false, false, false
    button.ihFill = button:CreateTexture(nil, "BACKGROUND")
    button.ihFill:SetAllPoints(button)
    button.foreverEdges = Edges(button, "OVERLAY")
    button:HookScript("OnEnter", function(self) self.ihHover = true; PaintButton(self) end)
    button:HookScript("OnLeave", function(self)
        self.ihHover, self.ihPressed = false, false
        PaintButton(self)
    end)
    button:HookScript("OnMouseDown", function(self) self.ihPressed = true; PaintButton(self) end)
    button:HookScript("OnMouseUp", function(self) self.ihPressed = false; PaintButton(self) end)
    button:HookScript("OnHide", function(self)
        self.ihHover, self.ihPressed = false, false
        PaintButton(self)
    end)
    button.ihRoot = Root(button)
    button.ihArt = button:CreateTexture(nil,"BACKGROUND",nil,1)
    button.ihArt:SetAllPoints(button)
    button.ihArtLoaded = button.ihArt:SetTexture(media .. "IHForeverButton") ~= false
    button.ihArt:Hide()
    buttons[#buttons+1] = button
    PaintButton(button)
end

function Theme.SetButtonEnabled(button, enabled)
    button.ihDisabled = not enabled
    if enabled then button:Enable() else button:Disable() end
    PaintButton(button)
end

function IH.MarkSelection(button, active)
    button.selected = active
    if type(button.dot) == "table" or type(button.dot) == "userdata" then button.dot:SetAlpha(active and 1 or 0) end
    PaintButton(button)
end

local function Strip(frame, top, inset, height, shade)
    local strip = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    local anchor = top and "TOP" or "BOTTOM"
    local y = shade and -12 or 0
    strip:SetPoint(anchor .. "LEFT", inset, y)
    strip:SetPoint(anchor .. "RIGHT", -inset, y)
    strip:SetHeight(height)
    if not shade then strip:SetColorTexture(.06, .07, .08, .58) end
    return strip
end

function IH.DecoratePanel(frame, width, height)
    frame:SetSize(width, height)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

    local base = frame:CreateTexture(nil, "BACKGROUND")
    base:SetAllPoints(frame)
    base:SetColorTexture(.074, .08, .087, 1)
    local body = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    body:SetAllPoints(frame)
    local left = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    left:SetPoint("BOTTOMLEFT")
    left:SetSize(13.2, 13.2)
    local right = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    right:SetPoint("BOTTOMRIGHT")
    right:SetTexCoord(1, 0, 0, 1)
    right:SetSize(13.2, 13.2)
    local shade = Strip(frame, true, 12, 25, true)
    local art = {body, left, right, shade,
        Strip(frame, true, 12, 12), Strip(frame, false, 22, 22)}
    for _, side in ipairs({"LEFT", "RIGHT"}) do
        local band = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
        band:SetPoint("TOP" .. side, 0, -12)
        band:SetPoint("BOTTOM" .. side, 0, 22)
        band:SetWidth(12)
        band:SetColorTexture(.06, .07, .08, .50)
        art[#art + 1] = band
        local cap = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
        cap:SetPoint("TOP" .. side)
        cap:SetSize(12, 12)
        cap:SetColorTexture(.06, .07, .08, .58)
        art[#art + 1] = cap
    end
    local crest = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    crest:SetPoint("TOP", frame, "TOP", 0, -2)
    crest:SetSize(78.75, 38.28)
    art[#art + 1] = crest
    local line = frame:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", 12, -42)
    line:SetPoint("TOPRIGHT", -12, -42)
    line:SetHeight(1)
    frame.ihShell = {art = art, shade = shade, crest = crest, edges = Edges(frame, "BORDER"), line = line}
    windows[#windows + 1] = frame

    local function Fit()
        local w, h = UIParent:GetWidth(), UIParent:GetHeight()
        if type(w) == "number" and type(h) == "number" and w > 32 and h > 32 then
            frame:SetScale(math.min(1, (w - 32) / width, (h - 96) / height))
        end
    end
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:SetScript("OnEvent", Fit)
    frame:SetScript("OnShow", function() Fit(); Theme.Refresh() end)
    Fit()
    Theme.Apply(frame)
end

function Theme.CloseButton(panel)
    local close = CreateFrame("Button", nil, panel)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -48, -9)
    close:SetNormalFontObject(Theme.Font("GameFontHighlightSmall"))
    close:SetText("×")
    close:SetScript("OnClick", function() panel:Hide() end)
    IH.StyleButton(close)
end
