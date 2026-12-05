"""Runs Craftline's Lua tests in Lua 5.1 (like WoW) via lupa.

Usage: python3 tests/run_tests.py
"""
import os
import sys

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.globals().ROOT = ROOT
    with open(os.path.join(ROOT, "tests", "wowstub.lua"), encoding="utf-8") as f:
        lua.execute(f.read())
    with open(os.path.join(ROOT, "tests", "tests.lua"), encoding="utf-8") as f:
        failures = lua.execute(f.read())
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
