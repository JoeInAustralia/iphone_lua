import copy, glob, json, os, re, shlex, shutil, subprocess, sys
log = open(sys.argv[1], errors="replace").read()
app = sys.argv[2]
start = log.index("AppIntentsSSUTraining (in target 'LuaEditor'")
print(log[start:start + 5000])
print("=== yaml")
print(open(app + "/Metadata.appintents/root.ssu.yaml").read())
data = json.load(open(app + "/Metadata.appintents/extract.actionsdata"))
print("=== actionsdata", json.dumps(data))
command = shlex.split(re.search(r"^\s+(/\S*appintentsnltrainingprocessor .*)$", log[start:], re.M).group(1))
work = "/tmp/siri"
def attempt(name, data, tool=None):
    shutil.rmtree(work, ignore_errors=True)
    shutil.copytree(app, work + "/LuaEditor.app", symlinks=True)
    meta = work + "/LuaEditor.app/Metadata.appintents"
    shutil.rmtree(meta + "/nlu", ignore_errors=True)
    if os.path.exists(meta + "/root.ssu.yaml"): os.remove(meta + "/root.ssu.yaml")
    json.dump(data, open(meta + "/extract.actionsdata", "w"))
    args = [a.replace(app, work + "/LuaEditor.app") for a in command]
    args[args.index("--temp-dir-path") + 1] = work + "/ssu"
    if tool: args[0] = tool
    r = subprocess.run(args, capture_output=True, text=True)
    out = r.stdout + r.stderr
    yaml = meta + "/root.ssu.yaml"
    print("###", name, "exit", r.returncode, "parse errors", out.count("Unable to parse"),
          "yaml", os.path.getsize(yaml) if os.path.exists(yaml) else None)
    return out, yaml
attempt("as built", data)
def without(path):
    d = copy.deepcopy(data)
    del d["actions"][path]
    return d
for action in data["actions"]:
    attempt("without " + action, without(action))
for key in data:
    if key not in ("actions", "autoShortcuts"):
        d = copy.deepcopy(data); del d[key]; attempt("without " + key, d)
for tool in sorted(glob.glob("/Applications/Xcode*.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/appintentsnltrainingprocessor")):
    if os.path.islink(tool.split("/Contents")[0]): continue
    out, yaml = attempt(tool.split("/")[2], data, tool)
    print("\n".join(l for l in out.splitlines() if "error" in l or "Training" in l)[:3000])
print(subprocess.run([command[0], "--help"], capture_output=True, text=True))
