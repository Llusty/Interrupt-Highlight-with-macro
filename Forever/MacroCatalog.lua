local _, IH = ...
if IH.client ~= "Forever" then return end
-- Partial reviewed CC catalog. Build 1.60.1.71139; stun entries can qualify for Cast Stop.
-- Facts: wago.tools; spellbook corroboration: talentsforever.com, Chris Baldwin, CC BY 4.0.
IH.macroOnlyCC = {
    [408] = {stun=true,name="Kidney Shot",rank="Rank 1",pet=false},
    [853] = {stun=true,name="Hammer of Justice",rank="Rank 1",pet=false},
    [1776] = {name="Gouge",rank="Rank 1",pet=false},
    [1777] = {name="Gouge",rank="Rank 2",pet=false},
    [1833] = {stun=true,name="Cheap Shot",rank="Unranked",pet=false},
    [5211] = {stun=true,name="Bash",rank="Rank 1",pet=false},
    [5588] = {stun=true,name="Hammer of Justice",rank="Rank 2",pet=false},
    [5589] = {stun=true,name="Hammer of Justice",rank="Rank 3",pet=false},
    [6798] = {stun=true,name="Bash",rank="Rank 2",pet=false},
    [8122] = {name="Psychic Scream",rank="Rank 1",pet=false},
    [8124] = {name="Psychic Scream",rank="Rank 2",pet=false},
    [8629] = {name="Gouge",rank="Rank 3",pet=false},
    [8643] = {stun=true,name="Kidney Shot",rank="Rank 2",pet=false},
    [8983] = {stun=true,name="Bash",rank="Rank 3",pet=false},
    [10308] = {stun=true,name="Hammer of Justice",rank="Rank 4",pet=false},
    [10888] = {name="Psychic Scream",rank="Rank 3",pet=false},
    [10890] = {name="Psychic Scream",rank="Rank 4",pet=false},
    [11285] = {name="Gouge",rank="Rank 4",pet=false},
    [11286] = {name="Gouge",rank="Rank 5",pet=false},
    [12809] = {stun=true,name="Concussion Blow",rank="Unranked",pet=false},
    [19503] = {name="Scatter Shot",rank="Unranked",pet=false},
}
