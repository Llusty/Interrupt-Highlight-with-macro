local _, IH = ...
if IH.client ~= "Forever" then return end

-- Forever TEST4-5.1 combines native metadata with the verified local catalog.
local watchedNameplates = {}
local runTime = 0
local activeCastObserved = false

local function PublicBoolean(call, ...)
    if type(issecretvalue)~="function" then return nil end
    if type(call) ~= "function" then return nil end
    local ok, result = pcall(call, ...)
    if not ok or not IH.IsPublicValue(result) then return nil end
    if result == true then return true end
    if result == false then return false end
    return nil
end

local function SpellIDForAction(action)
    if action and IH.IsPublicValue(action.spellID) and type(action.spellID) == "number" then
        return action.spellID
    end
    return nil
end

local function EnableSpellRangeIfNeeded()
    if not IH.db.onlyInRange then return end
    if not (C_Spell and type(C_Spell.EnableSpellRangeCheck) == "function") then return end
    for _, action in ipairs(IH.interruptActions or {}) do
        local spellID = SpellIDForAction(action)
        if spellID then pcall(C_Spell.EnableSpellRangeCheck, spellID, true) end
    end
end

-- A class is public metadata, never the value of a restricted result.
local function Class(value)
    if type(issecretvalue)~="function" then return "unsupported" end
    local ok,secret=pcall(issecretvalue,value)
    if not ok then return "error" end
    if secret then return "secret" end
    if not IH.IsPublicValue(value) then return "restricted" end
    if value == nil then return "nil" end
    if value == true then return "public-true" end
    if value == false then return "public-false" end
    return "invalid"
end
IH.ResultClass = Class
local function Bool(call, ...)
    if type(call) ~= "function" then return nil,"unsupported" end
    local ok,value=pcall(call,...)
    if not ok then return nil,"error" end
    return value,Class(value)
end
local function Duration(api,key,ignore)
    if type(api) ~= "function" then return nil,"unsupported","duration-api" end
    local ok,d=pcall(api,key,ignore)
    if not ok then return nil,"error","duration-api" end
    if not IH.IsPublicValue(d) then return nil,Class(d).."-object","duration-object" end
    if d==nil then return nil,"nil","duration-object" end
    if type(d)~="table" and type(d)~="userdata" then return nil,"invalid-object","duration-object" end
    local got,method=pcall(function() return d.IsActive end)
    if not got then return nil,"error","IsActive-lookup" end
    local value,class=Bool(method,d)
    return value,class,"IsActive"
end
local function Readiness(action)
    local gates,detail={}, {real="not-evaluated",includingGCD="not-evaluated",usable="not-evaluated"}
    if type(issecretvalue)~="function" then return gates,detail,"secret-classifier-unsupported" end
    local spell=SpellIDForAction(action)
    if IH.CatalogEntry(spell) then
        local known,why=IH.IsKnownCatalogSpell(spell)
        if not known then return gates,detail,why end
    end
    if action.castStop and IH.IsKnownSpell(spell, false) ~= true then
        return gates,detail,"not-learned"
    end
    local api,key
    if action.slot then api,key=C_ActionBar and C_ActionBar.GetActionCooldownDuration,action.slot
    else api,key=C_Spell and C_Spell.GetSpellCooldownDuration,spell end
    if not key then return gates,detail,"missing-key" end
    local real,rc,rs=Duration(api,key,true);detail.real=rc;detail.realStage=rs
    local inc,ic,ics=Duration(api,key,false);detail.includingGCD=ic;detail.includingGCDStage=ics
    local usable,uc=Bool(C_Spell and C_Spell.IsSpellUsable,spell);detail.usable=uc
    gates={{value=real,class=rc,pass=false},{value=inc,class=ic,pass=false},{value=usable,class=uc,pass=true}}
    return gates,detail
end
IH.ReadinessGates=Readiness
function IH.IsActionReady(action)
    local gates,d,why=Readiness(action)
    if why then return false,why end
    if d.real=="public-true" then return false,"real-cooldown" end
    if d.includingGCD=="public-true" then return false,"gcd-or-cooldown" end
    for _,g in ipairs(gates) do
        if g.class=="secret" then return false,"secret-forwardable" end
        if g.class~=(g.pass and "public-true" or "public-false") then return false,"gate-"..g.class end
    end
    return true,"ready"
end
local function RangeGate(action,unit)
    if not IH.db.onlyInRange then return true,"public-true" end
    local value,class=Bool(C_Spell and C_Spell.IsSpellInRange,SpellIDForAction(action),unit)
    -- Only public nil allows fallback; public false and secret are authoritative.
    if class=="nil" and action.slot then
        if action.actionType=="macro" then
            local _,supported=Bool(C_ActionBar and C_ActionBar.HasRangeRequirements,action.slot)
            if supported~="public-true" then return nil,"unsupported-macro-range" end
        end
        return Bool(C_ActionBar and C_ActionBar.IsActionInRange,action.slot,unit)
    end
    return value,class
end
function IH.ActionInRange(action,unit)
    local value,class=RangeGate(action,unit)
    if class=="public-true" then return true end
    if class=="public-false" then return false end
end
IH.RangeGate=RangeGate

local function IsHostile(unit)
    if type(UnitExists) ~= "function" or type(UnitCanAttack) ~= "function" then return false end
    return PublicBoolean(UnitExists, unit) == true
       and PublicBoolean(UnitCanAttack, "player", unit) == true
end

local function CastStatus(unit)
    local function Read(api, channel)
        if type(api) ~= "function" then return false, "unsupported" end
        if type(issecretvalue)~="function" then return false,"unsupported" end
        local ok, name, _, _, _, _, _, v7, v8 = pcall(api, unit)
        if not ok then return false, "error" end
        -- A restricted name is not absence; still inspect only the flag's class.
        if IH.IsPublicValue(name) and type(name) ~= "string" then return false,"unknown" end
        local flag
        if channel then flag=v7 else flag=v8 end
        local class=Class(flag)
        if class=="secret" then return true,"restricted",flag,true end
        if class=="public-false" then return true,"known-interruptible",false,true end
        if class=="public-true" then return true,"known-blocked" end
        return true, class
    end
    local active, state, flag, renderable = Read(UnitCastingInfo, false)
    if active then return active, state, flag, renderable end
    return Read(UnitChannelInfo, true)
end
IH.CastStatus = CastStatus

local function CollectCastingUnits()
    local candidates = {"target"}
    if IH.db.detectionMode == "all" then
        for nameplate in pairs(watchedNameplates) do candidates[#candidates+1]=nameplate end
    end
    local active, eligible, observed, flags, castStopUnits = false, {}, {}, {}, {}
    for _, unit in ipairs(candidates) do
        if IsHostile(unit) then
            local casting, state, flag, renderable = CastStatus(unit)
            if casting then
                active=true
                castStopUnits[#castStopUnits+1] = unit
                if #observed < 8 then observed[#observed+1]={unit=unit, interruptibility=state} end
            end
            if renderable then
                if state=="known-interruptible" then table.insert(eligible,1,unit) else eligible[#eligible+1]=unit end
                flags[unit]=flag
            end
        end
    end
    return active, eligible, observed, flags, castStopUnits
end

function IH.UpdateRuntime()
    if not IH.db then return end
    if IH.previewRemaining then
        if IH.InCombat() or not IH.db.enabled then IH.EndPreview("disabled-or-combat")
        else IH.ApplyPreview(); return end
    end
    local hasActions = (IH.interruptActions and #IH.interruptActions > 0)
        or (IH.GetCDMRecords and #IH.GetCDMRecords() > 0)
    if not IH.db.enabled or not hasActions then
        IH.HideAllGlows()
        activeCastObserved = false
        if IH.traceEnabled then IH.CaptureSnapshot({}, {}, 0, "disabled-or-empty-cache") end
        return
    end
    local active,units,observed,flags,castStopUnits=CollectCastingUnits()
    activeCastObserved=active
    IH.runtimeDetails={}
    local requested,conditional=0,0
    local function Render(button,actions,valid)
        local state="hide"
        local first = actions[1]
        if valid and active and first then
            if first.castStop then
                if IH.db.enableCastStopHighlight and IH.db.highlightPotentialCastStops then
                    state=IH.RenderRuntimeGates(button,actions,castStopUnits,flags,true)
                else IH.SetGlow(button,false) end
            else
                state=IH.RenderRuntimeGates(button,actions,units,flags)
            end
        else IH.SetGlow(button,false) end
        if state=="show" then requested=requested+1 end
        if state=="conditional-alpha" then conditional=conditional+1 end
    end
    local bySlot={}
    for _,action in ipairs(IH.interruptActions) do bySlot[action.slot]=action end
    for slot,buttons in pairs(IH.actionButtons or {}) do
        for _,button in ipairs(buttons) do Render(button,{bySlot[slot]},IH.ValidButton(button,slot)) end
    end
    if IH.BlizzardCDMEnabled and IH.BlizzardCDMEnabled() then
        for _,record in ipairs(IH.GetCDMRecords()) do Render(record.button,record.actions,IH.ValidCDMRecord(record)) end
    else IH.ClearCooldownManagerCache() end
    if IH.traceEnabled and (active or not IH.lastSnapshot) then
        IH.CaptureSnapshot(observed,units,requested,not active and "no-cast-observed" or nil,conditional)
    end
end

local function DiscoverButtonFrames()
    local actionsBySlot, found, count = {}, {}, 0
    for _, action in ipairs(IH.interruptActions or {}) do
        actionsBySlot[action.slot] = true
    end
    if not next(actionsBySlot) or type(EnumerateFrames) ~= "function" then
        IH.actionButtons = found
        IH.actionButtonCount = 0
        return
    end
    local ok, frame = pcall(EnumerateFrames)
    while ok and frame and count < 10000 do
        count = count + 1
        local actionSlot = nil
        local slotOK, candidate = pcall(function() return frame.action end)
        if slotOK and IH.IsPublicValue(candidate) and type(candidate) == "number" then
            actionSlot = candidate
        end
        if not actionSlot and type(frame.GetAttribute) == "function" then
            slotOK, candidate = pcall(frame.GetAttribute, frame, "action")
            if slotOK and IH.IsPublicValue(candidate) and type(candidate) == "number" then
                actionSlot = candidate
            end
        end
        if actionSlot and actionsBySlot[actionSlot] and type(frame.GetWidth) == "function" then
            local widthOK, width = pcall(frame.GetWidth, frame)
            if widthOK and IH.IsPublicValue(width) and type(width) == "number" and width > 8 then
                if not found[actionSlot] then found[actionSlot] = {} end
                found[actionSlot][#found[actionSlot]+1] = frame
            end
        end
        ok, frame = pcall(EnumerateFrames, frame)
    end
    IH.actionButtons = found
    local targets = 0
    for _, buttons in pairs(found) do
        for _, button in ipairs(buttons) do
            IH.GetGlowOverlay(button)
            targets = targets + 1
        end
    end
    IH.actionButtonCount = targets
end

function IH.RebuildRuntimeCache(_reason)
    if IH.InCombat() then
        IH.combatRefreshPending = true
        return false
    end
    IH.combatRefreshPending = false
    if IH.previewRemaining then IH.EndPreview("cache-rebuild") end
    IH.HideAllGlows()
    EnableSpellRangeIfNeeded()
    IH.mappingInvalid = false
    DiscoverButtonFrames() -- bounded, only startup/manual/deferred scans
    if type(IH.RebuildCooldownManagerCache) == "function" then
        IH.RebuildCooldownManagerCache()
    end
    IH.UpdateRuntime()
    IH.RefreshPanel()
    return true
end

-- One bounded rebuild per event burst; never enumerate globally in combat.
local refreshQueued = false
function IH.QueueRefresh(reason)
    IH.scanPending = true
    IH.combatRefreshPending = true
    if IH.InCombat() or refreshQueued then return end
    refreshQueued = true
    local function Refresh()
        refreshQueued = false
        if IH.InCombat() then return end
        if not IH.scanPending and not IH.combatRefreshPending then return end
        IH.ScanActionSlots(reason or "automatic")
    end
    if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(0.15, Refresh)
    else Refresh() end
end
-- Trace metadata is bounded and public; no API operands or frame references retained.
function IH.TraceTransition(reason, unit, affected)
    if not IH.traceEnabled then return end
    local counts=IH.traceCounters or {}; IH.traceCounters=counts
    if counts[reason]==nil then
        local size=0;for _ in pairs(counts) do size=size+1 end
        if size>=31 then reason="other" end
    end
    counts[reason]=math.min((counts[reason] or 0)+1,65535)
    local history=IH.traceHistory or {}; IH.traceHistory=history
    local entry={reason=reason,unit=unit or "none",affected=affected or 0}
    history[#history+1]=entry
    if #history>24 then table.remove(history,1) end
    return entry
end
function IH.InvalidateMappings(reason)
    if IH.previewRemaining then IH.EndPreview("mapping-changed") end
    -- Pending discovery is not evidence that every existing reference changed.
    -- UpdateRuntime revalidates each known frame and exact slot identity locally.
    IH.mappingInvalid = true -- refresh status only, never a global render veto
    IH.lastScanResult = "changed; automatic refresh pending"
    IH.QueueRefresh(reason)
    IH.UpdateRuntime()
    if IH.traceEnabled then
        local affected=0
        for slot,buttons in pairs(IH.actionButtons or {}) do
            for _,button in ipairs(buttons) do
                if IH.TargetVisible(button) and not IH.ValidButton(button,slot) then affected=affected+1 end
            end
        end
        local entry=IH.TraceTransition("mapping-"..reason,"none",affected)
        if affected>0 then IH.lastMappingBlock=entry end
    end
end

local frame = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_REGEN_DISABLED", "ACTIONBAR_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_FLAGS", "UNIT_FACTION",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "PLAYER_REGEN_ENABLED", "CVAR_UPDATE", "ADDON_LOADED",
    "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_TALENT_UPDATE", "SPELLS_CHANGED", "UNIT_PET", "ACTIONBAR_SLOT_CHANGED", "UPDATE_SHAPESHIFT_FORM", "UPDATE_MACROS", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "EDIT_MODE_LAYOUTS_UPDATED",
}) do frame:RegisterEvent(event) end

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "NAME_PLATE_UNIT_ADDED" then
        if IH.IsPublicValue(arg1) and type(arg1) == "string" and arg1:match("^nameplate%d+$") then watchedNameplates[arg1] = true end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if IH.IsPublicValue(arg1) and type(arg1) == "string" and arg1:match("^nameplate%d+$") then watchedNameplates[arg1] = nil end
    elseif event == "CVAR_UPDATE" then
        if IH.IsPublicValue(arg1) and arg1 == "cooldownViewerEnabled" then
            if not (IH.BlizzardCDMEnabled and IH.BlizzardCDMEnabled()) then
                IH.ClearCooldownManagerCache()
            elseif IH.InCombat() then
                IH.combatRefreshPending = true
            else
                IH.RebuildCooldownManagerCache()
            end
        end
    elseif event == "ADDON_LOADED" then
        if IH.IsPublicValue(arg1) and arg1 == "Blizzard_CooldownViewer" and IH.db then
            if type(IH.RegisterCooldownManagerCallbacks) == "function" then
                IH.RegisterCooldownManagerCallbacks()
            end
            if IH.InCombat() then IH.combatRefreshPending=true
            else IH.RebuildCooldownManagerCache() end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if IH.scanPending or IH.combatRefreshPending then IH.QueueRefresh("combat-deferred") end
    elseif event == "SPELLS_CHANGED" or event == "UNIT_PET"
        or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "PLAYER_TALENT_UPDATE"
        or event == "ACTIONBAR_SLOT_CHANGED" or event == "UPDATE_MACROS"
        or event == "UPDATE_SHAPESHIFT_FORM" or event == "ACTIONBAR_PAGE_CHANGED"
        or event == "UPDATE_BONUS_ACTIONBAR" or event == "EDIT_MODE_LAYOUTS_UPDATED" then
        IH.InvalidateMappings(event)
    end
    if event == "PLAYER_REGEN_DISABLED" and IH.previewRemaining then IH.EndPreview("combat") end
    if IH.traceEnabled then
        local unit
        if IH.IsPublicValue(arg1) and type(arg1)=="string" and (arg1=="target" or arg1:match("^nameplate%d+$")) then unit=arg1 end
        IH.TraceTransition(event,unit,0)
    end
    if IH.db then IH.UpdateRuntime() end
end)

frame:SetScript("OnUpdate", function(_, elapsed)
    if IH.previewRemaining then
        IH.previewRemaining=IH.previewRemaining-elapsed
        if IH.previewRemaining<=0 then IH.EndPreview("timer"); IH.UpdateRuntime() else IH.ApplyPreview() end
        return
    end
    if not activeCastObserved then return end
    runTime = runTime + elapsed
    if runTime >= 0.20 then
        runTime = 0
        IH.UpdateRuntime()
    end
end)
