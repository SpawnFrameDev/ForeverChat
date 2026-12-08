-- ForeverChat: Core.lua
-- Saved settings, the tab list, and creating/closing Blizzard chat tabs.
-- The addon never restyles chat. It only creates normal Blizzard tabs and
-- tells each one which message types to receive.

local ADDON, ns = ...
local L = ns.L
ns.VERSION = "0.9.1"

-- Tab order as they appear after General. "key" is used in saved settings.
ns.TABS = {
    { key = "group",    name = L["Group"], en = "Group" },
    { key = "guild",    name = L["Guild"], en = "Guild" },
    { key = "friends",  name = L["Friends"], en = "Friends" },
    { key = "loot",     name = L["Loot"], en = "Loot" },
    { key = "professions", name = L["Professions"], en = "Professions" },
    { key = "system",   name = L["System"], en = "System" },
}

-- Blizzard message groups each tab subscribes to (only groups the client
-- knows are added). Fine sorting on top of this happens in Sorting.lua.
ns.GROUPS = {
    group    = { "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING",
                 "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" },
    guild    = { "GUILD", "OFFICER" },
    friends  = { "WHISPER", "BN_WHISPER", "SAY", "YELL" },
    loot     = { "LOOT", "MONEY", "CURRENCY", "SYSTEM", "TRADESKILLS" },
    professions = { "TRADESKILLS", "SKILL", "LOOT" },
    system   = { "SYSTEM", "ACHIEVEMENT", "GUILD_ACHIEVEMENT", "SKILL",
                 "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN", "COMBAT_FACTION_CHANGE",
                 "CHANNEL", "BN_INLINE_TOAST_ALERT", "ERRORS", "IGNORED",
                 "AFK", "DND", "PET_INFO", "TARGETICONS" },
}

local DEFAULTS = {
    enabled = true,
    tabs = { group = true, guild = true, friends = true, loot = true, professions = true,
             system = true },
    tabSetsChat = true,    -- clicking a tab sets where you talk (/p, /g, say...)
    goldLines = true,      -- "Vendor: +1g 20s" lines in the Loot tab
    -- floating text on screen (0.7.0): your loot and auction notices
    floatText = true, floatItems = true, floatMoney = true,
    floatQuest = true, floatMail = true,   -- 0.8.0: quest rewards and mailbox money
    unreadCounts = true,                    -- 0.8.0: a count on Group, Guild and Friends tabs
    floatSold = true, floatWon = true, floatOutbid = true, floatExpired = true,
    floatPosted = false, floatCancelled = false,
    floatSize = 1,
    listings = {},         -- your listing prices by item name, so "Sold" can show them
    addonPrints = true,    -- addon print() output goes to the System tab
    otherCrafts = true,    -- "Bob creates X." lines from other players go to Professions (off = hidden)
    frames = {},           -- tab key -> chat frame index we created
}

ns.frameRole = {}          -- chat frame -> tab key ("general" for ChatFrame1)
ns.active = {}             -- tab key -> true while that tab exists and is on

ns.issecret = issecretvalue or function() return false end

function ns.Print(msg)
    (DEFAULT_CHAT_FRAME or ChatFrame1):AddMessage("|cff66ccffForeverChat:|r " .. msg)
end

---------------------------------------------------------------------------
-- Chat API lookups. Midnight-era clients moved some ChatFrame_* globals
-- into ChatFrameUtil or frame methods, so try each spelling.
---------------------------------------------------------------------------
local function chatUtil(name)
    if ChatFrameUtil and ChatFrameUtil[name] then return ChatFrameUtil[name] end
    return _G["ChatFrame_" .. name]
end
ns.chatUtil = chatUtil

local function frameCall(frame, name, ...)
    if type(frame[name]) == "function" then return frame[name](frame, ...) end
    local fn = chatUtil(name)
    if fn then return fn(frame, ...) end
end

local function hasGroup(group)
    return ChatTypeGroup == nil or ChatTypeGroup[group] ~= nil
end

local function numWindows()
    return NUM_CHAT_WINDOWS or 10
end

local function windowInUse(i)
    local name, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(i)
    return name and name ~= "" and (shown or docked), name
end

local function findByName(name)
    for i = 1, numWindows() do
        local used, wname = windowInUse(i)
        if used and wname == name then return i end
    end
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local function configure(frame, key)
    frameCall(frame, "RemoveAllMessageGroups")
    frameCall(frame, "RemoveAllChannels")
    for _, group in ipairs(ns.GROUPS[key]) do
        if hasGroup(group) then frameCall(frame, "AddMessageGroup", group) end
    end
end

-- Make sure a tab still receives every type it owns (General hides them, so
-- a missing type would vanish). Only adds; never removes what you added.
local function ensureGroups(frame, key)
    local list = frame.messageTypeList
    if type(list) ~= "table" then return end
    local have = {}
    for _, g in ipairs(list) do have[g] = true end
    for _, group in ipairs(ns.GROUPS[key]) do
        if not have[group] and hasGroup(group) then frameCall(frame, "AddMessageGroup", group) end
    end
end

-- Returns the chat frame for a tab, creating it if needed.
local function ensureTab(tab)
    local db = ForeverChatDB
    local index = db.frames[tab.key]
    if index and not windowInUse(index) then index = nil end
    index = index or findByName(tab.name) or (tab.en and findByName(tab.en))

    if index then
        db.frames[tab.key] = index
        local frame = _G["ChatFrame" .. index]
        if frame then ensureGroups(frame, tab.key) end
        return frame
    end

    if not FCF_OpenNewWindow then return nil end
    local frame = FCF_OpenNewWindow(tab.name)
    if not frame then
        local i = findByName(tab.name)
        frame = i and _G["ChatFrame" .. i]
    end
    if not frame then return nil end
    configure(frame, tab.key)
    db.frames[tab.key] = frame:GetID()
    return frame
end

local function closeTab(tab)
    local db = ForeverChatDB
    local index = db.frames[tab.key]
    if index and windowInUse(index) then
        local frame = _G["ChatFrame" .. index]
        local _, name = windowInUse(index)
        -- Only close it if it is still the tab we made (user didn't repurpose it).
        if frame and (name == tab.name or name == tab.en) and FCF_Close then FCF_Close(frame) end
    end
    db.frames[tab.key] = nil
end

-- Bring the tabs in line with the settings. Safe to call any time.
-- 0.4.0 merged Party, Raid and Instance into one Group tab. Close the old
-- tabs once so their slots are free (the game has very few).
local OLD_TABS = { { key = "party", name = "Party" }, { key = "raid", name = "Raid" },
                   { key = "instance", name = "Instance" } }
local function migrateGroupTabs(db)
    if db.migratedGroup then return end
    for _, tab in ipairs(OLD_TABS) do
        closeTab(tab)
        db.tabs[tab.key] = nil
    end
    db.migratedGroup = true
end

function ns.Apply()
    if InCombatLockdown() then ns.pendingApply = true; return end
    ns.pendingApply = nil
    local db = ForeverChatDB
    migrateGroupTabs(db)
    wipe(ns.frameRole)
    wipe(ns.active)
    ns.frameRole[ChatFrame1] = "general"

    -- Close tabs that are off first, so their slots can be reused right away.
    for _, tab in ipairs(ns.TABS) do
        if not (db.enabled and db.tabs[tab.key]) then closeTab(tab) end
    end
    local missing = {}
    for _, tab in ipairs(ns.TABS) do
        if db.enabled and db.tabs[tab.key] then
            local frame = ensureTab(tab)
            if frame then
                ns.frameRole[frame] = tab.key
                ns.active[tab.key] = true
            else
                missing[#missing + 1] = tab.name
            end
        end
    end
    if #missing > 0 then
        ns.Print(L["No free chat tab slot for: %s. Close a chat tab you don't use, then type /fchat apply."]
            :format(table.concat(missing, ", ")))
    end
    if ns.UpdatePrintHandler then ns.UpdatePrintHandler() end
end

-- Recreate one tab's message types from scratch (if the user changed them).
function ns.ResetTabGroups()
    for _, tab in ipairs(ns.TABS) do
        local index = ForeverChatDB.frames[tab.key]
        local frame = index and _G["ChatFrame" .. index]
        if frame and ns.active[tab.key] then configure(frame, tab.key) end
    end
end

function ns.FrameFor(key)
    if not ns.active[key] then return nil end
    local index = ForeverChatDB.frames[key]
    return index and _G["ChatFrame" .. index]
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------
local function copyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        ForeverChatDB = ForeverChatDB or {}
        copyDefaults(DEFAULTS, ForeverChatDB)
        if ns.InitSorting then ns.InitSorting() end
        if ns.InitExtras then ns.InitExtras() end
        if ns.InitFloat then ns.InitFloat() end
        if ns.InitTabChat then ns.InitTabChat() end
        if ns.InitUnread then ns.InitUnread() end
        if ns.InitSettings then ns.InitSettings() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        events:UnregisterEvent("PLAYER_ENTERING_WORLD")
        -- Wait one frame so Blizzard has restored the saved chat windows.
        C_Timer.After(0, ns.Apply)
    elseif event == "PLAYER_REGEN_ENABLED" and ns.pendingApply then
        ns.Apply()
    end
end)

---------------------------------------------------------------------------
-- /fchat
---------------------------------------------------------------------------
SLASH_FOREVERCHAT1 = "/fchat"
SLASH_FOREVERCHAT2 = "/foreverchat"
SlashCmdList.FOREVERCHAT = function(input)
    local cmd = strlower(strtrim(input or ""))
    if cmd == "apply" then
        ns.Apply(); ns.Print(L["Tabs updated."])
    elseif cmd == "reset" then
        ns.ResetTabGroups(); ns.Print(L["Tab message types reset to ForeverChat's defaults."])
    elseif cmd == "on" or cmd == "off" then
        ForeverChatDB.enabled = (cmd == "on"); ns.Apply()
        ns.Print(cmd == "on" and L["On."] or L["Off. Your sorted tabs are closed and chat is back to normal."])
    elseif cmd == "move" then
        if ns.ToggleFloatMove then ns.ToggleFloatMove() end
    elseif cmd == "float" then
        local err = ns.FloatTest and ns.FloatTest()
        ns.Print(err and ("Floating text error: " .. err) or "Sample floating text sent. If you don't see it, type /fchat check.")
    elseif cmd == "check" then
        local function has(x) return x and "|cff44ff44yes|r" or "|cffff4444NO|r" end
        ns.Print("v" .. ns.VERSION .. " API check:")
        ns.Print("  message filter: " .. has(chatUtil("AddMessageEventFilter")))
        ns.Print("  add message group: " .. has(chatUtil("AddMessageGroup") or ChatFrame1.AddMessageGroup))
        ns.Print("  new window: " .. has(FCF_OpenNewWindow) .. "   close window: " .. has(FCF_Close))
        ns.Print("  friend check: " .. has(C_FriendList and C_FriendList.IsFriend))
        ns.Print("  print handler: " .. has(setprinthandler))
        local list = {}
        for _, tab in ipairs(ns.TABS) do
            list[#list + 1] = tab.name .. "=" .. (ns.active[tab.key] and ("#" .. ForeverChatDB.frames[tab.key]) or "off")
        end
        ns.Print("  tabs: " .. table.concat(list, ", "))
        ns.Print("  last auction notice arrived: " .. (ns.lastAuctionVia or "none yet"))
        ns.Print("  floating text: " .. (ForeverChatDB.floatText and "on" or "OFF") .. ", events seen: " .. (ns.floatEvents or 0)
            .. (ns.floatError and (", last error: " .. ns.floatError) or ", no errors"))
    elseif ns.OpenSettings and cmd == "" then
        ns.OpenSettings()
    else
        ns.Print("/fchat — settings · /fchat apply · /fchat reset · /fchat on|off · /fchat move · /fchat float · /fchat check")
    end
end
