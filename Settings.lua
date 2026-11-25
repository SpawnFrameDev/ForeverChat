-- ForeverChat: Settings.lua
-- A page under Options > AddOns > ForeverChat. One checkbox per tab plus
-- the two extras. Every change applies right away.

local ADDON, ns = ...
local L = ns.L
local category

local LABELS = {
    group = { "Group", "Party, raid (including raid warnings) and instance chat. You're only ever in one group at a time, so they share a tab." },
    guild = { "Guild", "Guild and officer chat." },
    friends = { "Friends", "Whispers from people on your friends list and Battle.net friends. Their say/yell also shows here (and stays in General)." },
    loot = { "Loot", "Item drops from mobs and chests, gold looted, currency, vendor and auction house gold, and auction house sold/won/outbid/expired messages." },
    professions = { "Professions", "Crafting (yours, plus other players' if that setting is on), skill-ups, and what you get from fishing, mining and herbalism." },
    system = { "System", "Server and game messages: achievements, XP and reputation, errors, AFK/DND, friends coming online, channel notices." },
}

local function addCheckbox(name, key, tbl, default, tooltip, onChange)
    local setting = Settings.RegisterAddOnSetting(category, "ForeverChat_" .. key, key, tbl,
        Settings.VarType.Boolean, name, default)
    Settings.CreateCheckbox(category, setting, tooltip)
    setting:SetValueChangedCallback(onChange)
end

local function build()
    local db = ForeverChatDB
    category = Settings.RegisterVerticalLayoutCategory("ForeverChat")

    addCheckbox(L["Enable ForeverChat"], "enabled", db, true,
        L["Turn off to close the sorted tabs. General chat goes back to showing everything."], ns.Apply)

    for _, tab in ipairs(ns.TABS) do
        local label = LABELS[tab.key]
        addCheckbox(L["%s tab"]:format(L[label[1]]), tab.key, db.tabs, true,
            L[label[2]] .. "\n\n" .. L["Turned off: these messages stay in General like normal."], ns.Apply)
    end

    addCheckbox(L["Clicking a tab sets where you talk"], "tabSetsChat", db, true,
        L["Click Group to talk in your party, raid or instance group (whichever you're in), Guild for guild. Friends whispers the last friend you talked to. General, Loot, Professions and System use Say. If you're not in that group yet, it uses Say. Typing /p, /g etc. still works as normal."],
        function() end)
    addCheckbox(L["Gold lines in Loot"], "goldLines", db, true,
        L["Adds a short line to the Loot tab when gold changes at a vendor, the auction house, the mailbox, a trainer or a flight master (the game doesn't print these)."],
        function() end)
    addCheckbox(L["Show other players' crafting"], "otherCrafts", db, true,
        L["\"Bob creates Bolt of Linen Cloth.\" lines from people near you. On: shown in the Professions tab. Off: hidden. Your own crafts always show."],
        function() end)
    addCheckbox(L["Addon messages in System"], "addonPrints", db, true,
        L["Text that addons print goes to the System tab instead of General. Some addons write straight to General and can't be moved."],
        ns.UpdatePrintHandler)

    Settings.RegisterAddOnCategory(category)
end

function ns.InitSettings()
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting) then return end
    local ok, err = pcall(build)
    if not ok then
        category = nil
        ns.Print(L["Settings page couldn't load (%s). Use /fchat commands instead."]:format(tostring(err)))
    end
end

function ns.OpenSettings()
    if category and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    else
        SlashCmdList.FOREVERCHAT("help")
    end
end
