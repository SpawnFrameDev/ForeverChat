"""ForeverChat test: unread counts on the Group, Guild and Friends tabs (0.8.0), on a mocked game.
Run: python dev/tests/unread_test.py <addon folder>"""
import os, sys
from lupa import LuaRuntime
root = sys.argv[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
function GetLocale() return "enUS" end
function UnitName() return "Zack" end
local proto = {}; proto.__index = proto
function proto:RegisterEvent() end
function proto:SetScript(k, fn) self.scripts = self.scripts or {}; self.scripts[k] = fn end
function proto:HookScript(k, fn) self.hooks = self.hooks or {}; self.hooks[k] = fn end
function proto:IsVisible() return self.visible end
function proto:GetID() return self.id end
function proto:CreateFontString()
  local fs = { text = "", shown = false }
  function fs:SetPoint() end function fs:SetTextColor() end
  function fs:SetText(t) self.text = t end function fs:Show() self.shown = true end function fs:Hide() self.shown = false end
  self.badge = fs; return fs
end
function CreateFrame() return setmetatable({}, proto) end
frames = {}
for i, key in ipairs({ "group", "guild", "friends", "loot" }) do
  local f = setmetatable({ id = i + 2, visible = false }, proto)
  frames[key] = f
  _G["ChatFrame" .. (i + 2) .. "Tab"] = setmetatable({}, proto)
end
''')
ns = lua.eval('''{ issecret = function() return false end, slots = {}, frameRole = {}, active = { group = true, guild = true, friends = true, loot = true },
  isFriend = function(guid) return guid == "friend-guid" end }''')
lua.execute("return function(ns) ns.FrameFor = function(k) return ns.active[k] and frames[k] end; for k, f in pairs(frames) do ns.frameRole[f] = k end end")(ns)
for f in ["Locales.lua", "Unread.lua"]:
    lua.execute("return function(...) " + open(os.path.join(root, f), encoding="utf-8").read() + "\nend")("ForeverChat", ns)
lua.execute("ForeverChatDB = { enabled = true, unreadCounts = true }")
g = lua.globals()
fails = 0
def check(name, cond, detail=""):
    global fails
    fails += not cond
    print("PASS" if cond else "FAIL", name, "" if cond else detail)
def badge(i):
    tab = g["ChatFrame%dTab" % i]
    return (tab.badge.text if tab.badge and tab.badge.shown else "")

on = ns._onUnreadChat
on("CHAT_MSG_GUILD", "Bob", None); on("CHAT_MSG_OFFICER", "Ann", None)
check("guild counts 2", badge(4) == "2", badge(4))
on("CHAT_MSG_GUILD", "Zack", None); check("your own message doesn't count", badge(4) == "2", badge(4))
on("CHAT_MSG_PARTY", "Bob", None); on("CHAT_MSG_RAID_WARNING", "Bob", None)
check("group counts party and raid warnings", badge(3) == "2", badge(3))
on("CHAT_MSG_WHISPER", "Stranger", "other-guid"); check("a stranger's whisper doesn't count", badge(5) == "", badge(5))
on("CHAT_MSG_WHISPER", "Pal", "friend-guid"); on("CHAT_MSG_BN_WHISPER", "Pal", None)
check("friend and Battle.net whispers count", badge(5) == "2", badge(5))
on("CHAT_MSG_LOOT", "Bob", None); check("no count on Loot", badge(6) == "", badge(6))
g.frames.guild.visible = True; on("CHAT_MSG_GUILD", "Bob", None)
check("no count while you're looking at the tab", badge(4) == "2", badge(4))
g.frames.guild.hooks.OnShow()
check("opening the tab clears it", badge(4) == "", badge(4))
lua.execute("ForeverChatDB.unreadCounts = false"); ns.UpdateUnread("group")
check("setting off hides the counts", badge(3) == "", badge(3))
lua.execute("ForeverChatDB.unreadCounts = true"); g.frames.guild.visible = False
for i in range(120): on("CHAT_MSG_GUILD", "Bob", None)
check("big numbers cap at 99+", badge(4) == "99+", badge(4))
print("\nFAILURES:", fails)
sys.exit(1 if fails else 0)
