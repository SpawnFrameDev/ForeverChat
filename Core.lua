-- ForeverChat: Core.lua
-- Saved settings, the tab list, and creating/closing Blizzard chat tabs.
-- The addon never restyles chat. It only creates normal Blizzard tabs and
-- tells each one which message types to receive.

local ADDON, ns = ...
local L = ns.L
ns.VERSION = "0.9.2"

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
    frames = {},           -- up to 0.9.1: tab key -> window number (now per character, see ForeverChatCharDB)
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
    local frame = _G["ChatFrame" .. i]
    return name and name ~= "" and (shown or docked or (frame and frame.isDocked)) and true or false, name
end

-- The message types a window has, as the game saves them (so the answer is the
-- same now and at the next login). Returns a set and how many there are.
local function windowTypes(i)
    local set, n = {}, 0
    local function add(g) 
        if type(g) ~= "string" then return end
        g = g:upper()
        if not set[g] then set[g] = true; n = n + 1 end
    end
    if GetChatWindowMessages then
        for _, g in ipairs({ GetChatWindowMessages(i) }) do add(g) end
    end
    if n == 0 then
        local frame = _G["ChatFrame" .. i]
        for _, g in pairs(frame and frame.messageTypeList or {}) do add(g) end
    end
    return set, n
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

---------------------------------------------------------------------------
-- Which tabs are ours (0.9.2)
-- The game keeps chat windows per character, so what we made is saved per
-- character too. A slot number or a name alone proves nothing: slots get reused
-- and anyone can have a "Guild" tab. When we can't tell, the tab is left alone
-- and its messages stay in General.
---------------------------------------------------------------------------
ns.slots = {}              -- tab key -> chat window number, while it's ours

local function records()
    ForeverChatCharDB = ForeverChatCharDB or {}
    ForeverChatCharDB.tabs = ForeverChatCharDB.tabs or {}
    return ForeverChatCharDB.tabs
end

local function signature(i)
    local list = {}
    for g in pairs((windowTypes(i))) do list[#list + 1] = g end
    table.sort(list)
    return table.concat(list, ",")
end

-- "exact": the window has exactly this tab's types. "part": only this tab's types,
-- but not all of them. nil: it has others too, or none.
local function matchTypes(i, key)
    local have, n = windowTypes(i)
    if n == 0 then return nil end
    local want, wanted = {}, 0
    for _, g in ipairs(ns.GROUPS[key]) do
        if hasGroup(g) and not want[g] then want[g] = true; wanted = wanted + 1 end
    end
    for g in pairs(have) do if not want[g] then return nil end end
    return n == wanted and "exact" or "part"
end

local function isOurName(tab, name) return name == tab.name or name == tab.en end

-- First run of 0.9.2+ on this character after an older version made its tabs.
local function upgrading()
    records()
    return not ForeverChatCharDB.upgraded and next(ForeverChatDB.frames) ~= nil
end

-- Finds this character's window for a tab. Returns its number, and true if we're
-- not sure enough to ever close it. taken: windows already used by another tab.
local function findTab(tab, taken)
    local rec = records()[tab.key]
    local slot = ns.slots[tab.key]
    -- found earlier this session and still open: keep it, whatever was renamed or changed
    if slot and not taken[slot] and windowInUse(slot) and select(2, windowTypes(slot)) > 0 then
        return slot, rec and rec.unsure
    end
    if rec and not taken[rec.slot] then
        local used, name = windowInUse(rec.slot)
        if used and name == rec.name
            and (signature(rec.slot) == rec.types or matchTypes(rec.slot, tab.key)) then
            return rec.slot, rec.unsure
        end
    end
    -- made by an older version, or on this character before 0.9.2
    local exact, part
    for i = 2, numWindows() do
        local used, name = windowInUse(i)
        if used and not taken[i] then
            local match = matchTypes(i, tab.key)
            if match == "exact" then
                if isOurName(tab, name) then return i end
                exact = exact or i
            elseif match == "part" and isOurName(tab, name) then
                part = part or i
            end
        end
    end
    if exact then return exact end
    -- Only when upgrading: our name and nothing but our types. Use it, never close it.
    if part and not rec and upgrading() then return part, true end
end

local function remember(tab, slot, unsure)
    local _, name = windowInUse(slot)
    records()[tab.key] = { slot = slot, name = name, types = signature(slot), unsure = unsure or nil }
end

-- Works out which windows are ours right now. Never creates, changes or closes one.
function ns.Bind()
    local db, taken, found = ForeverChatDB, {}, {}
    for _, tab in ipairs(ns.TABS) do
        if db.enabled and db.tabs[tab.key] then
            local slot, unsure = findTab(tab, taken)
            if slot then
                taken[slot] = true
                found[tab.key] = slot
                remember(tab, slot, unsure)
            end
        end
    end
    wipe(ns.frameRole)
    wipe(ns.active)
    wipe(ns.slots)
    ns.frameRole[ChatFrame1] = "general"
    for key, slot in pairs(found) do
        local frame = _G["ChatFrame" .. slot]
        if frame then
            ns.slots[key] = slot
            ns.active[key] = true
            ns.frameRole[frame] = key
        end
    end
    if ns.UpdatePrintHandler then ns.UpdatePrintHandler() end
    if ns.RefreshUnread then ns.RefreshUnread() end
end

local function openTab(tab)
    if not FCF_OpenNewWindow then return false end
    local before = {}
    for i = 1, numWindows() do before[i] = windowInUse(i) and true or false end
    local frame = FCF_OpenNewWindow(tab.name)
    if type(frame) ~= "table" then
        frame = nil                -- a client that doesn't return it: which window is new?
        for i = 1, numWindows() do
            if not before[i] and windowInUse(i) then frame = _G["ChatFrame" .. i]; break end
        end
    end
    if not frame then return false end
    configure(frame, tab.key)
    ns.slots[tab.key] = frame:GetID()
    remember(tab, frame:GetID())
    return true
end

local function closeTab(tab)
    local slot, unsure = findTab(tab, {})
    if slot and FCF_Close then
        local _, name = windowInUse(slot)
        -- a tab you renamed is yours now
        if unsure then
            ns.Print(L["The %s tab was left open because ForeverChat can't tell if you made it. Close it yourself if you don't need it."]:format(name))
        elseif isOurName(tab, name) then
            FCF_Close(_G["ChatFrame" .. slot])
        end
    end
    ns.slots[tab.key] = nil
    records()[tab.key] = nil
end

-- Bring the tabs in line with the settings. Safe to call any time.
-- 0.4.0 merged Party, Raid and Instance into one Group tab. Close the old
-- tabs once so their slots are free (the game has very few).
local OLD_TABS = { party = { "Party", "PARTY" }, raid = { "Raid", "RAID" },
                   instance = { "Instance", "INSTANCE_CHAT" } }
local function migrateGroupTabs(db)
    if db.migratedGroup then return end
    for key, old in pairs(OLD_TABS) do
        local slot = db.frames[key]
        local used, name = nil, nil
        if slot then used, name = windowInUse(slot) end
        -- its own chat type and nothing outside the Group tab's types
        if used and name == old[1] and matchTypes(slot, "group") and windowTypes(slot)[old[2]] and FCF_Close then
            FCF_Close(_G["ChatFrame" .. slot])
        end
        db.frames[key] = nil
        db.tabs[key] = nil
    end
    db.migratedGroup = true
end

local busy                 -- we're opening/closing tabs: don't react to our own changes
local function applyNow()
    local db = ForeverChatDB
    migrateGroupTabs(db)
    -- Close tabs that are off first, so their slots can be reused right away.
    for _, tab in ipairs(ns.TABS) do
        if not (db.enabled and db.tabs[tab.key]) and (ns.slots[tab.key] or records()[tab.key] or upgrading()) then
            closeTab(tab)
        end
    end
    ns.Bind()
    local missing = {}
    for _, tab in ipairs(ns.TABS) do
        if db.enabled and db.tabs[tab.key] and not ns.active[tab.key] and not openTab(tab) then
            missing[#missing + 1] = tab.name
        end
    end
    ns.Bind()
    ForeverChatCharDB.upgraded = true
    if #missing > 0 then
        ns.Print(L["No free chat tab slot for: %s. Close a chat tab you don't use, then type /fchat apply."]
            :format(table.concat(missing, ", ")))
    end
end

function ns.Apply()
    if InCombatLockdown() then ns.pendingApply = true; ns.Bind(); return end
    ns.pendingApply = nil
    busy = true
    local ok, err = pcall(applyNow)
    busy = false
    if not ok then error(err, 0) end
end

-- A tab was closed, or the game (re)loaded its chat windows: look again.
local function rebind()
    if not busy and ForeverChatDB then ns.Bind() end
end

-- Recreate one tab's message types from scratch (if the user changed them).
function ns.ResetTabGroups()
    for _, tab in ipairs(ns.TABS) do
        local frame = ns.FrameFor(tab.key)
        if frame then configure(frame, tab.key) end
    end
    ns.Bind()
end

-- The chat frame for a tab, or nil if it isn't there. With an event, only if the
-- tab really receives that kind of message: closing a tab, or unticking a message
-- type in it, sends those lines back to General instead of nowhere.
function ns.FrameFor(key, event)
    local slot = ns.active[key] and ns.slots[key]
    local frame = slot and _G["ChatFrame" .. slot]
    if not frame or ns.frameRole[frame] ~= key then return nil end
    if event and frame.IsEventRegistered and not frame:IsEventRegistered(event) then return nil end
    return frame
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
events:RegisterEvent("PLAYER_LOGOUT")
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
        C_Timer.After(0, function()
            ns.Apply()
            events:RegisterEvent("UPDATE_CHAT_WINDOWS")
            if FCF_Close and hooksecurefunc then hooksecurefunc("FCF_Close", rebind) end
        end)
    elseif event == "UPDATE_CHAT_WINDOWS" then
        C_Timer.After(0, rebind)            -- after the chat windows have handled it themselves
    elseif event == "PLAYER_LOGOUT" then
        rebind()                            -- save tabs as they are now (renamed, types changed)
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
            list[#list + 1] = tab.name .. "=" .. (ns.slots[tab.key] and ("#" .. ns.slots[tab.key]) or "off")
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
