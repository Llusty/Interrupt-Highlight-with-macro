local _, IH = ...
if IH.client ~= "Forever" then return end
local function PublicCall(object, method, ...)
    local ok, value = pcall(function(...) return object[method](object, ...) end, ...)
    if ok and IH.IsPublicValue(value) then return value end
end
function IH.TargetVisible(button)
    return PublicCall(button, "IsVisible") == true
end
function IH.ValidButton(button, slot)
    if not IH.TargetVisible(button) then return false end
    local ok, value = pcall(function() return button.action end)
    if not ok or not IH.IsPublicValue(value) then return false end
    if type(value) ~= "number" then value = PublicCall(button, "GetAttribute", "action") end
    if not IH.IsPublicValue(value) or type(value) ~= "number" or value ~= slot then return false end
    -- Exact action identity, including the learned rank; no stale slot reuse.
    local action = IH.QualifySlot(slot)
    if not action or not IH.IsPublicValue(action.spellID) or type(action.spellID)~="number" then return false end
    for _, cached in ipairs(IH.interruptActions or {}) do
        if cached.slot == slot then return action.spellID == cached.spellID and action.actionType == cached.actionType
                and action.actionValue == cached.actionValue and action.subType == cached.subType
                and action.castStop == cached.castStop end
    end
    return false
end
function IH.ValidCDMRecord(record)
    if not IH.BlizzardCDMEnabled() or not IH.TargetVisible(record.button) then return false end
    local id = PublicCall(record.button, "GetSpellID")
    return IH.IsPublicValue(id) and type(id)=="number" and id == record.spellID
end
local function Targets(report)
    local result, seen = {}, {}
    local bars, cdm, visible = 0, 0, 0
    local function Add(button, valid, kind, castStop)
        if seen[button] then return end
        seen[button]=true
        if kind=="action" then bars=bars+1 else cdm=cdm+1 end
        if IH.TargetVisible(button) then visible=visible+1 end
        local overlay=IH.HasCachedGlow(button)
        if valid and overlay and (not castStop or IH.db.enableCastStopHighlight) then
            result[#result+1]={button=button,castStop=castStop}
        end
        if report then
            local name=PublicCall(button,"GetName")
            if type(name)~="string" then name="anonymous" end
            IH.Chat("target "..kind.." name="..name..", visible="..tostring(IH.TargetVisible(button))
                ..", mapping-valid="..tostring(valid)..", overlay-created="..tostring(overlay)
                ..", show-requested="..tostring(valid and overlay))
        end
    end
    for _, action in ipairs(IH.interruptActions or {}) do
        for _, b in ipairs(IH.actionButtons[action.slot] or {}) do
            Add(b, IH.ValidButton(b,action.slot), "action", action.castStop)
        end
    end
    if IH.BlizzardCDMEnabled() then
        for _, r in ipairs(IH.GetCDMRecords()) do Add(r.button,IH.ValidCDMRecord(r),"CDM",r.actions[1].castStop) end
    end
    return result, bars, cdm, visible
end
function IH.EndPreview(reason)
    if not IH.previewRemaining then return end
    IH.previewRemaining=nil
    IH.HideAllGlows()
    IH.Chat("preview ended: "..reason)
end
function IH.ApplyPreview()
    IH.HideAllGlows()
    local targets=Targets()
    if #targets==0 then IH.EndPreview("no targets or mapping unsafe"); return end
    for _, target in ipairs(targets) do IH.SetGlow(target.button,true,target.castStop) end
end
function IH.PreviewGlow()
    if IH.InCombat() then IH.Chat("preview refused: combat"); return end
    if not IH.db or not IH.db.enabled then IH.Chat("preview refused: addon disabled; /ih on"); return end
    if IH.previewRemaining then IH.EndPreview("restarted") end
    local targets,bars,cdm,visible=Targets(true)
    if #targets==0 then
        IH.Chat("preview no targets: action buttons="..bars..", CDM="..cdm..", visible="..visible.."; mapping invalid, hidden or overlay unavailable; /ih scan")
        return
    end
    IH.previewRemaining=3
    IH.ApplyPreview()
    IH.Chat("preview started: action buttons="..bars..", CDM="..cdm..", visible="..visible..", show requested="..#targets..", duration=3s; manual visual check PENDING")
end
function IH.CaptureSnapshot(observed, units, requested, reason, conditional)
    -- Only allow-listed public data; never retain API values/frames/durations.
    local s={mode=IH.db.detectionMode, casts=observed, actions={}, targets=#Targets(), requested=requested, conditional=conditional or 0}
    local actions={}
    for _, a in ipairs(IH.interruptActions or {}) do actions[#actions+1]=a end
    for _, r in ipairs(IH.GetCDMRecords()) do
        for _, a in ipairs(r.actions) do if not a.slot then actions[#actions+1]=a end end
    end
    for i=1,math.min(#actions,8) do
        local a=actions[i]
        local d=IH.runtimeDetails and IH.runtimeDetails[a]
        if not d then d={real="not-evaluated",includingGCD="not-evaluated",usable="not-evaluated",range=IH.db.onlyInRange and "not-evaluated" or "off",gate="not-evaluated"} end
        s.actions[#s.actions+1]={slot=a.slot or 'CDM',id=a.spellID or 'unknown',source=a.source,
            realStage=d.realStage or "not-evaluated",includingGCDStage=d.includingGCDStage or "not-evaluated",cooldown=d.real,includingGCD=d.includingGCD,usable=d.usable,reason=d.gate,range=d.range}

    end
    s.reason = reason or ((conditional or 0)>0 and 'secret-forwarded' or (requested>0 and 'eligible-public' or (#units==0 and 'no-eligible-cast' or 'readiness-or-range-or-api')))
    IH.lastSnapshot=s
    if #observed>0 then
        if s.targets>0 then IH.lastCastSnapshot=s
        else s.reason="mapping-invalid-local"; IH.lastMappingSnapshot=s end
    end
    local signature=s.reason..":"..requested..":"..s.conditional..":"..s.targets..":"..#observed
    if signature~=IH.lastTraceSignature then
        IH.lastTraceSignature=signature
        IH.TraceTransition(s.reason,observed[1] and observed[1].unit,s.targets)
    end
end
function IH.Diagnose()
    IH.Status()
    IH.Chat("runtime API availability: selector="..tostring(type(C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean)=="function")
        ..", action-duration="..tostring(type(C_ActionBar and C_ActionBar.GetActionCooldownDuration)=="function")
        ..", spell-duration="..tostring(type(C_Spell and C_Spell.GetSpellCooldownDuration)=="function"))
    Targets(true)
    -- Explicit opt-in command; only public allow-listed metadata, never body.
    local function Text(v)
        if not IH.IsPublicValue(v) then return "restricted" end
        if type(v)=="string" then return (v:gsub("[%c|]","?")):sub(1,80) end
        if type(v)=="number" then return tostring(v) end
        return "unknown"
    end
    for _,d in ipairs(IH.slotDiagnostics or {}) do
        if d.actionType=="macro" or d.actionType=="spell" or d.restricted then
            local mapped,visible,valid=0,0,0
            for _,button in ipairs((IH.actionButtons or {})[d.slot] or {}) do
                mapped=mapped+1
                if IH.TargetVisible(button) then visible=visible+1 end
                if IH.ValidButton(button,d.slot) then valid=valid+1 end
            end
            IH.Chat("slot="..d.slot..", type="..Text(d.actionType)..", value-type="..Text(d.actionValueType)
                ..", value="..Text(d.actionValue)..", subType="..Text(d.subType)
                ..", class="..Text(d.macroClass)..", stage="..Text(d.macroStage)..", returns="..Text(d.macroReturnTypes)..", arity="..Text(d.macroReturnArity)
                ..", parser="..Text(d.macroParserReason)..", macro-name-type="..Text(d.macroNameType)
                ..", associated-id="..Text(d.macroAssociation)..", macro-index="..Text(d.macroIndex)..", macro-name="..Text(d.macroName)
                ..", source="..Text(d.resolutionSource or d.source)..", resolution="..Text(d.resolution or d.source)..", actual-id="..Text(d.spellID)
                ..", reason="..Text(d.reason)..", mapped="..mapped..", visible="..visible..", valid="..valid)
        end
    end
    local blocked=IH.lastMappingSnapshot
    if blocked then IH.Chat("MAPPING BLOCK SNAPSHOT: targets="..blocked.targets..", reason="..blocked.reason) end
    local m=IH.lastMappingBlock
    if m then IH.Chat("MAPPING TRANSITION: reason="..m.reason..", affected="..m.affected..", unit="..m.unit) end
    for _,t in ipairs(IH.traceHistory or {}) do IH.Chat("transition "..t.reason..", unit="..t.unit..", affected="..t.affected) end
    local s=IH.lastCastSnapshot or IH.lastSnapshot
    if not s then IH.Chat('No retained cast snapshot. /ih trace on before combat; /ih diagnose afterwards.');return end
    IH.Chat('LAST DIAGNOSTIC: mode='..s.mode..', targets='..s.targets..', renderer requested '..(s.conditional>0 and 'conditional-alpha' or (s.requested>0 and 'show' or 'hide'))..', reason='..s.reason)
    for _,c in ipairs(s.casts) do IH.Chat('unit='..c.unit..', cast=detected, interruptibility='..c.interruptibility) end
    for _,a in ipairs(s.actions) do
        IH.Chat('slot='..a.slot..', id='..a.id..', source='..a.source..', cooldown='..a.cooldown..', real-stage='..a.realStage..', includingGCD-stage='..a.includingGCDStage..', includingGCD='..a.includingGCD..', usable='..a.usable..', gate='..a.reason..', range='..a.range)
    end
    IH.Chat('Snapshot retained after cast/combat; requested state only, no alpha readback. Max 8 casts/actions.')
end
