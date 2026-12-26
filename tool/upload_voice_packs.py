"""Uploads the voice packs to Neon object storage.

    python tool/upload_voice_packs.py --dry-run   # count only, sends nothing
    python tool/upload_voice_packs.py             # upload

Needs these environment variables (the same values the Worker uses):
NEON_S3_ENDPOINT, NEON_S3_ACCESS_KEY_ID, NEON_S3_SECRET_ACCESS_KEY,
and optionally NEON_S3_BUCKET (aac-media) and NEON_S3_REGION.

Safe to run again: unchanged files are skipped. A pack whose sounds changed gets
a new version, and the app then shows an update icon to people who have it.
"""
import datetime
import hashlib
import hmac
import json
import os
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

AUDIO = pathlib.Path(__file__).resolve().parent.parent / "assets" / "audio"
LABELS = {
    "am_male": "Amharic Male",
    "en_female": "English Female",
    "en_male": "English Male",
    "om_female": "Afaan Oromoo Female",
    "om_male": "Afaan Oromoo Male",
    "ti_female": "Tigrinya Female",
    "ti_male": "Tigrinya Male",
}


def pack_files(pack):
    lang, gender = pack.split("_")
    folder = AUDIO / ("am_male" if pack == "am_male" else lang)
    male = gender == "male"
    return sorted(p for p in folder.glob("*.mp3") if p.name.endswith("_male.mp3") == male)


def request(method, key, body=b"", content_type="audio/mpeg"):
    """One path-style S3 request signed with AWS Signature V4."""
    endpoint = os.environ["NEON_S3_ENDPOINT"].rstrip("/")
    bucket = os.environ.get("NEON_S3_BUCKET", "aac-media")
    url = urllib.parse.urlsplit(f"{endpoint}/{bucket}/{key}")
    found = re.search(r"(us|eu|ap|sa|ca)-[a-z]+-\d", url.netloc)
    region = os.environ.get("NEON_S3_REGION") or (found.group(0) if found else "us-east-1")
    now = datetime.datetime.now(datetime.timezone.utc)
    stamp, day = now.strftime("%Y%m%dT%H%M%SZ"), now.strftime("%Y%m%d")
    payload = hashlib.sha256(body).hexdigest()
    headers = {"host": url.netloc, "x-amz-content-sha256": payload, "x-amz-date": stamp}
    if method == "PUT":
        headers["content-type"] = content_type
    names = ";".join(sorted(headers))
    canonical = "\n".join([
        method, urllib.parse.quote(url.path), "",
        "".join(f"{k}:{headers[k]}\n" for k in sorted(headers)), names, payload,
    ])
    scope = f"{day}/{region}/s3/aws4_request"
    to_sign = "\n".join(["AWS4-HMAC-SHA256", stamp, scope,
                         hashlib.sha256(canonical.encode()).hexdigest()])
    signing = ("AWS4" + os.environ["NEON_S3_SECRET_ACCESS_KEY"]).encode()
    for part in (day, region, "s3", "aws4_request"):
        signing = hmac.new(signing, part.encode(), hashlib.sha256).digest()
    signature = hmac.new(signing, to_sign.encode(), hashlib.sha256).hexdigest()
    headers["authorization"] = (
        f"AWS4-HMAC-SHA256 Credential={os.environ['NEON_S3_ACCESS_KEY_ID']}/{scope}, "
        f"SignedHeaders={names}, Signature={signature}")
    req = urllib.request.Request(url.geturl(), data=body if method == "PUT" else None,
                                 headers=headers, method=method)
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=60) as res:
                return res.status, res.headers
        except urllib.error.HTTPError as e:
            if e.code < 500:
                return e.code, e.headers
        except OSError:
            pass
        time.sleep(2 ** attempt)
    raise SystemExit(f"Could not reach storage for {key}. Run the script again.")


def upload(key, body, content_type="audio/mpeg"):
    status, _ = request("PUT", key, body, content_type)
    if status not in (200, 201):
        raise SystemExit(f"Upload refused ({status}) for {key}. Check the keys and region.")


def live_manifest(pack):
    """The pack's published file list, or an empty one before its first upload."""
    endpoint = os.environ["NEON_S3_ENDPOINT"].rstrip("/")
    bucket = os.environ.get("NEON_S3_BUCKET", "aac-media")
    try:
        with urllib.request.urlopen(
                f"{endpoint}/{bucket}/voice_packs/{pack}.manifest.json", timeout=60) as res:
            return json.load(res)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return {}
        raise SystemExit(f"Could not read the published {pack} list ({e.code}).")
    except OSError as e:
        raise SystemExit(f"Could not read the published {pack} list: {e}")


def pack_version(entries, live):
    """Keeps the published version while the sounds are the same."""
    sounds = sorted((e["name"], e["sha256"]) for e in entries)
    if sounds == sorted((e["name"], e["sha256"]) for e in live.get("files", [])):
        return str(live.get("version", "1"))
    return hashlib.sha256(json.dumps(sounds).encode()).hexdigest()[:12]


def upload_clip(job):
    pack, path, unchanged = job
    key = f"voice_packs/{pack}/{path.name}"
    if unchanged:
        status, headers = request("HEAD", key)
        if status == 200 and headers.get("Content-Length") == str(path.stat().st_size):
            return
    upload(key, path.read_bytes())


def main():
    dry_run = "--dry-run" in sys.argv
    catalog = []
    for pack, label in LABELS.items():
        files = pack_files(pack)
        if not files:
            raise SystemExit(f"No audio found for {pack}.")
        entries = [{"name": p.name, "size": p.stat().st_size,
                    "sha256": hashlib.sha256(p.read_bytes()).hexdigest()} for p in files]
        total = sum(e["size"] for e in entries)
        print(f"{pack}: {len(files)} files, {total / 1e6:.0f} MB", flush=True)
        if dry_run:
            continue
        live = live_manifest(pack)
        published = {e["name"]: e["sha256"] for e in live.get("files", [])}
        version = pack_version(entries, live)
        unchanged = {e["name"] for e in entries if published.get(e["name"]) == e["sha256"]}
        print(f"  {len(entries) - len(unchanged)} new or changed, version {version}", flush=True)
        lang, gender = pack.split("_")
        catalog.append({"id": pack, "lang": lang, "gender": gender, "label": label,
                        "version": version, "fileCount": len(files), "totalBytes": total})
        with ThreadPoolExecutor(max_workers=8) as pool:
            for done, _ in enumerate(pool.map(upload_clip, [(pack, p, p.name in unchanged) for p in files]), 1):
                if done % 200 == 0:
                    print(f"  {done}/{len(files)}", flush=True)
        upload(f"voice_packs/{pack}.manifest.json",
               json.dumps({"version": version, "files": entries, "totalBytes": total}).encode(), "application/json")
    if dry_run:
        print("Dry run: nothing was sent.")
        return
    # The catalog goes last, so the app only lists packs that are complete.
    upload("voice_packs/manifest.json", json.dumps({"packs": catalog}).encode(), "application/json")
    print("All voice packs uploaded.")


if __name__ == "__main__":
    main()
