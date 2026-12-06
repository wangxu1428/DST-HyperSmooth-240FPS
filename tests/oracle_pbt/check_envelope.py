#!/usr/bin/env python3
"""Generate or verify Phase 2 immutable oracle envelope SHA-256 manifest."""
import hashlib
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST = os.path.join(ROOT, "refactor_artifacts", "oracle_envelope.sha256")
LOCKED_FILES = [
    "refactor_artifacts/phase1_invariants.md",
    "refactor_artifacts/phase2_approved_diffs.md",
    "refactor_artifacts/hw_probe.py",
    "tests/oracle_pbt/verify_phase1_invariants.py",
    "tests/oracle_pbt/baseline_old_pacer.h",
    "tests/oracle_pbt/baseline_old_pbo_tex_ring.h",
    "tests/oracle_pbt/test_pacer_pbo_oracle.cpp",
]


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def write_manifest() -> int:
    lines = []
    for rel in LOCKED_FILES:
        full = os.path.join(ROOT, rel)
        digest = sha256_file(full)
        lines.append(f"{digest}  {rel}")
    with open(MANIFEST, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print(f"[ENVELOPE_LOCKED] Wrote {len(lines)} SHA-256 entries to {MANIFEST}")
    for line in lines:
        print(" ", line)
    return 0


def verify_manifest() -> int:
    if not os.path.isfile(MANIFEST):
        print(f"[ENVELOPE_FAIL] Missing manifest: {MANIFEST}", file=sys.stderr)
        return 1
    with open(MANIFEST, "r", encoding="utf-8") as f:
        entries = [line.strip().split("  ", 1) for line in f if line.strip()]
    if len(entries) != len(LOCKED_FILES):
        print(f"[ENVELOPE_FAIL] Entry count mismatch: {len(entries)} != {len(LOCKED_FILES)}", file=sys.stderr)
        return 1
    bad = 0
    for expected, rel in entries:
        full = os.path.join(ROOT, rel)
        if not os.path.isfile(full):
            print(f"[ENVELOPE_FAIL] Missing locked file: {rel}", file=sys.stderr)
            bad += 1
            continue
        actual = sha256_file(full)
        if actual != expected:
            print(f"[ENVELOPE_FAIL] TAMPERED {rel}: expected={expected} actual={actual}", file=sys.stderr)
            bad += 1
    if bad:
        return 1
    print(f"[ENVELOPE_OK] All {len(entries)} locked Phase 1-2 files verified byte-exact (0 tampering).")
    return 0


if __name__ == "__main__":
    if "--write" in sys.argv:
        sys.exit(write_manifest())
    sys.exit(verify_manifest())
