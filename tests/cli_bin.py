"""Use the packaged CLI where possible. Never run a real session locker in tests."""
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / "lib/kamimusubi-cli"
_build = tempfile.TemporaryDirectory()
BINDIR = Path(_build.name)
CLI = Path(os.environ.get("KAMIMUSUBI_TEST_CLI", BINDIR / "kamimusubi"))
if "KAMIMUSUBI_TEST_CLI" not in os.environ:
    subprocess.run(["go", "build", "-mod=readonly", "-o", CLI, "."], cwd=MODULE, check=True)

# Keep the production binary pinned to /usr/bin/qs, even with an altered PATH.
MOCK_CLI = BINDIR / "mock-kamimusubi"
subprocess.run([
    "go", "build", "-mod=readonly", "-o", MOCK_CLI,
    "-ldflags=-X github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/shell.QS=mock-qs", ".",
], cwd=MODULE, check=True)
