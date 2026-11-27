import os
import re
import subprocess
import sys
import zipfile

ROOT_DIR = os.path.dirname(os.path.abspath(__file__))
LIB_SRC_DIR = os.path.join(ROOT_DIR, "lib_source")
LIB_ZIP_PATH = os.path.join(ROOT_DIR, "lib", "playlet-lib.zip")
DIST_DIR = os.path.join(ROOT_DIR, "dist")
DIST_LIB_ZIP = os.path.join(DIST_DIR, "playlet-lib.zip")
DIST_CHANNEL_ZIP = os.path.join(DIST_DIR, "RokuTube-by-wastrike.zip")
MANIFEST_PATH = os.path.join(ROOT_DIR, "manifest")

EXCLUDED_SUFFIXES = (".bak", ".modified", ".orig", ".DS_Store")


def detect_github_repo():
    env_repo = os.environ.get("GITHUB_REPOSITORY", "").strip()
    if env_repo and "/" in env_repo:
        return env_repo
    try:
        out = subprocess.check_output(
            ["git", "-C", ROOT_DIR, "remote", "get-url", "origin"],
            stderr=subprocess.DEVNULL,
            text=True,
        ).strip()
        m = re.search(r"github\.com[:/]([^/]+/[^/]+?)(?:\.git)?$", out)
        if m:
            return m.group(1)
    except Exception:
        pass
    return ""


def write_manifest_with_ota_repo(ota_repo):
    with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
        lines = f.read().splitlines()

    updated = []
    found = False
    for line in lines:
        if line.startswith("rokutube_ota_repo="):
            existing = line.split("=", 1)[1].strip()
            val = ota_repo if ota_repo else existing
            updated.append(f"rokutube_ota_repo={val}")
            found = True
        else:
            updated.append(line)
    if not found:
        updated.append(f"rokutube_ota_repo={ota_repo}")
    return "\n".join(updated) + "\n"


def should_skip(filename):
    return filename.endswith(EXCLUDED_SUFFIXES)


def build():
    os.makedirs(os.path.dirname(LIB_ZIP_PATH), exist_ok=True)
    os.makedirs(DIST_DIR, exist_ok=True)

    ota_repo = detect_github_repo()
    if ota_repo:
        print(f"Detected GitHub OTA repo: {ota_repo}")

    print("1. Packaging lib_source into playlet-lib.zip...")
    if os.path.exists(LIB_ZIP_PATH):
        os.remove(LIB_ZIP_PATH)

    with zipfile.ZipFile(LIB_ZIP_PATH, "w", zipfile.ZIP_DEFLATED) as z:
        for root, _, files in os.walk(LIB_SRC_DIR):
            for file in files:
                if should_skip(file):
                    continue
                full_path = os.path.join(root, file)
                rel_path = os.path.relpath(full_path, LIB_SRC_DIR).replace("\\", "/")
                z.write(full_path, rel_path)

    with open(LIB_ZIP_PATH, "rb") as src_f, open(DIST_LIB_ZIP, "wb") as dst_f:
        dst_f.write(src_f.read())

    print(f"   Created {DIST_LIB_ZIP} ({os.path.getsize(LIB_ZIP_PATH) / 1024:.1f} KB)")

    print("2. Packaging RokuTube channel zip...")
    if os.path.exists(DIST_CHANNEL_ZIP):
        os.remove(DIST_CHANNEL_ZIP)

    manifest_content = write_manifest_with_ota_repo(ota_repo)

    with zipfile.ZipFile(DIST_CHANNEL_ZIP, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("manifest", manifest_content.encode("utf-8"))
        for item in ["LICENSE", "components", "source", "images", "lib", "videos"]:
            item_path = os.path.join(ROOT_DIR, item)
            if os.path.isfile(item_path):
                z.write(item_path, item)
            elif os.path.isdir(item_path):
                for root, _, files in os.walk(item_path):
                    for file in files:
                        if should_skip(file):
                            continue
                        full_path = os.path.join(root, file)
                        rel_path = os.path.relpath(full_path, ROOT_DIR).replace("\\", "/")
                        z.write(full_path, rel_path)

    print(f"   Created {DIST_CHANNEL_ZIP} ({os.path.getsize(DIST_CHANNEL_ZIP) / 1024:.1f} KB)")
    print("SUCCESS: RokuTube by wastrike build complete!")


if __name__ == "__main__":
    sys.exit(build() or 0)
