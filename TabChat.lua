-- ForeverChat: TabChat.lua
-- Clicking a tab sets where your next message goes, like typing /p or /g:
--   Group -> instance chat, raid or party (whichever group you're in),
--   Guild -> guild,
--   Friends -> whisper the last friend you talked to,
--   everything else (General, Loot, Professions, System) -> say.
-- If you're not in that kind of group, it uses say. With no recent friend, Friends leaves the
-- chat box exactly as it is and says so: a private message must never end up in say by surprise.
-- Only General and ForeverChat's own tabs do this; your other tabs are untouched.

local _, ns = ...
local issecret = ns.issecret

-- Last friend you whispered with: { chatType = "WHISPER"/"BN_WHISPER", target = name }
local lastFriend

local function rememberFriend(event, author, guid)
    if type(author) ~= "string" or issecret(author) or author == "" then return end
    if event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM" then
        lastFriend = { chatType = "BN_WHISPER", target = author }
    elseif ns.isFriend and ns.isFriend(guid) then
        lastFriend = { chatType = "WHISPER", target = author }
    end
end

local function inInstanceGroup()
    return LE_PARTY_CATEGORY_INSTANCE and IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
end

-- Returns chatType, tellTarget for a tab key (nil = nobody to whisper: change nothing).
local function chatFor(key)
    if key == "group" then
        if inInstanceGroup() then return "INSTANCE_CHAT" end
        if IsInRaid and IsInRaid() then return "RAID" end
        if IsInGroup and IsInGroup() then return "PARTY" end
    end
    if key == "guild" and IsInGuild and IsInGuild() then return "GUILD" end
    if key == "friends" then
        if lastFriend then return lastFriend.chatType, lastFriend.target end
        return nil
    end
    return "SAY"
end

local function editBoxFor(frame)
    local choose = _G.ChatEdit_ChooseBoxForSend
        or (ChatFrameUtil and ChatFrameUtil.ChooseBoxForSend)
    local box = choose and choose(frame)
    return box or frame.editBox or _G.ChatFrame1EditBox
end

local function updateHeader(box)
    local fn = _G.ChatEdit_UpdateHeader or (ChatFrameUtil and ChatFrameUtil.UpdateHeader)
    if fn then fn(box) elseif box.UpdateHeader then box:UpdateHeader() end
end

local function onTabClick(tab, button)
    if button and button ~= "LeftButton" then return end
    if not (ForeverChatDB.enabled and ForeverChatDB.tabSetsChat) then return end
    if InCombatLockdown() then return end          -- never touch the chat box in combat
    local frame = _G["ChatFrame" .. tab:GetID()]
    local key = frame and ns.frameRole[frame]
    if not key then return end                      -- not General or one of our tabs

    local box = editBoxFor(frame)
    if not box then return end
    local chatType, target = chatFor(key)
    if not chatType then
        -- in the Friends tab itself: that's the one you're looking at
        frame:AddMessage("|cff66ccffForeverChat:|r " .. ns.L["No friend to whisper yet, so the chat box wasn't changed. Check where it says you're talking before you press Enter."])
        return
    end
    box:SetAttribute("chatType", chatType)
    box:SetAttribute("stickyType", chatType)
    if target then box:SetAttribute("tellTarget", target) end
    updateHeader(box)
end

function ns.InitTabChat()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local tab = _G["ChatFrame" .. i .. "Tab"]
        if tab and tab.HookScript then tab:HookScript("OnClick", onTabClick) end
    end

    local watch = CreateFrame("Frame")
    for _, e in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
        "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM" }) do
        pcall(watch.RegisterEvent, watch, e)
    end
    watch:SetScript("OnEvent", function(_, event, _, author, ...)
        local guid = select(10, ...)                -- arg12
        rememberFriend(event, author, guid)
    end)
end

-- Exposed for testing.
ns._chatFor, ns._onTabClick, ns._rememberFriend = chatFor, onTabClick, rememberFriend
