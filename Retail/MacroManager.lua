local _, IH = ...
if IH.client ~= "Retail" then return end

local Call = IH.CallMacroAPI
local additionalMacroCastStops = IH.additionalMacroCastStops

local function SpellInfo(spellID)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = Call(C_Spell.GetSpellInfo, spellID)
        if type(info) == "table" then
            return Call(function() return info.name, info.iconID end)
        end
    end
    if GetSpellInfo then local name, _, icon = Call(GetSpellInfo, spellID); return name, icon end
end

local function SpellAvailable(spellID)
    return Call(IsPlayerSpell, spellID) == true or Call(IsSpellKnown, spellID) == true
end

local function PositiveSpellID(value)
    value = tonumber(value)
    return value and value > 0 and value or nil
end

local function SpellBookPlayerBank()
    return Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
end

local function SpellBookContains(spellID)
    local bank = SpellBookPlayerBank()
    if not spellID then return false end
    if not bank or not C_SpellBook or not C_SpellBook.IsSpellInSpellBook then
        return SpellAvailable(spellID)
    end
    return Call(C_SpellBook.IsSpellInSpellBook, spellID, bank, true) == true
end

local function FindMappedSpell(api, spellID)
    local mapped = Call(api, spellID)
    if type(mapped) == "number" and mapped > 0 and mapped < math.huge and mapped % 1 == 0 then
        return mapped
    end
end

local function ResolveCastStop(canonicalSpellID)
    canonicalSpellID = PositiveSpellID(canonicalSpellID)
    if not canonicalSpellID then return nil, false end

    local override = FindMappedSpell(C_Spell and C_Spell.GetOverrideSpell, canonicalSpellID)
    local bookOverride = FindMappedSpell(C_SpellBook and C_SpellBook.FindSpellOverrideByID, canonicalSpellID)
    local effectiveSpellID = override ~= canonicalSpellID and override or bookOverride or canonicalSpellID
    local baseSpellID = FindMappedSpell(C_SpellBook and C_SpellBook.FindBaseSpellByID, effectiveSpellID)
    local known = SpellBookContains(canonicalSpellID) or SpellBookContains(effectiveSpellID)
        or SpellBookContains(bookOverride) or SpellBookContains(baseSpellID)
    return effectiveSpellID, known
end

function IH:RefreshMacroCandidates()
    local records = {}
    for canonicalSpellID, definition in pairs(additionalMacroCastStops) do
        local effectiveSpellID, known = ResolveCastStop(canonicalSpellID)
        local name, icon = SpellInfo(effectiveSpellID or canonicalSpellID)
        if known then
            records[#records + 1] = {
                spellID = canonicalSpellID, effectiveSpellID = effectiveSpellID or canonicalSpellID,
                name = name, icon = icon, castStopType = definition.category, label = definition.label,
                class = definition.class, spec = definition.spec,
            }
        end
        self.castStopDiagnostics = self.castStopDiagnostics or {}
        self.castStopDiagnostics[canonicalSpellID] = {
            known = known, effectiveSpellID = effectiveSpellID or canonicalSpellID, name = name,
        }
    end
    table.sort(records, function(a, b) return a.spellID < b.spellID end)
    self.spellbookCastStopRecords = records
    if self.RefreshMacroRows and self.optionsPanel and self.optionsPanel:IsShown() then
        self:RefreshMacroRows()
    end
    return records
end

local function Ability(spellID, effectiveID, kind, label)
    local name, icon = SpellInfo(effectiveID)
    if type(name) ~= "string" or name == "" or name:find("[%c;]") then return end
    return {
        spellID = spellID, effectiveID = effectiveID, name = name, icon = icon or 134400, kind = kind, label = label,
        body = IH.FocusMacroBody(name),
    }
end

function IH:BuildDetectedAbilities(includeActionBar)
    local result, seen = {}, {}
    local function Add(spellID, effectiveID, kind, label)
        if seen[spellID] then return end
        local ability = Ability(spellID, effectiveID, kind, label)
        if ability then result[#result + 1] = ability; seen[spellID] = true end
    end
    for spellID in pairs(self.interruptSpells) do
        local effectiveID = FindMappedSpell(C_Spell and C_Spell.GetOverrideSpell, spellID) or spellID
        if SpellAvailable(spellID) or SpellAvailable(effectiveID) then Add(spellID, effectiveID, "trueInterrupt") end
    end
    for _, record in ipairs(self.spellbookCastStopRecords or {}) do
        Add(record.spellID, record.effectiveSpellID, "castStop", record.label)
    end
    if includeActionBar then
        for _, record in ipairs(self.interruptRecords or {}) do
            if record.spellID then Add(record.canonicalID or record.spellID, record.effectiveID or record.spellID, "trueInterrupt") end
        end
    end
    table.sort(result, function(a, b)
        if a.kind ~= b.kind then return a.kind == "trueInterrupt" end
        return a.name < b.name
    end)
    return result
end

function IH:RecognizeGeneratedSpellForMacro(index)
    local macro = self.ReadMacro(index)
    if not macro then return end
    local name = macro.body:match("^#showtooltip ([^%c;]+)\n")
    if not name or not self.MacroBodyMatches(macro.body, self.FocusMacroBody(name)) then return end
    local association = self.MacroAssociation(index)
    local recognized
    for _, ability in ipairs(self:BuildDetectedAbilities()) do
        if ability.name == name then
            if not association or association == ability.effectiveID or association == ability.spellID then
                if recognized and recognized ~= ability.spellID then return end
                recognized = ability.spellID
            end
        end
    end
    return recognized
end

function IH:ResolveMacroSpellForActionLabel(slot, expectedSpellID, names)
    local label = Call(C_ActionBar and C_ActionBar.GetActionText or GetActionText, slot)
    local index = self.MacroIndexForLabel(names, label)
    if not index then return end
    local strict = self:RecognizeGeneratedSpellForMacro(index)
    if not strict then
        local associated = self.MacroAssociation(index)
        if associated == expectedSpellID then return associated, false end
        return
    end
    local ability = self:ResolveRuntimeCastStop(strict) or self:ResolveRuntimeInterrupt(strict)
    if strict == expectedSpellID or (ability and ability.effectiveID == expectedSpellID) then
        return strict, true
    end
end

function IH:ScheduleMacroStateRefresh()
    if self.macroRefreshPending then return end
    self.macroRefreshPending = true
    local function Refresh()
        self.macroRefreshPending = nil
        self:RefreshButtonCache()
        if self.RefreshCooldownManagerCache then self:RefreshCooldownManagerCache() end
        self:Evaluate(true)
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.05, Refresh) else Refresh() end
end

function IH:CreateGeneratedMacro(ability)
    if not ability or Call(InCombatLockdown) ~= false then return end
    for _, current in ipairs(self:BuildDetectedAbilities(true)) do
        if current.spellID == ability.spellID and current.body == ability.body then
            if self.CreateFocusMacro(current) then
                self:ScheduleMacroStateRefresh()
            else
                self:Print("Macro not created. Check the character macro bank and refresh the list.")
            end
            return
        end
    end
end
