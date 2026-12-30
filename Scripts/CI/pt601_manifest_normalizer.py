#!/usr/bin/env python3
"""Normalize only checkout-local fields in a SwiftPM dump-package manifest.

SwiftPM records the absolute checkout path in ``packageKind.root``.  That is
provenance, not package semantics, so it must not make an otherwise identical
manifest fail when the repository is checked out somewhere else.  All other
fields, including array order, remain part of the semantic comparison.
"""

from __future__ import annotations

import hashlib
import json
from typing import Any


CHECKOUT_ROOT = "<checkout-root>"
CHECKOUT_PATH_FIELDS = {("packageKind", "root")}


def normalize(value: Any, path: tuple[str | int, ...] = ()) -> Any:
    """Return a JSON-compatible semantic copy without reordering arrays."""

    if isinstance(value, dict):
        return {
            key: normalize(child, path + (key,))
            for key, child in value.items()
        }
    if isinstance(value, list):
        if path in CHECKOUT_PATH_FIELDS:
            return [CHECKOUT_ROOT for _ in value]
        return [normalize(child, path + (index,)) for index, child in enumerate(value)]
    if isinstance(value, tuple):
        return normalize(list(value), path)
    return value


def semantic_hash(value: Any) -> str:
    payload = json.dumps(
        normalize(value),
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


def semantic_differences(left: Any, right: Any, path: str = "$", limit: int = 20) -> list[str]:
    """Describe semantic differences with JSON-like paths for gate output."""

    left = normalize(left)
    right = normalize(right)
    differences: list[str] = []

    def walk(lhs: Any, rhs: Any, current: str) -> None:
        if len(differences) >= limit:
            return
        if isinstance(lhs, dict) and isinstance(rhs, dict):
            for key in sorted(set(lhs) | set(rhs)):
                child = f"{current}.{key}"
                if key not in lhs:
                    differences.append(f"{child}: missing from live manifest")
                elif key not in rhs:
                    differences.append(f"{child}: extra in live manifest")
                else:
                    walk(lhs[key], rhs[key], child)
            return
        if isinstance(lhs, list) and isinstance(rhs, list):
            if len(lhs) != len(rhs):
                differences.append(f"{current}: array length live={len(lhs)} snapshot={len(rhs)}")
            for index in range(min(len(lhs), len(rhs))):
                walk(lhs[index], rhs[index], f"{current}[{index}]")
            return
        if lhs != rhs:
            differences.append(f"{current}: live={lhs!r} snapshot={rhs!r}")

    walk(left, right, path)
    return differences
