local _, IH = ...
if IH.client ~= "Retail" then return end

IH.styles = {
    CLASSIC = "Classic WoW Glow",
    MODERN = "Modern WoW Glow",
    ASSISTED = "Blizzard Assisted Highlight",
}

local overlays, interruptButtonsBySpell, castStopButtonsBySpell = {}, {}, {}
local castStopRecords, unboundInterruptButtons = {}, {}
local activeRuntime, wantedRuntime = {}, {}
local activePreview, wantedPreview = {}, {}
local candidateButtons, candidateSet, interruptRecords, macroCandidateRecords = {}, {}, {}, {}
local fullScanQueued = false
local testOverrideUntil = 0
local testButtons = {}
local buttonSlots = {}
local buttonSpells = {}
local templateMacroButtons = {}
local spellFallbackTargets = {}
local rangeSpellIDs = {}
local rangeActionSlots = {}
local enabledRangeSpellIDs = {}
local lastRangeSource

local function SetRangeSource(source)
    if source == lastRangeSource then return end
    lastRangeSource = source
    IH.lastRangeSource = source
end

local function Public(value)
    return not (issecretvalue and issecretvalue(value))
        and not (canaccessvalue and not canaccessvalue(value))
end

local function PublicActionInfo(slot)
    local ok, kind, value, subtype = pcall(GetActionInfo, slot)
    if ok and Public(kind) and Public(value) and Public(subtype) then return kind, value, subtype end
end

local function ActionFromButton(button)
    local action = button and button.action
    if not Public(action) then return end
    if action == nil and button and button.GetAttribute then
        local ok, value = pcall(button.GetAttribute, button, "action")
        if ok then action = value end
    end
    if not Public(action) then return end
    local ok, numericAction = pcall(tonumber, action)
    if not ok then return nil end
    action = numericAction
    if action and action > 0 then return action end
end

local function SpellFromAction(action, macroNames)
    local actionType, id, subtype = PublicActionInfo(action)
    if actionType == "spell" then
        if type(id) == "number" and id > 0 and id < math.huge and id % 1 == 0 then return id end
        return
    end
    if actionType ~= "macro" then return end
    if subtype == "spell" then
        if type(id) ~= "number" or id <= 0 or id >= math.huge or id % 1 ~= 0 then return end
        local recognized, strict
        if IH.ResolveMacroSpellForActionLabel then recognized, strict = IH:ResolveMacroSpellForActionLabel(action, id, macroNames) end
        if recognized then return recognized, strict end
        return
    end
    if subtype ~= nil and subtype ~= "macro" then return end
    if type(id) ~= "number" or id < 1 or id >= math.huge or id % 1 ~= 0 then return end
    local templateSpellID = IH.RecognizeGeneratedSpellForMacro and IH:RecognizeGeneratedSpellForMacro(id)
    if templateSpellID then return templateSpellID, true end
    local spellID = IH.MacroAssociation(id)
    if type(spellID) == "number" and spellID > 0 and spellID < math.huge and spellID % 1 == 0 then return spellID end
end

local function IsActionButton(frame)
    if not frame then return false end
    if not ActionFromButton(frame) then return false end
    if not frame.GetObjectType then return true end
    local ok, objectType = pcall(frame.GetObjectType, frame)
    return not ok or objectType == "CheckButton" or objectType == "Button"
end

local function AddCandidate(button)
    if IsActionButton(button) and not candidateSet[button] then
        candidateSet[button] = true
        candidateButtons[#candidateButtons + 1] = button
    end
end

local STANDARD_BUTTONS = {
    { "ActionButton", 12 }, { "MultiBarBottomLeftButton", 12 },
    { "MultiBarBottomRightButton", 12 }, { "MultiBarRightButton", 12 },
    { "MultiBarLeftButton", 12 }, { "MultiBar5Button", 12 },
    { "MultiBar6Button", 12 }, { "MultiBar7Button", 12 },
    { "PetActionButton", 10 }, { "StanceButton", 10 },
}

local function AddStandardButtons()
    for _, definition in ipairs(STANDARD_BUTTONS) do
        for index = 1, definition[2] do AddCandidate(_G[definition[1] .. index]) end
    end
end

local function IsInterruptSlot(slot, spellID)
    if C_ActionBar and C_ActionBar.IsInterruptAction then
        local ok, result = pcall(C_ActionBar.IsInterruptAction, slot)
        if ok and Public(result) and result == true then return true end
    end
    return spellID and IH.interruptSpells and IH.interruptSpells[spellID] or false
end

local function IndexButton(index, spellID, button)
    local list = index[spellID]
    if not list then list = {}; index[spellID] = list end
    list[#list + 1] = button
end

local function RebuildRecords()
    wipe(interruptButtonsBySpell)
    wipe(castStopButtonsBySpell)
    wipe(castStopRecords)
    wipe(unboundInterruptButtons)
    wipe(interruptRecords)
    wipe(macroCandidateRecords)
    local macroNames
    for _, button in ipairs(candidateButtons) do
        buttonSlots[button], buttonSpells[button], templateMacroButtons[button] = nil, nil, nil
        local slot = ActionFromButton(button)
        if slot then
            buttonSlots[button] = slot
            local actionType, directSpellID, subtype = PublicActionInfo(slot)
            if actionType == "macro" and subtype == "spell" and macroNames == nil then
                macroNames = IH.IndexMacroNames() or false
            end
            local spellID, templateMacro = SpellFromAction(slot, macroNames)
            buttonSpells[button] = spellID
            templateMacroButtons[button] = templateMacro and true or nil
            local castStop = spellID and IH.additionalMacroCastStops and IH.additionalMacroCastStops[spellID]
            local runtimeCastStop, isCastStop
            if IH.ResolveRuntimeCastStop then
                runtimeCastStop, isCastStop = IH:ResolveRuntimeCastStop(spellID)
                if not spellID and actionType == "macro" and subtype == "spell" then
                    local _, advertisedCastStop = IH:ResolveRuntimeCastStop(directSpellID)
                    isCastStop = advertisedCastStop
                end
            end
            if runtimeCastStop and runtimeCastStop.available then
                local canonicalID = runtimeCastStop.canonicalID
                castStopRecords[#castStopRecords + 1] = {
                    button = button, slot = slot, category = runtimeCastStop.category,
                    canonicalID = canonicalID, effectiveID = runtimeCastStop.effectiveID,
                    spellID = spellID,
                }
                IndexButton(castStopButtonsBySpell, canonicalID, button)
            end
            local ability = IH.ResolveRuntimeInterrupt and IH:ResolveRuntimeInterrupt(spellID)
            local nativeEligible = actionType ~= nil and (actionType ~= "macro" or spellID ~= nil)
            if not (castStop or isCastStop) and (ability or (nativeEligible and IsInterruptSlot(slot, spellID))) then
                interruptRecords[#interruptRecords + 1] = {
                    button = button, slot = slot, spellID = spellID, ownedMacro = templateMacro,
                    category = "TRUE_INTERRUPT", canonicalID = ability and ability.canonicalID,
                    effectiveID = ability and ability.effectiveID,
                }
                if ability then
                    IndexButton(interruptButtonsBySpell, ability.canonicalID, button)
                elseif not spellID or not (IH.interruptSpells and IH.interruptSpells[spellID]) then
                    unboundInterruptButtons[#unboundInterruptButtons + 1] = button
                end
            end

            -- This is intentionally independent from interruptRecords. Every
            -- cached action button is inspected directly, including actions
            -- for which C_ActionBar.IsInterruptAction returns false.
            if castStop then
                macroCandidateRecords[#macroCandidateRecords + 1] = {
                    button = button, slot = slot, spellID = spellID,
                    castStopType = castStop.category, label = castStop.label,
                }
            end
        end
    end
    IH.cachedActionButtons = #candidateButtons
    IH.interruptRecords = interruptRecords
    IH.castStopRecords = castStopRecords
    IH.macroCandidateRecords = macroCandidateRecords
    if IH.RefreshDetectedAbilities then IH:RefreshDetectedAbilities() end
end

local function AddPulse(frame, texture, duration)
    local group = texture:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0.48); alpha:SetToAlpha(1); alpha:SetDuration(duration or 0.5)
    frame.animation = group
end

local function AddFlipBook(frame, texture, duration, rows, columns, frames, frameWidth, frameHeight)
    local group = texture:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local flip = group:CreateAnimation("FlipBook")
    local ok = pcall(function()
        flip:SetDuration(duration)
        flip:SetOrder(1)
        flip:SetFlipBookRows(rows)
        flip:SetFlipBookColumns(columns)
        flip:SetFlipBookFrames(frames)
        if frameWidth and flip.SetFlipBookFrameWidth then flip:SetFlipBookFrameWidth(frameWidth) end
        if frameHeight and flip.SetFlipBookFrameHeight then flip:SetFlipBookFrameHeight(frameHeight) end
    end)
    if ok then frame.animation = group; return true end
    AddPulse(frame, texture, 0.5)
    return false
end

local function TryAtlas(texture, atlas)
    local ok = pcall(texture.SetAtlas, texture, atlas, false)
    return ok and texture:GetTexture() ~= nil
end

local function AddFallbackBorder(frame)
    frame.textures = {}
    for i = 1, 4 do
        local line = frame:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(1, 1, 1, 1)
        frame.textures[i] = line
    end
    frame.textures[1]:SetPoint("TOPLEFT", -4, 4); frame.textures[1]:SetPoint("TOPRIGHT", 4, 4); frame.textures[1]:SetHeight(4)
    frame.textures[2]:SetPoint("BOTTOMLEFT", -4, -4); frame.textures[2]:SetPoint("BOTTOMRIGHT", 4, -4); frame.textures[2]:SetHeight(4)
    frame.textures[3]:SetPoint("TOPLEFT", -4, 4); frame.textures[3]:SetPoint("BOTTOMLEFT", -4, -4); frame.textures[3]:SetWidth(4)
    frame.textures[4]:SetPoint("TOPRIGHT", 4, 4); frame.textures[4]:SetPoint("BOTTOMRIGHT", 4, -4); frame.textures[4]:SetWidth(4)
    AddPulse(frame, frame.textures[1], 0.42)
end

local function UpdateOverlayGeometry(frame)
    if not frame or not frame.button then return end
    local scale = tonumber(IH.db and IH.db.glowScale) or 1
    scale = math.max(0, math.min(1.5, scale))
    local width = math.max(frame.button:GetWidth(), 36)
    local height = math.max(frame.button:GetHeight(), 36)
    if frame.mainTexture then
        frame.mainTexture:SetSize(width * frame.baseSize * scale, height * frame.baseSize * scale)
    elseif frame.atlasFallback then
        -- Keep the real fallback border at four pixels; only its footprint moves.
        local x = math.max(0.5, 4 + width * frame.baseSize * (scale - 1) * 0.5)
        local y = math.max(0.5, 4 + height * frame.baseSize * (scale - 1) * 0.5)
        for _, texture in ipairs(frame.textures) do texture:ClearAllPoints() end
        frame.textures[1]:SetPoint("TOPLEFT", -x, y); frame.textures[1]:SetPoint("TOPRIGHT", x, y)
        frame.textures[2]:SetPoint("BOTTOMLEFT", -x, -y); frame.textures[2]:SetPoint("BOTTOMRIGHT", x, -y)
        frame.textures[3]:SetPoint("TOPLEFT", -x, y); frame.textures[3]:SetPoint("BOTTOMLEFT", -x, -y)
        frame.textures[4]:SetPoint("TOPRIGHT", x, y); frame.textures[4]:SetPoint("BOTTOMRIGHT", x, -y)
    end
end

local function CreateOverlay(button, style, parent)
    local frame = CreateFrame("Frame", nil, parent or button)
    frame:SetAllPoints(button)
    frame:SetFrameLevel(button:GetFrameLevel() + 8)
    frame.textures = {}
    frame.button = button
    frame.baseSize = style == "CLASSIC" and 1.20 or 1.65

    if style == "CLASSIC" then
        local texture = frame:CreateTexture(nil, "OVERLAY")
        texture:SetPoint("CENTER")
        texture:SetTexture("Interface\\SpellActivationOverlay\\IconAlertAnts")
        frame.textures[1] = texture
        frame.mainTexture = texture
        -- IconAlertAnts is a 256x256 sheet containing 22 used 48x48 cells
        -- arranged in five columns. Explicit cell dimensions are essential:
        -- a naive 256/5 split includes sheet padding and bleeds adjacent cells.
        frame.flipBookReady = AddFlipBook(frame, texture, 0.37, 5, 5, 22, 48, 48)
    else
        local texture = frame:CreateTexture(nil, "OVERLAY")
        texture:SetPoint("CENTER")
        local atlas = style == "MODERN" and "UI-HUD-ActionBar-Proc-Loop-Flipbook"
            or "rotationhelper_ants_flipbook"
        if TryAtlas(texture, atlas) then
            frame.textures[1] = texture
            frame.mainTexture = texture
            frame.flipBookReady = AddFlipBook(frame, texture, 1, 6, 5, 30)
        else
            texture:Hide()
            AddFallbackBorder(frame)
            frame.atlasFallback = atlas
        end
    end
    UpdateOverlayGeometry(frame)
    frame:Hide()
    return frame
end

function IH:RefreshGlowGeometry()
    for _, styles in pairs(overlays) do
        for _, entry in pairs(styles) do
            UpdateOverlayGeometry(entry.testFrame)
            for _, layer in ipairs(entry.layers) do UpdateOverlayGeometry(layer) end
        end
    end
end

local function ApplyColor(frame, color)
    local r, g, b = color.r or 1, color.g or 0.82, color.b or 0.12
    for _, texture in ipairs(frame.textures or {}) do
        pcall(texture.SetDesaturated, texture, true)
        texture:SetVertexColor(r, g, b, 1)
    end
end

local function PlayOverlay(frame, color)
    if frame.glowColor ~= color or frame.glowR ~= color.r or frame.glowG ~= color.g or frame.glowB ~= color.b then
        ApplyColor(frame, color)
        frame.glowColor, frame.glowR, frame.glowG, frame.glowB = color, color.r, color.g, color.b
    end
    frame:Show()
    if frame.animation and not frame.animation:IsPlaying() then frame.animation:Play() end
end

-- Settings thumbnails use their own frames and never enter the action-bar cache.
function IH.RefreshStyleSamples(samples)
    if InCombatLockdown() then return end
    for _, sample in ipairs(samples) do
        local overlay = sample.sampleOverlay
        if not overlay then
            overlay = CreateOverlay(sample, sample.sampleStyle)
            sample.sampleOverlay = overlay
        end
        UpdateOverlayGeometry(overlay)
        PlayOverlay(overlay, IH.db.color)
    end
end

function IH.HideStyleSamples(samples)
    for _, sample in ipairs(samples) do
        local overlay = sample.sampleOverlay
        if overlay then
            if overlay.animation then overlay.animation:Stop() end
            overlay:Hide()
        end
    end
end

function IH:RefreshButtonCache()
    AddStandardButtons()
    RebuildRecords()
end

function IH:RequestFullButtonScan(announce)
    if InCombatLockdown and InCombatLockdown() then
        fullScanQueued = true
        if announce then self:Print("scan queued until combat ends") end
        return false
    end
    AddStandardButtons()
    local frame, visited = EnumerateFrames(), 0
    while frame and visited < 10000 do
        AddCandidate(frame)
        visited = visited + 1
        frame = EnumerateFrames(frame)
    end
    if self.RefreshMacroCandidates then self:RefreshMacroCandidates() end
    if self.RefreshRuntimeAbilities then self:RefreshRuntimeAbilities() end
    RebuildRecords()
    if self.RefreshCooldownManagerCache then self:RefreshCooldownManagerCache() end
    fullScanQueued = false
    self.fullScanCount = (self.fullScanCount or 0) + 1
    self.lastScanVisited = visited
    if announce then
        self:Print(("scan complete — %d action buttons, %d interrupts, %d cast stops."):format(
            #candidateButtons, #interruptRecords, #castStopRecords))
        if #interruptRecords == 0 then
            self:Print("Place an interrupt on an action bar and use /ih scan or the Scan button in settings.")
        end
    end
    if self.UpdateScanStatus then self:UpdateScanStatus() end
    return true
end

function IH:RunQueuedButtonScan()
    if not fullScanQueued then return end
    if self.startupScanPending then
        self:PerformStartupScan()
    else
        self:RequestFullButtonScan(true)
    end
end

local function HideLayer(entry, index)
    local layer = entry.layers[index]
    if layer.animation and layer.animation:IsPlaying() then layer.animation:Stop() end
    layer:Hide()
    entry.rangeGates[index]:Hide()
end

local function HideRuntime(entry)
    for index = 1, entry.visibleLayers do HideLayer(entry, index) end
    entry.visibleLayers = 0
    entry.gate:Hide()
end

local function HidePreview(entry)
    if entry.testFrame.animation and entry.testFrame.animation:IsPlaying() then entry.testFrame.animation:Stop() end
    entry.testFrame:Hide()
end

function IH:HideAllGlows()
    for entry in pairs(activeRuntime) do HideRuntime(entry) end
    for entry in pairs(activePreview) do HidePreview(entry) end
    wipe(activeRuntime); wipe(activePreview)
end

local function EnsureEntry(button)
    local styles = overlays[button]
    if not styles then styles = {}; overlays[button] = styles end
    local entry = styles[IH.db.style]
    if not entry then
        local gate = CreateFrame("Frame", nil, button)
        gate:SetAllPoints(button)
        gate:SetFrameLevel(button:GetFrameLevel() + 7)
        gate:Hide()
        entry = { gate = gate, layers = {}, rangeGates = {}, visibleLayers = 0 }
        styles[IH.db.style] = entry
    end
    return entry
end

local function ShowTest(buttons)
    wipe(wantedPreview)
    local shown = 0
    for _, button in ipairs(buttons or {}) do
        if not spellFallbackTargets[button] or (IH.db.highlightCooldownManager
            and IH.GetCooldownManagerPreviewCategory and IH:GetCooldownManagerPreviewCategory(button)) then
            local category = IH.previewCategories and IH.previewCategories[button]
            if category ~= "CAST_STOP_STUN" or IH.db.enableCastStopHighlight then
                local entry = EnsureEntry(button)
                if not entry.testFrame then entry.testFrame = CreateOverlay(button, IH.db.style, button) end
                wantedPreview[entry], shown = true, shown + 1
                local color = category == "CAST_STOP_STUN" and IH.db.castStopColor or IH.db.color
                PlayOverlay(entry.testFrame, color)
            end
        end
    end
    for entry in pairs(activePreview) do
        if not wantedPreview[entry] then HidePreview(entry) end
    end
    activePreview, wantedPreview = wantedPreview, activePreview
    return shown
end

function IH:IsTestOverrideActive()
    return testOverrideUntil > 0 and GetTime() < testOverrideUntil
end

function IH:ShowTestButtons()
    if self:IsTestOverrideActive() then ShowTest(testButtons) end
end

local function ReadCooldownActive(api, ...)
    local read, duration = pcall(api, ...)
    if not read or not Public(duration) or (type(duration) ~= "table" and type(duration) ~= "userdata") then return end
    local methodOK, active = pcall(function() return duration:IsActive() end)
    if methodOK and (not Public(active) or type(active) == "boolean") then return true, active end
end

local function ApplyCooldownGate(gate, slot, spellID, templateMacro)
    local function SpellFallback()
        if not (templateMacro or spellFallbackTargets[gate.interruptHighlightTarget]) or not spellID
            or not C_Spell or not C_Spell.GetSpellCooldownDuration
            or not gate.SetAlphaFromBoolean then
            gate:SetAlpha(0)
            return false
        end
        local known, active = ReadCooldownActive(C_Spell.GetSpellCooldownDuration, spellID)
        if not known then gate:SetAlpha(0); return false end
        gate:SetAlphaFromBoolean(active, 0, 1)
        return true
    end
    if not slot or not C_ActionBar or not C_ActionBar.GetActionCooldownDuration
        or not gate.SetAlphaFromBoolean then return SpellFallback() end
    local known, active = ReadCooldownActive(C_ActionBar.GetActionCooldownDuration, slot, true)
    if not known then return SpellFallback() end
    -- IsActive may itself be secret. The widget consumes it directly: an
    -- active real cooldown gets alpha 0, while zero/inactive/expired gets 1.
    gate:SetAlphaFromBoolean(active, 0, 1)
    return true
end

-- C_ActionBar.IsActionInRange is documented as boolean?/nil. Keep the API
-- call and boolean coercion protected so a future restricted value fails
-- closed instead of being compared or used as Lua control flow.
local function ActionSlotInRange(slot, unit)
    if not slot or not unit or not C_ActionBar or not C_ActionBar.IsActionInRange then return nil end
    local ok, value = pcall(C_ActionBar.IsActionInRange, slot, unit)
    if ok and Public(value) and type(value) == "boolean" then return value end
end

local function QualifyActionSlots(slots, unit)
    local checked, anyInRange = {}, false
    for _, slot in ipairs(slots or {}) do
        checked[#checked + 1] = slot
        local inRange = ActionSlotInRange(slot, unit)
        if inRange == true then anyInRange = true end
    end
    return anyInRange, checked
end

local function AddUniqueSpellID(result, seen, spellID)
    if not Public(spellID) then return end
    local ok, numericID = pcall(tonumber, spellID)
    if ok and numericID and numericID > 0 and not seen[numericID] then
        seen[numericID] = true
        result[#result + 1] = numericID
    end
end

-- Resolve the player's usable interrupt spell independently of action bars.
-- The effective spell is preferred, followed by the canonical and base IDs;
-- clients may expose only one of these variants to the range API.
local function InterruptRangeSpellIDs(canonicalSpellID)
    local canonicalID = canonicalSpellID
    if IH.interruptSpells and not IH.interruptSpells[canonicalID] then
        for knownID in pairs(IH.interruptSpells) do
            local effectiveID
            if C_Spell and C_Spell.GetOverrideSpell then
                local ok, value = pcall(C_Spell.GetOverrideSpell, knownID)
                if ok and Public(value) then effectiveID = value end
            end
            if canonicalID == effectiveID then canonicalID = knownID; break end
            if C_Spell and C_Spell.GetBaseSpell then
                local ok, value = pcall(C_Spell.GetBaseSpell, canonicalSpellID)
                if ok and Public(value) and value == knownID then canonicalID = knownID; break end
            end
        end
    end

    local result, seen = {}, {}
    local effectiveID
    if C_Spell and C_Spell.GetOverrideSpell then
        local ok, value = pcall(C_Spell.GetOverrideSpell, canonicalID)
        if ok and Public(value) then effectiveID = value end
    end
    AddUniqueSpellID(result, seen, effectiveID)
    AddUniqueSpellID(result, seen, canonicalID)
    if C_Spell and C_Spell.GetBaseSpell then
        local ok, value = pcall(C_Spell.GetBaseSpell, effectiveID or canonicalID)
        if ok then AddUniqueSpellID(result, seen, value) end
    end
    if C_SpellBook and C_SpellBook.FindBaseSpellByID then
        local ok, value = pcall(C_SpellBook.FindBaseSpellByID, effectiveID or canonicalID)
        if ok then AddUniqueSpellID(result, seen, value) end
    end
    return result, canonicalID
end

local function IsInterruptInRangeForUnit(canonicalSpellID, unitToken)
    if not canonicalSpellID or not unitToken or not C_Spell or not C_Spell.IsSpellInRange then
        return nil, nil
    end
    local candidates = InterruptRangeSpellIDs(canonicalSpellID)
    for _, rangeSpellID in ipairs(candidates) do
        if C_Spell.EnableSpellRangeCheck and not enabledRangeSpellIDs[rangeSpellID] then
            local ok = pcall(C_Spell.EnableSpellRangeCheck, rangeSpellID, true)
            if ok then enabledRangeSpellIDs[rangeSpellID] = true end
        end
        local ok, inRange = pcall(C_Spell.IsSpellInRange, rangeSpellID, unitToken)
        if ok and type(inRange) ~= "nil" then return inRange, rangeSpellID end
    end
    return nil, candidates[1]
end

function IH:IsInterruptInRangeForUnit(canonicalSpellID, unitToken)
    return IsInterruptInRangeForUnit(canonicalSpellID, unitToken)
end

local function RangeResultLabel(value)
    if not Public(value) then return "result-restricted" end
    return value == true and "in-range" or "out-of-range"
end

local function ApplyRangeGate(gate, slot, unit, spellID, templateMacro, matchingSlots)
    if not IH.db.onlyInRange then
        gate:SetAlpha(1)
        SetRangeSource("off")
        return true, true
    end
    local target = gate.interruptHighlightTarget
    local canonicalSpellID = rangeSpellIDs[target] or spellID
    local inRange, usedSpellID = IsInterruptInRangeForUnit(canonicalSpellID, unit)
    if type(inRange) ~= "nil" and gate.SetAlphaFromBoolean then
        -- The possibly restricted result goes directly to the secure widget
        -- gate and is never required as Lua control flow.
        gate:SetAlphaFromBoolean(inRange, 1, 0)
        SetRangeSource(("%s: %s -> spell %s %s"):format(tostring(spellID or canonicalSpellID),
            unit, tostring(usedSpellID), RangeResultLabel(inRange)))
        return true, Public(inRange) and inRange == true
    end

    -- Spell-native nil means unknown. Retain action-slot range strictly as a
    -- compatibility fallback; successful operation never requires a slot.
    local slots = matchingSlots
    if not slots or #slots == 0 then slots = slot and { slot } or {} end
    if #slots == 0 or not unit or not gate.SetAlphaFromBoolean then
        gate:SetAlpha(0)
        SetRangeSource(("%s: %s -> spell range unknown"):format(
            tostring(spellID or canonicalSpellID), tostring(unit)))
        return false
    end
    local inRange, checked = QualifyActionSlots(slots, unit)
    if #checked == 0 then gate:SetAlpha(0); return false end
    gate:SetAlphaFromBoolean(inRange, 1, 0)
    local labels = table.concat(checked, ",")
    SetRangeSource(("%s: %s -> spell range unknown; fallback slot%s %s %s"):format(
        tostring(spellID or canonicalSpellID), unit, #checked == 1 and "" or "s", labels,
        inRange and "in-range" or "out-of-range"))
    return true, inRange
end

local function ShowLayer(entry, button, index, color)
    local rangeGate = entry.rangeGates[index]
    if not rangeGate then
        rangeGate = CreateFrame("Frame", nil, entry.gate)
        rangeGate:SetAllPoints(button)
        rangeGate.interruptHighlightTarget = button
        entry.rangeGates[index] = rangeGate
        entry.layers[index] = CreateOverlay(button, IH.db.style, rangeGate)
    end
    rangeGate:Show()
    local layer = entry.layers[index]
    PlayOverlay(layer, color)
    return layer, rangeGate
end

local function ShowTrueInterrupt(button, casts)
    local entry = EnsureEntry(button)
    entry.gate.interruptHighlightTarget = button
    ApplyCooldownGate(entry.gate, buttonSlots[button], buttonSpells[button], templateMacroButtons[button])
    local count = 0
    if not IH.db.onlyInRange then
        for _, cast in ipairs(casts) do
            if Public(cast.notInterruptible) and cast.notInterruptible == false then
                count = 1
                local layer, rangeGate = ShowLayer(entry, button, count, IH.db.color)
                layer:SetAlpha(1)
                rangeGate:SetAlpha(1)
                SetRangeSource("off")
                break
            end
        end
    end
    if count == 0 then
        for _, cast in ipairs(casts) do
            local flag = cast.notInterruptible
            if not Public(flag) or flag == false then
                count = count + 1
                local layer, rangeGate = ShowLayer(entry, button, count, IH.db.color)
                local _, confirmedRange = ApplyRangeGate(rangeGate, buttonSlots[button], cast.unit, buttonSpells[button],
                    templateMacroButtons[button], rangeActionSlots[button])
                if layer.SetAlphaFromBoolean then layer:SetAlphaFromBoolean(flag, 0, 1)
                else layer:SetAlpha(0) end
                if confirmedRange and Public(flag) and flag == false and layer.SetAlphaFromBoolean then
                    for index = 1, count - 1 do HideLayer(entry, index) end
                    entry.layers[1], entry.layers[count] = entry.layers[count], entry.layers[1]
                    entry.rangeGates[1], entry.rangeGates[count] = entry.rangeGates[count], entry.rangeGates[1]
                    count = 1
                    break
                end
            end
        end
    end
    return entry, count
end

local function CastStopCooldown(ability)
    local spellID = ability.effectiveID
    if not C_Spell or not C_Spell.IsSpellUsable or not C_Spell.GetSpellCooldownDuration then return end
    local ok, usable, insufficientPower = pcall(C_Spell.IsSpellUsable, spellID)
    if not ok or not Public(usable) or usable ~= true or not Public(insufficientPower)
        or insufficientPower == true then return end
    if C_Spell.GetSpellCharges then
        local read, charges = pcall(C_Spell.GetSpellCharges, spellID)
        if not read or not Public(charges) then return end
        if charges ~= nil then
            if type(charges) ~= "table" then return end
            local amount = charges.currentCharges
            if not Public(amount) or type(amount) ~= "number" or amount ~= amount or amount < 0 then return end
            if amount == 0 then return true, true end
        end
    end
    return ReadCooldownActive(C_Spell.GetSpellCooldownDuration, spellID, true)
end

local function CastStopInRange(ability, button, unit)
    if not IH.db.onlyInRange then return true end
    if C_Spell and C_Spell.IsSpellInRange then
        local function Query(id)
            local read, value = pcall(C_Spell.IsSpellInRange, id, unit)
            if not read or not Public(value) then return false end
            return value
        end
        local inRange = Query(ability.effectiveID)
        if inRange == nil and ability.canonicalID ~= ability.effectiveID then inRange = Query(ability.canonicalID) end
        if inRange == nil and ability.baseID ~= ability.canonicalID and ability.baseID ~= ability.effectiveID then
            inRange = Query(ability.baseID)
        end
        if inRange ~= nil then return inRange == true end
    end
    for _, slot in ipairs(rangeActionSlots[button] or {}) do
        if ActionSlotInRange(slot, unit) == true then return true end
    end
    return ActionSlotInRange(buttonSlots[button], unit) == true
end

local function ShowCastStop(button, ability, casts, cooldown)
    for _, cast in ipairs(casts) do
        if CastStopInRange(ability, button, cast.unit) then
            local entry = EnsureEntry(button)
            if not entry.gate.SetAlphaFromBoolean then return end
            entry.gate:SetAlphaFromBoolean(cooldown, 0, 1)
            local layer, rangeGate = ShowLayer(entry, button, 1, IH.db.castStopColor)
            layer:SetAlpha(1)
            rangeGate:SetAlpha(1)
            return entry, 1
        end
    end
end

local renderedButtons = {}
local eligibleCastStops = {}
local NO_TARGETS = {}

function IH:ShowForAbilities(interrupts, castStops, casts)
    wipe(wantedRuntime); wipe(renderedButtons); wipe(eligibleCastStops)
    for entry in pairs(activePreview) do HidePreview(entry) end
    wipe(activePreview)
    local function Mark(button, entry, count)
        if not entry then return end
        for index = count + 1, entry.visibleLayers do HideLayer(entry, index) end
        entry.visibleLayers = count
        entry.gate:SetShown(count > 0)
        renderedButtons[button] = true
        wantedRuntime[entry] = true
    end
    for _, ability in ipairs(interrupts) do
        local buttons = interruptButtonsBySpell[ability.canonicalID]
        if not buttons and #interrupts == 1 then buttons = unboundInterruptButtons end
        for _, button in ipairs(buttons or NO_TARGETS) do
            if not renderedButtons[button] then Mark(button, ShowTrueInterrupt(button, casts)) end
        end
        if self.db.highlightCooldownManager and self.GetCooldownManagerTargets then
            for _, button in ipairs(self:GetCooldownManagerTargets(ability.canonicalID, ability.category)) do
                if not renderedButtons[button] and self:IsCurrentCooldownTarget(button, ability.canonicalID, ability.category) then
                    Mark(button, ShowTrueInterrupt(button, casts))
                end
            end
        end
    end
    if castStops and #castStops > 0 then
        for _, cast in ipairs(casts) do
            if self:AllowsCastStopOn(cast.unit) then eligibleCastStops[#eligibleCastStops + 1] = cast end
        end
        if #eligibleCastStops > 0 then
            for _, ability in ipairs(castStops) do
                local buttons = castStopButtonsBySpell[ability.canonicalID] or NO_TARGETS
                local cdm = self.db.highlightCooldownManager and self.db.highlightCastStopInCooldownManager
                    and self.GetCooldownManagerTargets and self:GetCooldownManagerTargets(ability.canonicalID, ability.category)
                    or NO_TARGETS
                if #buttons + #cdm > 0 then
                    local known, cooldown = CastStopCooldown(ability)
                    if known then
                        for _, button in ipairs(buttons) do
                            if not renderedButtons[button] then Mark(button, ShowCastStop(button, ability, eligibleCastStops, cooldown)) end
                        end
                        for _, button in ipairs(cdm) do
                            if not renderedButtons[button] and self:IsCurrentCooldownTarget(button, ability.canonicalID, ability.category) then
                                Mark(button, ShowCastStop(button, ability, eligibleCastStops, cooldown))
                            end
                        end
                    end
                end
            end
        end
    end
    for entry in pairs(activeRuntime) do
        if not wantedRuntime[entry] then HideRuntime(entry) end
    end
    activeRuntime, wantedRuntime = wantedRuntime, activeRuntime
    wipe(eligibleCastStops)
end

function IH:RegisterHighlightTarget(frame, slot, spellID, allowSpellCooldownFallback, rangeSpellID, matchingSlots)
    if not frame then return end
    buttonSlots[frame] = slot
    buttonSpells[frame] = spellID
    templateMacroButtons[frame] = nil
    spellFallbackTargets[frame] = allowSpellCooldownFallback and true or nil
    rangeSpellIDs[frame] = rangeSpellID
    rangeActionSlots[frame] = matchingSlots
end

function IH:UnregisterHighlightTarget(frame)
    buttonSlots[frame], buttonSpells[frame], templateMacroButtons[frame] = nil, nil, nil
    spellFallbackTargets[frame], rangeSpellIDs[frame], rangeActionSlots[frame] = nil, nil, nil
end

function IH:GetDetectedInterruptButtons()
    local result, seen = {}, {}
    for _, record in ipairs(interruptRecords) do
        local button = record.button
        if button and not seen[button] then seen[button] = true; result[#result + 1] = button end
    end
    return result
end

function IH:TestGlow()
    if not self.rendererReady then self:InitializeRenderer() else self:RefreshButtonCache() end
    if #interruptRecords == 0 and (not self.db.enableCastStopHighlight or #castStopRecords == 0) then
        self:RequestFullButtonScan(false)
    end
    wipe(testButtons)
    self.previewCategories = self.previewCategories or {}
    wipe(self.previewCategories)
    local function Add(button, category)
        if self.previewCategories[button] then return end
        self.previewCategories[button] = category
        testButtons[#testButtons + 1] = button
    end
    for _, button in ipairs(self:GetDetectedInterruptButtons()) do Add(button, "TRUE_INTERRUPT") end
    if self.db.enableCastStopHighlight then
        for _, record in ipairs(castStopRecords) do Add(record.button, record.category) end
    end
    if self.db.highlightCooldownManager and self.GetAllCooldownManagerTargets then
        for _, target in ipairs(self:GetAllCooldownManagerTargets()) do
            local category = self:GetCooldownManagerPreviewCategory(target)
            if category then Add(target, category) end
        end
    end
    self:HideAllGlows()
    testOverrideUntil = GetTime() + 5
    local shown = ShowTest(testButtons)
    if shown == 0 then
        testOverrideUntil = 0
        self:Evaluate(true)
        self:Print("test: no interrupt highlight target was detected")
        return
    end
    self:Print(("test: showing %s on %d interrupt button(s) for 5 seconds"):format(self.styles[self.db.style], shown))
    C_Timer.After(5, function()
        if GetTime() >= testOverrideUntil then
            testOverrideUntil = 0
            wipe(testButtons)
            wipe(self.previewCategories)
            self:HideAllGlows()
            self:Evaluate(true)
        end
    end)
end

function IH:RendererStatus()
    local buttons = self:GetDetectedInterruptButtons()
    local fallbacks = 0
    for _, styles in pairs(overlays) do
        local entry = styles[self.db.style]
        if entry and entry.testFrame and entry.testFrame.atlasFallback then fallbacks = fallbacks + 1 end
    end
    self:Print(("enabled=%s, mode=%s, only in range=%s, range=%s, cooldown manager=%s, CDM=%s, cache=%d, refresh=%s, secret items skipped=%d, style=%s, glow size=%d%%, action buttons=%d, true interrupts=%d, spellbook cast-stops=%d, startup guaranteed scan=%s, attempts=%d, recovery scans=%d, recovery pending=%s, renderer=%s, atlas fallbacks=%d"):format(
        self.db.enabled and "yes" or "no", self.db.mode == "TARGET" and "Target only" or "All visible enemies",
        self.db.onlyInRange and "on" or "off", self.lastRangeSource or "idle",
        self.db.highlightCooldownManager and "on" or "off",
        self.cooldownManagerEnabled and "enabled" or "disabled",
        self.cooldownManagerInterruptIcons or 0,
        self.cooldownManagerRefreshPending and "pending-combat" or "ready",
        self.cooldownManagerSecretItemsSkipped or 0,
        self.styles[self.db.style] or "unknown",
        math.floor((self.db.glowScale or 1) * 100 + 0.5), self.cachedActionButtons or 0, #buttons,
        #(self.spellbookCastStopRecords or {}),
        self.startupFullScanDone and "done" or "pending", self.startupScanAttempts or 0,
        self.recoveryScanCount or 0, (self.recoveryScanPending or self.recoveryScanDeferred) and "yes" or "no",
        self.rendererReady and "ready" or "not ready", fallbacks))
    self:Print(("True Interrupt: %d abilities / %d buttons / %d CDM. Cast Stop: %d abilities / %d buttons / %d CDM. Cast Stop glow: %s. Potential Cast Stops: %s. Stun susceptibility API: unavailable (UNKNOWN)."):format(
        #(self.runtimeInterrupts or {}), #buttons, self.cooldownManagerInterruptIcons or 0,
        #(self.runtimeCastStops or {}), #castStopRecords, self.cooldownManagerCastStopIcons or 0,
        self.db.enableCastStopHighlight and "on" or "off", self.db.highlightPotentialCastStops and "on" or "off"))
end

function IH:InitializeRenderer()
    if self.RefreshMacroCandidates then self:RefreshMacroCandidates() end
    if self.RefreshRuntimeAbilities then self:RefreshRuntimeAbilities() end
    self:RefreshButtonCache()
    self.rendererReady = true
end

IH._DiscoveryTestHooks = {
    AddCandidate = AddCandidate,
    RebuildRecords = RebuildRecords,
    ApplyCooldownGate = ApplyCooldownGate,
    ApplyRangeGate = ApplyRangeGate,
    ActionSlotInRange = ActionSlotInRange,
    QualifyActionSlots = QualifyActionSlots,
    InterruptRangeSpellIDs = InterruptRangeSpellIDs,
    IsInterruptInRangeForUnit = IsInterruptInRangeForUnit,
    UpdateOverlayGeometry = UpdateOverlayGeometry,
    Reset = function()
        wipe(candidateButtons); wipe(candidateSet); wipe(interruptRecords); wipe(macroCandidateRecords); wipe(interruptButtonsBySpell); wipe(castStopButtonsBySpell); wipe(castStopRecords); wipe(unboundInterruptButtons); wipe(buttonSlots); wipe(buttonSpells); wipe(templateMacroButtons); wipe(spellFallbackTargets); wipe(rangeSpellIDs); wipe(rangeActionSlots); wipe(enabledRangeSpellIDs); lastRangeSource = nil
    end,
    GetTestOverrideUntil = function() return testOverrideUntil end,
}
