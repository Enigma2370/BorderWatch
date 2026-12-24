#!/usr/bin/env python3
"""Builds ../rsrc_windows_amd64.syso: the updater's Windows resources
(icon, version details, manifest). Go links any .syso file in the package
folder automatically, so `go build` for Windows picks it up with no extra
tools. Python standard library only.

Run from anywhere:  python3 tools/updater/res/mkres.py
Re-run after changing the icon PNGs or the details below, and commit the
.syso it writes.
"""
import os
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "rsrc_windows_amd64.syso")

VERSION = (1, 1, 1, 0)
STRINGS = [
    ("CompanyName", "Barrens Border Watch"),
    ("FileDescription", "Border Watch Updater"),
    ("FileVersion", "%d.%d.%d.%d" % VERSION),
    ("InternalName", "BorderWatchUpdater"),
    ("LegalCopyright", "Barrens Border Watch guild, WoW Forever"),
    ("OriginalFilename", "BorderWatchUpdater.exe"),
    ("ProductName", "Border Watch Updater"),
    ("ProductVersion", "%d.%d.%d.%d" % VERSION),
    ("Comments", "Installs Border Watch addon releases from github.com/Enigma2370/BorderWatch"),
]
ICON_SIZES = (16, 24, 32, 48, 64, 128, 256)
LANG = 0x0409  # English (United States)

MANIFEST = b"""<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">
  <assemblyIdentity type="win32" name="BarrensBorderWatch.BorderWatchUpdater" version="%d.%d.%d.%d" processorArchitecture="amd64"/>
  <description>Border Watch Updater</description>
  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v3">
    <security>
      <requestedPrivileges>
        <requestedExecutionLevel level="asInvoker" uiAccess="false"/>
      </requestedPrivileges>
    </security>
  </trustInfo>
  <compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1">
    <application>
      <supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}"/>
      <supportedOS Id="{1f676c76-80e1-4239-95bb-83d0f6d0da78}"/>
    </application>
  </compatibility>
  <application xmlns="urn:schemas-microsoft-com:asm.v3">
    <windowsSettings>
      <dpiAware xmlns="http://schemas.microsoft.com/SMI/2005/WindowsSettings">true/pm</dpiAware>
      <dpiAwareness xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">PerMonitorV2</dpiAwareness>
    </windowsSettings>
  </application>
</assembly>
""" % VERSION

RT_ICON, RT_GROUP_ICON, RT_VERSION, RT_MANIFEST = 3, 14, 16, 24


def pad4(b):
    return b + b"\0" * (-len(b) % 4)


def wstr(s):
    return (s + "\0").encode("utf-16-le")


def block(key, value=b"", value_len=0, typ=1, children=b""):
    """One VS_VERSIONINFO-style node: wLength, wValueLength, wType, key,
    value and children, each part 32-bit aligned."""
    b = pad4(struct.pack("<HHH", 0, value_len, typ) + wstr(key))
    b += value
    if children:
        b = pad4(b) + children
    b = struct.pack("<H", len(b)) + b[2:]
    return pad4(b)


def version_info():
    ms = (VERSION[0] << 16) | VERSION[1]
    ls = (VERSION[2] << 16) | VERSION[3]
    fixed = struct.pack("<13I", 0xFEEF04BD, 0x00010000, ms, ls, ms, ls,
                        0x3F, 0, 0x00040004, 1, 0, 0, 0)  # VOS_NT_WINDOWS32, VFT_APP
    strings = b"".join(block(k, wstr(v), len(v) + 1, 1) for k, v in STRINGS)
    table = block("%04x04b0" % LANG, children=strings)
    sfi = block("StringFileInfo", children=table)
    var = block("Translation", struct.pack("<HH", LANG, 1200), 4, 0)
    vfi = block("VarFileInfo", children=var)
    return block("VS_VERSION_INFO", fixed, len(fixed), 0, sfi + vfi)


def icons():
    """RT_ICON entries (PNG images, fine on Windows Vista and later) and the group."""
    entries, group = [], b""
    for i, s in enumerate(ICON_SIZES, start=1):
        png = open(os.path.join(HERE, "icon-%d.png" % s), "rb").read()
        assert png[:8] == b"\x89PNG\r\n\x1a\n", s
        entries.append((i, png))
        dim = 0 if s >= 256 else s
        group += struct.pack("<BBBBHHIH", dim, dim, 0, 0, 1, 32, len(png), i)
    return entries, struct.pack("<HHH", 0, 1, len(entries)) + group


def build():
    icon_entries, group = icons()
    # type -> [(id, data)]
    res = {
        RT_ICON: icon_entries,
        RT_GROUP_ICON: [(1, group)],
        RT_VERSION: [(1, version_info())],
        RT_MANIFEST: [(1, MANIFEST)],
    }
    types = sorted(res)

    # Layout: root dir, type dirs, name dirs (one language each), data entries, data.
    def dirsize(n):
        return 16 + 8 * n

    root_size = dirsize(len(types))
    off = root_size
    type_off = {}
    for t in types:
        type_off[t] = off
        off += dirsize(len(res[t]))
    lang_off = {}
    for t in types:
        for rid, _ in res[t]:
            lang_off[(t, rid)] = off
            off += dirsize(1)
    entry_off = {}
    for t in types:
        for rid, _ in res[t]:
            entry_off[(t, rid)] = off
            off += 16
    data_off = {}
    for t in types:
        for rid, data in res[t]:
            off += -off % 8
            data_off[(t, rid)] = off
            off += len(data)
    size = off + (-off % 8)

    buf = bytearray(size)

    def put_dir(at, children):  # children: [(id, offset, is_dir)]
        struct.pack_into("<IIHHHH", buf, at, 0, 0, 0, 0, 0, len(children))
        for i, (cid, coff, is_dir) in enumerate(children):
            struct.pack_into("<II", buf, at + 16 + 8 * i, cid, coff | (0x80000000 if is_dir else 0))

    put_dir(0, [(t, type_off[t], True) for t in types])
    relocs = []
    for t in types:
        put_dir(type_off[t], [(rid, lang_off[(t, rid)], True) for rid, _ in res[t]])
        for rid, data in res[t]:
            put_dir(lang_off[(t, rid)], [(LANG, entry_off[(t, rid)], False)])
            e = entry_off[(t, rid)]
            # OffsetToData is an RVA: stored as the section offset, fixed up by
            # the linker through an ADDR32NB relocation against the section.
            struct.pack_into("<IIII", buf, e, data_off[(t, rid)], len(data), 0, 0)
            relocs.append(e)
            buf[data_off[(t, rid)]:data_off[(t, rid)] + len(data)] = data

    # COFF object: header, one .rsrc section, raw data, relocations, symbol table.
    n_sec = 1
    hdr_size = 20 + 40 * n_sec
    raw_ptr = hdr_size
    rel_ptr = raw_ptr + len(buf)
    sym_ptr = rel_ptr + 10 * len(relocs)
    out = bytearray()
    out += struct.pack("<HHIIIHH", 0x8664, n_sec, 0, sym_ptr, 1, 0, 0)
    out += struct.pack("<8sIIIIIIHHI", b".rsrc", 0, 0, len(buf), raw_ptr, rel_ptr, 0,
                       len(relocs), 0, 0x40000040)  # initialized data, readable
    out += buf
    for r in relocs:
        out += struct.pack("<IIH", r, 0, 3)  # IMAGE_REL_AMD64_ADDR32NB, symbol 0
    out += struct.pack("<8sIhHBB", b".rsrc", 0, 1, 0, 3, 0)  # section symbol, static
    out += struct.pack("<I", 4)  # empty string table
    with open(OUT, "wb") as f:
        f.write(out)
    print("wrote", os.path.normpath(OUT), len(out), "bytes")


if __name__ == "__main__":
    build()
