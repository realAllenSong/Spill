#!/usr/bin/env python3
"""Copy the latest GitHub release's macOS installers to ModelScope (China mirror).

Mainland visitors download from ModelScope's CDN inside China. The product site and
the in-app updater read `latest.json` in the ModelScope repo and only use files it
lists with a sha256, so a release that is still uploading falls back to R2
(dl.entropinia.com) and then GitHub. latest.json is uploaded last.

Auth: MODELSCOPE_TOKEN (CI) or the ModelScope login already on this Mac.
Usage: python scripts/mirror_modelscope.py --github OWNER/REPO --modelscope OWNER/REPO
                                         [--tag vX.Y.Z] [--force] [--keep 2]
"""
import argparse, hashlib, json, os, re, sys, tempfile, urllib.request

# Same files the R2 mirror keeps: installers, not checksums or appcasts.
WANT = re.compile(r"\.(dmg|zip)$", re.I)


def gh(repo, path):
    req = urllib.request.Request(f"https://api.github.com/repos/{repo}/{path}",
                                 headers={"Accept": "application/vnd.github+json", "User-Agent": "entropinia-mirror"})
    if os.environ.get("GITHUB_TOKEN"):
        req.add_header("Authorization", "Bearer " + os.environ["GITHUB_TOKEN"])
    return json.load(urllib.request.urlopen(req, timeout=60))


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--github", required=True, help="OWNER/REPO whose releases are mirrored")
    ap.add_argument("--modelscope", required=True, help="OWNER/REPO on modelscope.cn")
    ap.add_argument("--tag")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--keep", type=int, default=2, help="releases kept on the mirror")
    a = ap.parse_args()
    resolve = f"https://modelscope.cn/models/{a.modelscope}/resolve/master/"

    rel = gh(a.github, f"releases/tags/{a.tag}") if a.tag else gh(a.github, "releases/latest")
    tag = rel["tag_name"]
    assets = [x for x in rel["assets"] if WANT.search(x["name"])]
    if not assets:
        sys.exit(f"{tag}: no .dmg/.zip assets")
    try:
        old = json.load(urllib.request.urlopen(resolve + "latest.json", timeout=30))
    except Exception:
        old = {}
    if old.get("tag") == tag and not a.force:
        print(f"{tag} already on ModelScope; nothing to do")
        return

    from modelscope.hub.api import HubApi
    api = HubApi()
    if os.environ.get("MODELSCOPE_TOKEN"):
        api.login(os.environ["MODELSCOPE_TOKEN"])

    manifest = {"tag": tag, "source": rel["html_url"], "assets": {}}
    with tempfile.TemporaryDirectory() as tmp:
        for x in assets:
            local = os.path.join(tmp, x["name"])
            print(f"download {x['name']} ({x['size']} bytes)", flush=True)
            urllib.request.urlretrieve(x["browser_download_url"], local)
            digest = sha256(local)
            want = (x.get("digest") or "").removeprefix("sha256:")
            if os.path.getsize(local) != x["size"] or (want and want != digest):
                sys.exit(f"{x['name']}: size or sha256 does not match GitHub; not uploading")
            remote = f"{tag}/{x['name']}"
            print(f"upload {remote}", flush=True)
            api.upload_file(repo_id=a.modelscope, path_or_fileobj=local, path_in_repo=remote,
                            commit_message=f"{tag}: {x['name']}")
            manifest["assets"][x["name"]] = {"url": resolve + remote, "size": x["size"], "sha256": digest}
            os.remove(local)

        mpath = os.path.join(tmp, "latest.json")
        with open(mpath, "w") as f:
            json.dump(manifest, f, indent=2)
        api.upload_file(repo_id=a.modelscope, path_or_fileobj=mpath, path_in_repo="latest.json",
                        commit_message=f"latest.json -> {tag}")

    try:  # housekeeping: keep the newest releases only; never fail the mirror for it
        recent = [r["tag_name"] for r in gh(a.github, "releases?per_page=20")
                  if not r["draft"] and not r["prerelease"]][:a.keep]
        files = api.get_model_files(a.modelscope, recursive=True)
        tops = {f["Path"].split("/")[0] for f in files if "/" in f["Path"]}
        for t in sorted(tops - set(recent) - {tag}):
            paths = [f["Path"] for f in files if f["Path"].startswith(t + "/") and f.get("Type") != "tree"]
            if paths:
                api.delete_files(a.modelscope, file_paths=paths, commit_message=f"remove {t}")
            print(f"removed {t}")
    except Exception as e:
        print(f"prune skipped: {e!r}")
    print(f"{tag} mirrored: {resolve}latest.json")


if __name__ == "__main__":
    main()
