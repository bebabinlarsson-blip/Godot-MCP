"""docs/TOOLS.md and the README count match the tools the server publishes."""

from __future__ import annotations

import runpy
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_tools_doc_and_readme_count_are_current():
    count, doc = runpy.run_path(str(ROOT / "script" / "generate-tools-doc.py"))["render"]()
    hint = "run: python script/generate-tools-doc.py"
    assert (ROOT / "docs" / "TOOLS.md").read_text(encoding="utf-8") == doc, hint
    assert count in (ROOT / "README.md").read_text(encoding="utf-8"), hint
