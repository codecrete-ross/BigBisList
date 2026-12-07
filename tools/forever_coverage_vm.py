"""Build the test-only source instrumentation on the pinned Lua 5.1.5 VM."""

from __future__ import annotations

import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import tarfile
import urllib.request

from tools.project import ROOT

LUA_URL = "https://www.lua.org/ftp/lua-5.1.5.tar.gz"
LUA_SHA256 = "2640fc56a795f29d28ef15e13c34a47e223960b0240e8cb0a82d9b0738695333"
INSTRUMENTATION = ("forever_coverage_vm.c", "forever_coverage_vm.h")


def digest(path: Path) -> str:
    checksum = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            checksum.update(block)
    return checksum.hexdigest()


def replace(path, before, after):
    text = path.read_bytes()
    before = before.encode("ascii")
    if text.count(before) != 1:
        raise ValueError(f"Expected one instrumentation site in {path.name}: {before!r}")
    path.write_bytes(text.replace(before, after.encode("ascii")))


def patch(source):
    def edit(name, before, after):
        replace(source / name, before, after)

    for name in ("lapi.c", "lcode.c", "lparser.c", "lvm.c"):
        edit(name, '#include "lua.h"', '#include "lua.h"\n#include "forever_coverage_vm.h"')

    edit("lobject.h", "  TString  *source;", "  TString  *source;\n  struct Function *bbl_coverage;")
    edit("lfunc.c", "  f->sizecode = 0;", "  f->sizecode = 0;\n  f->bbl_coverage = NULL;")
    edit("lopcodes.h", "OP_VARARG/*", "OP_VARARG,/*")
    edit("lopcodes.h", "} OpCode;", "OP_BBLSTATEMENT,\nOP_BBLCONSTANT\n} OpCode;")
    edit("lopcodes.h", "cast(int, OP_VARARG) + 1", "cast(int, OP_BBLCONSTANT) + 1")
    edit("lopcodes.c", '  "VARARG",\n', '  "VARARG",\n  "BBLSTATEMENT",\n  "BBLCONSTANT",\n')
    edit("lopcodes.c", "/* OP_VARARG */\n};",
         "/* OP_VARARG */\n ,opmode(0, 0, OpArgN, OpArgN, iABC)\n ,opmode(0, 0, OpArgU, OpArgN, iABC)\n};")
    edit("lparser.c", "    islast = statement(ls);", """    if (bbl_cover_source(getstr(ls->source))) {
      luaK_codeABC(ls->fs, OP_BBLSTATEMENT, 0, 0, 0);
      luaK_fixline(ls->fs, ls->linenumber);
    }
    islast = statement(ls);""")
    for kinds, truth in (("VK: case VKNUM: case VTRUE", 1), ("VNIL: case VFALSE", 0)):
        edit("lcode.c", f"case {kinds}: {{\n      pc = NO_JUMP;",
             f"""case {kinds}: {{
      if (bbl_cover_source(getstr(fs->ls->source)))
        luaK_codeABC(fs, OP_BBLCONSTANT, 0, {truth}, 0);
      pc = NO_JUMP;""")
    edit("lapi.c", '  lua_lock(L);\n  if (!chunkname) chunkname = "?";',
         '  char coverage_name[4096];\n  lua_lock(L);\n  if (!chunkname) chunkname = "?";\n'
         '  chunkname = bbl_cover_chunkname(L, chunkname, coverage_name, sizeof coverage_name);')
    edit("lapi.c", "  status = luaD_protectedparser(L, &z, chunkname);",
         "  status = luaD_protectedparser(L, &z, chunkname);\n"
         "  if (status == 0) bbl_cover_compiled(clvalue(L->top - 1)->l.p);")
    edit("lvm.c", "      case OP_MOVE: {", """      case OP_BBLSTATEMENT: {
        bbl_cover_statement(cl->p, pc - 1);
        continue;
      }
      case OP_BBLCONSTANT: {
        bbl_cover_branch(cl->p, pc - 1, GETARG_B(i));
        continue;
      }
      case OP_MOVE: {""")
    for condition in (
        "equalobj(L, rb, rc) == GETARG_A(i)",
        "luaV_lessthan(L, RKB(i), RKC(i)) == GETARG_A(i)",
        "lessequal(L, RKB(i), RKC(i)) == GETARG_A(i)",
        "l_isfalse(ra) != GETARG_C(i)",
        "l_isfalse(rb) != GETARG_C(i)",
        "luai_numlt(0, step) ? luai_numle(idx, limit)\n                                : luai_numle(limit, idx)",
        "!ttisnil(cb)",
    ):
        edit("lvm.c", f"if ({condition})", f"if (bbl_cover_branch(cl->p, pc - 1, {condition}))")


def build(out: Path, archive: Path | None = None) -> Path:
    out.mkdir(parents=True, exist_ok=True)
    source_receipt = out / "build.sha256"
    binary = out / ("lua-cover.exe" if os.name == "nt" else "lua-cover")
    inputs = [Path(__file__), *(ROOT / "tests" / path for path in INSTRUMENTATION)]
    build_id = hashlib.sha256(LUA_SHA256.encode("ascii"))
    for path in inputs:
        build_id.update(path.read_bytes())
    expected = build_id.hexdigest()
    if binary.is_file() and source_receipt.is_file():
        if source_receipt.read_text().splitlines() == [expected, digest(binary)]:
            return binary

    if archive is None:
        archive = out / "lua-5.1.5.tar.gz"
        if not archive.exists():
            with urllib.request.urlopen(LUA_URL, timeout=45) as response:
                data = response.read(2_000_000)
            if hashlib.sha256(data).hexdigest() != LUA_SHA256:
                raise ValueError("Downloaded Lua source differs from Lua 5.1.5 pin")
            archive.write_bytes(data)
    if digest(archive) != LUA_SHA256:
        raise ValueError("The Lua source archive differs from Lua 5.1.5 pin")
    with tempfile.TemporaryDirectory(prefix="lua-cover-build-", dir=out) as scratch:
        build_path = Path(scratch)
        source = build_path / "src"
        source.mkdir()
        with tarfile.open(archive, "r:gz") as package:
            for member in package.getmembers():
                prefix = "lua-5.1.5/src/"
                if member.isfile() and member.name.startswith(prefix):
                    name = member.name.removeprefix(prefix)
                    if "/" in name or Path(name).suffix not in {".c", ".h"}:
                        continue
                    with package.extractfile(member) as stream, (source / name).open("wb") as target:
                        shutil.copyfileobj(stream, target)
        for file in INSTRUMENTATION:
            shutil.copyfile(ROOT / "tests" / file, source / file)
        patch(source)
        sources = [str(path) for path in sorted(source.glob("*.c")) if path.name not in {"luac.c", "print.c"}]
        if os.name == "nt":
            command = ["cl.exe", "/nologo", "/O2", "/W3", "/D_CRT_SECURE_NO_WARNINGS", *sources, "/Fe:" + str(binary)]
        else:
            flags = [] if sys.platform == "darwin" else ["-ldl"]
            command = [os.environ.get("CC", "cc"), "-O2", "-std=gnu99", "-DLUA_USE_POSIX", "-DLUA_USE_DLOPEN",
                       *sources, "-o", str(binary), "-lm", *flags]
        subprocess.run(command, cwd=build_path, check=True)
    source_receipt.write_text(expected + "\n" + digest(binary) + "\n")
    return binary
