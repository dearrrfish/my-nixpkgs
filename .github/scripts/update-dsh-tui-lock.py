"""Regenerate the runtime-only package-lock.json for dsh-tui from an npm tarball."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile


def load_manifest(tarball: Path) -> dict:
    with tarfile.open(tarball, "r:*") as tf:
        member = tf.extractfile("package/package.json")
        if member is None:
            raise ValueError(f"package/package.json not found in {tarball}")
        return json.load(member)


def build_runtime_manifest(manifest: dict) -> dict:
    name = manifest.get("name")
    version = manifest.get("version")
    if not isinstance(name, str) or not name:
        raise ValueError("Missing or invalid package name in manifest")
    if not isinstance(version, str) or not version:
        raise ValueError("Missing or invalid package version in manifest")
    bundled = set(
        manifest.get("bundledDependencies") or manifest.get("bundleDependencies") or []
    )
    dependencies = {
        dep: spec
        for dep, spec in (manifest.get("dependencies") or {}).items()
        if dep not in bundled
    }
    return {
        "name": name,
        "version": version,
        "dependencies": dependencies,
    }


def regenerate_lockfile(tarball: Path, lockfile: Path, npm_bin: Path) -> None:
    manifest = load_manifest(tarball)
    runtime_manifest = build_runtime_manifest(manifest)
    version = runtime_manifest["version"]

    with tempfile.TemporaryDirectory(prefix="dsh-tui-lock-") as directory:
        workdir = Path(directory)
        (workdir / "package.json").write_text(
            json.dumps(runtime_manifest, indent=2) + "\n",
            encoding="utf-8",
        )
        if lockfile.exists():
            shutil.copyfile(lockfile, workdir / "package-lock.json")

        npm_dir = str(npm_bin.resolve().parent)
        existing_path = os.environ.get("PATH", "")
        env = {
            **os.environ,
            "PATH": f"{npm_dir}{os.pathsep}{existing_path}"
            if existing_path
            else npm_dir,
            "npm_config_cache": str(workdir / ".npm-cache"),
        }
        subprocess.run(
            [
                str(npm_bin),
                "install",
                "--package-lock-only",
                "--ignore-scripts",
                "--no-audit",
                "--no-fund",
            ],
            cwd=workdir,
            env=env,
            check=True,
        )

        generated_path = workdir / "package-lock.json"
        generated_text = generated_path.read_text(encoding="utf-8")
        generated_lock = json.loads(generated_text)
        if generated_lock.get("version") != version:
            raise ValueError(
                f"Generated lockfile version {generated_lock.get('version')!r} != {version!r}"
            )
        root_pkg = generated_lock.get("packages", {}).get("", {})
        if root_pkg.get("version") != version:
            raise ValueError(
                f"Generated lockfile root package version {root_pkg.get('version')!r} != {version!r}"
            )

        normalized = generated_text.rstrip("\n") + "\n"
        lockfile.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_name = tempfile.mkstemp(
            prefix=f".{lockfile.name}.",
            dir=lockfile.parent,
        )
        tmp_path = Path(tmp_name)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                handle.write(normalized)
            tmp_path.replace(lockfile)
        except Exception:
            tmp_path.unlink(missing_ok=True)
            raise


def main() -> None:
    if len(sys.argv) != 4:
        raise SystemExit(
            f"Usage: {sys.argv[0]} <tarball_path> <lockfile_path> <npm_bin>"
        )
    tarball, lockfile, npm_bin = (Path(arg) for arg in sys.argv[1:])
    regenerate_lockfile(tarball, lockfile, npm_bin)


if __name__ == "__main__":
    main()
