"""Copy only the unmodified assets needed from a local 1.1.2 source tree."""
import argparse
from pathlib import Path
from shutil import copyfile
from hashlib import sha256

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("project", type=Path, help="Path to your local 1.1.2 project")
    source = ap.parse_args().project.resolve()
    here = Path(__file__).resolve().parent
    needed = []
    for line in (here / "assets.sha256").read_text(encoding="utf-8").splitlines():
        digest, name = line.split("  ", 1)
        src, dest = source / name, here / name
        if not name.startswith("assets/") or ".." in Path(name).parts:
            raise SystemExit(f"Invalid path: {name}")
        if not src.resolve().is_relative_to(source) or not dest.resolve().is_relative_to(here):
            raise SystemExit(f"Path outside project: {name}")
        if dest.is_file() and sha256(dest.read_bytes()).hexdigest() == digest:
            continue
        if dest.exists():
            raise SystemExit(f"Refusing to overwrite: {name}")
        if not src.is_file() or sha256(src.read_bytes()).hexdigest() != digest:
            raise SystemExit(f"Missing file or wrong 1.1.2 version: {name}")
        needed.append((src, dest, digest))
    for src, dest, digest in needed:
        dest.parent.mkdir(parents=True, exist_ok=True)
        copyfile(src, dest)
        if sha256(dest.read_bytes()).hexdigest() != digest:
            raise SystemExit(f"Copy failed: {dest.name}")
    print(f"OK, copied {len(needed)} assets.")

if __name__ == "__main__":
    main()
