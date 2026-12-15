#!/usr/bin/env python3
"""Removes ALL temporary probe blocks (add_probes.py and add_bisect_probes.py). Usage: python3 remove_probes.py <test file>"""
import re, sys
p = sys.argv[1]
s = open(p).read()
new, n = re.subn(r"    // ==== TEMPORARY (?:BISECT )?PROBES.*?// ==== END TEMPORARY (?:BISECT )?PROBES ====\n\n", "", s, flags=re.S)
assert n >= 1, "no probe block found"
open(p, "w").write(new)
print(f"removed {n} probe block(s)")
