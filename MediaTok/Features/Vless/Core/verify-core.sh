#!/bin/bash
# Checks a built app that the VLESS core can not start the Go runtime unless the VPN is switched on:
#   1. MTXrayCore.framework is in Frameworks/ and exports the bridge;
#   2. no binary of the app (main executable, frameworks, extensions) has a load command for it;
#   3. no binary other than the core carries Go runtime or bridge symbols (nothing linked it statically).
# If all three hold, the only way the runtime gets into the process is MTVless's dlopen.
#
#   MediaTok/Features/Vless/Core/verify-core.sh bazel-bin/Telegram/Telegram.ipa
#   MediaTok/Features/Vless/Core/verify-core.sh path/to/Telegram.app

set -euo pipefail
export LC_ALL=C

input="${1:?usage: verify-core.sh <Telegram.ipa | Telegram.app>}"

python3 - "$input" <<'PY'
import os
import struct
import sys
import tempfile
import time
import zipfile

t0 = time.monotonic()
input_path = sys.argv[1]

MACHO_MAGICS = {
    b"\xfe\xed\xfa\xce": (">", False),
    b"\xce\xfa\xed\xfe": ("<", False),
    b"\xfe\xed\xfa\xcf": (">", True),
    b"\xcf\xfa\xed\xfe": ("<", True),
}
FAT_MAGICS = {
    b"\xca\xfe\xba\xbe": (">", False),
    b"\xbe\xba\xfe\xca": ("<", False),
    b"\xca\xfe\xba\xbf": (">", True),
    b"\xbf\xba\xfe\xca": ("<", True),
}
DYLIB_CMDS = {0x0C, 0x18, 0x1F, 0x20, 0x23, 0x80000018, 0x8000001F, 0x80000023}
FORBIDDEN_SYMS = {b"_mtxc_start", b"_x_cgo_init", b"_runtime.sysmon"}
REQUIRED_CORE_SYM = b"_mtxc_start"


def read_uleb128(buf, pos, end):
    val = 0
    shift = 0
    while pos < end and shift < 64:
        b = buf[pos]
        pos += 1
        val |= (b & 0x7F) << shift
        if (b & 0x80) == 0:
            return val, pos
        shift += 7
    return val, pos


def walk_export_trie(trie, wanted):
    found = set()
    n = len(trie)
    if n == 0:
        return found
    stack = [(0, b"")]
    visited = set()
    while stack:
        off, prefix = stack.pop()
        if off >= n or off in visited:
            continue
        visited.add(off)
        term_size, pos = read_uleb128(trie, off, n)
        if term_size > 0:
            if prefix in wanted:
                found.add(prefix)
                if len(found) == len(wanted):
                    return found
            pos = min(pos + term_size, n)
        if pos >= n:
            continue
        child_count = trie[pos]
        pos += 1
        for _ in range(child_count):
            nul = trie.find(b"\x00", pos, n)
            if nul < 0:
                break
            edge = trie[pos:nul]
            pos = nul + 1
            child_off, pos = read_uleb128(trie, pos, n)
            child_prefix = prefix + edge
            if any(w.startswith(child_prefix) for w in wanted):
                stack.append((child_off, child_prefix))
    return found


def parse_macho_slice(data, base, size, wanted_syms):
    dylibs = []
    found_syms = set()
    if base + 28 > len(data):
        return dylibs, found_syms
    magic = data[base : base + 4]
    if magic not in MACHO_MAGICS:
        return dylibs, found_syms
    endian, is64 = MACHO_MAGICS[magic]
    hdr_size = 32 if is64 else 28
    if base + hdr_size > len(data):
        return dylibs, found_syms
    _, _, _, _, ncmds, sizeofcmds = struct.unpack_from(endian + "IIIIII", data, base)
    off = base + hdr_size
    cmd_end = min(off + sizeofcmds, base + size, len(data))

    symtab = None
    export_range = None

    for _ in range(ncmds):
        if off + 8 > cmd_end:
            break
        cmd, cmdsize = struct.unpack_from(endian + "II", data, off)
        if cmdsize < 8 or off + cmdsize > cmd_end:
            break
        if cmd in DYLIB_CMDS and cmdsize >= 12:
            str_off = struct.unpack_from(endian + "I", data, off + 8)[0]
            if str_off < cmdsize:
                raw = data[off + str_off : off + cmdsize]
                dylibs.append(raw.split(b"\x00", 1)[0].decode("utf-8", "replace"))
        elif cmd == 0x02 and cmdsize >= 24:
            symtab = struct.unpack_from(endian + "IIII", data, off + 8)
        elif cmd in (0x22, 0x80000022) and cmdsize >= 48:
            exp_off, exp_sz = struct.unpack_from(endian + "II", data, off + 40)
            if exp_sz > 0:
                export_range = (exp_off, exp_sz)
        elif cmd == 0x80000033 and cmdsize >= 16:
            exp_off, exp_sz = struct.unpack_from(endian + "II", data, off + 8)
            if exp_sz > 0:
                export_range = (exp_off, exp_sz)
        off += cmdsize

    if symtab is not None:
        symoff, nsyms, stroff, strsize = symtab
        str_start = base + stroff
        str_end = min(str_start + strsize, len(data))
        strtab = data[str_start:str_end]
        if any(w in strtab for w in wanted_syms):
            nlist_fmt = endian + ("IBBHQ" if is64 else "IBBHI")
            nlist_sz = 16 if is64 else 12
            sym_pos = base + symoff
            sym_limit = min(sym_pos + nsyms * nlist_sz, len(data))
            while sym_pos + nlist_sz <= sym_limit:
                n_strx, n_type, _, _, _ = struct.unpack_from(nlist_fmt, data, sym_pos)
                sym_pos += nlist_sz
                # External defined non-STAB symbol (equivalent to nm -gU)
                if (n_type & 0xE0) == 0 and (n_type & 0x01) != 0 and (n_type & 0x0E) != 0x00:
                    if n_strx < len(strtab):
                        nul = strtab.find(b"\x00", n_strx)
                        name = strtab[n_strx : nul if nul >= 0 else len(strtab)]
                        if name in wanted_syms:
                            found_syms.add(name)
                            if len(found_syms) == len(wanted_syms):
                                break

    if export_range is not None and len(found_syms) < len(wanted_syms):
        exp_off, exp_sz = export_range
        e_start = base + exp_off
        e_end = min(e_start + exp_sz, len(data))
        if e_start < e_end:
            found_syms |= walk_export_trie(data[e_start:e_end], wanted_syms - found_syms)

    return dylibs, found_syms


def inspect_binary(path, wanted_syms):
    with open(path, "rb") as f:
        head = f.read(4)
        if head not in MACHO_MAGICS and head not in FAT_MAGICS:
            return None
        f.seek(0)
        data = f.read()

    dylibs = []
    found_syms = set()
    if head in MACHO_MAGICS:
        d, s = parse_macho_slice(data, 0, len(data), wanted_syms)
        dylibs.extend(d)
        found_syms |= s
    else:
        endian, is64 = FAT_MAGICS[head]
        if len(data) < 8:
            return None
        nfat = struct.unpack_from(endian + "I", data, 4)[0]
        arch_fmt = endian + ("IIQQII" if is64 else "IIIII")
        arch_sz = 32 if is64 else 20
        pos = 8
        for _ in range(min(nfat, 16)):
            if pos + arch_sz > len(data):
                break
            fields = struct.unpack_from(arch_fmt, data, pos)
            pos += arch_sz
            s_off, s_sz = fields[2], fields[3]
            d, s = parse_macho_slice(data, s_off, s_sz, wanted_syms)
            dylibs.extend(d)
            found_syms |= s
    return dylibs, found_syms


def verify_app(app_dir):
    core = os.path.normpath(os.path.join(app_dir, "Frameworks", "MTXrayCore.framework", "MTXrayCore"))
    status = 0

    if os.path.isfile(core):
        res = inspect_binary(core, {REQUIRED_CORE_SYM})
        if res is not None and REQUIRED_CORE_SYM in res[1]:
            print("ok: MTXrayCore.framework is bundled and exports the bridge")
        else:
            print("FAIL: MTXrayCore does not export _mtxc_start")
            status = 1
    else:
        print("note: MTXrayCore.framework is not bundled (build-core.sh was not run); the VPN screen will say so")

    checked = 0
    for root, _, files in os.walk(app_dir):
        for fn in files:
            path = os.path.normpath(os.path.join(root, fn))
            if path == core or os.path.islink(path):
                continue
            res = inspect_binary(path, FORBIDDEN_SYMS)
            if res is None:
                continue
            checked += 1
            dylibs, found_syms = res
            if any("MTXrayCore" in d for d in dylibs):
                print(f"FAIL: {path} links MTXrayCore (the runtime would start at launch)")
                status = 1
            if found_syms:
                syms_str = ", ".join(sorted(s.decode("ascii", "replace") for s in found_syms))
                print(f"FAIL: {path} contains Go runtime or bridge symbols ({syms_str})")
                status = 1

    elapsed = time.monotonic() - t0
    if status == 0:
        print(f"ok: nothing links the core; the Go runtime starts only when the VPN is switched on (checked {checked} Mach-O binaries in {elapsed:.2f}s)")
    return status


if os.path.isdir(input_path):
    rc = verify_app(input_path)
else:
    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(input_path, "r") as zf:
            zf.extractall(tmp)
        payload = os.path.join(tmp, "Payload")
        apps = [
            os.path.join(payload, d)
            for d in sorted(os.listdir(payload))
            if d.endswith(".app") and os.path.isdir(os.path.join(payload, d))
        ]
        if not apps:
            print("FAIL: no .app bundle found inside IPA")
            sys.exit(1)
        rc = verify_app(apps[0])

sys.exit(rc)
PY
