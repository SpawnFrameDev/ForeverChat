-- ForeverChat: Extras.lua
-- 1) Gold lines: the game prints nothing when you sell to a vendor, buy from
--    one, pay an AH deposit or take gold from mail. These add one short line
--    to the Loot tab, e.g. "Vendor: +1g 20s". Nothing is printed anywhere else.
--    Since 0.6.0 a vendor sale or purchase, an auction house purchase and an
--    auction deposit also name the item: "Vendor: +96c  [Linen Cloth] x4". Mail
--    stays as it is (a letter can be money alone, or many items).
-- 2) Addon prints: text addons send with print() goes to the System tab.

local _, ns = ...

---------------------------------------------------------------------------
-- Gold lines
---------------------------------------------------------------------------
local place            -- "Vendor", "Auction House", "Mail", "Trainer", "Flight"
function ns.GoldPlace() return place end   -- FloatText: money taken at the mailbox
local lastMoney

local function moneyText(copper)
    if GetMoneyString then return GetMoneyString(copper, true) end
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        return C_CurrencyInfo.GetCoinTextureString(copper)
    end
    local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
    return (g > 0 and g .. "g " or "") .. ((g > 0 or s > 0) and s .. "s " or "") .. c .. "c"
end

-- What the next gold change is for: a click remembers its item here, and the
-- next change of gold in the same direction takes it (oldest first).
local pending = {}
local NOTE_LIFE = 5 -- seconds a click waits for its gold

local function note(sign, link, count, extra)
    if not link then return end
    local now = GetTime()
    for i = #pending, 1, -1 do if now - pending[i].t > NOTE_LIFE then table.remove(pending, i) end end
    pending[#pending + 1] = { t = now, sign = sign, link = link, count = count or 1, extra = extra }
end
local function takeNote(sign)
    local now = GetTime()
    for i, n in ipairs(pending) do
        if now - n.t <= NOTE_LIFE and n.sign == sign then
            table.remove(pending, i)
            return n
        end
    end
end
local function noteText(n)
    if not n then return "" end
    local s = "  " .. n.link .. ((n.count or 1) > 1 and ("|cffbbbbbb x" .. n.count .. "|r") or "")
    if n.extra then s = s .. " |cffbbbbbb(" .. n.extra .. ")|r" end
    return s
end

local function onMoney()
    local now = GetMoney()
    local delta = lastMoney and (now - lastMoney) or 0
    lastMoney = now
    if delta == 0 or not place or not ForeverChatDB.goldLines then return end
    local frame = ns.FrameFor("loot", "CHAT_MSG_LOOT")
    if not frame then return end
    local sign, color = "+", "|cff44ff44"
    if delta < 0 then sign, color = "-", "|cffff6666" end
    -- mail is left as it is: a letter can be money alone, or many items
    local n = place ~= "Mail" and takeNote(sign) or nil
    frame:AddMessage(string.format("%s: %s%s|r %s%s", ns.L[place], color, sign, moneyText(math.abs(delta)), noteText(n)),
        1, 0.82, 0)
end
ns.GoldNote, ns.GoldPending = note, pending -- for the tests

---------------------------------------------------------------------------
-- Which item a click was for. Post-hooks only: the game's own functions run
-- untouched first, then these read what was clicked.
---------------------------------------------------------------------------
local function bagItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return info.hyperlink, info.stackCount end
    elseif GetContainerItemInfo then
        local _, count, _, _, _, _, link = GetContainerItemInfo(bag, slot)
        return link, count
    end
end
local cursor -- the bag item last picked up (dragging it onto a vendor sells it)
-- every note is wrapped: a missing game function must never break the click it's watching
local function Hook(a, b, c)
    local fn = c or b
    local safe = function(...) pcall(fn, ...) end
    if c then hooksecurefunc(a, b, safe) else hooksecurefunc(a, safe) end
end
local function hookItems()
    local function sell(bag, slot)
        if not pcall(bagItem, bag, slot) then return end
        if place == "Vendor" and MerchantFrame and MerchantFrame:IsShown() then
            local link, count = bagItem(bag, slot)
            note("+", link, count)
        end
    end
    if C_Container and C_Container.UseContainerItem then Hook(C_Container, "UseContainerItem", sell)
    elseif UseContainerItem then Hook("UseContainerItem", sell) end
    local function pick(bag, slot) local link, count = bagItem(bag, slot); cursor = link and { link = link, count = count } or nil end
    if C_Container and C_Container.PickupContainerItem then Hook(C_Container, "PickupContainerItem", pick)
    elseif PickupContainerItem then Hook("PickupContainerItem", pick) end
    if MerchantFrame then
        MerchantFrame:HookScript("OnReceiveDrag", function() if cursor then note("+", cursor.link, cursor.count) end end)
    end
    if BuyMerchantItem then
        Hook("BuyMerchantItem", function(index, qty)
            pcall(function()
                local link = GetMerchantItemLink and GetMerchantItemLink(index)
                -- a plain click buys one lot (the vendor's stack size); a split buys qty items.
                -- Newer clients have C_MerchantFrame.GetItemInfo instead of GetMerchantItemInfo (0.6.1).
                local stack = 1
                if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
                    local info = C_MerchantFrame.GetItemInfo(index)
                    stack = info and (info.stackCount or info.quantity) or 1
                elseif GetMerchantItemInfo then
                    stack = select(4, GetMerchantItemInfo(index)) or 1
                end
                note("-", link, qty or math.max(1, stack))
            end)
        end)
    end
    if BuybackItem then
        Hook("BuybackItem", function(index)
            pcall(function()
                local link = GetBuybackItemLink and GetBuybackItemLink(index)
                note("-", link, GetBuybackItemInfo and select(4, GetBuybackItemInfo(index)) or 1)
            end)
        end)
    end
    local AH = C_AuctionHouse
    if AH then
        local function itemLink(id)
            if not id then return nil end
            local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            return (get and select(2, get(id))) or ("item:" .. id)
        end
        if AH.ConfirmCommoditiesPurchase then
            Hook(AH, "ConfirmCommoditiesPurchase", function(itemID, qty) note("-", itemLink(itemID), qty) end)
        end
        -- a buyout or bid on a single item: the item comes from the auction being bought
        if AH.PlaceBid then
            Hook(AH, "PlaceBid", function(auctionID)
                local link
                if AH.GetAuctionInfoByID then local info = AH.GetAuctionInfoByID(auctionID); link = info and info.itemLink end
                note("-", link, 1)
            end)
        end
        local function deposit(item, qty)
            local ok, link = pcall(function() return item and C_Item and C_Item.GetItemLink and C_Item.GetItemLink(item) end)
            if not ok then link = nil end
            note("-", link, qty, ns.L["deposit"])
        end
        if AH.PostItem then Hook(AH, "PostItem", function(item, _, qty) deposit(item, qty) end) end
        if AH.PostCommodity then Hook(AH, "PostCommodity", function(item, _, qty) deposit(item, qty) end) end
    end
end

-- Interaction types -> label (newer clients open vendors etc. through this).
local INTERACTION = {}
local function mapInteraction()
    local T = Enum and Enum.PlayerInteractionType
    if not T then return end
    if T.Merchant then INTERACTION[T.Merchant] = "Vendor" end
    if T.Auctioneer then INTERACTION[T.Auctioneer] = "Auction House" end
    if T.MailInfo then INTERACTION[T.MailInfo] = "Mail" end
    if T.Trainer then INTERACTION[T.Trainer] = "Trainer" end
    if T.TaxiNode then INTERACTION[T.TaxiNode] = "Flight" end
end

local OPEN = {
    MERCHANT_SHOW = "Vendor", AUCTION_HOUSE_SHOW = "Auction House", MAIL_SHOW = "Mail",
    TRAINER_SHOW = "Trainer", TAXIMAP_OPENED = "Flight",
}
local CLOSE = {
    MERCHANT_CLOSED = true, AUCTION_HOUSE_CLOSED = true, MAIL_CLOSED = true,
    TRAINER_CLOSED = true, TAXIMAP_CLOSED = true,
}

local watcher = CreateFrame("Frame")
ns._goldWatcher = watcher -- for the tests
local function tryRegister(event) pcall(watcher.RegisterEvent, watcher, event) end

local openCount = 0
local function opened(label)
    openCount = openCount + 1
    place = label
    lastMoney = GetMoney()
end
local function closed()
    -- Gold from the last click can land just after the window closes.
    local token = openCount
    C_Timer.After(0.5, function() if openCount == token then place = nil end end)
end

watcher:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_MONEY" then
        onMoney()
    elseif event == "PLAYER_ENTERING_WORLD" then
        lastMoney = GetMoney()
    elseif OPEN[event] then
        opened(OPEN[event])
    elseif CLOSE[event] then
        closed()
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and INTERACTION[arg1] then
        opened(INTERACTION[arg1])
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and INTERACTION[arg1] then
        closed()
    end
end)

---------------------------------------------------------------------------
-- Addon prints -> System tab
---------------------------------------------------------------------------
local originalHandler
local hooked = false

local function ourHandler(...)
    local frame = ns.FrameFor("system", "CHAT_MSG_SYSTEM")
    local n = select("#", ...)
    for i = 1, n do
        if ns.issecret((select(i, ...))) then frame = nil; break end
    end
    if not frame then return originalHandler(...) end
    local parts = {}
    for i = 1, n do parts[i] = tostring((select(i, ...))) end
    frame:AddMessage(table.concat(parts, " "))
end

function ns.UpdatePrintHandler()
    if not setprinthandler or not getprinthandler then return end
    local want = ForeverChatDB.enabled and ForeverChatDB.addonPrints and ns.active.system
    if want and not hooked then
        originalHandler = getprinthandler()
        setprinthandler(ourHandler)
        hooked = true
    elseif not want and hooked then
        -- Only restore if nobody replaced it after us.
        if getprinthandler() == ourHandler then setprinthandler(originalHandler) end
        hooked = false
    end
end

function ns.InitExtras()
    mapInteraction()
    pcall(hookItems)
    for _, e in ipairs({ "PLAYER_MONEY", "PLAYER_ENTERING_WORLD",
        "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do
        tryRegister(e)
    end
    for e in pairs(OPEN) do tryRegister(e) end
    for e in pairs(CLOSE) do tryRegister(e) end
end
