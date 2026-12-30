"""Build the seven addon folders from the validated manifests."""
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

from validate_toc import ROOT, main, package_files

if __name__ == "__main__":
    if main():
        raise SystemExit(1)
    target = Path(ROOT) / "dist/HearthCore-local.zip"
    target.parent.mkdir(exist_ok=True)
    with ZipFile(target, "w", ZIP_DEFLATED) as archive:
        for path in package_files():
            name = path.relative_to(ROOT).as_posix()
            archive.write(path, name if name.startswith("HearthCore_") else "HearthCore/" + name)
    print(f"Built {target}")
