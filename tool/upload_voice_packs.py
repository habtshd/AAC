"""Uploads the voice packs to Neon object storage.

    python tool/upload_voice_packs.py --dry-run   # count only, sends nothing
    python tool/upload_voice_packs.py             # upload
    python tool/upload_voice_packs.py --verify    # check the published packs, changes nothing

--verify downloads every published clip and compares it with its pack's
published list. It needs no keys, and exits 1 if anything is missing or different.

Uploading needs NEON_S3_ACCESS_KEY_ID and NEON_S3_SECRET_ACCESS_KEY. They are read
from the environment, then from .dev.vars (ignored by git), and otherwise the
script asks for them. Optional: NEON_S3_ENDPOINT, NEON_S3_BUCKET, NEON_S3_REGION.

Safe to run again: a file is skipped only when the stored copy has the same
SHA-256, so wrong copies are repaired. Each pack goes up as clips, then its list,
and the catalog comes last. Before a list is published every clip is downloaded
and checked; bad ones are sent once more, and if any still differ the script
stops without publishing that list. If a run stops early, run it again: until
then some new clips may sit beside the old list and fail the app's check. A pack whose sounds changed gets
a new version, and the app then shows an update icon to people who have it.
"""
import datetime
import getpass
import hashlib
import hmac
import http.client
import json
import os
import pathlib
import re
import sys
import threading
import time
import urllib.parse
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parent.parent
AUDIO = ROOT / "assets" / "audio"
# The app's public storage address, not a secret.
DEFAULT_ENDPOINT = "https://br-little-lake-bddv8fsq.storage.c-8.us-east-2.aws.neon.tech"
LABELS = {
    "am_male": "Amharic Male",
    "en_female": "English Female",
    "en_male": "English Male",
    "om_female": "Afaan Oromoo Female",
    "om_male": "Afaan Oromoo Male",
    "ti_female": "Tigrinya Female",
    "ti_male": "Tigrinya Male",
}


def load_settings(need_keys):
    """Fills in missing storage settings before any work starts."""
    dev_vars = ROOT / ".dev.vars"
    if dev_vars.exists():
        for line in dev_vars.read_text(encoding="utf-8-sig").splitlines():
            name, _, value = line.partition("=")
            name, value = name.strip(), value.strip().strip("\"'")
            if name.startswith("NEON_S3_") and value and not os.environ.get(name):
                os.environ[name] = value
    if not os.environ.get("NEON_S3_ENDPOINT"):
        os.environ["NEON_S3_ENDPOINT"] = DEFAULT_ENDPOINT
    if not need_keys:
        return
    for name, label in (("NEON_S3_ACCESS_KEY_ID", "Access key ID"),
                        ("NEON_S3_SECRET_ACCESS_KEY", "Secret access key")):
        if os.environ.get(name):
            continue
        try:
            value = getpass.getpass(f"{label} (hidden while you paste, then press Enter): ").strip()
        except EOFError:
            value = ""
        if not value:
            raise SystemExit(f"{label} is needed to upload. Nothing was sent.")
        os.environ[name] = value


def pack_files(pack):
    lang, gender = pack.split("_")
    folder = AUDIO / ("am_male" if pack == "am_male" else lang)
    male = gender == "male"
    return sorted(p for p in folder.glob("*.mp3") if p.name.endswith("_male.mp3") == male)


_local = threading.local()


def send(method, url, body=None, headers=None):
    """One HTTP request on this thread's open connection. Returns status, headers, body.

    Opening a connection can take seconds, so each thread keeps its own open.
    """
    url = urllib.parse.urlsplit(url)
    conn = getattr(_local, "conn", None)
    if conn is None or _local.address != (url.scheme, url.netloc):
        kind = http.client.HTTPConnection if url.scheme == "http" else http.client.HTTPSConnection
        conn = _local.conn = kind(url.netloc, timeout=30)
        _local.address = (url.scheme, url.netloc)
    try:
        conn.request(method, url.path, body=body, headers=headers or {})
        res = conn.getresponse()
        return res.status, res.headers, res.read()
    except (OSError, http.client.HTTPException):
        conn.close()
        _local.conn = None
        raise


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
    for attempt in range(4):
        try:
            status, res_headers, _ = send(method, url.geturl(), body if method == "PUT" else None, headers)
            if status < 500:
                return status, res_headers
        except (OSError, http.client.HTTPException):
            pass
        time.sleep(2 ** attempt)
    raise SystemExit(f"Could not reach storage for {key}. Run the script again.")


def upload(key, body, content_type="audio/mpeg"):
    status, _ = request("PUT", key, body, content_type)
    if status not in (200, 201):
        raise SystemExit(f"Upload refused ({status}) for {key}. Check the keys and region.")


def public_get(key):
    """Downloads one object without keys. None when it does not exist."""
    endpoint = os.environ["NEON_S3_ENDPOINT"].rstrip("/")
    bucket = os.environ.get("NEON_S3_BUCKET", "aac-media")
    url = f"{endpoint}/{bucket}/{urllib.parse.quote(key)}"
    for attempt in range(4):
        code = None
        try:
            code, _, body = send("GET", url)
            if code == 200:
                return body
            if code == 404:
                return None
            problem = f"HTTP {code}"
        except (OSError, http.client.HTTPException) as e:
            problem = str(e) or type(e).__name__
        if attempt == 3 or (code and code < 500 and code != 429):
            raise OSError(f"could not read {key}: {problem}")
        time.sleep(2 ** attempt)


def live_manifest(pack):
    """The pack's published file list, or an empty one before its first upload."""
    try:
        body = public_get(f"voice_packs/{pack}.manifest.json")
        return {} if body is None else json.loads(body)
    except (OSError, ValueError) as e:
        raise SystemExit(f"Could not read the published {pack} list: {e}")


def clip_problem(pack, name, sha256):
    """What is wrong with the stored clip, or None when its content matches."""
    try:
        body = public_get(f"voice_packs/{pack}/{name}")
    except OSError as e:
        return str(e)
    if body is None:
        return "missing"
    return None if hashlib.sha256(body).hexdigest() == sha256 else "different content"


def find_bad(pack, entries):
    """Checks clips in parallel. Returns {name: problem} for the bad ones."""
    with ThreadPoolExecutor(max_workers=16) as pool:
        problems = pool.map(lambda e: clip_problem(pack, e["name"], e["sha256"]), entries)
        return {e["name"]: problem for e, problem in zip(entries, problems) if problem}


def print_bad(pack, bad):
    for name, problem in sorted(bad.items()):
        print(f"  BAD {pack}/{name}: {problem}", flush=True)


def pack_version(entries, live):
    """Keeps the published version while the sounds are the same."""
    sounds = sorted((e["name"], e["sha256"]) for e in entries)
    if sounds == sorted((e["name"], e["sha256"]) for e in live.get("files", [])):
        return str(live.get("version", "1"))
    return hashlib.sha256(json.dumps(sounds).encode()).hexdigest()[:12]


def upload_clip(job):
    """Sends one clip unless the stored copy is already right. True when sent."""
    pack, entry, body, unchanged = job
    if unchanged and clip_problem(pack, entry["name"], entry["sha256"]) is None:
        return False
    upload(f"voice_packs/{pack}/{entry['name']}", body)
    return True


def confirm_clips(pack, entries, bodies):
    """Stops the run unless every stored clip matches the list about to go live."""
    bad = find_bad(pack, entries)
    if not bad:
        return
    print(f"  {len(bad)} stored clips are wrong, sending them again", flush=True)
    again = [e for e in entries if e["name"] in bad]
    with ThreadPoolExecutor(max_workers=8) as pool:
        list(pool.map(lambda e: upload(f"voice_packs/{pack}/{e['name']}", bodies[e["name"]]), again))
    bad = find_bad(pack, again)
    if bad:
        print_bad(pack, bad)
        raise SystemExit(f"Stopped: {len(bad)} {pack} clips are still wrong in storage. "
                         f"The {pack} list and the catalog were not published. Run the script again.")


def verify():
    """Compares every published clip with its pack's published list. Read only."""
    checked = problems = 0
    for pack in LABELS:
        try:
            entries = live_manifest(pack).get("files", [])
        except SystemExit as e:
            print(f"{pack}: {e}", flush=True)
            problems += 1
            continue
        if not entries:
            print(f"{pack}: no published list", flush=True)
            problems += 1
            continue
        bad = find_bad(pack, entries)
        print(f"{pack}: {len(entries)} clips checked, {len(bad)} bad", flush=True)
        print_bad(pack, bad)
        checked += len(entries)
        problems += len(bad)
    print(f"Total: {checked} clips checked, {problems} problems.")
    if problems:
        raise SystemExit(1)


def main():
    dry_run = "--dry-run" in sys.argv
    load_settings(need_keys=not dry_run and "--verify" not in sys.argv)
    if "--verify" in sys.argv:
        verify()
        return
    catalog = []
    for pack, label in LABELS.items():
        files = pack_files(pack)
        if not files:
            raise SystemExit(f"No audio found for {pack}.")
        # Read once: the bytes hashed here are exactly the bytes sent below.
        bodies = {p.name: p.read_bytes() for p in files}
        entries = [{"name": name, "size": len(body), "sha256": hashlib.sha256(body).hexdigest()}
                   for name, body in bodies.items()]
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
        jobs = [(pack, e, bodies[e["name"]], e["name"] in unchanged) for e in entries]
        sent = []
        with ThreadPoolExecutor(max_workers=16) as pool:
            for done, (entry, was_sent) in enumerate(zip(entries, pool.map(upload_clip, jobs)), 1):
                if was_sent:
                    sent.append(entry)
                if done % 200 == 0:
                    print(f"  {done}/{len(files)}", flush=True)
        # The clips not sent were already downloaded and compared just now.
        print(f"  {len(sent)} sent, checking them", flush=True)
        confirm_clips(pack, sent, bodies)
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
