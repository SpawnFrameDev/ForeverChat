-- ForeverChat: Unread.lua (0.8.0)
-- A small count on the Group, Guild and Friends tabs when messages arrive while you're looking at
-- another tab: "Guild 3". Only those three: General, Loot, Professions and System have messages all
-- the time, so a count there would only be noise.
--   Group:   party, raid, raid warnings and instance chat
--   Guild:   guild and officer chat
--   Friends: whispers from friends and Battle.net friends (their say/yell copies don't count)
-- Your own messages never count. Opening the tab clears it.

local _, ns = ...
local issecret = ns.issecret

local EVENTS = {
    CHAT_MSG_PARTY = "group", CHAT_MSG_PARTY_LEADER = "group",
    CHAT_MSG_RAID = "group", CHAT_MSG_RAID_LEADER = "group", CHAT_MSG_RAID_WARNING = "group",
    CHAT_MSG_INSTANCE_CHAT = "group", CHAT_MSG_INSTANCE_CHAT_LEADER = "group",
    CHAT_MSG_GUILD = "guild", CHAT_MSG_OFFICER = "guild",
    CHAT_MSG_WHISPER = "friends", CHAT_MSG_BN_WHISPER = "friends",
}

local counts = { group = 0, guild = 0, friends = 0 }
local badges = {}                 -- tab key -> font string on that tab
local hooked = {}                 -- frames whose OnShow clears their count

local function me(author)
    if type(author) ~= "string" or issecret(author) then return false end
    local name = UnitName and UnitName("player")
    if not name then return false end
    return author == name or author:match("^([^%-]+)") == name
end

local function badgeFor(key)
    local frame = ns.FrameFor(key)
    if not frame or not frame.GetID then return nil end
    local tab = _G["ChatFrame" .. frame:GetID() .. "Tab"]
    if not tab then return nil end
    local b = badges[key]
    if not b or b.tab ~= tab then
        if b and b.text then b.text:Hide() end
        local fs = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("BOTTOMRIGHT", tab, "TOPRIGHT", -4, -8)
        fs:SetTextColor(1, 0.82, 0.25)
        b = { tab = tab, text = fs }
        badges[key] = b
    end
    if not hooked[frame] and frame.HookScript then
        hooked[frame] = true
        frame:HookScript("OnShow", function()
            local k = ns.frameRole[frame]
            if k and counts[k] then counts[k] = 0; ns.UpdateUnread(k) end
        end)
    end
    return b
end

function ns.UpdateUnread(key)
    local b = badgeFor(key)
    if not b then return end
    local n = counts[key] or 0
    if n > 0 and ForeverChatDB.unreadCounts then
        b.text:SetText(n > 99 and "99+" or tostring(n))
        b.text:Show()
    else
        b.text:Hide()
    end
end

-- Tabs changed: drop the counts of tabs that are gone, so a number can't stay on a reused slot.
function ns.RefreshUnread()
    for key in pairs(counts) do
        local b, frame = badges[key], ns.FrameFor(key)
        local tab = frame and _G["ChatFrame" .. frame:GetID() .. "Tab"]
        if not tab or (b and b.tab ~= tab) then
            counts[key] = 0
            if b then b.text:Hide(); badges[key] = nil end
        end
    end
end

local function onChat(event, author, guid)
    if not (ForeverChatDB.enabled and ForeverChatDB.unreadCounts) then return end
    local key = EVENTS[event]
    if not key or not ns.active[key] then return end
    if me(author) then return end
    if event == "CHAT_MSG_WHISPER" and not (ns.isFriend and not issecret(guid) and ns.isFriend(guid)) then return end
    local frame = ns.FrameFor(key, event)
    if not frame or frame:IsVisible() then return end   -- you're looking at it (or it's its own window)
    counts[key] = (counts[key] or 0) + 1
    ns.UpdateUnread(key)
end

function ns.InitUnread()
    local f = CreateFrame("Frame")
    for e in pairs(EVENTS) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", function(_, event, _, author, ...)
        local guid = select(10, ...)              -- arg12
        pcall(onChat, event, author, guid)
    end)
end

-- for the tests
ns._onUnreadChat, ns._unreadCounts = onChat, counts
