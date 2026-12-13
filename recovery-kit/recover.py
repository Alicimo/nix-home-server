#!/usr/bin/env python3
"""List or restore all three repositories using an extracted recovery kit."""

import argparse
import datetime
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

GROUPS = ("core", "documents", "photos")


def parse_arguments(kit):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", nargs="?", default="snapshots", choices=["snapshots", "ls", "restore"])
    parser.add_argument("destination", nargs="?", type=Path, help="NEW directory for restored files")
    parser.add_argument("--only", choices=GROUPS, help="Limit the operation to one repository")
    parser.add_argument("--snapshot", default="latest", help="Snapshot ID with --only (default: latest in each repository)")
    parser.add_argument("--dry-run", action="store_true", help="Preview a restore without creating directories or writing files")
    args = parser.parse_args()
    if (args.command == "restore") != (args.destination is not None):
        parser.error("Only restore requires a destination")
    if args.dry_run and args.command != "restore":
        parser.error("--dry-run requires restore")
    if args.snapshot != "latest" and (not args.only or args.command == "snapshots"):
        parser.error("A snapshot ID requires --only and either ls or restore")
    if args.destination is not None:
        args.destination = args.destination.absolute()
        if args.destination.resolve().is_relative_to(kit) or os.path.lexists(args.destination):
            parser.error("Restore into a NEW directory outside the extracted kit")
    return args


def load_kit(kit):
    repositories = json.loads((kit / "KIT-INFO.json").read_text())["repositories"]
    credentials = json.loads((kit / "credentials/b2.json").read_text())
    if set(credentials) != {"B2_ACCOUNT_ID", "B2_ACCOUNT_KEY"} or not all(
        isinstance(v, str) and v and "\x00" not in v for v in credentials.values()
    ):
        raise ValueError("Invalid B2 credential file")
    password = kit / "credentials/restic-password"
    if not password.is_file() or not password.read_bytes().strip():
        raise ValueError("Missing or empty restic password file")
    environment = {k: v for k, v in os.environ.items() if not k.startswith(("RESTIC_", "B2_", "AWS_"))}
    environment.update(credentials)

    def restic(group, *arguments):
        return ["restic", "--no-lock", "--no-cache", "--repo", repositories[group],
                "--password-file", str(password), *arguments]

    return restic, environment


def read_snapshots(groups, requested, restic, environment):
    catalog = {}
    failed = []
    for group in groups:
        command = restic(group, "snapshots", "--json")
        if requested != "latest":
            command.extend(["--", requested])
        result = subprocess.run(command, env=environment, capture_output=True, text=True)
        if result.returncode:
            print(f"{group}: cannot list snapshots (restic exit {result.returncode})", file=sys.stderr)
            failed.append(group)
            continue
        snapshots = json.loads(result.stdout)
        if not snapshots:
            print(f"{group}: no snapshots found", file=sys.stderr)
            failed.append(group)
            continue
        catalog[group] = sorted(
            snapshots,
            key=lambda item: datetime.datetime.fromisoformat(item["time"].replace("Z", "+00:00")),
        )
    if failed:
        raise RuntimeError("Could not select snapshots for: " + ", ".join(failed) + ". No restore started.")
    return catalog


def list_snapshots(catalog):
    for group, snapshots in catalog.items():
        print(f"\n{group}", flush=True)
        for snapshot in snapshots:
            print(f"  {snapshot['id'][:8]}  {snapshot['time']}", flush=True)
    return 0


def list_files(selected, restic, environment):
    failed = []
    for group, snapshot_id in selected.items():
        print(f"\n{group}", flush=True)
        if subprocess.call(restic(group, "ls", "--", snapshot_id), env=environment):
            failed.append(group)
    if failed:
        print("Could not list files for: " + ", ".join(failed), file=sys.stderr)
        return 1
    return 0


def restore_files(selected, destination, dry_run, restic, environment):
    if not dry_run:
        destination.mkdir(mode=0o700)
    failed = []
    for group, snapshot_id in selected.items():
        target = destination / group
        if not dry_run:
            target.mkdir(mode=0o700)
        print(f"{'Previewing' if dry_run else 'Restoring'} {group} to {target}", flush=True)
        command = restic(group, "restore", "--target", str(target))
        if dry_run:
            command.extend(["--dry-run", "--verbose=2"])
        command.extend(["--", snapshot_id])
        try:
            if subprocess.call(command, env=environment):
                failed.append(group)
        finally:
            if not dry_run:
                target.chmod(0o700)
    if failed:
        detail = ". No files restored." if dry_run else ". Partial files retained; retry into a new directory."
        print("Failed: " + ", ".join(failed) + detail, file=sys.stderr)
        return 1
    if dry_run:
        print("Dry run complete. No directories created or files restored.")
    else:
        print(f"Restore complete: {destination}. Open representative files to verify recovery.")
    return 0


def main():
    kit = Path(__file__).resolve().parent
    args = parse_arguments(kit)
    os.umask(0o077)
    if not shutil.which("restic"):
        raise RuntimeError("restic is required (Ubuntu: sudo apt install restic)")
    restic, environment = load_kit(kit)
    groups = (args.only,) if args.only else GROUPS
    catalog = read_snapshots(groups, args.snapshot, restic, environment)
    if args.command == "snapshots":
        return list_snapshots(catalog)
    # Resolve each latest snapshot once; IDs belong to one repository.
    latest = {group: [snapshots[-1]] for group, snapshots in catalog.items()}
    list_snapshots(latest)
    selected = {group: snapshots[0]["id"] for group, snapshots in latest.items()}
    if args.command == "ls":
        return list_files(selected, restic, environment)
    return restore_files(selected, args.destination, args.dry_run, restic, environment)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, RuntimeError) as error:
        sys.exit(f"Recovery failed: {error}")
