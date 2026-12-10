local _, IH = ...
if IH.client ~= "Forever" then return end

local Call = IH.CallMacroAPI

function IH.MacroCompatibility()
    for _,api in ipairs({"FocusUnit","ClearFocus","SecureCmdOptionParse","CreateMacro","GetMacroInfo","GetMacroIndexByName","GetNumMacros","PickupMacro"}) do
        if type(_G[api])~="function" then return false,api.." unavailable; no macro saved" end
    end
    if type(SLASH_FOCUS1)~="string" or type(SLASH_CLEARFOCUS1)~="string" then return false,"focus slash commands unavailable" end
    return true,"Focus macro APIs available"
end
local function SpellInfo(id)
    if C_Spell and type(C_Spell.GetSpellInfo)=="function" then
        local info=Call(C_Spell.GetSpellInfo,id)
        if type(info)=="table" and IH.IsPublicValue(info.name) and IH.IsPublicValue(info.iconID) and IH.IsPublicValue(info.spellID) then
            return info.name,info.iconID,info.spellID
        end
    end
    local name,_,icon,_,_,_,actual=Call(GetSpellInfo,id)
    return name,icon,actual
end
local function Ability(id,definition,kind)
    local known
    if kind=="trueInterrupt" then known=IH.IsKnownCatalogSpell(id) else known=IH.IsKnownSpell(id,false)==true end
    if not known then return end
    local name,icon=SpellInfo(id)
    if type(name)~="string" or name=="" then return end
    local rank=Call(C_Spell and C_Spell.GetSpellSubtext,id)
    if rank==nil and type(GetSpellInfo)=="function" then local _,r=Call(GetSpellInfo,id);rank=r end
    local token=name
    local reason
    if definition.rank~="Unranked" then
        if type(rank)~="string" or rank=="" then reason="localized rank unavailable" else token=name.."("..rank..")" end
    end
    -- Resolve the exact localized name/rank through this client's spell API.
    local _,_,actual=SpellInfo(token)
    if actual~=id then reason="localized name/rank does not resolve to actual ID "..id end
    if token:find("[\r\n;]") then reason="unsafe spell token" end
    local body=IH.FocusMacroBody(token)
    if not IH.MacroFits(body) then reason="macro exceeds client byte limit" end
    return {spellID=id,name=name,rank=rank,token=token,icon=icon or 134400,kind=kind,blocked=reason,body=body}
end
function IH.MacroAbilities()
    if IH.InCombat() then return {} end
    local list={}
    for id,def in pairs(IH.catalog) do local a=Ability(id,def,"trueInterrupt");if a then list[#list+1]=a end end
    for id,def in pairs(IH.macroOnlyCC or {}) do local a=Ability(id,def,"castStop");if a then list[#list+1]=a end end
    table.sort(list,function(a,b)if a.kind~=b.kind then return a.kind=="trueInterrupt" end;return a.spellID<b.spellID end)
    return list
end
local function Records()
    if type(InterruptHighlightForeverCharacterDB) ~= "table" then InterruptHighlightForeverCharacterDB = {} end
    local db = InterruptHighlightForeverCharacterDB
    if type(db.generatedMacros) ~= "table" then db.generatedMacros = {} end
    return db.generatedMacros
end

function IH.MacroAction(action, ability)
    if not ability or not IH.MacroCompatibility() or Call(InCombatLockdown) ~= false then return end
    local id = ability.spellID
    local definition = IH.catalog[id] or IH.macroOnlyCC[id]
    if not definition then return end
    ability = Ability(id, definition, IH.catalog[id] and "trueInterrupt" or "castStop")
    if not ability then return end
    if action == "DRAG" then return IH.PickupFocusMacro(ability) end
    if action ~= "SAVE" and action ~= "REFRESH" then return end

    local records = Records()
    local macro
    if action == "SAVE" then
        macro = IH.CreateFocusMacro(ability)
        if not macro then
            IH.Chat("Macro not created. Check the character macro bank and refresh the list.")
            return
        end
        records[id] = {name = macro.name, body = ability.body}
    elseif type(SetMacroSpell) == "function" then
        local state, live = IH.FocusMacroState(ability)
        local record = records[id] or records[tostring(id)]
        if state == "READY" and type(record) == "table" and record.name == live.name
            and type(record.body) == "string" and IH.MacroBodyMatches(record.body, ability.body) then macro = live end
    end

    if macro and type(SetMacroSpell) == "function" and Call(InCombatLockdown) == false
        and IH.MacroAssociation(macro.index) ~= id then
        pcall(SetMacroSpell, macro.index, ability.token)
        if IH.MacroAssociation(macro.index) ~= id then IH.Chat("Native macro cooldown association could not be confirmed.") end
    end
    IH.QueueRefresh("macro-refresh")
    return true
end

-- Read-only resolution. No ownership adoption, command parser or protected calls.
-- Built once per existing 180-slot scan, never per runtime frame.
local macroNames, macroPatterns = {}, {}
local macroIndexLimit = 0
function IH.PrepareMacroResolution()
    if IH.InCombat() then return end
    local accountLimit, characterLimit
    macroNames, accountLimit, characterLimit = IH.IndexMacroNames()
    macroNames = macroNames or {}
    macroIndexLimit = (accountLimit or 0) + (characterLimit or 0)
    macroPatterns = {}
    for _,a in ipairs(IH.MacroAbilities()) do
        if not a.blocked then
            local bodies={a.body, "/cast "..a.token,
                "#showtooltip "..a.token.."\n/cast "..a.token,
                "#showtooltip\n/cast "..a.token}
            -- Resolve bare syntax through the client, not the highest catalog rank.
            local _,_,bareID=SpellInfo(a.name)
            if bareID==a.spellID and not a.name:find("[%c;]") then
                bodies[#bodies+1]="/cast "..a.name
                bodies[#bodies+1]="#showtooltip "..a.name.."\n/cast "..a.name
                bodies[#bodies+1]="#showtooltip\n/cast "..a.name
            end
            for _,body in ipairs(bodies) do
                if macroPatterns[body]~=nil and macroPatterns[body]~=a.spellID then
                    macroPatterns[body]=false
                else macroPatterns[body]=a.spellID end
            end
        end
    end
    return macroNames, accountLimit, characterLimit
end
local function SemanticSpell(m)
    local id=macroPatterns[m.body:gsub("\r\n","\n"):gsub("\n$","")]
    if not id then return end
    if IH.catalog[id] then
        if not IH.IsKnownCatalogSpell(id) then return end
    elseif not IH.IsKnownSpell(id,false) then return end
    return id
end
function IH.MacroActionSpell(slot,value,subType,detail)
    detail=detail or {}
    if not IH.IsPublicValue(value) or not IH.IsPublicValue(subType) then
        return nil,"macro-action-restricted"
    end
    if value~=nil and type(value)~="number" then return nil,"macro-action-type-invalid" end
    local index
    if subType==nil or subType=="macro" then
        -- Legacy index contract: only a real, bounded live macro may be read.
        if type(value)=="number" and value%1==0 and value>=1 and value<=macroIndexLimit then index=value end
    elseif subType~="spell" then
        return nil,"unsupported-macro-subtype"
    end
    if subType=="spell" or not index then
        -- 71139 ActionButton.lua consumes value as spellID, never macro index.
        local name=Call(C_ActionBar and C_ActionBar.GetActionText or GetActionText,slot)
        -- Use the unique label indexed during the scan. Verify the live macro below.
        if type(name)=="string" then index=macroNames[name:lower()];detail.macroName=name end
        if not index then return nil,type(name)=="string" and "ambiguous-macro-identity" or "macro-spell-unresolved" end
    end
    local m=IH.ReadMacro(index)
    if not m then return nil,"macro-spell-unresolved" end
    if detail.macroName and m.name~=detail.macroName then
        return nil,"macro-identity-changed"
    end
    detail.macroIndex=m.index;detail.macroName=m.name
    local associated=IH.MacroAssociation(index)
    detail.macroAssociation=associated
    local actual=SemanticSpell(m)
    if actual then
        -- Never replace a different family returned by the client with body ID.
        local native=subType=="spell" and (type(value)=="number" and value or nil) or associated
        if type(native)=="number" and native~=actual then
            local nativeName=SpellInfo(native)
            local actualName=SpellInfo(actual)
            if type(nativeName)~="string" or nativeName~=actualName then
                return nil,"macro-native-body-conflict"
            end
        end
        detail.resolutionSource=native==actual and "native+verified-macro" or "catalog+verified-macro"
        return actual,"verified-macro-semantics"
    end
    if subType=="spell" then return nil,"ambiguous-or-unsupported-macro-body" end
    -- A native base ID is not proof of the rank selected by arbitrary text.
    -- No parser for conditionals, castsequence, /run, aliases or multiple spells.
    return nil,"ambiguous-or-unsupported-macro-body"
end
