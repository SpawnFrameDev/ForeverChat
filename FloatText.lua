-- ForeverChat: FloatText.lua
-- Short text that floats up and fades near the middle of the screen:
--   your loot:      "+38c", "+Frilled Lichen x3" (quick repeats of the same item merge)
--   auction notices: "Sold: Linen Cloth · 7s each", "Outbid: Copper Ore", ...
--   quest rewards and mailbox money (0.8.0): "+1g 20s  Quest", "+3g 40s  Mail"
-- Each kind has its own checkbox. Nothing runs until you loot something or an
-- auction notice arrives; a handful of text lines are reused, and the game's
-- own fade animation does the moving (no per-frame code).

local _, ns = ...
local L = ns.L
local issecret = ns.issecret

local LOOT_LIFE, AH_LIFE = 2.2, 4.5   -- seconds on screen
local MERGE_WINDOW = 1.5              -- same item again within this: merge into one line
local LINE_GAP, POOL = 20, 8

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------
local anchor, pool, active = nil, {}, {}
local lastSpawn, lastSlot = 0, 0

local function db() return ForeverChatDB end

local function placeAnchor()
    local p = db().floatPos
    anchor:ClearAllPoints()
    anchor:SetPoint("CENTER", UIParent, "CENTER", p and p.x or 0, p and p.y or 110)
end

local function ensureAnchor()
    if anchor then return end
    anchor = CreateFrame("Frame", "ForeverChatFloatAnchor", UIParent)
    anchor:SetSize(260, 24)
    anchor:SetFrameStrata("HIGH")
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    placeAnchor()
end

local function newLine()
    local f = CreateFrame("Frame", nil, anchor)
    f:SetSize(400, 22)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.text:SetPoint("CENTER")
    f.text:SetShadowOffset(1, -1)
    local ag = f:CreateAnimationGroup()
    f.move = ag:CreateAnimation("Translation")
    f.fade = ag:CreateAnimation("Alpha")
    f.fade:SetFromAlpha(1); f.fade:SetToAlpha(0)
    ag:SetScript("OnFinished", function()
        f:Hide()
        if f.key and active[f.key] == f then active[f.key] = nil end
        f.key = nil
        pool[#pool + 1] = f
    end)
    ag:SetToFinalAlpha(true)
    f.anim = ag
    return f
end

local function play(f, life, y)
    f:ClearAllPoints()
    f:SetPoint("CENTER", anchor, "CENTER", 0, y or 0)
    f.move:SetOffset(0, 60); f.move:SetDuration(life)
    f.fade:SetStartDelay(life * 0.55); f.fade:SetDuration(life * 0.45)
    f:SetScale(db().floatSize or 1)   -- size applies to the text, so the saved position never shifts
    f:SetAlpha(1); f:Show()
    f.anim:Stop(); f.anim:Play()
end

-- key: lines with the same key merge (count adds up) while still on screen.
-- render(count) builds the text for a given count.
local function show(key, life, count, render)
    ensureAnchor()
    local f = key and active[key]
    local now = GetTime()
    if f and f.anim:IsPlaying() and now - f.born <= MERGE_WINDOW + life then
        f.count = f.count + count
        f.text:SetText(render(f.count))
        f.born = now
        play(f, life, f.y)
        return
    end
    f = table.remove(pool) or newLine()
    -- several at once: step each new line down so they don't overlap
    if now - lastSpawn < 0.45 then lastSlot = (lastSlot + 1) % 4 else lastSlot = 0 end
    lastSpawn = now
    f.y = -lastSlot * LINE_GAP
    f.key, f.count, f.born = key, count, now
    if key then active[key] = f end
    f.text:SetText(render(count))
    play(f, life, f.y)
end
ns._floatShow = show

---------------------------------------------------------------------------
-- Text helpers
---------------------------------------------------------------------------
local function moneyText(copper)
    if GetMoneyString then return GetMoneyString(copper, true) end
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        return C_CurrencyInfo.GetCoinTextureString(copper)
    end
    local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
    return (g > 0 and g .. "g " or "") .. ((g > 0 or s > 0) and s .. "s " or "") .. c .. "c"
end

local function itemInfo(text)
    -- text is an item link, or a plain item name (auction notices often give the name)
    local link = type(text) == "string" and text:match("|c%x+|Hitem:.-|h.-|h|r") or nil
    local name = link and link:match("|h%[?(.-)%]?|h") or text
    local color = link and link:match("|c(%x%x%x%x%x%x%x%x)")
    local icon
    pcall(function()
        local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if instant then
            local _, _, _, _, tex = instant(link or name)
            icon = tex
        end
    end)
    pcall(function()
        local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local n, l, q, _, _, _, _, _, _, tex = get(link or name)
        if n then
            name = n
            icon = icon or tex
            if not color and l then color = l:match("|c(%x%x%x%x%x%x%x%x)") end
        end
    end)
    return name or "?", color or "ffffffff", icon
end

local function itemText(text, count)
    local name, color, icon = itemInfo(text)
    local s = (icon and ("|T" .. icon .. ":20:20:0:0|t ") or "") .. "|c" .. color .. name .. "|r"
    if count and count > 1 then s = s .. " |cffffffffx" .. count .. "|r" end
    return s, name
end

---------------------------------------------------------------------------
-- Your loot
---------------------------------------------------------------------------
local selfLootPatterns
local function ownLoot(msg)
    if type(msg) ~= "string" or issecret(msg) then return nil end
    if not selfLootPatterns then
        selfLootPatterns = {}
        for _, g in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF" }) do
            local f = _G[g]
            if type(f) == "string" and f ~= "" then
                local p = f:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
                p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
                selfLootPatterns[#selfLootPatterns + 1] = "^" .. p .. "$"
            end
        end
    end
    for _, p in ipairs(selfLootPatterns) do
        local item, count = msg:match(p)
        if item then return item, tonumber(count) or 1 end
    end
end

local lootOpen, lootToken, lastMoney = false, 0, nil

local function onLoot(msg)
    if not db().floatText or not db().floatItems then return end
    local item, count = ownLoot(msg)
    if not item then return end
    local _, name = itemText(item, 1)
    show("item:" .. name, LOOT_LIFE, count, function(n) return "+" .. (itemText(item, n)) end)
end

local function tagged(n, tag) return "|cffffffff+" .. moneyText(n) .. "|r  |cffbbbbbb" .. tag .. "|r" end

local function onMoney()
    local now = GetMoney()
    local delta = lastMoney and (now - lastMoney) or 0
    lastMoney = now
    if delta <= 0 or not db().floatText then return end
    if lootOpen then
        if not db().floatMoney then return end
        show("money", LOOT_LIFE, delta, function(n) return "|cffffffff+" .. moneyText(n) .. "|r" end)
    elseif ns.GoldPlace and ns.GoldPlace() == "Mail" and db().floatMail then
        -- money taken from letters: one line that adds up while you go through them
        show("mail", LOOT_LIFE, delta, function(n) return tagged(n, L["Mail"]) end)
    end
end

-- Quest rewards: the game says how much money the quest gave (QUEST_TURNED_IN)
local function onQuest(money)
    if type(money) ~= "number" or money <= 0 then return end
    if not (db().floatText and db().floatQuest) then return end
    show("quest", LOOT_LIFE, money, function(n) return tagged(n, L["Quest"]) end)
end

---------------------------------------------------------------------------
-- Auction notices (the game's own text, so every language works)
---------------------------------------------------------------------------
local NOTICES = {
    { kind = "Sold",      setting = "floatSold",      color = "ffffd100", strings = { "ERR_AUCTION_SOLD_S" } },
    { kind = "Won",       setting = "floatWon",       color = "ff40ff40", strings = { "ERR_AUCTION_WON_S", "ERR_AUCTION_WON_COMMODITY" } },
    { kind = "Outbid",    setting = "floatOutbid",    color = "ffff8040", strings = { "ERR_AUCTION_OUTBID_S" } },
    { kind = "Expired",   setting = "floatExpired",   color = "ffaaaaaa", strings = { "ERR_AUCTION_EXPIRED_S" } },
    { kind = "Posted",    setting = "floatPosted",    color = "ff80c0ff", strings = { "ERR_AUCTION_STARTED" } },
    { kind = "Cancelled", setting = "floatCancelled", color = "ffaaaaaa", strings = { "ERR_AUCTION_REMOVED_S", "ERR_AUCTION_REMOVED" } },
}
local noticePatterns

local function buildNotices()
    noticePatterns = {}
    for _, n in ipairs(NOTICES) do
        for _, g in ipairs(n.strings) do
            local f = _G[g]
            if type(f) == "string" and f ~= "" then
                local order = {}
                for spec in f:gmatch("%%%d?%$?([sd])") do order[#order + 1] = spec end
                local p = f:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
                p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
                noticePatterns[#noticePatterns + 1] = { notice = n, pattern = "^" .. p .. "$", order = order }
            end
        end
    end
end

-- Listing prices remembered when you post, so "Sold" can say what it was listed at.
-- Kept per item name for 2 days (the longest auction), at most 300 names.
local function remember(name, unit, isEach)
    if not name or not unit or unit <= 0 then return end
    local list = db().listings
    list[name] = { p = unit, each = isEach, t = time() }
    local n, oldestName, oldestT = 0, nil, math.huge
    for k, v in pairs(list) do
        n = n + 1
        if time() - (v.t or 0) > 172800 then list[k] = nil; n = n - 1
        elseif v.t < oldestT then oldestName, oldestT = k, v.t end
    end
    if n > 300 and oldestName then list[oldestName] = nil end
end
ns._remember = remember

local lastPosted   -- "Auction created." has no item: the post hook says which one

local function postHook(isCommodity)
    return function(itemLocation, _, quantity, a, b)
        pcall(function()
            local name = C_Item and C_Item.GetItemName and C_Item.GetItemName(itemLocation)
            local link = C_Item and C_Item.GetItemLink and C_Item.GetItemLink(itemLocation)
            if not name and link then name = link:match("|h%[?(.-)%]?|h") end
            if isCommodity then remember(name, a, true)        -- PostCommodity(loc, dur, qty, unitPrice)
            else remember(name, b or a, false) end              -- PostItem(loc, dur, qty, bid, buyout)
            lastPosted = { text = link or name, count = quantity or 1 }
        end)
    end
end

local lastNotice, lastNoticeT, lastVia = nil, 0, nil
local function onSystem(msg, via)
    if type(msg) ~= "string" or issecret(msg) or not db().floatText then return end
    -- the same notice can reach us twice (chat event and the game's direct line)
    local now = GetTime()
    if msg == lastNotice and via ~= lastVia and now - lastNoticeT < 1 then return end
    lastNotice, lastNoticeT, lastVia = msg, now, via
    if not noticePatterns then buildNotices() end
    for _, np in ipairs(noticePatterns) do
        local caps = { msg:match(np.pattern) }
        if caps[1] ~= nil then
            local n = np.notice
            if not db()[n.setting] then return end
            local item, count
            for i, spec in ipairs(np.order) do
                if spec == "s" and not item then item = caps[i] elseif spec == "d" then count = tonumber(caps[i]) end
            end
            if not item and n.kind == "Posted" and lastPosted then item, count = lastPosted.text, lastPosted.count end
            local head = "|c" .. n.color .. L[n.kind] .. ":|r "
            if not item then
                show(nil, AH_LIFE, 1, function() return "|c" .. n.color .. L[n.kind] .. "|r" end)
                return
            end
            local _, name = itemText(item, 1)
            local price = ""
            if n.kind == "Sold" then
                local l = db().listings[name]
                if l then
                    price = " |cffbbbbbb· " .. (l.each and L["listed at %s each"]:format(moneyText(l.p))
                        or L["listed at %s"]:format(moneyText(l.p))) .. "|r"
                end
            end
            show(n.kind .. ":" .. name, AH_LIFE, count or 1, function(c)
                return head .. itemText(item, c) .. price
            end)
            return
        end
    end
end

---------------------------------------------------------------------------
-- Moving it: /fchat move shows a box you can drag
---------------------------------------------------------------------------
function ns.ToggleFloatMove()
    ensureAnchor()
    if not anchor.box then
        anchor.box = anchor:CreateTexture(nil, "BACKGROUND")
        anchor.box:SetAllPoints()
        anchor.box:SetColorTexture(0, 0.9, 1, 0.25)
        anchor.label = anchor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        anchor.label:SetPoint("CENTER")
        anchor.label:SetText(L["Drag me, then type /fchat move again"])
        anchor:SetScript("OnDragStart", anchor.StartMoving)
        anchor:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local cx, cy = UIParent:GetCenter()
            local x, y = self:GetCenter()
            db().floatPos = { x = x - cx, y = y - cy }
            placeAnchor()
        end)
    end
    local on = not anchor.moving
    anchor.moving = on
    anchor:EnableMouse(on)
    if on then anchor:RegisterForDrag("LeftButton") else anchor:RegisterForDrag() end
    anchor.box:SetShown(on); anchor.label:SetShown(on)
    if on then show(nil, AH_LIFE, 1, function() return "|cffffd100" .. L["Sold"] .. ":|r Linen Cloth |cffffffffx20|r" end) end
    return on
end

-- /fchat float: shows a sample of each kind so you can see where it appears
function ns.FloatTest()
    ns.floatError = nil
    local ok, err = pcall(function()
        show(nil, LOOT_LIFE + 1, 1, function() return itemText("|cffffffff|Hitem:6948::::::::::::|h[Hearthstone]|h|r", 1) end)
        show(nil, LOOT_LIFE + 1, 1, function() return "|cffffffff+" .. moneyText(3800) .. "|r" end)
        show(nil, AH_LIFE, 1, function() return "|cffffd100" .. L["Sold"] .. ":|r " .. itemText("Linen Cloth", 2) end)
    end)
    if not ok then ns.floatError = tostring(err) end
    return ns.floatError
end

function ns.UpdateFloat()
    -- new size is used by the next line that shows; nothing to redraw
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------
function ns.InitFloat()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM", "PLAYER_MONEY", "PLAYER_ENTERING_WORLD",
        "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED", "QUEST_TURNED_IN" }) do
        pcall(f.RegisterEvent, f, e)
    end
    local function safe(fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then ns.floatError = tostring(err) end
    end
    f:SetScript("OnEvent", function(_, event, msg, _, money)
        ns.floatEvents = (ns.floatEvents or 0) + 1
        if event == "CHAT_MSG_LOOT" then safe(onLoot, msg)
        elseif event == "QUEST_TURNED_IN" then safe(onQuest, money)
        elseif event == "CHAT_MSG_SYSTEM" then safe(onSystem, msg, "event")
        elseif event == "PLAYER_MONEY" then safe(onMoney)
        elseif event == "PLAYER_ENTERING_WORLD" then lastMoney = GetMoney()
        elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
            lootToken = lootToken + 1; lootOpen = true
        elseif event == "LOOT_CLOSED" then
            -- money can land a moment after the window closes
            local token = lootToken
            C_Timer.After(1, function() if lootToken == token then lootOpen = false end end)
        end
    end)
    local AH = C_AuctionHouse
    if AH and hooksecurefunc then
        if AH.PostItem then hooksecurefunc(AH, "PostItem", postHook(false)) end
        if AH.PostCommodity then hooksecurefunc(AH, "PostCommodity", postHook(true)) end
    end
end

-- for the tests
ns._onLoot, ns._onSystem, ns._onMoney, ns._onQuest = onLoot, onSystem, onMoney, onQuest
ns._setLootOpen = function(v) lootOpen = v end
ns._floatActive = active
