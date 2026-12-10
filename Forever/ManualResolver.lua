local _,IH=...
if IH.client ~= "Forever" then return end
-- Read-only spellbook resolution for a single manual cast.
local previousPrepare,previousResolve=IH.PrepareMacroResolution,IH.MacroActionSpell
local names,cache={},{}
local bound=0
local Simple,BookToken
local function PublicCall(api,...)
    if type(api)~="function" then return false end
    local function Capture(...)return select("#",...),... end
    local ok,count,a,b,c=pcall(function(...)return Capture(api(...))end,...)
    if not ok then return false end
    if not IH.IsPublicValue(a) or not IH.IsPublicValue(b) or not IH.IsPublicValue(c) then return false end
    return true,a,b,c,count
end
function IH.PrepareMacroResolution()
    if IH.InCombat() then return end
    local account, character
    names, account, character = previousPrepare()
    names = names or {}
    bound, cache = (account or 0) + (character or 0), {}
    for i = 1, bound do
        local macro = IH.ReadMacro(i)
        local token = macro and Simple(macro.body)
        if token and not cache[token] then
            local id, why, spellName, rank = BookToken(token)
            cache[token] = {id=id, why=why, name=spellName, rank=rank}
        end
    end
end
local function KnownRank(id)
    local def = IH.CatalogEntry(id)
    if def then return IH.IsKnownCatalogSpell(id) end
    local cc = IH.macroOnlyCC[id]
    return cc and cc.stun and IH.IsKnownSpell(id, cc.pet) == true
end
local function CatalogRank(id)
    return IH.CatalogEntry(id) or IH.macroOnlyCC[id]
end
-- Bare /cast names select the highest learned rank. A name lookup may point
-- to the first/base rank, so enumerate public learned book entries once per
-- token per existing out-of-combat scan. Partial catalog => unknown rank closes.
local function BareRank(name,bank)
    local book=C_SpellBook
    if not Enum or not Enum.SpellBookSpellBank or bank~=Enum.SpellBookSpellBank.Player then return nil,"bare-pet-rank-unverified" end
    local ok,count=PublicCall(book.GetNumSpellBookSkillLines)
    if not ok or type(count)~="number" or count<1 or count>64 or count%1~=0 then return nil,"bare-rank-enumeration-unavailable" end
    local best,bestRank,family,visited=nil,-1,nil,0
    for line=1,count do
        local good,section=PublicCall(book.GetSpellBookSkillLineInfo,line)
        if not good or type(section)~="table" then return nil,"bare-book-section-unavailable" end
        local offset,amount=section.itemIndexOffset,section.numSpellBookItems
        if not IH.IsPublicValue(offset) or not IH.IsPublicValue(amount) then return nil,"bare-book-section-restricted" end
        if type(offset)~="number" or type(amount)~="number" or offset<0 or amount<0 or offset%1~=0 or amount%1~=0 or offset+amount>4096 then return nil,"bare-book-section-invalid" end
        visited=visited+amount;if visited>4096 then return nil,"bare-book-limit" end
        for slot=offset+1,offset+amount do
            local readable,item=PublicCall(book.GetSpellBookItemInfo,slot,bank)
            if not readable or type(item)~="table" or not IH.IsPublicValue(item.name) then return nil,"bare-book-item-restricted" end
            if item.name==name then
                for _,key in ipairs({"spellID","subName","isPassive","isOffSpec"}) do
                    if not IH.IsPublicValue(item[key]) then return nil,"bare-book-rank-restricted" end
                end
                if item.isPassive==false and item.isOffSpec==false then
                    local learned=IH.IsKnownSpell(item.spellID,false)
                    if learned==nil then return nil,"bare-learned-state-unknown" end
                    if learned then
                    local def=CatalogRank(item.spellID)
                    if not def or not KnownRank(item.spellID) then return nil,"bare-rank-outside-verified-catalog" end
                    if family and (family.name~=def.name or family.class~=def.class or family.pet~=def.pet) then return nil,"bare-rank-family-ambiguous" end
                    family=def
                    local rank=def.rank=="Unranked" and 0 or tonumber(def.rank:match("^Rank (%d+)$"))
                    if not rank or type(item.subName)~="string" then return nil,"bare-rank-unverified" end
                    if rank==bestRank and best.spellID~=item.spellID then return nil,"bare-rank-ambiguous" end
                    if rank>bestRank then best=item;bestRank=rank end
                    end
                end
            end
        end
    end
    if not best then return nil,"bare-learned-rank-not-found" end
    return best
end
BookToken=function(token)
    local book=C_SpellBook
    if not book or type(book.FindSpellBookSlotForSpell)~="function" or type(book.GetSpellBookItemInfo)~="function" then return nil,"spellbook-api-unavailable" end
    local ok,slot,bank=PublicCall(book.FindSpellBookSlotForSpell,token,false,false,false,false)
    if not ok then return nil,"spellbook-restricted" end
    if type(slot)~="number" or type(bank)~="number" then return nil,"spellbook-token-not-found" end
    local good,info=PublicCall(book.GetSpellBookItemInfo,slot,bank)
    if not good or type(info)~="table" then return nil,"spellbook-item-unavailable" end
    for _,key in ipairs({"spellID","name","subName","isPassive","isOffSpec"}) do
        if not IH.IsPublicValue(info[key]) then return nil,"spellbook-item-restricted" end
    end
    local id=info.spellID
    if type(id)~="number" or type(info.name)~="string" or type(info.subName)~="string" then return nil,"spellbook-item-invalid" end
    if info.isPassive~=false or info.isOffSpec~=false then return nil,"spellbook-item-inactive" end
    local ranked=info.subName~="" and info.name.."("..info.subName..")" or info.name
    if token~=info.name and token~=ranked then return nil,"spellbook-token-mismatch" end
    if not KnownRank(id) then return nil,"spellbook-rank-not-qualified" end
    if token==info.name then
        local best,why=BareRank(info.name,bank)
        if not best then return nil,why end
        return best.spellID,"spellbook-highest-verified-learned-rank",best.name,best.subName
    end
    return id,"spellbook-exact-token",info.name,info.subName
end
-- Recognize target groups without evaluating conditions or selecting a unit.
local targetUnits={focus=true,mouseover=true,target=true,player=true,pet=true}
local targetChecks={harm=true,help=true,exists=true,dead=true,nodead=true}
local function TargetGroup(group)
    if group=="" then return true end
    local unit, rest=group:match("^@([a-z]+)(.*)$")
    if not unit or not targetUnits[unit] then return false end
    while rest~="" do
        local check, tail=rest:match("^,([a-z]+)(.*)$")
        if not check or not targetChecks[check] then return false end
        rest=tail
    end
    return true
end

-- Only one cast token may follow the optional target groups.
Simple=function(body)
    if not IH.IsPublicValue(body) or type(body)~="string" then return nil,"body-unavailable" end
    if #body>4096 then return nil,"body-limit" end
    body=body:gsub("\r\n","\n")
    if body:find("[\r%z]") then return nil,"unsupported-control" end
    local lines={}
    for rawLine in (body.."\n"):gmatch("([^\n]*)\n") do
        local line=rawLine:match("^[ \t]*(.-)[ \t]*$")
        if line~="" then lines[#lines+1]=line end
    end
    if #lines<1 or #lines>2 then return nil,"command-count" end
    local cast=lines[#lines]:match("^/cast[ \t]+(.+)$")
    if not cast then return nil,"unsupported-command" end
    while cast:sub(1,1)=="[" do
        local group, rest=cast:match("^%[([^%[%]]*)%][ \t]*(.*)$")
        if not group or not TargetGroup(group) then return nil,"unsupported-target-group" end
        cast=rest
    end
    if cast=="" then return nil,"missing-cast-token" end
    if cast:find("[%c;%[%]!,/]") then return nil,"unsupported-cast-syntax" end
    if #lines==2 then
        local tip=lines[1]:match("^#showtooltip(.*)$")
        if tip==nil or (tip~="" and not tip:match("^[ \t]")) then return nil,"unsupported-tooltip" end
        tip=tip:match("^[ \t]*(.-)[ \t]*$")
        if tip~="" and tip~=cast then return nil,"tooltip-token-conflict" end
    end
    return cast,"single-cast"
end
function IH.MacroActionSpell(slot,value,subType,detail)
    detail=detail or {}
    detail.macroClass="unresolved";detail.macroStage="identity"
    if not IH.IsPublicValue(value) or not IH.IsPublicValue(subType) then return nil,"macro-action-restricted" end
    if subType~=nil and subType~="macro" and subType~="spell" then return nil,"unsupported-macro-subtype" end
    if value~=nil and type(value)~="number" then return nil,"macro-action-type-invalid" end
    local index
    if (subType==nil or subType=="macro") and type(value)=="number" and value%1==0 and value>=1 and value<=bound then index=value end
    if not index then
        local ok,name=PublicCall(C_ActionBar and C_ActionBar.GetActionText or GetActionText,slot)
        if ok and type(name)=="string" then
            detail.macroName=name;detail.macroNameType="string"
            index=names[name:lower()]
        end
    end
    if not index then return previousResolve(slot,value,subType,detail) end
    local ok,name,icon,body=PublicCall(GetMacroInfo,index)
    if not ok or type(name)~="string" or type(body)~="string" then return nil,"macro-info-restricted-or-missing" end
    if detail.macroName and name~=detail.macroName then return nil,"macro-identity-changed" end
    detail.macroIndex=index;detail.macroName=name;detail.macroNameType=type(name)
    local token,parseReason=Simple(body)
    detail.macroParserReason=parseReason
    if not token then
        detail.macroClass="complex-or-owned";detail.macroStage="existing-verified-resolver"
        local id,why=previousResolve(slot,value,subType,detail)
        if detail.resolutionSource=="owned-verified-macro" then detail.macroClass="owned-generated" end
        return id,why
    end
    detail.macroIndex=index;detail.macroClass="manual-simple";detail.macroStage="association"
    local safe,first,rank,third,arity=PublicCall(GetMacroSpell,index)
    detail.macroReturnArity=arity
    detail.macroReturnTypes=safe and (type(first).."/"..type(rank).."/"..type(third)) or "restricted-or-error"
    if type(GetMacroSpell)=="function" and not safe then return nil,"macro-association-restricted" end
    if safe and arity>3 then return nil,"macro-association-unsupported-arity" end
    if safe and ((first~=nil and type(first)~="number" and type(first)~="string")
        or (rank~=nil and type(rank)~="string") or (third~=nil and type(third)~="number")) then
        return nil,"macro-association-unsupported-types"
    end
    local associated=type(third)=="number" and third or (type(first)=="number" and first or nil)
    detail.macroAssociation=associated
    detail.macroStage="spellbook"
    local result=cache[token]
    if not result then return nil,"manual-token-cache-pending-scan" end
    if result.id then
        if type(first)=="string" and first~=result.name and first~=token then return nil,"macro-association-name-conflict" end
        if type(rank)=="string" and rank~="" and rank~=result.rank then return nil,"macro-association-rank-conflict" end
        -- A conflicting family is not overridden by a name match. Verify IDs.
        local function Compatible(native)
            if type(native)~="number" or native==result.id then return true end
            -- Verified catalog family plus exact public client ID, never name alone.
            local def,actual=CatalogRank(native),CatalogRank(result.id)
            if def and actual and def.name==actual.name and def.class==actual.class and def.pet==actual.pet
                and KnownRank(native) and C_Spell then
                local ok,info=PublicCall(C_Spell.GetSpellInfo,native)
                if ok and type(info)=="table" and IH.IsPublicValue(info.spellID) and IH.IsPublicValue(info.name)
                    and info.spellID==native and info.name==result.name then return true end
            end
            local api=C_Spell and C_Spell.GetBaseSpell
            local a,base=PublicCall(api,result.id)
            local b,nativeBase=PublicCall(api,native)
            return a and b and type(base)=="number" and base==nativeBase
        end
        if not Compatible(associated) or (subType=="spell" and not Compatible(value)) then
            return nil,"macro-native-spellbook-conflict"
        end
        detail.macroStage="qualified";detail.resolutionSource="manual-spellbook-verified"
        return result.id,"manual-spellbook-exact"
    end
    -- Preserve the previously verified exact-token path if book API is absent.
    -- A present but contradictory/restricted book result must fail closed.
    if result.why=="spellbook-api-unavailable" then
        detail.macroStage="existing-exact-token"
        return previousResolve(slot,value,subType,detail)
    end
    return nil,result.why
end
IH.ManualResolverTest={Simple=Simple,BookToken=BookToken}
