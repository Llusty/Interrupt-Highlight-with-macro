local _, IH = ...

local function Public(value)
    return not (issecretvalue and issecretvalue(value))
        and not (canaccessvalue and not canaccessvalue(value))
end

function IH.CallMacroAPI(api, ...)
    if type(api) ~= "function" then return end
    local ok, a, b, c, d, e, f, g = pcall(api, ...)
    if ok and Public(a) and Public(b) and Public(c) and Public(d)
        and Public(e) and Public(f) and Public(g) then return a, b, c, d, e, f, g end
end
local Call = IH.CallMacroAPI

local function Limit(key, fallback)
    local constants = Constants and Constants.MacroConsts
    local value = constants and constants[key]
    if Public(value) and value == nil then value = _G[key] end
    if Public(value) and type(value) == "number" and value >= 1 and value <= 1000 and value % 1 == 0 then
        return value
    end
    return fallback
end

function IH.FocusMacroBody(token)
    return ("#showtooltip %s\n/cast [@focus,exists,nodead,harm] %s\n/stopmacro [@focus,exists,nodead,harm]\n/focus target\n/cleartarget\n/targetenemy\n/cast %s\n/target focus\n/clearfocus\n/startattack"):format(token, token, token)
end

function IH.MacroFits(body)
    return #body <= Limit("MAX_MACRO_LENGTH", 255)
end

function IH.MacroBodyMatches(body, expected)
    return body == expected or body == expected .. "\n"
end

function IH.ReadMacro(index)
    if not Public(index) or type(index) ~= "number" or index < 1 or index % 1 ~= 0 then return end
    local name, icon, body = Call(GetMacroInfo, index)
    if type(name) == "string" and name ~= "" and type(body) == "string" then
        return { index = index, name = name, icon = icon, body = body }
    end
end

function IH.MacroAssociation(index)
    local first, _, third = Call(GetMacroSpell, index)
    if type(third) == "number" then return third end
    if type(first) == "number" then return first end
end

-- Cache labels for one action-bar scan. Duplicate names cannot identify a slot.
function IH.IndexMacroNames()
    local names = {}
    local accountLimit = Limit("MAX_ACCOUNT_MACROS", 120)
    local characterLimit = Limit("MAX_CHARACTER_MACROS", 30)
    for index = 1, accountLimit + characterLimit do
        local ok, name = pcall(GetMacroInfo, index)
        if not ok or not Public(name) or (name ~= nil and type(name) ~= "string") then return end
        if name and name ~= "" then
            local key = name:lower()
            if names[key] == nil then names[key] = index else names[key] = false end
        end
    end
    return names, accountLimit, characterLimit
end

function IH.MacroIndexForLabel(names, label)
    if not names or type(label) ~= "string" or label == "" then return end
    local index = names[label:lower()]
    if index and Call(GetMacroIndexByName, label) == index then return index end
end

local function FocusMacroSlot(ability, names, accountLimit)
    local base = "IH" .. ability.spellID
    local maxName = Limit("MAX_MACRO_NAME_LENGTH", 16)
    local free, ready, ambiguous
    local function Check(suffix)
        local name = base:sub(1, maxName - #suffix) .. suffix
        local index = names[name:lower()]
        if index and index > accountLimit then
            local macro = IH.ReadMacro(index)
            if macro and macro.name:lower() == name:lower() and IH.MacroBodyMatches(macro.body, ability.body) then
                if ready then ambiguous = true else ready = macro end
            end
        elseif index == nil and not free and Call(GetMacroIndexByName, name) == 0 then
            free = name
        end
    end
    Check("")
    for code = 65, 90 do Check(string.char(code)) end
    for number = 2, 99 do Check(tostring(number)) end
    if ambiguous then return "UNAVAILABLE" end
    if ready then return "READY", ready end
    if free then return "CREATE", free end
    return "UNAVAILABLE"
end

function IH.FocusMacroState(ability, names, accountLimit)
    if Call(InCombatLockdown) ~= false or not ability or ability.blocked or not IH.MacroFits(ability.body) then
        return "UNAVAILABLE"
    end
    if names == nil then names, accountLimit = IH.IndexMacroNames() end
    if not names then return "UNAVAILABLE" end
    return FocusMacroSlot(ability, names, accountLimit)
end

-- No EditMacro or DeleteMacro. A collision uses a free technical suffix.
function IH.CreateFocusMacro(ability)
    if Call(InCombatLockdown) ~= false or not ability or ability.blocked or not IH.MacroFits(ability.body) then return end
    local names, accountLimit, characterLimit = IH.IndexMacroNames()
    if not names then return end
    local state, name = FocusMacroSlot(ability, names, accountLimit)
    if state ~= "CREATE" then return end
    local _, count = Call(GetNumMacros)
    if type(count) ~= "number" or count < 0 or count % 1 ~= 0 or count >= characterLimit then return end
    if Call(GetMacroIndexByName, name) ~= 0 or Call(InCombatLockdown) ~= false then return end
    local saved = IH.ReadMacro(Call(CreateMacro, name, ability.icon, ability.body, true))
    if saved and saved.index > accountLimit and saved.index <= accountLimit + characterLimit
        and saved.name == name and IH.MacroBodyMatches(saved.body, ability.body) then
        return saved
    end
end

function IH.PickupFocusMacro(ability)
    local state, macro = IH.FocusMacroState(ability)
    if state ~= "READY" or Call(InCombatLockdown) ~= false or type(PickupMacro) ~= "function" then return false end
    return (pcall(PickupMacro, macro.index))
end
