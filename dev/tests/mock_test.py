"""ForeverChat test: mocks the WoW chat API. Run: python dev/tests/mock_test.py <addon folder>"""

import sys
from lupa import LuaRuntime

ADDON = sys.argv[1]
lua = LuaRuntime(unpack_returned_tuples=True)

MOCK = r'''
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
strlower, strtrim = string.lower, function(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end
floor = math.floor
NUM_CHAT_WINDOWS = 10
ERR_AUCTION_SOLD_S = "A buyer has been found for your auction of %s."
ERR_AUCTION_WON_S = "You won an auction for %s"
ERR_AUCTION_OUTBID_S = "You have been outbid on %s."
ERR_AUCTION_STARTED = "Auction created."
ChatTypeGroup = {}
for _, g in ipairs({"PARTY","PARTY_LEADER","GUILD","OFFICER","WHISPER","BN_WHISPER","SAY","YELL",
  "LOOT","MONEY","CURRENCY","TRADESKILLS","SYSTEM","RAID","RAID_LEADER","RAID_WARNING",
  "INSTANCE_CHAT","INSTANCE_CHAT_LEADER","ACHIEVEMENT","GUILD_ACHIEVEMENT","SKILL",
  "COMBAT_XP_GAIN","COMBAT_HONOR_GAIN","COMBAT_FACTION_CHANGE","CHANNEL","BN_INLINE_TOAST_ALERT",
  "ERRORS","IGNORED","AFK","DND","PET_INFO","TARGETICONS","EMOTE"}) do
  ChatTypeGroup[g] = { "CHAT_MSG_" .. g }
end
ChatTypeGroup.WHISPER = {"CHAT_MSG_WHISPER","CHAT_MSG_WHISPER_INFORM"}
ChatTypeGroup.BN_WHISPER = {"CHAT_MSG_BN_WHISPER","CHAT_MSG_BN_WHISPER_INFORM"}

local frameProto = {}
frameProto.__index = frameProto
function frameProto:RegisterEvent(e) self.events[e] = true end
function frameProto:UnregisterEvent(e) self.events[e] = nil end
function frameProto:IsEventRegistered(e) return self.events[e] == true end
function frameProto:SetScript(_, fn) self.onEvent = fn end
function frameProto:GetID() return self.id end
function frameProto:AddMessage(t) table.insert(self.log, t) end
function CreateFrame() return setmetatable({events={}, log={}}, frameProto) end

windows = {}
for i = 1, 10 do
  local f = setmetatable({id=i, events={}, log={}, messageTypeList={}}, frameProto)
  _G["ChatFrame"..i] = f
  windows[i] = {name = "", shown = false}
end
windows[1] = {name="General", shown=true}; windows[2] = {name="Combat Log", shown=true}
DEFAULT_CHAT_FRAME = ChatFrame1
for i = 1, 10 do
  local tab = { id = i, hooks = {} }
  function tab:GetID() return self.id end
  function tab:HookScript(_, fn) table.insert(self.hooks, fn) end
  function tab:Click(btn) for _, fn in ipairs(self.hooks) do fn(self, btn or "LeftButton") end end
  _G["ChatFrame"..i.."Tab"] = tab
end
ChatFrame1EditBox = { attrs = {} }
function ChatFrame1EditBox:SetAttribute(k, v) self.attrs[k] = v end
function ChatEdit_UpdateHeader() end
inGroup, inGuild, inRaid = false, true, false
function IsInGroup(cat) if cat then return false end return inGroup end
function IsInGuild() return inGuild end
function IsInRaid() return inRaid end
function GetChatWindowMessages(i) return table.unpack(_G["ChatFrame"..i].messageTypeList) end
function GetChatWindowInfo(i) local w = windows[i]; return w.name,14,0,0,0,1,w.shown,false,w.shown end
function ChatFrame_AddMessageGroup(f, g)
  table.insert(f.messageTypeList, g)
  for _, e in ipairs(ChatTypeGroup[g]) do f.events[e] = true end
end
function ChatFrame_RemoveAllMessageGroups(f) f.messageTypeList = {}; f.events = {} end
function ChatFrame_RemoveAllChannels(f) end
function FCF_OpenNewWindow(name)
  for i = 3, 10 do if not windows[i].shown then windows[i] = {name=name, shown=true}; return _G["ChatFrame"..i] end end
end
function FCF_Close(f) windows[f.id] = {name="", shown=false}; ChatFrame_RemoveAllMessageGroups(f) end
filters = {}
function ChatFrame_AddMessageEventFilter(e, fn) filters[e] = filters[e] or {}; table.insert(filters[e], fn) end
function InCombatLockdown() return false end
C_Timer = { After = function(_, fn) fn() end }
friends = { ["Player-1-FRIEND"] = true }
C_FriendList = { IsFriend = function(g) return friends[g] or false end }
money = 1000
function GetMoney() return money end
-- gold lines with items (0.6.0)
clock = 100
function GetTime() return clock end
function hooksecurefunc(t, name, fn)
  if type(t) == "string" then t, name, fn = _G, t, name end
  local orig = t[name]
  t[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end
unpack = unpack or table.unpack
bags = { [0] = { [1] = { hyperlink = "|cffffffff|Hitem:2589|h[Linen Cloth]|h|r", stackCount = 4 } } }
C_Container = {
  GetContainerItemInfo = function(b, s) return bags[b] and bags[b][s] end,
  UseContainerItem = function() end,
  PickupContainerItem = function() end,
}
merchantShown = false
MerchantFrame = { IsShown = function() return merchantShown end, HookScript = function() end }
function GetMerchantItemLink(i) return "|cffffffff|Hitem:3371|h[Empty Vial]|h|r" end
C_MerchantFrame = { GetItemInfo = function(i) return { name = "Empty Vial", price = 0, stackCount = 4 } end }  -- the newer client: no GetMerchantItemInfo
function BuyMerchantItem() end
SlashCmdList = {}
TRADESKILL_LOG_FIRSTPERSON = "You create %s."
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
function UnitGUID() return "Player-1-ME" end

-- General gets the usual defaults
for _, g in ipairs({"SAY","YELL","EMOTE","WHISPER","BN_WHISPER","PARTY","PARTY_LEADER","GUILD","OFFICER",
  "RAID","RAID_LEADER","RAID_WARNING","INSTANCE_CHAT","INSTANCE_CHAT_LEADER","LOOT","MONEY","SYSTEM",
  "ACHIEVEMENT","SKILL","ERRORS","TRADESKILLS","EMOTE"}) do ChatFrame_AddMessageGroup(ChatFrame1, g) end

lineID = 0
function send(event, msg, guid)
  lineID = lineID + 1
  local shownIn = {}
  for i = 1, 10 do
    local f = _G["ChatFrame"..i]
    if f.events[event] then
      local hide = false
      for _, fn in ipairs(filters[event] or {}) do
        if fn(f, event, msg, "Someone", "", "", "", "", 0, 0, "", 0, lineID, guid) then hide = true end
      end
      if not hide then table.insert(shownIn, windows[i].name) end
    end
  end
  return table.concat(shownIn, ",")
end
'''
lua.execute(MOCK)

ns = lua.eval("{}")
for f in ["Locales.lua", "Core.lua", "Sorting.lua", "Extras.lua", "FloatText.lua", "TabChat.lua", "Settings.lua"]:
    src = open(f"{ADDON}/{f}", encoding="utf-8").read()
    lua.execute("return function(...) " + src + "\nend")("ForeverChat", ns)  # type: ignore

g = lua.globals()
# Find the event frame (Core) and fire startup events
# Re-run the startup by calling handlers via the ns functions directly.
g.ForeverChatDB = None
lua.execute("""
ForeverChatDB = nil
""")
# simulate ADDON_LOADED by calling the init path manually
lua.execute("""
ForeverChatDB = {}
""")
ns_tbl = ns
# copy defaults manually: easiest is to reuse the module's ADDON_LOADED — call InitSorting etc after defaults
lua.execute("""
ForeverChatDB = { enabled = true, goldLines = true, addonPrints = true, frames = {}, otherCrafts = true,
  tabs = { group=true, guild=true, friends=true, loot=true, professions=true, system=true } }
""")
ns.InitSorting(); ns.InitExtras(); ns.InitFloat(); ns.InitTabChat(); ns.Apply()
send = g.send
fails = 0
def run(title, cases):
    global fails
    print("\n--", title, "--")
    for ev, msg, guid, want in cases:
        got = send(ev, msg, guid); ok = got == want; fails += not ok
        print(("PASS" if ok else "FAIL"), ev, repr(msg)[:40], "->", repr(got), "" if ok else f"(want {want!r})")

# gold lines name the item (vendor sale, vendor purchase); mail stays plain
lua.execute("ForeverChatDB.enabled = true"); ns.Apply()
w = ns._goldWatcher
lootlog = lambda: lua.eval("(function() for i = 1, 10 do if windows[i].name == 'Loot' then return _G['ChatFrame'..i].log end end end)()")
lua.execute("merchantShown = true")
w.onEvent(w, "MERCHANT_SHOW")
lua.execute("C_Container.UseContainerItem(0, 1); money = money + 96")
w.onEvent(w, "PLAYER_MONEY")
lua.execute("BuyMerchantItem(5, 2); money = money - 40")
w.onEvent(w, "PLAYER_MONEY")
lua.execute("money = money + 7")                  # gold with no click behind it: plain line
w.onEvent(w, "PLAYER_MONEY")
w.onEvent(w, "MERCHANT_CLOSED")
w.onEvent(w, "MAIL_SHOW")
ns.GoldNote("+", "[Something]", 3)                 # even with a note waiting, mail stays plain
lua.execute("money = money + 210")
w.onEvent(w, "PLAYER_MONEY")
log = lootlog()
lines = [log[i] for i in range(1, len(log) + 1)][-4:]
for want, line in zip(["Linen Cloth", "Empty Vial", None, None], lines):
    ok = (want in line) if want else ("[" not in line)
    if want == "Empty Vial": ok = ok and "x2" in line
    if want == "Linen Cloth": ok = ok and "x4" in line and "+" in line
    fails += not ok
    print("PASS" if ok else "FAIL", "gold line:", line)
# auction notice the game writes straight into General (no chat event)
lua.execute('ChatFrame1:AddMessage("A buyer has been found for your auction of Wintersbite.", 1, 1, 0)')
lua.execute('ChatFrame1:AddMessage("Bob: A buyer has been found for your auction of x")')
sysidx = ns.slots["system"]
syslog = [g["ChatFrame%d" % sysidx].log[i] for i in range(1, len(g["ChatFrame%d" % sysidx].log) + 1)]
genlog = [g.ChatFrame1.log[i] for i in range(1, len(g.ChatFrame1.log) + 1)]
ok = any("Wintersbite" in x for x in syslog) and not any("Wintersbite" in x for x in genlog) and any("Bob:" in x for x in genlog)
fails += not ok
print("PASS" if ok else "FAIL", "direct auction line goes to System, chat stays in General")
print("open windows:", [g.windows[i].name for i in range(1, 11) if g.windows[i].shown])
run("all tabs on", [
    ("CHAT_MSG_SAY", "hello", "Player-1-STRANGER", "General"),
    ("CHAT_MSG_SAY", "hi from friend", "Player-1-FRIEND", "General,Friends"),
    ("CHAT_MSG_WHISPER", "psst friend", "Player-1-FRIEND", "Friends"),
    ("CHAT_MSG_PARTY", "pull", None, "Group"),
    ("CHAT_MSG_RAID_WARNING", "move", None, "Group"),
    ("CHAT_MSG_INSTANCE_CHAT", "go", None, "Group"),
    ("CHAT_MSG_LOOT", "You receive loot: [Small Egg].", "Player-1-ME", "Loot"),
    ("CHAT_MSG_LOOT", "Bob receives loot: [Small Egg].", "Player-1-OTHER", "Loot"),
    ("CHAT_MSG_MONEY", "You loot 5 Silver", None, "Loot"),
    ("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of [Linen Cloth].", None, "System"),
    ("CHAT_MSG_SYSTEM", "Bob has come online.", None, "System"),
    ("CHAT_MSG_SKILL", "Your skill in Fishing has increased to 50.", None, "Professions"),
    ("CHAT_MSG_TRADESKILLS", "Raiilla Silverine creates Bolt of Linen Cloth.", "Player-1-OTHER", "Professions"),
    ("CHAT_MSG_TRADESKILLS", "You create Bolt of Linen Cloth.", "Player-1-ME", "Professions"),
    ("CHAT_MSG_TRADESKILLS", "You create Bolt of Linen Cloth.", None, "Professions"),
])
ns._setGathering(True)
run("while fishing / gathering", [
    ("CHAT_MSG_LOOT", "You receive loot: [Raw Brilliant Smallfish].", "Player-1-ME", "Professions"),
    ("CHAT_MSG_LOOT", "You receive loot: [Copper Ore]x2.", None, "Professions"),
    ("CHAT_MSG_LOOT", "Bob receives loot: [Linen Cloth].", "Player-1-OTHER", "Loot"),
])
ns._setGathering(False)
lua.execute("ForeverChatDB.otherCrafts = false")
run("other players' crafting off", [
    ("CHAT_MSG_TRADESKILLS", "Raiilla Silverine creates Bolt of Linen Cloth.", "Player-1-OTHER", ""),
    ("CHAT_MSG_TRADESKILLS", "You create Bolt of Linen Cloth.", "Player-1-ME", "Professions"),
])
lua.execute("ForeverChatDB.otherCrafts = true; ForeverChatDB.tabs.professions = false")
ns.Apply()
ns._setGathering(True)
run("Professions tab off (falls back)", [
    ("CHAT_MSG_TRADESKILLS", "You create Bolt of Linen Cloth.", "Player-1-ME", "Loot"),
    ("CHAT_MSG_TRADESKILLS", "Bob creates X.", "Player-1-OTHER", "General"),
    ("CHAT_MSG_SKILL", "Your skill in Fishing has increased to 51.", None, "System"),
    ("CHAT_MSG_LOOT", "You receive loot: [Fish].", "Player-1-ME", "Loot"),
])
ns._setGathering(False)
lua.execute("ForeverChatDB.tabs.loot = false; ForeverChatDB.tabs.system = false")
ns.Apply()
run("Professions, Loot and System off", [
    ("CHAT_MSG_TRADESKILLS", "You create X.", "Player-1-ME", "General"),
    ("CHAT_MSG_SKILL", "skill up", None, "General"),
    ("CHAT_MSG_LOOT", "You receive loot: [X].", "Player-1-ME", "General"),
])
print("\n-- tab click sets chat --")
lua.execute("ForeverChatDB.tabSetsChat = true")
def click(name, want, target=None):
    global fails
    idx = [i for i in range(1, 11) if g.windows[i].name == name][0]
    lua.execute(f"ChatFrame{idx}Tab:Click()")
    got = g.ChatFrame1EditBox.attrs["chatType"]; tt = g.ChatFrame1EditBox.attrs["tellTarget"]
    ok = got == want and (target is None or tt == target); fails += not ok
    print(("PASS" if ok else "FAIL"), name, "->", got, tt if target else "", "" if ok else f"(want {want} {target})")
lua.execute("ForeverChatDB.tabs.loot = true; ForeverChatDB.tabs.system = true; ForeverChatDB.tabs.professions = true")
ns.Apply()
click("Group", "SAY")          # not in group
lua.execute("inGroup = true")
click("Group", "PARTY")
lua.execute("inRaid = true")
click("Group", "RAID")
lua.execute("inRaid = false")
click("Guild", "GUILD")
click("General", "SAY")
click("Loot", "SAY")
click("Guild", "GUILD")
click("Friends", "GUILD")      # no friend yet: the chat box stays where it was
ns._rememberFriend("CHAT_MSG_WHISPER", "Stranger", "Player-1-STRANGER")
click("Friends", "GUILD")
ns._rememberFriend("CHAT_MSG_WHISPER", "Buddy", "Player-1-FRIEND")
click("Friends", "WHISPER", "Buddy")
ns._rememberFriend("CHAT_MSG_BN_WHISPER", "|Kq1|k", None)
click("Friends", "BN_WHISPER", "|Kq1|k")
lua.execute("ChatFrame1EditBox.attrs.chatType = 'X'; ChatFrame2Tab:Click()")
ok = g.ChatFrame1EditBox.attrs["chatType"] == "X"; fails += not ok
print("PASS" if ok else "FAIL", "Combat Log tab untouched")
lua.execute("ForeverChatDB.tabSetsChat = false")
click("Guild", "X")
lua.execute("ForeverChatDB.enabled = false")
ns.Apply()
run("everything off", [
    ("CHAT_MSG_PARTY", "pull", None, "General"),
    ("CHAT_MSG_TRADESKILLS", "Bob creates X.", "Player-1-OTHER", "General"),
])
print("open windows:", [g.windows[i].name for i in range(1, 11) if g.windows[i].shown])
print("\nFAILURES:", fails)
sys.exit(1 if fails else 0)
