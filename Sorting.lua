-- ForeverChat: Sorting.lua
-- Decides which tab "owns" each chat line, then hides it everywhere else.
-- Only ChatFrame1 (General) and the tabs we created are affected; any other
-- chat window you have is left alone.

local _, ns = ...
local issecret = ns.issecret

-- Message type -> owning tab. Anything not listed stays where Blizzard puts it.
local OWNER = {
    CHAT_MSG_PARTY = "group", CHAT_MSG_PARTY_LEADER = "group",
    CHAT_MSG_GUILD = "guild", CHAT_MSG_OFFICER = "guild",
    CHAT_MSG_RAID = "group", CHAT_MSG_RAID_LEADER = "group", CHAT_MSG_RAID_WARNING = "group",
    CHAT_MSG_INSTANCE_CHAT = "group", CHAT_MSG_INSTANCE_CHAT_LEADER = "group",
    CHAT_MSG_MONEY = "loot", CHAT_MSG_CURRENCY = "loot",
    CHAT_MSG_SKILL = "professions",
}
for _, e in ipairs({
    "CHAT_MSG_ACHIEVEMENT", "CHAT_MSG_GUILD_ACHIEVEMENT",
    "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_COMBAT_FACTION_CHANGE",
    "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE", "CHAT_MSG_CHANNEL_NOTICE",
    "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL_LIST",
    "CHAT_MSG_BN_INLINE_TOAST_ALERT", "CHAT_MSG_BN_INLINE_TOAST_BROADCAST",
    "CHAT_MSG_BN_INLINE_TOAST_BROADCAST_INFORM",
    "CHAT_MSG_RESTRICTED", "CHAT_MSG_FILTERED", "CHAT_MSG_IGNORED",
    "CHAT_MSG_AFK", "CHAT_MSG_DND", "CHAT_MSG_PET_INFO", "CHAT_MSG_TARGETICONS",
}) do OWNER[e] = "system" end

-- These need a closer look (sender or text).
local SPECIAL = {
    CHAT_MSG_SYSTEM = true,
    CHAT_MSG_WHISPER = true, CHAT_MSG_WHISPER_INFORM = true,
    CHAT_MSG_BN_WHISPER = true, CHAT_MSG_BN_WHISPER_INFORM = true,
    CHAT_MSG_SAY = true, CHAT_MSG_YELL = true,
    CHAT_MSG_TRADESKILLS = true,
    CHAT_MSG_LOOT = true,
}

---------------------------------------------------------------------------
-- Auction house lines arrive as system messages. Build match patterns from
-- the game's own text so this works in any client language.
---------------------------------------------------------------------------
local AUCTION_STRINGS = {
    "ERR_AUCTION_SOLD_S", "ERR_AUCTION_WON_S", "ERR_AUCTION_STARTED",
    "ERR_AUCTION_REMOVED", "ERR_AUCTION_REMOVED_S", "ERR_AUCTION_OUTBID_S",
    "ERR_AUCTION_EXPIRED_S", "ERR_AUCTION_BID_PLACED", "ERR_AUCTION_COMMODITY_PURCHASED",
    "ERR_AUCTION_WON_COMMODITY",
}
local auctionPatterns = {}

local function toPattern(fmt)
    local p = fmt:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("\1", ".+"):gsub("\2", "%%d+")
    return "^" .. p .. "$"
end

local function buildPatterns()
    wipe(auctionPatterns)
    for _, name in ipairs(AUCTION_STRINGS) do
        local s = _G[name]
        if type(s) == "string" and s ~= "" then
            auctionPatterns[#auctionPatterns + 1] = toPattern(s)
        end
    end
end

ns._toPattern = toPattern

local function isAuctionLine(msg)
    if type(msg) ~= "string" or issecret(msg) then return false end
    for i = 1, #auctionPatterns do
        if msg:find(auctionPatterns[i]) then return true end
    end
    return false
end
ns.isAuctionLine = isAuctionLine

---------------------------------------------------------------------------
-- Friends
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Crafting: "You create X." is yours; "Bob creates X." is someone nearby.
---------------------------------------------------------------------------
local ownCraftPattern
local function isOwnCraft(msg, guid)
    if guid and not issecret(guid) and guid ~= "" and UnitGUID then
        return guid == UnitGUID("player")
    end
    if type(msg) ~= "string" or issecret(msg) then return true end   -- can't tell: keep it
    if ownCraftPattern == nil then
        local f = _G.TRADESKILL_LOG_FIRSTPERSON
        ownCraftPattern = type(f) == "string" and f ~= "" and ns._toPattern(f) or false
    end
    if ownCraftPattern then return msg:find(ownCraftPattern) ~= nil end
    return msg:find("^You ") ~= nil
end

---------------------------------------------------------------------------
-- Gathering: loot from a fishing bobber or a node (herb, ore, etc.) goes to
-- Professions. A loot window counts as gathering if the game says it's fishing
-- loot or any slot came from a world object rather than a creature.
---------------------------------------------------------------------------
local gathering, lootToken = false, 0

local function lootIsGathering()
    if IsFishingLoot and IsFishingLoot() then return true end
    if not (GetNumLootItems and GetLootSourceInfo) then return false end
    for i = 1, GetNumLootItems() do
        local src = GetLootSourceInfo(i)
        if type(src) == "string" and not issecret(src) and src:find("^GameObject") then return true end
    end
    return false
end

local lootWatch = CreateFrame("Frame")
lootWatch:SetScript("OnEvent", function(_, event)
    if event == "LOOT_READY" or event == "LOOT_OPENED" then
        lootToken = lootToken + 1
        gathering = gathering or lootIsGathering()
    elseif event == "LOOT_CLOSED" then
        -- Loot lines can print just after the window closes.
        local token = lootToken
        C_Timer.After(1, function() if lootToken == token then gathering = false end end)
    end
end)

-- "You receive loot: X." (your own pickup) vs. someone else in your group.
local ownLootPatterns
local function isOwnLoot(msg, guid)
    if guid and not issecret(guid) and guid ~= "" and UnitGUID then
        return guid == UnitGUID("player")
    end
    if type(msg) ~= "string" or issecret(msg) then return false end
    if not ownLootPatterns then
        ownLootPatterns = {}
        for _, name in ipairs({ "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE" }) do
            local f = _G[name]
            if type(f) == "string" and f ~= "" then ownLootPatterns[#ownLootPatterns + 1] = ns._toPattern(f) end
        end
    end
    for _, p in ipairs(ownLootPatterns) do if msg:find(p) then return true end end
    return false
end

local function isFriend(guid)
    if not guid or issecret(guid) or guid == "" then return false end
    if C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid) then return true end
    if C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID
        and C_BattleNet.GetGameAccountInfoByGUID(guid) then return true end
    return false
end

---------------------------------------------------------------------------
-- Classify: returns owner, copyTo
--   owner  = tab key that the line belongs to ("general" = stays in General)
--   copyTo = a tab that also shows it without taking it out of General
---------------------------------------------------------------------------
local active = ns.active
local lastEvent, lastLine, lastOwner, lastCopy

local function classify(event, msg, guid, lineID)
    if lineID and lineID == lastLine and event == lastEvent then return lastOwner, lastCopy end

    local owner, copy = OWNER[event], nil
    if owner == nil and SPECIAL[event] then
        if event == "CHAT_MSG_SYSTEM" then
            owner = (active.loot and isAuctionLine(msg)) and "loot" or "system"
        elseif event == "CHAT_MSG_LOOT" then
            owner = (gathering and isOwnLoot(msg, guid)) and "professions" or "loot"
        elseif event == "CHAT_MSG_TRADESKILLS" then
            if isOwnCraft(msg, guid) then owner = "professions"
            else owner = ForeverChatDB.otherCrafts and "professions" or "hidden" end
        elseif event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM" then
            owner = "friends"               -- Battle.net whispers are always friends
        elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
            owner = isFriend(guid) and "friends" or "general"
        else                                -- say / yell: stays in General, copied if friend
            owner = "general"
            if isFriend(guid) then copy = "friends" end
        end
    end
    -- Professions off: your crafts and gathering go to Loot, skill-ups to System,
    -- other players' crafting to General (or hidden).
    if owner == "professions" and not active.professions then
        if event == "CHAT_MSG_SKILL" then owner = "system"
        elseif event == "CHAT_MSG_TRADESKILLS" and not isOwnCraft(msg, guid) then owner = "general"
        else owner = "loot" end
    end
    -- A line whose tab is off falls back to General.
    if owner and owner ~= "general" and owner ~= "hidden" and not active[owner] then owner = "general" end

    if lineID and not issecret(lineID) then
        lastEvent, lastLine, lastOwner, lastCopy = event, lineID, owner, copy
    end
    return owner, copy
end

-- Blizzard calls this once per chat window per line. Return true = hide here.
local function filter(frame, event, msg, ...)
    local role = ns.frameRole[frame]
    if not role or not ForeverChatDB.enabled then return false end
    local lineID, guid = select(10, ...)        -- arg11 = lineID, arg12 = sender GUID
    if issecret(lineID) then lineID = nil end
    local owner, copy = classify(event, msg, guid, lineID)
    if owner == nil then return false end
    if role == "general" then return owner ~= "general" end
    return owner ~= role and copy ~= role
end

function ns.InitSorting()
    buildPatterns()
    for _, e in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED" }) do
        pcall(lootWatch.RegisterEvent, lootWatch, e)
    end
    local add = ns.chatUtil("AddMessageEventFilter")
    if not add then
        ns.Print(ns.L["Can't find the chat filter API on this client. Type /fchat check and send the result."])
        return
    end
    for event in pairs(OWNER) do add(event, filter) end
    for event in pairs(SPECIAL) do add(event, filter) end
end

-- Exposed for testing.
ns._classify, ns._filter = classify, filter
ns.isFriend = isFriend
ns._setGathering = function(v) gathering = v end
