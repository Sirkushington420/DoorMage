# Runs every scenario in scenarios.lua against the addon in a simulated client.
import sys
from pathlib import Path
import lupa.lua51 as lua

here = Path(__file__).resolve().parent
addon = Path(sys.argv[1]) if len(sys.argv) > 1 else here.parent
files = [l.strip() for l in (addon / "DoorMage.toc").read_text().splitlines() if l.strip().endswith(".lua")]

rt = lua.LuaRuntime(unpack_returned_tuples=True)
rt.execute((here / "mock.lua").read_text())
rt.execute("FILES = {}")
rt.globals().HAVE_FILE = lambda path: any((addon / (path.replace("Interface\\AddOns\\DoorMage\\", "").replace("\\", "/") + end)).is_file() for end in ("", ".tga"))
if len(sys.argv) > 2:
    rt.execute(f"SEEDS = {int(sys.argv[2])}")
add = rt.eval("function(n, s) table.insert(FILES, { name = n, src = s }) end")
for name in files:
    add(name, (addon / name).read_text())
results = rt.execute((here / "scenarios.lua").read_text())
failed = 0
for i in range(1, len(results) + 1):
    name, good, err = results[i][1], results[i][2], results[i][3]
    print("PASS" if good else "FAIL", name)
    if not good:
        failed += 1
        print("    ", "\n     ".join(str(err).splitlines()[:9]))
print("chaos steps:", rt.eval("CHAOS"), " customers served:", rt.eval("CHAOS_DONE"), " buffs:", rt.eval("CHAOS_BUFFS"))
print(len(results) - failed, "passed,", failed, "failed")
sys.exit(failed > 0)
