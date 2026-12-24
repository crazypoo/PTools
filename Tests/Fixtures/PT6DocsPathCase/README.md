# PT6 documentation path-case fixture

This fixture models the case-only `Docs/` → `docs/` rename that can be hidden
by a case-insensitive macOS checkout. `validate_pt6_docs_path_case.py` verifies
that the collision detector still catches the synthetic pair without placing a
second real documentation tree in the repository.
