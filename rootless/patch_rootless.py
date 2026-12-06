#!/usr/bin/env python3
"""NineUnlock kaynagini rootless (Dopamine, /var/jb, iphoneos-arm64) icin yamalar.

Kullanim: NineUnlock repo kokunde  ->  python3 rootless/patch_rootless.py
Birden fazla calistirmak guvenlidir (ayni yamayi iki kez uygulamaz).
"""
import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".")


def edit(rel, fn):
    p = ROOT / rel
    old = p.read_text()
    new = fn(old)
    if new != old:
        p.write_text(new)
        print(f"[+] yamalandi: {rel}")
    else:
        print(f"[=] degisiklik yok: {rel}")


def add_rootless_import(src):
    if "<rootless.h>" in src:
        return src
    return "#import <rootless.h>\n" + src


def wrap_jb_paths(src):
    # @"/Library/..." ve @"/usr/..." -> ROOT_PATH_NS(@"...")  (/var/mobile dokunulmaz)
    src = re.sub(r'(?<!ROOT_PATH_NS\()@"(/(?:Library|usr)/[^"]*)"', r'ROOT_PATH_NS(@"\1")', src)
    # C stringleri: "/usr/bin/killall" -> ROOT_PATH("/usr/bin/killall")
    src = re.sub(r'(?<![@(\w])"(/usr/bin/[^"]*)"', r'ROOT_PATH("\1")', src)
    # /User symlink'i yerine gercek yol
    src = src.replace('@"/User/Library/Preferences/', '@"/var/mobile/Library/Preferences/')
    # iOS 10'da kaldirilan openURL: -> openURL:options:completionHandler:
    src = re.sub(r"openURL:(\[NSURL URLWithString:@\"[^\"]*\"\])\]",
                 r"openURL:\1 options:@{} completionHandler:nil]", src)
    return src


# --- Ana Makefile -----------------------------------------------------------
def root_makefile(s):
    s = s.replace("TARGET := iphone:clang:latest:7.0", "TARGET := iphone:clang:latest:15.0")
    # Tweak colorpicker'i hic kullanmiyor; gereksiz baglanti SpringBoard'a yuk olmasin
    s = re.sub(r"^\$\(TWEAK_NAME\)_LIBRARIES = colorpicker\n", "", s, flags=re.M)
    if "THEOS_PACKAGE_SCHEME" not in s:
        s = "THEOS_PACKAGE_SCHEME = rootless\n" + s
    return s


# --- Ayarlar paketi Makefile'i ----------------------------------------------
def pref_makefile(s):
    s = re.sub(r"^SDKVERSION = .*\n", "", s, flags=re.M)
    s = re.sub(r"^SYSROOT = .*\n", "", s, flags=re.M)
    s = s.replace("TARGET := iphone:clang:latest:7.0", "TARGET := iphone:clang:latest:15.0")
    stub = "NineUnlockPref_LDFLAGS += -L$(CURDIR)/../rootless\n"
    if stub not in s:
        s = s.replace("NineUnlockPref_LIBRARIES = colorpicker\n",
                      "NineUnlockPref_LIBRARIES = colorpicker\n" + stub)
    return s


# --- control ----------------------------------------------------------------
def control(s):
    s = re.sub(r"^Architecture: .*$", "Architecture: iphoneos-arm64", s, flags=re.M)
    s = re.sub(r"^Version: (\d[\d.]*)$", r"Version: \1+rootless", s, flags=re.M)
    # libcolorpicker yerine rootless destekli Alderis (libcolorpicker.dylib shim'ini saglar)
    s = s.replace("org.thebigboss.libcolorpicker", "ws.hbang.alderis (>= 1.2)")
    s = s.replace("firmware (>= 13.0)", "firmware (>= 15.0)")
    return s


edit("Makefile", root_makefile)
edit("nineunlockpref/Makefile", pref_makefile)
edit("control", control)
edit("Tweak.xm", lambda s: wrap_jb_paths(add_rootless_import(s)))
edit("nineunlockpref/NineUnlockRootListController.m", lambda s: wrap_jb_paths(add_rootless_import(s)))
print("Tamam. Simdi: make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless")
