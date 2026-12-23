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
    loot = { "Loot", "Item drops from mobs, gold looted, currency, and vendor and auction house gold." },
    professions = { "Professions", "Crafting (yours, plus other players' if that setting is on), skill-ups, and what you get from fishing, mining, herbalism and chests (the game reports chests the same way as nodes)." },
    system = { "System", "Server and game messages: achievements, XP and reputation, errors, AFK/DND, friends coming online, channel notices, and auction house sold/won/outbid/expired messages." },
}

local function addCheckbox(name, key, tbl, default, tooltip, onChange)
    local setting = Settings.RegisterAddOnSetting(category, "ForeverChat_" .. key, key, tbl,
        Settings.VarType.Boolean, name, default)
    Settings.CreateCheckbox(category, setting, tooltip)
    setting:SetValueChangedCallback(onChange)
end

local layout
local function header(text)
    -- section titles are a nicety: skip them if this client's settings API differs
    pcall(function()
        if layout and CreateSettingsListSectionHeaderInitializer then
            layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
        end
    end)
end

local FLOAT = {
    { "floatItems",     true,  "Looted items",      "\"+Frilled Lichen x3\" when you loot an item from a mob, chest, fish or node. The same item looted again quickly adds up on one line." },
    { "floatMoney",     true,  "Looted money",      "\"+38c\" when you loot money." },
    { "floatQuest",     true,  "Quest money",       "\"+1g 20s  Quest\" when a quest you hand in pays money." },
    { "floatMail",      true,  "Mail money",        "\"+3g 40s  Mail\" when you take money from letters (auction sales, other players). Several letters add up on one line." },
    { "floatSold",      true,  "Auction sold",      "When one of your auctions sells, wherever you are. Shows the price you listed it at, if you posted it with ForeverChat installed (before the auction house cut)." },
    { "floatWon",       true,  "Auction won",       "When you win an auction." },
    { "floatOutbid",    true,  "Outbid",            "When someone outbids you." },
    { "floatExpired",   true,  "Auction expired",   "When one of your auctions ends without selling." },
    { "floatPosted",    false, "Auction posted",    "When you post an auction." },
    { "floatCancelled", false, "Auction cancelled", "When you cancel an auction." },
}

local function build()
    local db = ForeverChatDB
    category, layout = Settings.RegisterVerticalLayoutCategory("ForeverChat")

    addCheckbox(L["Enable ForeverChat"], "enabled", db, true,
        L["Turn off to close the sorted tabs. General chat goes back to showing everything."], ns.Apply)

    for _, tab in ipairs(ns.TABS) do
        local label = LABELS[tab.key]
        addCheckbox(L["%s tab"]:format(L[label[1]]), tab.key, db.tabs, true,
            L[label[2]] .. "\n\n" .. L["Turned off: these messages stay in General like normal."], ns.Apply)
    end

    addCheckbox(L["Clicking a tab sets where you talk"], "tabSetsChat", db, true,
        L["Click Group to talk in your party, raid or instance group (whichever you're in), Guild for guild. Friends whispers the last friend you talked to; if there isn't one yet, the chat box stays as it is. General, Loot, Professions and System use Say. If you're not in that group yet, it uses Say. Typing /p, /g etc. still works as normal."],
        function() end)
    addCheckbox(L["Gold lines in Loot"], "goldLines", db, true,
        L["Adds a short line to the Loot tab when gold changes at a vendor, the auction house, the mailbox, a trainer or a flight master (the game doesn't print these)."],
        function() end)
    addCheckbox(L["Show other players' crafting"], "otherCrafts", db, true,
        L["\"Bob creates Bolt of Linen Cloth.\" lines from people near you. On: shown in the Professions tab. Off: hidden. Your own crafts always show."],
        function() end)
    addCheckbox(L["Unread counts on tabs"], "unreadCounts", db, true,
        L["A small number on the Group, Guild and Friends tabs when messages arrive while you're on another tab. Not on General, Loot, Professions or System, where messages never stop. Your own messages don't count."],
        function() for _, k in ipairs({ "group", "guild", "friends" }) do if ns.UpdateUnread then ns.UpdateUnread(k) end end end)
    addCheckbox(L["Addon messages in System"], "addonPrints", db, true,
        L["Text that addons print goes to the System tab instead of General. Some addons write straight to General and can't be moved."],
        ns.UpdatePrintHandler)

    header(L["Floating text"])
    addCheckbox(L["Floating text on screen"], "floatText", db, true,
        L["Short text that floats up and fades near the middle of the screen for your loot and auction notices. Pick which ones below. Type /fchat move to move it."],
        function() end)
    for _, f in ipairs(FLOAT) do
        addCheckbox(L[f[3]], f[1], db, f[2], L[f[4]], function() end)
    end
    pcall(function()
        local setting = Settings.RegisterAddOnSetting(category, "ForeverChat_floatSize", "floatSize", db,
            Settings.VarType.Number, L["Floating text size"], 1)
        local options = Settings.CreateSliderOptions(0.6, 2, 0.1)
        if MinimalSliderWithSteppersMixin and options.SetLabelFormatter then
            options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
                function(v) return math.floor(v * 100 + 0.5) .. "%" end)
        end
        Settings.CreateSlider(category, setting, options, L["How big the floating text is."])
        setting:SetValueChangedCallback(function() if ns.UpdateFloat then ns.UpdateFloat() end end)
    end)

    -- who makes it (studio standard: every product says who made it and links home)
    header("ForeverChat " .. ns.VERSION .. "  ·  SpawnFrame  ·  spawnframe.dev")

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
