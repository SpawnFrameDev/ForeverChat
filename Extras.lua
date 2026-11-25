-- ForeverChat: Extras.lua
-- 1) Gold lines: the game prints nothing when you sell to a vendor, buy from
--    one, pay an AH deposit or take gold from mail. These add one short line
--    to the Loot tab, e.g. "Vendor: +1g 20s". Nothing is printed anywhere else.
-- 2) Addon prints: text addons send with print() goes to the System tab.

local _, ns = ...

---------------------------------------------------------------------------
-- Gold lines
---------------------------------------------------------------------------
local place            -- "Vendor", "Auction House", "Mail", "Trainer", "Flight"
local lastMoney

local function moneyText(copper)
    if GetMoneyString then return GetMoneyString(copper, true) end
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        return C_CurrencyInfo.GetCoinTextureString(copper)
    end
    local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
    return (g > 0 and g .. "g " or "") .. ((g > 0 or s > 0) and s .. "s " or "") .. c .. "c"
end

local function onMoney()
    local now = GetMoney()
    local delta = lastMoney and (now - lastMoney) or 0
    lastMoney = now
    if delta == 0 or not place or not ForeverChatDB.goldLines then return end
    local frame = ns.FrameFor("loot")
    if not frame then return end
    local sign, color = "+", "|cff44ff44"
    if delta < 0 then sign, color = "-", "|cffff6666" end
    frame:AddMessage(string.format("%s: %s%s|r %s", ns.L[place], color, sign, moneyText(math.abs(delta))),
        1, 0.82, 0)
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
    local frame = ns.FrameFor("system")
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
    for _, e in ipairs({ "PLAYER_MONEY", "PLAYER_ENTERING_WORLD",
        "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do
        tryRegister(e)
    end
    for e in pairs(OPEN) do tryRegister(e) end
    for e in pairs(CLOSE) do tryRegister(e) end
end
