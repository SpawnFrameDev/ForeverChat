"""ForeverChat test: mocks the WoW chat API. Run: python dev/tests/migrate_test.py <addon folder>"""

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

g.NS = ns
# Slot 3 is a hidden reserved Blizzard window: usable slots are 1,2,4-10 (9 total).
lua.execute("""
function FCF_OpenNewWindow(name)
  for i = 4, 10 do if not windows[i].shown then windows[i] = {name=name, shown=true}; return _G["ChatFrame"..i] end end
end
local old = {"Party","Guild","Friends","Loot","Raid","Instance","System"}
local keys = {"party","guild","friends","loot","raid","instance","system"}
ForeverChatDB = { enabled = true, goldLines = true, addonPrints = true, otherCrafts = true, tabSetsChat = true, frames = {},
  tabs = { party=true, guild=true, friends=true, loot=true, professions=true, raid=true, instance=true, system=true } }
for n, name in ipairs(old) do
  windows[n + 3] = {name=name, shown=true}
  ForeverChatDB.frames[keys[n]] = n + 3
  local own = { party={"PARTY","PARTY_LEADER"}, raid={"RAID","RAID_LEADER","RAID_WARNING"}, instance={"INSTANCE_CHAT","INSTANCE_CHAT_LEADER"} }
  for _, t in ipairs(own[keys[n]] or NS.GROUPS[keys[n]]) do ChatFrame_AddMessageGroup(_G["ChatFrame"..(n + 3)], t) end
end
-- what Core's copyDefaults adds for new keys
ForeverChatDB.tabs.group = true
""")
print("before:", [g.windows[i].name for i in range(1, 11) if g.windows[i].shown])
ns.InitSorting(); ns.InitExtras(); ns.InitFloat(); ns.InitTabChat(); ns.Apply()
after = [g.windows[i].name for i in range(1, 11) if g.windows[i].shown]
print("after: ", after)
want = ['General', 'Combat Log', 'Guild', 'Friends', 'Loot', 'Group', 'Professions', 'System']
fails = 0
ok = sorted(after) == sorted(want); fails += not ok
print("PASS" if ok else "FAIL", "tabs after upgrade")
send = g.send
for ev, msg, want_ in [("CHAT_MSG_PARTY","pull",None),("CHAT_MSG_RAID","x",None),("CHAT_MSG_INSTANCE_CHAT","y",None)]:
    got = send(ev, msg, want_); fails += got != "Group"; print("PASS" if got=="Group" else "FAIL", ev, "->", got)
got = send("CHAT_MSG_TRADESKILLS", "You create X.", "Player-1-ME"); fails += got != "Professions"; print("PASS" if got=="Professions" else "FAIL", "craft ->", got)
# turning a tab off frees its slot for others in the same click
lua.execute("ForeverChatDB.tabs.friends = false")
ns.Apply()
print("friends off:", [g.windows[i].name for i in range(1, 11) if g.windows[i].shown])
left = [g.windows[i].name for i in range(1, 11) if g.windows[i].shown]
ok = "Friends" not in left; fails += not ok
print("PASS" if ok else "FAIL", "Friends tab closed")
print("\nFAILURES:", fails)
sys.exit(1 if fails else 0)
