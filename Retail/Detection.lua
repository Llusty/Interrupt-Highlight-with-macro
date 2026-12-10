local _, IH = ...
if IH.client ~= "Retail" then return end

local INTERRUPTS = {
    [1766] = true, [6552] = true, [2139] = true, [47528] = true,
    [57994] = true, [96231] = true, [106839] = true, [116705] = true,
    [147362] = true, [183752] = true, [187707] = true, [351338] = true,
}
IH.interruptSpells = INTERRUPTS

-- Shared catalog for macro candidates and the separate Cast Stop runtime.
IH.additionalMacroCastStops = {
    [221562] = { category = "stun", class = "DEATHKNIGHT", label = "Cast stop (stun)" }, -- Asphyxiate
    [5211]   = { category = "stun", class = "DRUID", label = "Cast stop (stun)" },       -- Mighty Bash
    [22570]  = { category = "stun", class = "DRUID", label = "Cast stop (stun)" },       -- Maim
    [211881] = { category = "stun", class = "DEMONHUNTER", spec = "HAVOC", label = "Cast stop (stun)" }, -- Fel Eruption
    [19577]  = { category = "stun", class = "HUNTER", label = "Cast stop (stun)" },      -- Intimidation
    [853]    = { category = "stun", class = "PALADIN", label = "Cast stop (stun)" },     -- Hammer of Justice
    [1833]   = { category = "stun", class = "ROGUE", label = "Cast stop (stun)" },       -- Cheap Shot
    [408]    = { category = "stun", class = "ROGUE", label = "Cast stop (stun)" },       -- Kidney Shot
    [107570] = { category = "stun", class = "WARRIOR", label = "Cast stop (stun)" },     -- Storm Bolt
}

local TRUE_INTERRUPT = "TRUE_INTERRUPT"
local CAST_STOP_STUN = "CAST_STOP_STUN"
local runtimeInterrupts, runtimeCastStops, castStopAliases = {}, {}, {}
local interruptAliases = {}

local function Public(value)
    return not (issecretvalue and issecretvalue(value))
        and not (canaccessvalue and not canaccessvalue(value))
end

local function PublicSpellID(api, spellID)
    if not api then return end
    local ok, value = pcall(api, spellID)
    if ok and Public(value) and type(value) == "number"
        and value > 0 and value < math.huge and value % 1 == 0 then return value end
end

local function AddAlias(aliases, spellID, ability)
    if not spellID then return end
    local previous = aliases[spellID]
    if previous == nil or previous == ability then
        aliases[spellID] = ability
    else
        aliases[spellID] = false -- Conflicting aliases never bind a runtime target.
    end
end

function IH:RefreshRuntimeAbilities()
    wipe(runtimeInterrupts); wipe(runtimeCastStops); wipe(interruptAliases); wipe(castStopAliases)
    for spellID in pairs(INTERRUPTS) do
        local effectiveID = PublicSpellID(C_Spell and C_Spell.GetOverrideSpell, spellID) or spellID
        local okBase, baseKnown = pcall(IsPlayerSpell, spellID)
        local okEffective, effectiveKnown = pcall(IsPlayerSpell, effectiveID)
        if (okBase and Public(baseKnown) and baseKnown == true)
            or (okEffective and Public(effectiveKnown) and effectiveKnown == true) then
            local ability = { category = TRUE_INTERRUPT, canonicalID = spellID, effectiveID = effectiveID }
            runtimeInterrupts[#runtimeInterrupts + 1] = ability
            AddAlias(interruptAliases, spellID, ability)
            AddAlias(interruptAliases, effectiveID, ability)
        end
    end

    local class
    if UnitClass then
        local ok, _, value = pcall(UnitClass, "player")
        if ok and Public(value) and type(value) == "string" then class = value end
    end
    local specID
    if class == "DEMONHUNTER" then
        local specialization = C_SpecializationInfo
        local getIndex = specialization and specialization.GetSpecialization or GetSpecialization
        local getInfo = specialization and specialization.GetSpecializationInfo or GetSpecializationInfo
        if getIndex and getInfo then
            local ok, spec = pcall(getIndex)
            if ok and Public(spec) and type(spec) == "number" then specID = PublicSpellID(getInfo, spec) end
        end
    end
    local learned = {}
    for _, record in ipairs(self.spellbookCastStopRecords or {}) do learned[record.spellID] = record end
    for spellID, definition in pairs(self.additionalMacroCastStops) do
        local record = learned[spellID]
        local resolved = self.castStopDiagnostics and self.castStopDiagnostics[spellID]
        local effectiveID = resolved and resolved.effectiveSpellID or spellID
        local baseID = PublicSpellID(C_Spell and C_Spell.GetBaseSpell, effectiveID) or spellID
        local ability = {
            category = CAST_STOP_STUN, canonicalID = spellID, effectiveID = effectiveID, baseID = baseID,
            available = record ~= nil and class == definition.class and (not definition.spec or specID == 577),
        }
        AddAlias(castStopAliases, spellID, ability)
        AddAlias(castStopAliases, effectiveID, ability)
        AddAlias(castStopAliases, baseID, ability)
        if ability.available then runtimeCastStops[#runtimeCastStops + 1] = ability end
    end
    self.runtimeInterrupts = runtimeInterrupts
    self.runtimeCastStops = runtimeCastStops
end

function IH:ResolveRuntimeCastStop(spellID)
    if not spellID then return end
    local ability = castStopAliases[spellID]
    if ability == nil then
        local baseID = PublicSpellID(C_Spell and C_Spell.GetBaseSpell, spellID)
            or PublicSpellID(C_SpellBook and C_SpellBook.FindBaseSpellByID, spellID)
        ability = castStopAliases[baseID]
    end
    if ability then return ability, true end
    return nil, ability == false or self.additionalMacroCastStops[spellID] ~= nil
end

function IH:ResolveRuntimeInterrupt(spellID)
    local ability = interruptAliases[spellID]
    if ability ~= nil then return ability or nil end
    local baseID = spellID and PublicSpellID(C_Spell and C_Spell.GetBaseSpell, spellID)
    return interruptAliases[baseID] or nil
end

-- Retail has no verified unit-level stun susceptibility source.
function IH:GetStunSusceptibility()
    return "UNKNOWN"
end

function IH:AllowsCastStopOn(unit)
    local susceptibility = self:GetStunSusceptibility(unit)
    return susceptibility == "SUSCEPTIBLE" or (susceptibility == "UNKNOWN" and self.db.highlightPotentialCastStops)
end

local nameplateUnits = {}
local lastEvaluation = 0
local cooldownElapsed = 0

-- Cast start/end is ordinary control flow, but notInterruptible may be a
-- secret boolean in combat. Return it untouched; the renderer passes it to
-- Region:SetAlphaFromBoolean and Lua never tests or negates it.
local function ReadCast(unit)
    local exists, friendly = UnitExists(unit), UnitIsFriend("player", unit)
    if not Public(exists) or not exists or not Public(friendly) or friendly then return nil end

    local ok, name, _, _, _, _, _, _, notInterruptible = pcall(UnitCastingInfo, unit)
    if not ok or type(name) == "nil" then
        ok, name, _, _, _, _, _, notInterruptible = pcall(UnitChannelInfo, unit)
    end
    if not ok or type(name) == "nil" then return nil end
    return { unit = unit, notInterruptible = notInterruptible }
end

local function CollectCasts()
    local result = {}
    local targetCast = ReadCast("target")
    if targetCast then result[#result + 1] = targetCast end
    if IH.db.mode == "TARGET" then return result end

    for unit in pairs(nameplateUnits) do
        local ok, isTarget = pcall(UnitIsUnit, unit, "target")
        if not ok or not Public(isTarget) or isTarget ~= true then
            local cast = ReadCast(unit)
            if cast then result[#result + 1] = cast end
        end
    end
    return result
end

local function OnCooldownUpdate(_, elapsed)
    cooldownElapsed = cooldownElapsed + elapsed
    if cooldownElapsed < 0.20 then return end
    cooldownElapsed = 0
    IH:Evaluate(true)
end

local function UpdateCooldownTicker(hasCasts)
    local frame = IH.detectionFrame
    if not frame or IH.cooldownTickerActive == hasCasts then return end
    IH.cooldownTickerActive = hasCasts
    cooldownElapsed = 0
    frame:SetScript("OnUpdate", hasCasts and OnCooldownUpdate or nil)
end

function IH:Evaluate(force)
    if not self.db or not self.rendererReady then return end
    local now = GetTime()
    if not force and now - lastEvaluation < 0.05 then return end
    lastEvaluation = now

    if not self.db.enabled then
        UpdateCooldownTicker(false)
        self:HideAllGlows()
        return
    end
    if self:IsTestOverrideActive() then
        UpdateCooldownTicker(false)
        self:ShowTestButtons()
        return
    end

    local hasAbilities = #runtimeInterrupts > 0 or (self.db.enableCastStopHighlight and #runtimeCastStops > 0)
    local casts = hasAbilities and CollectCasts()
    if casts and #casts > 0 then
        self:ShowForAbilities(runtimeInterrupts, self.db.enableCastStopHighlight and runtimeCastStops or nil, casts)
        UpdateCooldownTicker(true)
    else
        UpdateCooldownTicker(false)
        self:HideAllGlows()
    end
end

function IH:InitializeDetection()
    local frame = CreateFrame("Frame")
    self.detectionFrame = frame
    local events = {
        "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
        "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
        "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
        "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
        "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "ACTIONBAR_SLOT_CHANGED",
        "ACTIONBAR_PAGE_CHANGED", "SPELLS_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
        "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED",
        "UPDATE_BINDINGS", "UPDATE_MACROS", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    }
    -- Talent event names vary across Retail revisions; unsupported names are
    -- harmless while SPELLS_CHANGED remains the universal refresh path.
    for _, event in ipairs(events) do pcall(frame.RegisterEvent, frame, event) end
    frame:SetScript("OnEvent", function(_, event, unit)
        if event == "NAME_PLATE_UNIT_ADDED" and unit then nameplateUnits[unit] = true
        elseif event == "NAME_PLATE_UNIT_REMOVED" and unit then nameplateUnits[unit] = nil
        elseif event == "UPDATE_MACROS" then
            IH:ScheduleMacroStateRefresh()
            IH:ScheduleRecoveryScan(event)
        elseif event == "ACTIONBAR_SLOT_CHANGED" or event == "ACTIONBAR_PAGE_CHANGED"
            or event == "SPELLS_CHANGED" or event == "PLAYER_SPECIALIZATION_CHANGED"
            or event == "PLAYER_TALENT_UPDATE" or event == "TRAIT_CONFIG_UPDATED"
            or event == "UPDATE_BINDINGS" then
            if event == "SPELLS_CHANGED" or event == "PLAYER_SPECIALIZATION_CHANGED"
                or event == "PLAYER_TALENT_UPDATE" or event == "TRAIT_CONFIG_UPDATED" then
                IH:RefreshMacroCandidates()
                IH:RefreshRuntimeAbilities()
            end
            IH:RefreshButtonCache()
            if IH.RefreshCooldownManagerCache then IH:RefreshCooldownManagerCache() end
            IH:ScheduleRecoveryScan(event)
        elseif event == "PLAYER_ENTERING_WORLD" then
            IH:RefreshMacroCandidates()
            IH:RefreshRuntimeAbilities()
            IH:RefreshButtonCache()
            if IH.RefreshCooldownManagerCache then IH:RefreshCooldownManagerCache() end
            IH:ScheduleRecoveryScan(event)
        elseif event == "PLAYER_REGEN_DISABLED" then
            if not IH:HasRuntimeRecoveryTargets() and not IH.firstCombatRecoveryRequested then
                IH.firstCombatRecoveryRequested = true
                IH.recoveryScanDeferred = true
                IH.recoveryScanReason = event
            end
        elseif event == "PLAYER_REGEN_ENABLED" then
            IH:RunQueuedButtonScan()
            if IH.startupFullScanPending then IH:PerformStartupScan() end
            if IH.ResumeCooldownManagerRefresh then IH:ResumeCooldownManagerRefresh() end
            IH:ResumeDeferredRecoveryScan()
        end
        IH:Evaluate(true)
    end)
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates(false)) do
            if plate.namePlateUnitToken then nameplateUnits[plate.namePlateUnitToken] = true end
        end
    end
    self:Evaluate(true)
end

IH._DetectionTestHooks = {
    ReadCast = ReadCast,
    CollectCasts = CollectCasts,
    AddNameplate = function(unit) nameplateUnits[unit] = true end,
    RemoveNameplate = function(unit) nameplateUnits[unit] = nil end,
    Reset = function() wipe(nameplateUnits); cooldownElapsed = 0 end,
}
