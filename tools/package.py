"""Builds dist/Craftline-<version>.zip like the release packager does.

The version comes from the newest "## x.y.z" heading in CHANGELOG.md and is
written into the TOC (the packager does the same with the git tag).
"""
import os
import re
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    with open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8") as f:
        version = re.search(r"^## (\d+\.\d+\.\d+\S*)", f.read(), re.M).group(1)
    with open(os.path.join(ROOT, "Craftline.toc"), encoding="utf-8") as f:
        toc = f.read()
    files = [l.strip() for l in toc.splitlines() if l.strip() and not l.startswith("#")]
    extra = ["LICENSE", "README.md", "CHANGELOG.md", "media/Logo.tga", "media/Glow.tga"]
    os.makedirs(os.path.join(ROOT, "dist"), exist_ok=True)
    out = os.path.join(ROOT, "dist", f"Craftline-{version}.zip")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("Craftline/Craftline.toc", toc.replace("@project-version@", version))
        for name in files + extra:
            z.write(os.path.join(ROOT, name), f"Craftline/{name}")
    print(out)


if __name__ == "__main__":
    main()
