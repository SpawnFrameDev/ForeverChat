"""ForeverChat test: every translated string exists in every language, with the same %s
placeholders. Run: python dev/tests/locale_test.py <addon folder>"""
import re, sys, os
from lupa import LuaRuntime

root = sys.argv[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute('GetLocale = function() return "enUS" end')
ns = lua.eval("{}")
lua.execute("return function(...) " + open(os.path.join(root, "Locales.lua"), encoding="utf-8").read() + "\nend")("ForeverChat", ns)

# Keys the code uses: L["..."] literals, the LABELS table and gold-line places.
keys = set()
for f in os.listdir(root):
    if not f.endswith(".lua") or f == "Locales.lua":
        continue
    src = open(os.path.join(root, f), encoding="utf-8").read()
    for m in re.finditer(r'L\["((?:[^"\\]|\\.)*)"\]', src):
        keys.add(m.group(1).replace('\\"', '"'))
    if f == "Settings.lua":
        for m in re.finditer(r'= \{ "([^"]+)", "((?:[^"\\]|\\.)*)" \}', src):
            keys.add(m.group(1)); keys.add(m.group(2).replace('\\"', '"'))
    if f == "Settings.lua":
        for m in re.finditer(r'\{ "float\w+",\s*(?:true|false),\s*"((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)" \}', src):
            keys.add(m.group(1).replace('\\"', '"')); keys.add(m.group(2).replace('\\"', '"'))
    if f == "FloatText.lua":
        for m in re.finditer(r'kind = "(\w+)"', src):
            keys.add(m.group(1))
    if f == "Extras.lua":
        for m in re.finditer(r'= "(Vendor|Auction House|Mail|Trainer|Flight)"', src):
            keys.add(m.group(1))

fails = 0
for loc, tbl in ns._locales.items():
    for k in sorted(keys):
        v = tbl[k]
        if v is None:
            fails += 1; print("MISSING", loc, repr(k[:60]))
        elif k.count("%s") != v.count("%s"):
            fails += 1; print("PLACEHOLDER", loc, repr(k[:60]))
    extra = [k for k in tbl.keys() if k not in keys]
    for k in extra:
        print("unused", loc, repr(k[:60]))
print(f"{len(keys)} strings x {len(list(ns._locales.keys()))} languages, FAILURES: {fails}")
sys.exit(1 if fails else 0)
