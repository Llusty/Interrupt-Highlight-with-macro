local _, IH = ...
if IH.client ~= "Retail" then return end

local VIEWER_NAMES = {
    "EssentialCooldownViewer", "UtilityCooldownViewer",
    "BuffIconCooldownViewer", "BuffBarCooldownViewer",
}

local records, targetsBySpell, targetsByFrame = {}, {}, {}
local NO_TARGETS = {}
local refreshQueued = false

local function IsUsablePublicValue(value)
    if issecretvalue and issecretvalue(value) then return false end
    if canaccessvalue and not canaccessvalue(value) then return false end
    return value ~= nil
end

local function IsCooldownViewerEnabled()
    if not GetCVarBool then return true end
    local ok, enabled = pcall(GetCVarBool, "cooldownViewerEnabled")
    if not ok or not IsUsablePublicValue(enabled) then return false end
    return enabled and true or false
end

local function ClearTargets()
    if IH.UnregisterHighlightTarget then
        for frame in pairs(targetsByFrame) do IH:UnregisterHighlightTarget(frame) end
    end
    wipe(records); wipe(targetsBySpell); wipe(targetsByFrame)
end

local function ClearCache()
    -- Hide before forgetting the frames. This path deliberately never reads an
    -- item spell ID, so disabling Blizzard's viewer is safe even in combat.
    if IH.HideAllGlows then IH:HideAllGlows() end
    ClearTargets()
    IH.cooldownManagerInterruptIcons = 0
    IH.cooldownManagerCastStopIcons = 0
    IH.cooldownManagerSecretItemsSkipped = 0
    IH.cooldownManagerRefreshPending = false
    if IH.UpdateScanStatus then IH:UpdateScanStatus() end
end

local function IsPublicSpellID(value)
    return IsUsablePublicValue(value) and type(value) == "number"
        and value > 0 and value < math.huge and value % 1 == 0
end

local function EffectiveSpellID(spellID)
    if not IsPublicSpellID(spellID) then return nil end
    if C_Spell and C_Spell.GetOverrideSpell then
        local ok, override = pcall(C_Spell.GetOverrideSpell, spellID)
        if ok and IsPublicSpellID(override) then return override end
    end
    return spellID
end

local function CanonicalInterrupt(spellID)
    if not IsPublicSpellID(spellID) then return nil end
    for canonicalID in pairs(IH.interruptSpells or {}) do
        local effectiveID = EffectiveSpellID(canonicalID)
        if spellID == canonicalID or spellID == effectiveID then return canonicalID, effectiveID end
        if C_Spell and C_Spell.GetBaseSpell then
            local ok, base = pcall(C_Spell.GetBaseSpell, spellID)
            if ok and IsUsablePublicValue(base) and base == canonicalID then return canonicalID, effectiveID end
        end
    end
end

local function BaseSpellID(spellID, canonicalID)
    if not IsUsablePublicValue(spellID) then return canonicalID end
    if C_Spell and C_Spell.GetBaseSpell then
        local ok, base = pcall(C_Spell.GetBaseSpell, spellID)
        if ok and IsPublicSpellID(base) then return base end
    end
    if C_SpellBook and C_SpellBook.FindBaseSpellByID then
        local ok, base = pcall(C_SpellBook.FindBaseSpellByID, spellID)
        if ok and IsPublicSpellID(base) then return base end
    end
    return canonicalID or spellID
end

local function ReadItemSpellID(item, countSkipped)
    for _, method in ipairs({ "GetSpellID", "GetBaseSpellID" }) do
        if item and type(item[method]) == "function" then
            local ok, spellID = pcall(item[method], item)
            if ok and IsPublicSpellID(spellID) then return spellID end
            if ok and not IsUsablePublicValue(spellID) and type(spellID) ~= "nil" then
                if countSkipped then IH.cooldownManagerSecretItemsSkipped = (IH.cooldownManagerSecretItemsSkipped or 0) + 1 end
                return nil
            end
        end
    end
    if item and type(item.GetCooldownID) == "function" and C_CooldownViewer
        and C_CooldownViewer.GetCooldownViewerCooldownInfo then
        local okID, cooldownID = pcall(item.GetCooldownID, item)
        if okID and IsPublicSpellID(cooldownID) then
            local okInfo, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cooldownID)
            if okInfo and IsUsablePublicValue(info) and type(info) == "table" then
                local spellID = info.spellID
                if not IsPublicSpellID(spellID) then spellID = info.overrideSpellID end
                if IsPublicSpellID(spellID) then return spellID end
                if countSkipped then IH.cooldownManagerSecretItemsSkipped = (IH.cooldownManagerSecretItemsSkipped or 0) + 1 end
            end
        end
    end
end

local function MatchingActionSlots(canonicalID, effectiveID)
    local result, seen = {}, {}
    for _, record in ipairs(IH.interruptRecords or {}) do
        local recordCanonical, recordEffective = CanonicalInterrupt(record.spellID)
        if recordCanonical == canonicalID or record.spellID == canonicalID
            or record.spellID == effectiveID or recordEffective == effectiveID then
            local slot = tonumber(record.slot)
            if slot and not seen[slot] then
                seen[slot] = true
                result[#result + 1] = slot
            end
        end
    end
    table.sort(result)
    return result
end

local function MatchingCastStopSlots(canonicalID)
    local result, seen = {}, {}
    for _, record in ipairs(IH.castStopRecords or {}) do
        if record.canonicalID == canonicalID and not seen[record.slot] then
            seen[record.slot] = true
            result[#result + 1] = record.slot
        end
    end
    table.sort(result)
    return result
end

local function ClassifyTarget(spellID)
    if not IsPublicSpellID(spellID) then return end
    if IH.ResolveRuntimeCastStop then
        local ability, isCastStop = IH:ResolveRuntimeCastStop(spellID)
        if isCastStop then
            if ability and ability.available then return ability.canonicalID, ability.effectiveID, ability.category end
            return
        end
    end
    local canonicalID, effectiveID = CanonicalInterrupt(spellID)
    if canonicalID then return canonicalID, effectiveID, "TRUE_INTERRUPT" end
end

local function AddTarget(frame, spellID)
    local canonicalID, effectiveID, category = ClassifyTarget(spellID)
    if not canonicalID then return end
    local castStop = category == "CAST_STOP_STUN"
    local slots = castStop and MatchingCastStopSlots(canonicalID) or MatchingActionSlots(canonicalID, effectiveID)
    local baseSpellID = BaseSpellID(effectiveID, canonicalID)
    local record = { frame = frame, spellID = effectiveID, canonicalID = canonicalID,
        baseSpellID = baseSpellID, slot = slots[1], slots = slots, category = category, itemSpellID = spellID }
    records[#records + 1] = record
    targetsByFrame[frame] = record
    local ids = { [canonicalID] = true, [effectiveID] = true, [spellID] = true }
    for id in pairs(ids) do
        local categories = targetsBySpell[id]
        if not categories then categories = {}; targetsBySpell[id] = categories end
        local targets = categories[category]
        if not targets then targets = {}; categories[category] = targets end
        targets[#targets + 1] = frame
    end
    if castStop then
        IH.cooldownManagerCastStopIcons = IH.cooldownManagerCastStopIcons + 1
    else
        IH.cooldownManagerInterruptIcons = IH.cooldownManagerInterruptIcons + 1
    end
    IH:RegisterHighlightTarget(frame, record.slot, record.spellID, true, baseSpellID, slots)
end

function IH:RefreshCooldownManagerCache()
    if not self.db or not self.db.highlightCooldownManager then
        self.cooldownManagerEnabled = IsCooldownViewerEnabled()
        ClearCache()
        return false
    end
    self.cooldownManagerEnabled = IsCooldownViewerEnabled()
    if not self.cooldownManagerEnabled then
        ClearCache()
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        self.cooldownManagerRefreshPending = true
        if self.UpdateScanStatus then self:UpdateScanStatus() end
        return false
    end
    self.cooldownManagerRefreshPending = false
    self.cooldownManagerSecretItemsSkipped = 0
    ClearTargets()
    self.cooldownManagerInterruptIcons = 0
    self.cooldownManagerCastStopIcons = 0
    local seen = {}
    for _, name in ipairs(VIEWER_NAMES) do
        local viewer = _G[name]
        local pool = viewer and viewer.itemFramePool
        if pool and pool.EnumerateActive then
            for item in pool:EnumerateActive() do
                if item and not seen[item] then
                    seen[item] = true
                    AddTarget(item, ReadItemSpellID(item, true))
                end
            end
        end
    end
    if self.UpdateScanStatus then self:UpdateScanStatus() end
    return true
end

function IH:GetCooldownManagerTargets(spellID, category)
    local categories = targetsBySpell[spellID]
    return categories and categories[category or "TRUE_INTERRUPT"] or NO_TARGETS
end

function IH:IsCurrentCooldownTarget(frame, canonicalID, category)
    local record = targetsByFrame[frame]
    if not record or record.canonicalID ~= canonicalID or record.category ~= category then return false end
    local spellID = ReadItemSpellID(frame)
    -- Reject a proven recycle in either category. True Interrupt retains
    -- its existing cached identity if the live value is restricted.
    if not spellID then return category == "TRUE_INTERRUPT" end
    return spellID == record.canonicalID or spellID == record.spellID or spellID == record.itemSpellID
end

function IH:GetCooldownManagerPreviewCategory(frame)
    local record = targetsByFrame[frame]
    if not record or not self:IsCurrentCooldownTarget(frame, record.canonicalID, record.category) then return end
    if record.category ~= "CAST_STOP_STUN" or
        (self.db.enableCastStopHighlight and self.db.highlightCastStopInCooldownManager) then return record.category end
end

function IH:GetAllCooldownManagerTargets()
    local result = {}
    for _, record in ipairs(records) do result[#result + 1] = record.frame end
    return result
end

function IH:QueueCooldownManagerRefresh()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = false
        IH:RefreshCooldownManagerCache()
        IH:Evaluate(true)
    end)
end

function IH:OnCooldownViewerLoaded()
    self:QueueCooldownManagerRefresh()
end

function IH:OnCooldownViewerCVarChanged()
    self.cooldownManagerEnabled = IsCooldownViewerEnabled()
    if not self.cooldownManagerEnabled then
        ClearCache()
        if self.Evaluate then self:Evaluate(true) end
        return
    end
    self:QueueCooldownManagerRefresh()
end

function IH:ResumeCooldownManagerRefresh()
    if not self.cooldownManagerRefreshPending then return end
    self:QueueCooldownManagerRefresh()
end

function IH:InitializeCooldownManager()
    if self.cooldownManagerInitialized then return end
    self.cooldownManagerInitialized = true
    if EventRegistry and EventRegistry.RegisterCallback then
        for _, event in ipairs({
            "CooldownViewerSettings.OnDataChanged",
            "CooldownViewerSettings.OnShow",
            "CooldownViewerSettings.OnHide",
        }) do
            EventRegistry:RegisterCallback(event, function() IH:QueueCooldownManagerRefresh() end, self)
        end
    end
    if CVarCallbackRegistry and CVarCallbackRegistry.RegisterCallback then
        CVarCallbackRegistry:RegisterCallback("cooldownViewerEnabled", function()
            IH:OnCooldownViewerCVarChanged()
        end, self)
    else
        local cvarFrame = CreateFrame("Frame")
        pcall(cvarFrame.RegisterEvent, cvarFrame, "CVAR_UPDATE")
        cvarFrame:SetScript("OnEvent", function(_, _, name)
            if name == "cooldownViewerEnabled" then IH:OnCooldownViewerCVarChanged() end
        end)
        self.cooldownManagerCVarFrame = cvarFrame
    end
    local overrideFrame = CreateFrame("Frame")
    if pcall(overrideFrame.RegisterEvent, overrideFrame, "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED") then
        overrideFrame:SetScript("OnEvent", function() IH:QueueCooldownManagerRefresh() end)
    end
    self:RefreshCooldownManagerCache()
    if self.Evaluate then self:Evaluate(true) end
end

IH._CooldownManagerTestHooks = {
    CanonicalInterrupt = CanonicalInterrupt,
    IsUsablePublicValue = IsUsablePublicValue,
    IsCooldownViewerEnabled = IsCooldownViewerEnabled,
    ClearCache = ClearCache,
    ReadItemSpellID = ReadItemSpellID,
    MatchingActionSlots = MatchingActionSlots,
    MatchingActionSlot = function(canonicalID, effectiveID)
        return MatchingActionSlots(canonicalID, effectiveID)[1]
    end,
    GetRecords = function() return records end,
}
