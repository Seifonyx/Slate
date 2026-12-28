"""Looks into the finished keyboard: python3 ci/check.py Keyboard.appex "<name>" """
import os, plistlib, re, subprocess, sys

x, name = sys.argv[1], sys.argv[2]
info = plistlib.load(open(os.path.join(x, "Info.plist"), "rb"))
ext = info.get("NSExtension", {})
binary = os.path.join(x, info["CFBundleExecutable"])
run = lambda *a: subprocess.run(a, capture_output=True, text=True).stdout
asked = run("nm", "-u", binary)
# nothing that could send what is typed anywhere
net = sorted(set(re.findall(r"\S*(?:URLSession|NSURLConnection|CFNetwork|_nw_\w+|NWConnection|WKWebView|CFStreamCreatePair|CFSocket|_getaddrinfo|_socket$|_connect$|_sendto)\S*", asked, re.M)))
libs = [l.split()[0] for l in run("otool", "-L", binary).splitlines()[1:]]
size = sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(x) for f in fs)
checks = {
    "it is a keyboard": ext.get("NSExtensionPointIdentifier") == "com.apple.keyboard-service",
    "it is Tandem's": info["CFBundleIdentifier"] == "com.kdt.livecontainer.Keyboard",
    "it has its name, alone on its line": info["CFBundleDisplayName"] == name + "\n",
    "it asks for full access, for the clipboard": ext.get("NSExtensionAttributes", {}).get("RequestsOpenAccess") is True,
    "its first class has a name iOS can find": ext.get("NSExtensionPrincipalClass") == "KeyboardExtension.KeyboardViewController",
    "the words are in it": os.path.getsize(os.path.join(x, "words.bin")) > 5_000_000,
    "the emoji are in it": os.path.getsize(os.path.join(x, "emoji.txt")) > 20_000,
    "it can't reach the network: " + " ".join(net): bool(asked) and not net and not any(re.search("/(Network|CFNetwork|WebKit)\\.framework", l) for l in libs),
    "it runs on the iPhone": "arm64" in run("lipo", "-archs", binary),
}
for k, ok in checks.items():
    if not ok:
        print("  wrong:", k)
good = sum(checks.values())
print(f"iPhone build checks: {good} of {len(checks)} right -- {'PASS' if good == len(checks) else 'FAIL'} ({size / 1e6:.1f} MB)")
