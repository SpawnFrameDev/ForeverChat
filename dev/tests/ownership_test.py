"""ForeverChat test: which chat tabs are ours, and that no message is ever lost (0.9.2).
Every case starts a fresh mocked game. Run: python dev/tests/ownership_test.py <addon folder>"""
import os, re, sys
from lupa import LuaRuntime

ROOT = sys.argv[1]
MOCK = re.search(r"MOCK = r'''(.*?)'''", open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "mock_test.py"), encoding="utf-8").read(), re.S).group(1)
EXTRA = r'''
combat = false
function InCombatLockdown() return combat end
timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
function runTimers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
allFrames = {}
local make = CreateFrame
CreateFrame = function(...) local f = make(...); allFrames[#allFrames + 1] = f; return f end
function fire(e, ...) for _, f in ipairs(allFrames) do if f.events[e] and f.onEvent then f.onEvent(f, e, ...) end end end
DEFAULTS = {"SAY","YELL","GUILD","WHISPER","BN_WHISPER","PARTY","PARTY_LEADER","CHANNEL"}   -- what a new window gets
local open = FCF_OpenNewWindow
FCF_OpenNewWindow = function(name)
  local f = open(name); if not f then return nil end
  ChatFrame_RemoveAllMessageGroups(f)
  for _, g in ipairs(DEFAULTS) do ChatFrame_AddMessageGroup(f, g) end
  return f
end
function window(i, name, list)
  windows[i] = {name=name, shown=true}
  ChatFrame_RemoveAllMessageGroups(_G["ChatFrame"..i])
  for _, g in ipairs(list) do ChatFrame_AddMessageGroup(_G["ChatFrame"..i], g) end
end
for i = 1, 10 do
  local tab = _G["ChatFrame"..i.."Tab"]
  function tab:CreateFontString()
    local fs = { shown = false }
    function fs:SetPoint() end function fs:SetTextColor() end
    function fs:SetText(t) self.text = t end function fs:Show() self.shown = true end function fs:Hide() self.shown = false end
    self.badge = fs; return fs
  end
  local f = _G["ChatFrame"..i]
  f.IsVisible = function() return false end
  f.HookScript = function() end
end
function UnitName() return "Me" end
function badge(i) local b = _G["ChatFrame"..i.."Tab"].badge; return b and b.shown and b.text or "" end
printer = function(...) table.insert(ChatFrame1.log, (...)) end
function getprinthandler() return printer end
function setprinthandler(fn) printer = fn end
'''
FILES = ["Locales.lua", "Core.lua", "Sorting.lua", "Extras.lua", "FloatText.lua", "TabChat.lua", "Unread.lua", "Settings.lua"]
fails = 0

class Game:
    """One login. windows = what this character's chat looks like; db/char = saved settings."""
    def __init__(self, setup="", locale="enUS", nofilter=False):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(MOCK + EXTRA + f'\nfunction GetLocale() return "{locale}" end')
        self.ns = self.lua.eval("{}")
        self.lua.globals().NS = self.ns
        for f in FILES:
            self.lua.execute("return function(...) " + open(os.path.join(ROOT, f), encoding="utf-8").read() + "\nend")("ForeverChat", self.ns)
        self.x(setup)
        self.x('fire("ADDON_LOADED", "ForeverChat"); fire("PLAYER_ENTERING_WORLD"); runTimers()')
    def x(self, code): return self.lua.execute(code)
    def e(self, code): return self.lua.eval(code)
    def tabs(self): return [self.e(f"windows[{i}].name") for i in range(1, 11) if self.e(f"windows[{i}].shown")]
    def send(self, ev, guid=None): return self.e("send")("CHAT_MSG_" + ev, "x", guid)
    def types(self, i): return sorted(set(self.e(f'table.concat(ChatFrame{i}.messageTypeList, ",")').split(",")) - {""})
    def relog(self, before=""):
        """Log out and in again on the same character: windows and saved settings survive."""
        self.x('fire("PLAYER_LOGOUT")')
        ser = self.x('''local function s(v) if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
            local o = {} for k, x in pairs(v) do o[#o+1] = "[" .. s(k) .. "]=" .. s(x) end return "{" .. table.concat(o, ",") .. "}" end
            local w = "" for i = 3, 10 do if windows[i].shown then w = w .. string.format("window(%d,%q,%s) ", i, windows[i].name, s(_G["ChatFrame"..i].messageTypeList)) end end
            return w .. "ForeverChatDB=" .. s(ForeverChatDB) .. " ForeverChatCharDB=" .. s(ForeverChatCharDB)''')
        return Game(ser + "\n" + before)

def check(name, got, want=True):
    global fails
    ok = got == want; fails += not ok
    print("PASS" if ok else "FAIL", name, "" if ok else f"got {got!r}, want {want!r}")

OURS = ["General", "Combat Log", "Group", "Guild", "Friends", "Loot", "Professions", "System"]
OLD = '''ForeverChatDB = { migratedGroup = true, frames = {group=3,guild=4,friends=5,loot=6,professions=7,system=8} }
'''
OLDTABS = OLD + '''for n, t in ipairs(NS.TABS) do window(n + 2, t.en, NS.GROUPS[t.key]) end
'''

print("-- new install --")
g = Game(); check("six tabs", g.tabs(), OURS)
g = g.relog(); check("same tabs after relog", g.tabs(), OURS); check("guild sorted", g.send("GUILD"), "Guild")

print("-- a tab is closed by hand --")
for key, ev in [("guild", "GUILD"), ("guild", "OFFICER"), ("group", "PARTY"), ("group", "RAID"), ("loot", "LOOT"), ("loot", "MONEY"), ("system", "SYSTEM"), ("professions", "TRADESKILLS")]:
    g = Game(); g.x(f"FCF_Close(_G['ChatFrame'..NS.slots.{key}])")
    got = g.send(ev, "Player-1-ME" if ev in ("LOOT", "TRADESKILLS") else None)
    check(f"{key} closed: {ev} is still shown", got != "" and "General" in got or (ev == "TRADESKILLS" and got == "Loot"))
g = Game(); g.x("FCF_Close(_G['ChatFrame'..NS.slots.friends])")
check("friends closed: whisper in General", g.send("WHISPER", "Player-1-FRIEND"), "General")
g = Game(); g.x("FCF_Close(_G['ChatFrame'..NS.slots.system]); ChatFrame1.log = {}; ChatFrame1:AddMessage('A buyer has been found for your auction of X.'); printer('hello')")
check("system closed: auction notice and print in General", g.e("#ChatFrame1.log"), 2)
g = Game(); g.x("FCF_Close = nil; ChatFrame_RemoveAllMessageGroups(_G['ChatFrame'..NS.slots.guild]); windows[NS.slots.guild] = {name='', shown=false}")
check("gone without FCF_Close: still in General", g.send("GUILD"), "General")

print("-- a message type is removed from our tab --")
g = Game(); g.x('''local f = _G['ChatFrame'..NS.slots.guild]; f.events.CHAT_MSG_OFFICER = nil; f.messageTypeList = {"GUILD"}''')
check("officer falls back to General", g.send("OFFICER"), "General"); check("guild still sorted", g.send("GUILD"), "Guild")
g = g.relog(); check("no duplicate after relog", g.tabs(), OURS); check("your choice is kept", g.types(4), ["GUILD"])
g.x('SlashCmdList.FOREVERCHAT("reset")'); check("/fchat reset brings it back", g.send("OFFICER"), "Guild")

print("-- slot reused by a tab you made --")
g = Game(); g.x("FCF_Close(ChatFrame4); FCF_OpenNewWindow('My Raid')")
before = g.types(4)
check("your tab shows guild and General does too", g.send("GUILD"), "General,My Raid")
g = g.relog(); check("your tab untouched after relog", (g.e("windows[4].name"), g.types(4)), ("My Raid", before))
check("Guild tab made again elsewhere", g.e("windows[NS.slots.guild].name"), "Guild")
g.x("ForeverChatDB.enabled = false; NS.Apply()"); check("turning off closes only ours", g.tabs(), ["General", "Combat Log", "My Raid"])

print("-- your own tab with our name --")
g = Game("window(3, 'Guild', DEFAULTS)"); check("not adopted", g.e("NS.slots.guild ~= 3"))
g.x("ForeverChatDB.tabs.guild = false; NS.Apply()"); check("not closed", g.e("windows[3].name"), "Guild"); check("say still in it", "Guild" in g.send("SAY", "P-S"))
g = Game("window(3, 'Guild', {'GUILD'})"); check("guild-only tab on a new install not adopted", g.e("NS.slots.guild ~= 3"))

print("-- renamed tab --")
g = Game(); g.x("windows[4].name = 'Mates'"); g = g.relog()
check("still ours after relog", (g.e("NS.slots.guild"), len(g.tabs())), (4, 8)); check("guild goes there", g.send("GUILD"), "Mates")
g.x("ForeverChatDB.tabs.guild = false; NS.Apply()"); check("renamed tab isn't closed", "Mates" in g.tabs()); check("guild back in General", "General" in g.send("GUILD"))

print("-- upgrade from 0.9.1 --")
g = Game(OLDTABS); check("tabs recognised, none added", g.tabs(), OURS)
check("all sorted", [g.send(e) for e in ("PARTY", "GUILD", "SYSTEM")], ["Group", "Guild", "System"])
g = Game(OLD); check("alt without tabs gets its own", g.tabs(), OURS)
g = Game(OLD + "window(3, 'Trade', DEFAULTS)"); check("alt's own Trade tab untouched", (g.e("windows[3].name"), len(g.types(3))), ("Trade", 8)); check("party in Group", g.send("PARTY"), "Group,Trade" if g.e("NS.slots.group") < 3 else "Trade,Group")
g = Game(OLD + "window(3, 'Guild', NS.GROUPS.guild); window(4, 'Group', NS.GROUPS.group)")
check("alt with tabs in another order", (g.send("PARTY"), g.send("GUILD")), ("Group", "Guild"))
g = Game(OLDTABS + "window(4, 'My Raid', {'SAY','RAID','GUILD','OFFICER'})"); check("tab taken over by 0.9.1 is released", (g.e("NS.slots.guild ~= 4"), g.e("windows[4].name")), (True, "My Raid"))
g = Game(OLDTABS + "window(6, 'Loot', {'LOOT','TRADESKILLS'})"); check("client dropped some types: no duplicate", g.tabs(), OURS); check("dropped type in General", g.send("MONEY"), "General")
g.x("ForeverChatDB.tabs.loot = false; NS.Apply()"); check("unsure tab isn't closed", "Loot" in g.tabs())
g = g.relog(); check("said only once", g.e("#ChatFrame1.log"), 0)

g = Game("local o = FCF_OpenNewWindow; FCF_OpenNewWindow = function(n) o(n) end"); check("client that doesn't return the new window", g.tabs(), OURS)

print("-- no free slot --")
g = Game("for i = 3, 10 do window(i, 'Mine' .. i, DEFAULTS) end"); check("nothing taken", [t for t in g.tabs() if not t.startswith("Mine")], ["General", "Combat Log"])
check("guild in General", "General" in g.send("GUILD")); check("told once", g.e("#ChatFrame1.log"), 1)
g = Game(OLDTABS + "window(4, 'A', DEFAULTS); window(9, 'B', DEFAULTS); window(10, 'C', DEFAULTS)"); check("upgrade, no slot for Guild: General", "General" in g.send("GUILD")); check("others sorted", g.send("RAID"), "Group")

print("-- off and on, combat, late window loading --")
g = Game(); g.x("ForeverChatDB.enabled = false; NS.Apply()"); check("off", (g.tabs(), g.send("GUILD")), (["General", "Combat Log"], "General"))
g.x("ForeverChatDB.enabled = true; NS.Apply()"); check("on again", (g.tabs(), g.send("GUILD")), (OURS, "Guild"))
g = Game().relog("combat = true"); check("reload in combat still sorts", g.send("GUILD"), "Guild")
g = Game(); g.x("local w = windows[4]; windows[4] = {name='', shown=false}; ChatFrame4.events = {}; fire('UPDATE_CHAT_WINDOWS'); runTimers()"); check("window missing: General", g.send("GUILD"), "General")
g.x("window(4, 'Guild', NS.GROUPS.guild); fire('UPDATE_CHAT_WINDOWS'); runTimers()"); check("window back: sorted again", g.send("GUILD"), "Guild")

print("-- Friends with nobody to whisper --")
for start in ("SAY", "GUILD", "PARTY"):
    g = Game(); g.x(f"ChatFrame1EditBox.attrs = {{chatType='{start}', stickyType='{start}'}}; ChatFrame5Tab:Click()")
    check(f"box stays on {start}, notice in the tab", (g.e("ChatFrame1EditBox.attrs.chatType"), g.e("ChatFrame1EditBox.attrs.stickyType"), g.e("#ChatFrame5.log")), (start, start, 1))
g.x("NS._rememberFriend('CHAT_MSG_WHISPER', 'Pal', 'Player-1-FRIEND'); ChatFrame5Tab:Click()"); check("whispers once there is a friend", (g.e("ChatFrame1EditBox.attrs.chatType"), g.e("ChatFrame1EditBox.attrs.tellTarget")), ("WHISPER", "Pal"))

print("-- unread numbers --")
g = Game(); g.x("NS._onUnreadChat('CHAT_MSG_GUILD', 'Bob')"); check("counts", g.e("badge(4)"), "1")
g.x("ForeverChatDB.tabs.guild = false; NS.Apply()"); check("cleared when turned off", g.e("badge(4)"), "")
g = Game(); g.x("NS._onUnreadChat('CHAT_MSG_GUILD', 'Bob'); FCF_Close(ChatFrame4)"); check("cleared when closed", (g.e("badge(4)"), g.e("NS._unreadCounts.guild")), ("", 0))
g = Game(); g.x("NS._onUnreadChat('CHAT_MSG_GUILD', 'Bob'); ForeverChatDB.tabs.loot = false; NS.Apply()"); check("kept when another tab changes", g.e("badge(4)"), "1")

print("-- loot after gathering --")
SRC = "src = 'GameObject-1'; function GetNumLootItems() return 1 end function GetLootSourceInfo() return src end; fire('LOOT_READY'); fire('LOOT_OPENED')"
g = Game(); g.x(SRC); check("node or chest: Professions", g.send("LOOT", "Player-1-ME"), "Professions")
g.x("fire('LOOT_CLOSED')"); check("line just after closing", g.send("LOOT", "Player-1-ME"), "Professions")
g.x("src = 'Creature-1'; fire('LOOT_READY'); fire('LOOT_OPENED')"); check("mob right after: Loot", g.send("LOOT", "Player-1-ME"), "Loot")
g.x("runTimers()"); check("still Loot", g.send("LOOT", "Player-1-ME"), "Loot")
g = Game(); g.x("src = 'GameObject-1'; n = 1; function GetNumLootItems() return n end function GetLootSourceInfo() return src end; fire('LOOT_READY'); n = 0; fire('LOOT_OPENED')"); check("autoloot emptied the window: still Professions", g.send("LOOT", "Player-1-ME"), "Professions")

print("-- every language --")
for loc in ("deDE", "frFR", "esES", "ptBR", "ruRU"):
    g = Game(locale=loc); n = g.tabs(); check(f"{loc}: tabs made", len(n), 8)
    g.x("FCF_Close(ChatFrame4)"); check(f"{loc}: closed Guild falls back", g.send("GUILD"), "General")
    g = Game(OLDTABS, locale=loc); check(f"{loc}: English-named tabs recognised", g.tabs(), OURS)

print("-- another addon --")
g = Game(); g.x("""hits = 0; for _, e in ipairs({'CHAT_MSG_GUILD'}) do ChatFrame_AddMessageEventFilter(e, function() hits = hits + 1 return false end) end
window(9, 'Other', {'GUILD'})"""); check("a tab from another addon keeps its lines", g.send("GUILD"), "Guild,Other"); check("its filter still runs", g.e("hits > 0"))

print("\nFAILURES:", fails)
sys.exit(1 if fails else 0)
