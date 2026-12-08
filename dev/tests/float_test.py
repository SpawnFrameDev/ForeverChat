"""ForeverChat test: floating text for loot and auction notices, on a mocked game.
Run: python dev/tests/float_test.py <addon folder>"""
import os, sys
from lupa import LuaRuntime

root = sys.argv[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
strlower, strtrim, floor = string.lower, function(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end, math.floor
function GetLocale() return "enUS" end
now = 100
function GetTime() return now end
function time() return 1000000 end
money = 5000
function GetMoney() return money end
function GetMoneyString(c) return c .. "c" end
function InCombatLockdown() return false end
C_Timer = { After = function(_, fn) fn() end }
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
ERR_AUCTION_SOLD_S = "A buyer has been found for your auction of %s."
ERR_AUCTION_WON_S = "You won an auction for %s"
ERR_AUCTION_OUTBID_S = "You have been outbid on %s."
ERR_AUCTION_EXPIRED_S = "Your auction of %s has expired."
ERR_AUCTION_STARTED = "Auction created."
ERR_AUCTION_REMOVED_S = "Your auction of %s has been cancelled."
items = { ["Frilled Lichen"] = {"Frilled Lichen", "|cffffffff|Hitem:1:|h[Frilled Lichen]|h|r", 1, nil,nil,nil,nil,nil,nil, "icon-lichen"},
          ["Linen Cloth"] = {"Linen Cloth", "|cffffffff|Hitem:2:|h[Linen Cloth]|h|r", 1, nil,nil,nil,nil,nil,nil, "icon-linen"} }
function GetItemInfo(x)
  local name = type(x) == "string" and (x:match("|h%[(.-)%]|h") or x) or x
  local t = items[name]; if t then return t[1], t[2], t[3], nil, nil, nil, nil, nil, nil, t[10] end
end
-- frames, text and animations
local proto = {}; proto.__index = proto
function proto:SetSize() end function proto:SetFrameStrata() end function proto:SetMovable() end
function proto:SetClampedToScreen() end function proto:ClearAllPoints() end function proto:SetPoint() end
function proto:SetScale(s) self.scale = s end function proto:SetAlpha() end
function proto:Show() self.shown = true end function proto:Hide() self.shown = false end
function proto:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
function proto:SetScript(k, fn) self.scripts = self.scripts or {}; self.scripts[k] = fn end
function proto:CreateFontString()
  local fs = { text = "" }
  function fs:SetPoint() end function fs:SetShadowOffset() end
  function fs:SetText(t) self.text = t end function fs:GetText() return self.text end
  self.fs = fs; return fs
end
function proto:CreateAnimationGroup()
  local ag = { playing = false }
  function ag:CreateAnimation()
    local a = {}; function a:SetOffset() end function a:SetDuration() end
    function a:SetFromAlpha() end function a:SetToAlpha() end function a:SetStartDelay() end
    return a
  end
  function ag:SetToFinalAlpha() end
  function ag:SetScript(k, fn) self.done = fn end
  function ag:Play() self.playing = true end
  function ag:Stop() self.playing = false end
  function ag:IsPlaying() return self.playing end
  function ag:Finish() self.playing = false; self.done() end
  table.insert(allAnims, ag)
  return ag
end
allAnims, frames = {}, {}
function CreateFrame() local f = setmetatable({}, proto); table.insert(frames, f); return f end
UIParent = CreateFrame()
-- auction house posting
hooks = {}
function hooksecurefunc(t, name, fn) hooks[name] = fn end
C_AuctionHouse = { PostItem = function() end, PostCommodity = function() end }
C_Item = { GetItemName = function(loc) return loc.name end, GetItemLink = function(loc) return loc.link end }
''')
ns = lua.eval("{ issecret = function() return false end }")
for f in ["Locales.lua", "FloatText.lua"]:
    lua.execute("return function(...) " + open(os.path.join(root, f), encoding="utf-8").read() + "\nend")("ForeverChat", ns)
lua.execute('''ForeverChatDB = { floatText = true, floatItems = true, floatMoney = true, floatSold = true, floatWon = true,
  floatOutbid = true, floatExpired = true, floatPosted = false, floatCancelled = false, floatSize = 1, listings = {} }''')
ns.InitFloat()
g = lua.globals()

def lines():
    out = []
    for f in g.frames.values():
        if f.fs is not None and f.shown:
            out.append(f.fs.text)
    return out
def finish_all():
    for ag in g.allAnims.values():
        if ag.playing: ag.Finish(ag)

fails = 0
def check(name, cond, detail=""):
    global fails
    fails += not cond
    print("PASS" if cond else "FAIL", name, "" if cond else detail)

# loot items
ns._onLoot("You receive loot: |cffffffff|Hitem:1:|h[Frilled Lichen]|h|r.")
l = lines(); check("item shows", len(l) == 1 and "Frilled Lichen" in l[0] and "icon-lichen" in l[0], l)
g.now = 100.5
ns._onLoot("You receive loot: |cffffffff|Hitem:1:|h[Frilled Lichen]|h|rx2.")
l = lines(); check("same item quickly merges (x3)", len(l) == 1 and "x3" in l[0], l)
ns._onLoot("Bob receives loot: |cffffffff|Hitem:1:|h[Frilled Lichen]|h|r.")
check("other player's loot ignored", len(lines()) == 1, lines())
ns._onLoot("You receive item: |cffffffff|Hitem:2:|h[Linen Cloth]|h|r.")
check("vendor/quest 'receive item' ignored", len(lines()) == 1, lines())
finish_all(); check("lines go away after fading", len(lines()) == 0, lines())

# money
lua.execute("ForeverChatDB.floatItems = true"); ns._onMoney()  # sets baseline
ns._setLootOpen(True); g.money = 5038; ns._onMoney()
l = lines(); check("+38c while looting", l == ["|cffffffff+38c|r"], l)
g.money = 5050; ns._onMoney()
l = lines(); check("money merges (+50c)", l == ["|cffffffff+50c|r"], l)
finish_all(); ns._setLootOpen(False); g.money = 9000; ns._onMoney()
check("no float when not looting (vendor, quest, mail)", len(lines()) == 0, lines())

# quest rewards and mailbox money (0.8.0)
lua.execute("ForeverChatDB.floatQuest = true; ForeverChatDB.floatMail = true")
ns._onQuest(12000)
l = lines(); check("quest money floats", len(l) == 1 and "+12000c" in l[0] and "Quest" in l[0], l)
finish_all(); ns._onQuest(0); check("a quest with no money: nothing", len(lines()) == 0, lines())
lua.execute("ForeverChatDB.floatQuest = false"); ns._onQuest(500); check("quest off: nothing", len(lines()) == 0, lines())
lua.execute("ns_place = 'Mail'")
ns.GoldPlace = lua.eval("function() return ns_place end")
g.money = 9300; ns._onMoney(); g.money = 9500; ns._onMoney()
l = lines(); check("mail money adds up on one line", len(l) == 1 and "+500c" in l[0] and "Mail" in l[0], l)
finish_all(); lua.execute("ns_place = 'Vendor'"); g.money = 9900; ns._onMoney()
check("vendor money: no float", len(lines()) == 0, lines())
lua.execute("ForeverChatDB.floatMail = false; ns_place = 'Mail'"); g.money = 9950; ns._onMoney()
check("mail off: nothing", len(lines()) == 0, lines())
ns.GoldPlace = None

# auction notices
g.hooks.PostCommodity(lua.table_from({"name": "Linen Cloth", "link": "|cffffffff|Hitem:2:|h[Linen Cloth]|h|r"}), 1, 20, 700)
ns._onSystem("A buyer has been found for your auction of Linen Cloth.")
l = lines(); check("sold shows listing price", len(l) == 1 and "Sold:" in l[0] and "Linen Cloth" in l[0] and "700c each" in l[0], l)
ns._onSystem("A buyer has been found for your auction of Linen Cloth.")
l = lines(); check("two sales quickly merge (x2)", len(l) == 1 and "x2" in l[0], l)
finish_all()
ns._onSystem("Auction created.")
check("posted is off by default", len(lines()) == 0, lines())
lua.execute("ForeverChatDB.floatPosted = true"); ns._onSystem("Auction created.")
l = lines(); check("posted (when ticked) names the item", len(l) == 1 and "Posted:" in l[0] and "Linen Cloth" in l[0], l)
finish_all()
for msg, word in [("You won an auction for Frilled Lichen", "Won:"), ("You have been outbid on Frilled Lichen.", "Outbid:"),
                  ("Your auction of Frilled Lichen has expired.", "Expired:")]:
    ns._onSystem(msg); l = lines(); check(word + " shows", len(l) == 1 and word in l[0], l); finish_all()
ns._onSystem("Your auction of Frilled Lichen has been cancelled.")
check("cancelled is off by default", len(lines()) == 0, lines())
lua.execute("ForeverChatDB.floatSold = false")
ns._onSystem("A buyer has been found for your auction of Linen Cloth.")
check("sold off: nothing", len(lines()) == 0, lines())
lua.execute("ForeverChatDB.floatText = false; ForeverChatDB.floatSold = true")
ns._onSystem("A buyer has been found for your auction of Linen Cloth.")
ns._onLoot("You receive loot: |cffffffff|Hitem:1:|h[Frilled Lichen]|h|r.")
check("master switch off: nothing", len(lines()) == 0, lines())
ns._onSystem("Bob has come online.")
check("other system lines ignored", len(lines()) == 0, lines())

# listings stay small
lua.execute("ForeverChatDB.floatText = true")
for i in range(320): ns._remember("Item %d" % i, 100, True)
n = lua.eval("(function() local n=0 for _ in pairs(ForeverChatDB.listings) do n=n+1 end return n end)()")
check("listing memory capped at 300", n <= 301, n)

print("\nFAILURES:", fails)
sys.exit(1 if fails else 0)
