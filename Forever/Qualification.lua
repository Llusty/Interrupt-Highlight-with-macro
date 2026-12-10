local _, IH = ...
if IH.client ~= "Forever" then return end

function IH.PublicBoolean(call, ...)
    if type(call) ~= "function" then return nil end
    local ok, value = pcall(call, ...)
    if not ok or not IH.IsPublicValue(value) then return nil end
    if value == true then return true end
    if value == false then return false end
end

function IH.CatalogEntry(id)
    if not IH.IsPublicValue(id) or type(id) ~= "number" then return nil end
    return IH.catalog[id]
end

function IH.IsKnownSpell(id, pet)
    if not IH.IsPublicValue(id) or type(id) ~= "number" then return nil end
    if C_SpellBook and type(C_SpellBook.IsSpellKnown) == "function"
        and Enum and Enum.SpellBookSpellBank then
        local bank = pet and Enum.SpellBookSpellBank.Pet or Enum.SpellBookSpellBank.Player
        return IH.PublicBoolean(C_SpellBook.IsSpellKnown, id, bank)
    elseif type(IsSpellKnown) == "function" then
        return IH.PublicBoolean(IsSpellKnown, id, pet)
    end
end

function IH.IsKnownCatalogSpell(id)
    local entry = IH.CatalogEntry(id)
    if not entry then return false, "not-in-catalog" end
    local known = IH.IsKnownSpell(id, entry.pet)
    if known ~= true then return false, known == false and "not-learned" or "learned-unknown" end
    if entry.requiresOverride then
        -- The generic Feral Charge button also has a Cat variant without an
        -- interrupt. Never infer Bear from the name or from catalog membership.
        local api = C_Spell and C_Spell.GetOverrideSpell
        if type(api) ~= "function" then return false, "form-override-unavailable" end
        local ok, actual = pcall(api, id)
        if not ok or not IH.IsPublicValue(actual) then return false, "form-override-restricted" end
        if actual ~= entry.requiresOverride then return false, "not-confirmed-bear-override" end
    end
    return true, "known"
end

function IH.QualifySlot(slot)
    local native = IH.PublicBoolean(C_ActionBar and C_ActionBar.IsInterruptAction, slot)
    local d = {slot=slot, native=native == true, nativeState=native == nil and "unknown" or tostring(native), restricted=native == nil, catalog=false, source="none", reason="empty-or-unsupported"}
    local id, kind
    if type(GetActionInfo) == "function" then
        local ok, k, value, subType = pcall(GetActionInfo, slot)
        if ok and IH.IsPublicValue(k) then
            d.actionType=k;d.occupied=k~=nil
        end
        if ok and IH.IsPublicValue(k) and IH.IsPublicValue(value)
            and (k~="macro" or IH.IsPublicValue(subType)) then
            kind = k
            d.actionValue=value;d.actionValueType=type(value)
            if IH.IsPublicValue(subType) then d.subType=subType end
            if k ~= nil then d.occupied = true end
            -- Keep the actual rank for direct spells and public macro identities.
            -- Generated-body fallback is verified by the separate macro manager.
            if k == "spell" and type(value) == "number" then id=value
            elseif k == "macro" then
                if IH.MacroActionSpell then
                    id,d.resolution=IH.MacroActionSpell(slot,value,subType,d)
                elseif subType=="spell" and type(value)=="number" then id=value;d.resolution="native"
                elseif subType==nil and type(GetMacroSpell)=="function" then
                    local spellOK,spell=pcall(GetMacroSpell,value)
                    if spellOK and IH.IsPublicValue(spell) and type(spell)=="number" then id=spell end
                end
            end
        else d.restricted=true; d.reason="action-info-restricted" end
    else d.reason="action-info-unavailable" end
    d.spellID=id
    if kind=="macro" and not id then
        d.reason=d.resolution or "macro-spell-unresolved";return nil,d
    end
    local cc = id and IH.macroOnlyCC[id]
    if cc then
        if cc.stun and IH.IsKnownSpell(id, cc.pet) == true then
            d.source, d.reason, d.rank = "cast-stop", "qualified", cc.rank
            return {slot=slot, spellID=id, source=d.source, castStop=true, actionType=kind,
                actionValue=d.actionValue, subType=kind=="macro" and d.subType or nil}, d
        end
        d.reason="macro-only-CC";return nil,d
    end
    local entry=IH.CatalogEntry(id)
    local qualified, why=false, "not-in-catalog"
    if entry then
        d.rank=entry.rank
        qualified, why=IH.IsKnownCatalogSpell(id)
        d.catalog=qualified and (kind == "spell" or kind == "macro")
    end
    if native == true or d.catalog then
        d.source=native == true and (d.catalog and "native+catalog" or "native") or "catalog"
        d.reason="qualified"
        return {slot=slot, spellID=id, source=d.source, actionType=kind, actionValue=d.actionValue, subType=kind=="macro" and d.subType or nil, resolution=d.resolution}, d
    end
    if d.restricted then return nil,d end
    if kind == "spell" then d.reason=why
    elseif kind ~= nil then d.reason="unsupported-action-kind" end
    if native == nil then d.restricted=true end
    return nil,d
end
