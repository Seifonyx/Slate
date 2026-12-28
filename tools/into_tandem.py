"""Puts the finished keyboard into a finished Tandem .ipa. Nothing of Tandem is built or changed, only one folder is added.

  python -X utf8 tools/into_tandem.py Tandem.ipa Keyboard.appex.zip Tandem-with-keyboard.ipa

AltStore signs everything again when it installs the app, so the .ipa needs no signature of its own.
"""
import os, plistlib, sys, zipfile

tandem, keyboard, out = sys.argv[1:4]
INSIDE = "Payload/LiveContainer.app/PlugIns/Keyboard.appex/"
if os.path.abspath(tandem) == os.path.abspath(out):
    sys.exit("the result needs a name of its own")
with zipfile.ZipFile(tandem) as t, zipfile.ZipFile(keyboard) as k, zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as o:
    app = plistlib.loads(t.read("Payload/LiveContainer.app/Info.plist"))
    ext = plistlib.loads(k.read("Keyboard.appex/Info.plist"))
    if not ext["CFBundleIdentifier"].startswith(app["CFBundleIdentifier"] + "."):
        sys.exit(f"{ext['CFBundleIdentifier']} can't be inside {app['CFBundleIdentifier']}")
    kept = 0
    for i in t.infolist():
        if i.filename.startswith(INSIDE):
            continue  # an older keyboard makes room
        o.writestr(i, t.read(i)); kept += 1
    added = 0
    for i in k.infolist():
        if i.is_dir() or not i.filename.startswith("Keyboard.appex/") or ".." in i.filename:
            continue
        data = k.read(i)
        i.filename = INSIDE + i.filename[len("Keyboard.appex/"):]
        o.writestr(i, data); added += 1
with zipfile.ZipFile(out) as z:
    bad = z.testzip()
    parts = sorted({n.split("/")[3] for n in z.namelist() if n.startswith("Payload/LiveContainer.app/PlugIns/") and n.count("/") > 3})
    mode = z.getinfo(INSIDE + ext["CFBundleExecutable"]).external_attr >> 16
print(f"Tandem {app['CFBundleShortVersionString']} with {ext['CFBundleDisplayName'].strip()} {ext['CFBundleShortVersionString']}: {kept} files kept, {added} added, "
      f"{'whole' if bad is None else 'DAMAGED at ' + bad}, the keyboard can {'' if mode & 0o111 else 'NOT '}be started")
print("extensions:", ", ".join(parts), "=", len(parts) + 1, "App IDs")
