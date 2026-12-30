from __future__ import annotations

import ipaddress
import os
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / ".xgc2" / "scripts" / "check_client_privacy.sh"
PROBE_HOST = str(ipaddress.ip_address(bytes((192, 168, 0, 1))))


def test_privacy_gate_fails_closed_when_scanner_errors(tmp_path: Path) -> None:
    fake_bin = tmp_path / "bin"
    fake_bin.mkdir()
    fake_rg = fake_bin / "rg"
    fake_rg.write_text("#!/bin/sh\nexit 2\n", encoding="utf-8")
    fake_rg.chmod(0o755)
    environment = os.environ.copy()
    environment["PATH"] = f"{fake_bin}:{environment['PATH']}"

    result = subprocess.run(
        [str(SCRIPT), "source"],
        cwd=ROOT,
        env=environment,
        check=False,
        capture_output=True,
        text=True,
    )

    assert result.returncode == 2
    assert "Privacy scan failed" in result.stderr
    assert PROBE_HOST not in result.stdout + result.stderr


def test_privacy_gate_scans_deb_control_metadata(tmp_path: Path) -> None:
    package_root = tmp_path / "package"
    control_root = package_root / "DEBIAN"
    control_root.mkdir(parents=True)
    control_root.chmod(0o755)
    probe_url = f"http://{PROBE_HOST}:8080"
    (control_root / "control").write_text(
        "\n".join(
            [
                "Package: privacy-probe",
                "Version: 1.0-1",
                "Architecture: all",
                "Maintainer: Test <test@example.invalid>",
                f"Description: {probe_url} must never enter control metadata",
                "",
            ]
        ),
        encoding="utf-8",
    )
    deb = tmp_path / "privacy-probe.deb"
    subprocess.run(["dpkg-deb", "--build", str(package_root), str(deb)], check=True, capture_output=True)

    result = subprocess.run(
        [str(SCRIPT), "deb", str(deb)],
        cwd=ROOT,
        check=False,
        capture_output=True,
        text=True,
    )

    assert result.returncode != 0
    assert "Private or deployment-specific endpoint data" in result.stderr
    assert PROBE_HOST not in result.stdout + result.stderr


def test_privacy_gate_source_mode_accepts_tracked_tree() -> None:
    result = subprocess.run(
        [str(SCRIPT), "source"],
        cwd=ROOT,
        check=False,
        capture_output=True,
        text=True,
    )

    assert result.returncode == 0, result.stderr
    assert PROBE_HOST not in result.stdout + result.stderr


def test_privacy_checker_does_not_exempt_itself() -> None:
    text = SCRIPT.read_text(encoding="utf-8")
    assert "ls-files" in text
    assert 'check_client_privacy.sh"' not in text


def test_package_source_gate_preserves_global_git_configuration(tmp_path: Path) -> None:
    global_config = tmp_path / "gitconfig"
    before = b'[user]\n\tname = isolated owner\n[safe]\n\tdirectory = /existing-grant\n'
    global_config.write_bytes(before)
    environment = os.environ.copy()
    environment["GIT_CONFIG_GLOBAL"] = str(global_config)
    result = subprocess.run(
        [str(ROOT / ".xgc2/scripts/check_client_package.sh")], cwd=ROOT, env=environment,
        check=False, capture_output=True, text=True, timeout=10,
    )
    assert result.returncode == 0, result.stderr
    assert global_config.read_bytes() == before


def test_privacy_gate_scans_hidden_files_in_git_free_exports(tmp_path: Path) -> None:
    exported = tmp_path / ".xgc2/scripts/check_client_privacy.sh"
    exported.parent.mkdir(parents=True)
    exported.write_bytes(SCRIPT.read_bytes())
    (tmp_path / ".xgc2/product.yml").write_text("id: sample\n")
    desktop = tmp_path / "src/xgc_stt/desktop_support.py"
    desktop.parent.mkdir(parents=True)
    client = ROOT / "client" if (ROOT / "client/src").is_dir() else ROOT
    desktop.write_bytes((client / "src/xgc_stt/desktop_support.py").read_bytes())
    command = ["bash", str(exported), "exported-source"]

    subprocess.run(command, check=True, cwd=tmp_path, capture_output=True)
    hidden = tmp_path / ".unexpected"
    hidden.write_text(f"http://{PROBE_HOST}/private")
    result = subprocess.run(command, text=True, cwd=tmp_path, capture_output=True)
    assert result.returncode != 0
    assert PROBE_HOST not in result.stdout + result.stderr
    hidden.unlink()
    hidden.symlink_to(desktop)
    assert subprocess.run(command, cwd=tmp_path, capture_output=True).returncode != 0
