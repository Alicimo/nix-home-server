#!/usr/bin/env python3
"""Build a portable, passphrase-encrypted recovery kit; never stage plaintext."""

import argparse
import datetime
import getpass
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tarfile
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
SECRETS = Path("/etc/nixos/secrets")


def b2_credentials(path):
    # Parse assignments as data, never source a shell file or evaluate expansions.
    values = {}
    for line in path.read_text().splitlines():
        tokens = shlex.split(line, comments=True)
        if not tokens:
            continue
        if tokens[0] == "export":
            tokens = tokens[1:]
        if len(tokens) != 1 or "=" not in tokens[0]:
            raise ValueError("B2 file must contain one literal NAME=value assignment per line")
        name, value = tokens[0].split("=", 1)
        if name not in {"B2_ACCOUNT_ID", "B2_ACCOUNT_KEY"} or name in values or not value:
            raise ValueError("B2 file must contain exactly B2_ACCOUNT_ID and B2_ACCOUNT_KEY")
        if any(c in value for c in "$`\r\n\x00"):
            raise ValueError("B2 values must be literal, without shell expansions")
        values[name] = value
    if set(values) != {"B2_ACCOUNT_ID", "B2_ACCOUNT_KEY"}:
        raise ValueError("B2 file must contain exactly B2_ACCOUNT_ID and B2_ACCOUNT_KEY")
    return values


def passphrase():
    value = getpass.getpass("Kit encryption passphrase: ")
    if value != getpass.getpass("Confirm kit passphrase: "):
        raise ValueError("Passphrases do not match")
    if not 16 <= len(value.encode()) <= 1024 or any(c in value for c in "\r\n\x00"):
        raise ValueError("Use a strong passphrase of 16–1024 bytes, without newlines")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    parser.add_argument("output", nargs="?", type=Path,
                        default=Path("/var/tmp") / f"tiefenbacher-recovery-{stamp}",
                        help="New output directory (default: dated directory in /var/tmp)")
    args = parser.parse_args()
    os.umask(0o077)
    destination = args.output.resolve()
    if destination.is_relative_to(ROOT) or destination.exists():
        parser.error("Output must be a NEW directory outside this checkout")
    if not shutil.which("gpg"):
        parser.error("gpg is required (Ubuntu: sudo apt install gnupg)")
    credentials = b2_credentials(SECRETS / "restic-b2-recovery.env")
    password = (SECRETS / "restic-password").read_bytes()
    if not password.strip():
        raise ValueError("Restic password file is empty")
    secret = passphrase()
    source = (ROOT / "services/restic.nix").read_text()
    match = re.search(r'bucket\s*=\s*"([A-Za-z0-9-]+)"\s*;', source)
    if not match:
        raise ValueError("Cannot determine B2 bucket from services/restic.nix")
    repositories = {name: f"b2:{match[1]}:{name}" for name in ("core", "documents", "photos")}
    tracked = subprocess.check_output(["git", "-C", str(ROOT), "ls-files", "-z"]).split(b"\0")
    configuration = []
    for entry in tracked:
        if not entry:
            continue
        relative = Path(os.fsdecode(entry))
        # An allowlist avoids copying secrets/, history, build results or arbitrary files.
        if relative.parts[0] in {"secrets", ".git", ".agents", ".codex"}:
            continue
        if relative.suffix not in {".nix", ".toml", ".patch"} and relative.as_posix() != "flake.lock":
            continue
        path = ROOT / relative
        if path.is_symlink() or not path.resolve().is_relative_to(ROOT) or not path.is_file():
            raise ValueError(f"Configuration source is missing or unsafe: {relative}")
        configuration.append((relative, path))
    revision = subprocess.check_output(["git", "-C", str(ROOT), "rev-parse", "HEAD"], text=True).strip()
    dirty = bool(subprocess.check_output(["git", "-C", str(ROOT), "status", "--porcelain"]))
    info = {
        "created_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "source_revision": revision,
        "worktree_dirty": dirty,
        "configuration": "Current contents of tracked Nix/TOML/patch files and flake.lock; no Git history",
        "repositories": repositories,
        "b2_key_permissions": "Uses restic-b2-recovery.env; permissions need live verification",
        "gpg_version": subprocess.check_output(["gpg", "--version"], text=True).splitlines()[0],
    }
    # Publish a directory only after GPG has successfully closed the encrypted stream.
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".recovery-build-", dir=destination.parent) as temp:
        staging = Path(temp)
        home = staging / "gpg-home"
        home.mkdir(mode=0o700)
        bundle = staging / "recovery-kit.tar.gpg"
        read_fd, write_fd = os.pipe()
        try:
            os.write(write_fd, (secret + "\n").encode())
            os.close(write_fd)
            command = ["gpg", "--no-options", "--homedir", str(home), "--batch", "--yes",
                       "--pinentry-mode", "loopback", "--passphrase-fd", str(read_fd),
                       "--no-symkey-cache", "--symmetric", "--cipher-algo", "AES256",
                       "--s2k-mode", "3", "--s2k-count", "65011712", "--output", str(bundle)]
            with subprocess.Popen(command, stdin=subprocess.PIPE, pass_fds=(read_fd,)) as process:
                try:
                    with tarfile.open(fileobj=process.stdin, mode="w|") as archive:
                        def add(name, data, mode=0o600):
                            member = tarfile.TarInfo("recovery-kit-private/" + name)
                            member.size = len(data)
                            member.mode = mode
                            archive.addfile(member, io.BytesIO(data))

                        add("credentials/restic-password", password)
                        add("credentials/b2.json", json.dumps(credentials).encode())
                        add("KIT-INFO.json", json.dumps(info, indent=2).encode())
                        add("RUNBOOK.html", (HERE / "RUNBOOK.html").read_bytes())
                        add("BACKUP-DETAILS.txt", (ROOT / "docs/backups.md").read_bytes())
                        add("recover.py", (HERE / "recover.py").read_bytes(), 0o700)
                        for relative, path in configuration:
                            add("configuration/" + relative.as_posix(), path.read_bytes())
                    process.stdin.close()
                except BaseException:
                    process.stdin.close()
                    process.terminate()
                    process.wait()
                    raise
                if process.wait() != 0:
                    raise RuntimeError("GPG encryption failed; no kit published")
        finally:
            os.close(read_fd)
        shutil.rmtree(home)
        shutil.copyfile(HERE / "START-HERE.txt", staging / "START-HERE.txt")
        digest = hashlib.sha256(bundle.read_bytes()).hexdigest()
        (staging / "SHA256SUMS").write_text(f"{digest}  {bundle.name}\n")
        staging.rename(destination)
    print(f"Encrypted kit: {destination}")
    print("Not recovery-verified yet. Follow START-HERE.txt and test the kit before distributing copies.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(f"Kit build failed: {error}")
