"""Contracts for the CI and nightly workflows."""

from pathlib import Path

import yaml

WORKFLOWS = Path(__file__).resolve().parents[2] / ".github" / "workflows"


def test_ci_checkouts_do_not_persist_credentials() -> None:
    workflow = yaml.safe_load((WORKFLOWS / "ci.yml").read_text(encoding="utf-8"))
    checkouts = [
        step
        for job in workflow["jobs"].values()
        for step in job["steps"]
        if step.get("uses", "").startswith("actions/checkout@")
    ]
    assert checkouts
    assert all(step["with"]["persist-credentials"] is False for step in checkouts)


def test_nightly_diagnostics_are_credential_free_and_not_a_release_gate() -> None:
    raw = (WORKFLOWS / "nightly-diagnostics.yml").read_text(encoding="utf-8")
    workflow = yaml.safe_load(raw)
    triggers = workflow.get(True, workflow.get("on"))
    assert set(triggers) == {"schedule", "workflow_dispatch"}
    assert workflow["permissions"] == {"contents": "read"}
    assert workflow["env"]["GODOT_AI_DISABLE_TELEMETRY"] == "true"
    assert set(workflow["jobs"]) == {"editor-scenarios", "storm-baseline"}
    matrix = workflow["jobs"]["editor-scenarios"]["strategy"]["matrix"]["include"]
    assert {row["os"] for row in matrix} == {"ubuntu-latest", "macos-latest", "windows-latest"}
    # Diagnostics only: no signing/publishing environment, secret, or
    # release tooling, and nothing that release promotion reads.
    for forbidden in (
        "secrets.",
        "environment:",
        "release upload",
    ):
        assert forbidden not in raw
    assert "chickensoft-games/setup-godot@669df51f7f4c210f0b1d58fde5dd0a1b0f031c63" in raw
    assert "--measure-baseline" in raw
    assert "script.qualification_resources" in raw
    for name, job in workflow["jobs"].items():
        if name == "editor-scenarios":
            assert job["runs-on"] == "${{ matrix.os }}"
        else:
            assert job["runs-on"] == "ubuntu-latest"
        for step in job["steps"]:
            if step.get("uses", "").startswith("actions/checkout@"):
                assert step["with"]["persist-credentials"] is False
            if step.get("uses", "").startswith("actions/upload-artifact@"):
                assert step["with"]["retention-days"] == 14
        assert any(
            step.get("uses", "").startswith("actions/upload-artifact@") for step in job["steps"]
        )


def test_legacy_auto_bump_tag_push_workflow_is_retired() -> None:
    assert not (WORKFLOWS / "bump-and-release.yml").exists()
