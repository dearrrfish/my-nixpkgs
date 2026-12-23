"""Run the package update loop with isolated Git and release API fixtures."""

import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import textwrap
import unittest


GITHUB = Path(__file__).resolve().parents[1] / ".github"
WORKFLOW = GITHUB / "workflows/update.yml"
DIGEST = "sha256:" + "ab" * 32


def release(tag, *assets, prerelease=False, draft=False):
    return {
        "tag_name": tag,
        "prerelease": prerelease,
        "draft": draft,
        "assets": [
            {"name": name, "state": "uploaded", "digest": DIGEST} for name in assets
        ],
    }


def desktop_release(version, prefix, *arches, prerelease=False):
    return release(
        f"v{version}",
        *(f"{prefix}-{version}-{arch}.deb" for arch in arches),
        prerelease=prerelease,
    )


class PackageUpdateTests(unittest.TestCase):
    def run_update(
        self,
        package,
        release=None,
        fail=False,
        dirty=False,
        pins=None,
        build_fail=False,
        lock_version=None,
        target_version="0.21.2",
        src_no_change=False,
        no_src_fail=False,
    ):
        workflow = WORKFLOW.read_text()
        block = workflow.split("        id: packages\n", 1)[1]
        block = block.split("        run: |\n", 1)[1].split("      - name:", 1)[0]
        script = textwrap.dedent(block)
        with tempfile.TemporaryDirectory(prefix="update-packages-test-") as directory:
            root = Path(directory)
            package_file = root / "pkgs/by-name" / package / "package.nix"
            package_file.parent.mkdir(parents=True)
            package_file.write_text("original\n")
            lock_file = package_file.with_name("package-lock.json")
            if lock_version is not None:
                lock_file.write_text(
                    json.dumps(
                        {
                            "name": "@deepseek-harness-tui/dsh-tui",
                            "version": lock_version,
                            "lockfileVersion": 3,
                            "requires": True,
                            "packages": {
                                "": {
                                    "name": "@deepseek-harness-tui/dsh-tui",
                                    "version": lock_version,
                                    "dependencies": {"chalk": "^6.0.0"},
                                },
                                "node_modules/chalk": {"version": "6.0.0"},
                            },
                        },
                        indent=2,
                    )
                    + "\n"
                )
            if pins:
                package_file = package_file.with_name("release.json")
                package_file.write_text(json.dumps({"version": pins, "hashes": {}}))
            scripts = root / ".github/scripts"
            scripts.mkdir(parents=True)
            for script_path in (GITHUB / "scripts").glob("*.py"):
                shutil.copy(script_path, scripts)
            for args in [
                ["init", "--quiet"],
                ["config", "user.email", "test@example.invalid"],
                ["config", "user.name", "Test"],
                ["config", "commit.gpgsign", "false"],
                ["config", "core.hooksPath", "/dev/null"],
                ["add", "."],
                ["commit", "--quiet", "-m", "fixture"],
            ]:
                subprocess.run(
                    ["git", *args], cwd=root, check=True, capture_output=True
                )
            if dirty:
                package_file.write_text("user change\n")
            (root / "release.json").write_text(json.dumps(release))
            mock_tarball = root / f"dsh-tui-{target_version}.tgz"
            if lock_version is not None:
                manifest = json.dumps(
                    {
                        "name": "@deepseek-harness-tui/dsh-tui",
                        "version": target_version,
                        "dependencies": {
                            "chalk": "^6.0.0",
                            "@dsh-std/core": "*",
                        },
                        "bundledDependencies": ["@dsh-std/core"],
                        "devDependencies": {
                            "@deepseek-ai/dsh-agent-loop": "0.3.0-rc.1",
                        },
                        "peerDependencies": {
                            "@deepseek-ai/dsh-agent": "0.3.0-rc.1",
                        },
                        "optionalDependencies": {
                            "@dsh-std/core": "0.1.0",
                        },
                    }
                ).encode("utf-8")
                with tarfile.open(mock_tarball, "w:gz") as tf:
                    info = tarfile.TarInfo("package/package.json")
                    info.size = len(manifest)
                    tf.addfile(info, io.BytesIO(manifest))

            mock_node = root / "mock-nodejs"
            mock_node_bin = mock_node / "bin"
            mock_node_bin.mkdir(parents=True)
            (mock_node_bin / "npm").write_text(
                "#!/usr/bin/env python3\n"
                "import json, pathlib, sys\n"
                "assert sys.argv[1:] == ['install', '--package-lock-only', '--ignore-scripts', '--no-audit', '--no-fund'], sys.argv\n"
                "manifest = json.loads(pathlib.Path('package.json').read_text())\n"
                "assert manifest == {\n"
                "    'name': '@deepseek-harness-tui/dsh-tui',\n"
                f"    'version': {target_version!r},\n"
                "    'dependencies': {'chalk': '^6.0.0'},\n"
                "}, manifest\n"
                "lock = json.loads(pathlib.Path('package-lock.json').read_text())\n"
                "assert 'node_modules/chalk' in lock['packages'], lock\n"
                f"lock['version'] = {target_version!r}\n"
                f"lock['packages']['']['version'] = {target_version!r}\n"
                "pathlib.Path('package-lock.json').write_text(json.dumps(lock, indent=2) + '\\n')\n"
            )
            (mock_node_bin / "npm").chmod(0o755)

            mock = root / "bin"
            mock.mkdir()
            (mock / "nix").write_text(
                "#!/usr/bin/env bash\n"
                'if [[ "$1 $2" == "eval --raw" ]]; then echo "${TEST_EVAL_VERSION:-0.17.1}"; exit 0; fi\n'
                'if [[ "$1" == eval ]]; then printf \'["%s"]\' "$TEST_PACKAGE"; exit 0; fi\n'
                'printf "%s\\n" "$*" >> "$PWD/calls"\n'
                'if [[ "$1" == build ]]; then\n'
                '  if [[ "$*" == *"nixpkgs#nodejs_24"* ]]; then echo "$TEST_MOCK_NODEJS"; exit 0; fi\n'
                '  if [[ "$*" == *".src" ]]; then echo "$TEST_MOCK_TARBALL"; exit 0; fi\n'
                '  exit "$TEST_BUILD_FAIL"\n'
                "fi\n"
                'if [[ "$*" == *"--src-only"* ]]; then\n'
                '  if [[ "$TEST_SRC_NO_CHANGE" == "1" ]]; then exit "$TEST_FAIL"; fi\n'
                '  printf "updated src\\n" > "pkgs/by-name/$TEST_PACKAGE/package.nix"\n'
                '  exit "$TEST_FAIL"\n'
                "fi\n"
                'if [[ "$*" == *"--no-src"* ]]; then\n'
                '  printf "updated src and npmDepsHash\\n" > "pkgs/by-name/$TEST_PACKAGE/package.nix"\n'
                '  exit "$TEST_NO_SRC_FAIL"\n'
                "fi\n"
                'printf "partial update\\n" > "pkgs/by-name/$TEST_PACKAGE/package.nix"\n'
                'exit "$TEST_FAIL"\n'
            )
            (mock / "gh").write_text('#!/usr/bin/env bash\ncat "$PWD/release.json"\n')
            for executable in mock.iterdir():
                executable.chmod(0o755)
            output = root / "output"
            result = subprocess.run(
                ["bash", "--noprofile", "--norc", "-c", script],
                cwd=root,
                env={
                    **os.environ,
                    "PATH": f"{mock}:{os.environ['PATH']}",
                    "GITHUB_OUTPUT": str(output),
                    "TEST_PACKAGE": package,
                    "TEST_FAIL": str(int(fail)),
                    "TEST_BUILD_FAIL": str(int(build_fail)),
                    "TEST_EVAL_VERSION": target_version,
                    "TEST_MOCK_TARBALL": str(mock_tarball),
                    "TEST_MOCK_NODEJS": str(mock_node),
                    "TEST_SRC_NO_CHANGE": str(int(src_no_change)),
                    "TEST_NO_SRC_FAIL": str(int(no_src_fail)),
                },
                text=True,
                capture_output=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.last_lock_content = (
                lock_file.read_text() if lock_file.exists() else None
            )
            self.last_git_status = subprocess.run(
                ["git", "status", "--porcelain", "--", f"pkgs/by-name/{package}"],
                cwd=root,
                check=True,
                text=True,
                capture_output=True,
            ).stdout
            self.last_commit_message = subprocess.run(
                ["git", "log", "-1", "--format=%s"],
                cwd=root,
                check=True,
                text=True,
                capture_output=True,
            ).stdout.strip()
            self.last_commit_files = subprocess.run(
                ["git", "diff-tree", "--no-commit-id", "--name-only", "-r", "HEAD"],
                cwd=root,
                check=True,
                text=True,
                capture_output=True,
            ).stdout.splitlines()
            return (
                package_file.read_text(),
                output.read_text(),
                (root / "calls").read_text() if (root / "calls").exists() else "",
            )

    def test_failed_update_restores_package_and_reports_failure(self):
        content, output, _ = self.run_update("fr/freecontrol2", fail=True)
        self.assertEqual(content, "original\n")
        self.assertEqual(output, "failed=1\n")

    def test_dirty_package_is_preserved(self):
        content, output, calls = self.run_update("fr/freecontrol2", dirty=True)
        self.assertEqual(content, "user change\n")
        self.assertEqual(output, "failed=1\n")
        self.assertEqual(calls, "")

    def test_updates_use_locked_toolchain(self):
        _, output, calls = self.run_update("fr/freecontrol2")
        self.assertEqual(output, "failed=0\n")
        self.assertIn("run --inputs-from . nixpkgs#nix-update -- --flake", calls)
        self.assertIn("fr/freecontrol2 --commit", calls)

    def test_desktop_channels_update_both_architectures(self):
        releases = [
            [
                desktop_release("2.0.25-next", "DSH-NEXT", "amd64"),
                desktop_release("2.0.24-next", "DSH-NEXT", "amd64", "arm64"),
                desktop_release(
                    "2.0.24-beta.1",
                    "DSH-Desktop-Beta",
                    "amd64",
                    "arm64",
                    prerelease=True,
                ),
            ],
            [desktop_release("2.0.18", "DSH-Desktop", "amd64", "arm64")],
        ]
        for suffix, current, expected in [
            ("", "2.0.18", "2.0.18"),
            ("-next", "2.0.23-next", "2.0.24-next"),
            ("-beta", "2.0.23-beta.1", "2.0.24-beta.1"),
        ]:
            with self.subTest(suffix=suffix):
                content, output, calls = self.run_update(
                    "ds/dsh-desktop" + suffix, release=releases, pins=current
                )
                self.assertEqual(output, "failed=0\n")
                if current == expected:
                    self.assertEqual(calls, "")
                else:
                    self.assertIn(".tests.runtime-smoke", calls)
                pins = json.loads(content)
                self.assertEqual(pins["version"], expected)
                self.assertEqual(
                    set(pins["hashes"]),
                    {"amd64", "arm64"} if current != expected else set(),
                )

    def test_desktop_smoke_failure_restores_both_pins(self):
        content, output, calls = self.run_update(
            "ds/dsh-desktop-next",
            release=[[desktop_release("2.0.24-next", "DSH-NEXT", "amd64", "arm64")]],
            pins="2.0.23-next",
            build_fail=True,
        )
        self.assertEqual(json.loads(content), {"version": "2.0.23-next", "hashes": {}})
        self.assertEqual(output, "failed=1\n")
        self.assertIn(".tests.runtime-smoke", calls)

    def test_incomplete_release_is_deferred(self):
        content, output, calls = self.run_update(
            "cl/cli-proxy-api", release={"tag_name": "v8.0.47", "assets": []}
        )
        self.assertEqual(content, "original\n")
        self.assertEqual(output, "failed=0\n")
        self.assertEqual(calls, "")

    def test_complete_release_pins_selected_version(self):
        _, output, calls = self.run_update(
            "cl/cli-proxy-api",
            release={
                "tag_name": "v8.0.47",
                "assets": [
                    {
                        "name": "CLIProxyAPI_8.0.47_linux_amd64.tar.gz",
                        "state": "uploaded",
                    }
                ],
            },
        )
        self.assertEqual(output, "failed=0\n")
        self.assertIn("--version=8.0.47", calls)

    def test_dsh_go_packages_skip_automated_updates(self):
        for package in ("ds/dsh-go", "ds/dsh-go-relay", "ds/dsh-go-agent-host"):
            with self.subTest(package=package):
                content, output, calls = self.run_update(package)
                self.assertEqual(content, "original\n")
                self.assertEqual(output, "failed=0\n")
                self.assertEqual(calls, "")
                self.assertEqual(self.last_commit_message, "fixture")

    def test_dsh_go_prerelease_skips_automated_updates(self):
        # Generic nix-update would follow releases.atom to the stable tag or to
        # an Android-only prerelease; the preview pin is bumped manually after
        # checking that a Linux x64 tarball asset exists.
        content, output, calls = self.run_update(
            "ds/dsh-go-prerelease",
            release=[
                release(
                    "v2.3.0-run.1",
                    "dsh-run-2.3.0-run.1-arm64.apk",
                    prerelease=True,
                ),
                release("v2.3.0", "dsh-go-linux-x64-2.3.0.tar.gz"),
            ],
        )
        self.assertEqual(content, "original\n")
        self.assertEqual(output, "failed=0\n")
        self.assertEqual(calls, "")
        self.assertEqual(self.last_commit_message, "fixture")

    def test_dsh_go_stable_candidate_skips_automated_updates(self):
        # The opt-in 2.3.0 desktop candidate is pinned manually while the
        # version-locked trio stays at 2.2.0. Generic nix-update would follow
        # releases.atom to the Android-only v2.3.1 tag or bump it alone.
        content, output, calls = self.run_update(
            "ds/dsh-go-2.3.0",
            release=[
                release("v2.3.1", "dsh-go-2.3.1-arm64.apk"),
                release(
                    "v2.3.0",
                    "dsh-go-linux-x64-2.3.0.tar.gz",
                    "dsh-go-2.3.0-arm64.apk",
                ),
            ],
        )
        self.assertEqual(content, "original\n")
        self.assertEqual(output, "failed=0\n")
        self.assertEqual(calls, "")
        self.assertEqual(self.last_commit_message, "fixture")

    def test_dsh_tui_updates_runtime_lockfile_and_commits(self):
        content, output, calls = self.run_update(
            "ds/dsh-tui", lock_version="0.21.1", target_version="0.21.2"
        )
        self.assertEqual(content, "updated src and npmDepsHash\n")
        self.assertEqual(output, "failed=0\n")
        self.assertIn("--flake ds/dsh-tui --src-only", calls)
        self.assertIn("--flake ds/dsh-tui --no-src --version=skip", calls)
        self.assertIn('.#packages.x86_64-linux."ds/dsh-tui"', calls)
        lock = json.loads(self.last_lock_content)
        self.assertEqual(lock["version"], "0.21.2")
        self.assertEqual(lock["packages"][""]["version"], "0.21.2")
        self.assertEqual(self.last_git_status, "")
        self.assertEqual(
            self.last_commit_message, "fix(pkgs): update dsh-tui to 0.21.2"
        )
        self.assertEqual(
            sorted(self.last_commit_files),
            [
                "pkgs/by-name/ds/dsh-tui/package-lock.json",
                "pkgs/by-name/ds/dsh-tui/package.nix",
            ],
        )

    def test_dsh_tui_unchanged_skips_lockfile_and_build(self):
        content, output, calls = self.run_update(
            "ds/dsh-tui",
            lock_version="0.21.1",
            target_version="0.21.1",
            src_no_change=True,
        )
        self.assertEqual(content, "original\n")
        self.assertEqual(output, "failed=0\n")
        self.assertIn("--flake ds/dsh-tui --src-only", calls)
        self.assertNotIn("--no-src", calls)
        self.assertNotIn("build --no-link", calls)
        self.assertEqual(json.loads(self.last_lock_content)["version"], "0.21.1")
        self.assertEqual(self.last_commit_message, "fixture")

    def test_dsh_tui_build_failure_restores_package_and_lockfile(self):
        content, output, calls = self.run_update(
            "ds/dsh-tui",
            lock_version="0.21.1",
            target_version="0.21.2",
            build_fail=True,
        )
        self.assertEqual(content, "original\n")
        self.assertEqual(output, "failed=1\n")
        self.assertIn("--no-src --version=skip", calls)
        self.assertIn('.#packages.x86_64-linux."ds/dsh-tui"', calls)
        self.assertEqual(json.loads(self.last_lock_content)["version"], "0.21.1")
        self.assertEqual(self.last_git_status, "")
        self.assertEqual(self.last_commit_message, "fixture")


if __name__ == "__main__":
    unittest.main()
