"""Scan immutable JusticeConnect quarantine objects on a private ClamAV host."""
import datetime as dt
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

LIMIT = 3 * 1024 * 1024
SIGNATURES = {"application/pdf": b"%PDF-", "image/png": b"\x89PNG\r\n\x1a\n", "image/jpeg": b"\xff\xd8\xff"}


def scan(content, mime, expected_size):
    signature = SIGNATURES.get(mime)
    if not signature or len(content) != expected_size or len(content) > LIMIT or not content.startswith(signature):
        return "error"
    return scan_bytes(content)


def scan_bytes(content):
    result = subprocess.run([
        "clamscan", "--stdout", "--no-summary", "--fail-if-cvd-older-than=2",
        "--alert-encrypted=yes", "--alert-exceeds-max=yes", "-",
    ], input=content, capture_output=True, timeout=90, check=False)
    if result.returncode == 1 and result.stdout.rstrip().endswith(b" FOUND"):
        return "infected"
    if result.returncode == 0 and result.stdout.rstrip().endswith(b": OK"):
        return "clean"
    raise RuntimeError("Scanner unavailable or signatures out of date")


def scanner_self_test():
    # EICAR is a harmless standardized antivirus test pattern, not malware.
    test = b"X5O!P%@AP[4\\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*"
    return scan_bytes(b"JCStudio scanner health test") == "clean" and scan_bytes(test) == "infected"


class Queue:
    def __init__(self):
        self.base = os.environ["SUPABASE_URL"].rstrip("/")
        url = urllib.parse.urlsplit(self.base)
        if url.scheme != "https" or url.path or url.username or url.password or url.query or url.fragment:
            raise ValueError("Expected an HTTPS Supabase origin")
        self.headers = {"apikey": os.environ["SUPABASE_ANON_KEY"]}
        auth = self.call("/auth/v1/token?grant_type=password", payload={
            "email": os.environ["SCANNER_EMAIL"], "password": os.environ["SCANNER_PASSWORD"],
        })
        self.reauthenticate_at = time.monotonic() + max(0, int(auth["expires_in"])-120)
        self.headers["Authorization"] = "Bearer " + auth["access_token"]
        self.self_test_due = 0

    def report_health(self, healthy):
        self.call("/rest/v1/rpc/report_scanner_health", {"self_test_passed": healthy})

    def call(self, path, payload=None, raw=False, method=None):
        body = None if payload is None else json.dumps(payload).encode()
        req = urllib.request.Request(self.base+path, body, {**self.headers, "Content-Type": "application/json"}, method=method)
        with urllib.request.urlopen(req, timeout=45) as response:
            data = response.read(LIMIT+1)
        if len(data) > LIMIT:
            raise ValueError("Response too large")
        return data if raw else json.loads(data) if data else None

    def process(self, doc):
        # Queue records may predate the vault. Only scan canonical immutable paths.
        expected = doc["matter_id"] + "/" + doc["id"]
        if doc["storage_path"] != expected:
            return
        path = "/storage/v1/object/jcstudio-private/" + urllib.parse.quote(expected)
        if doc["scan_status"] != "pending":
            self.remove(expected, doc["id"])
            return
        try:
            content = self.call(path, raw=True)
        except urllib.error.HTTPError as exc:
            # Storage can return HTTP 400 with a 404 statusCode for missing objects.
            detail = exc.read(4096)
            missing = exc.code == 404 or (exc.code == 400 and str(json.loads(detail).get("statusCode")) == "404")
            created = dt.datetime.fromisoformat(doc["created_at"])
            if not missing:
                raise
            if dt.datetime.now(dt.timezone.utc)-created < dt.timedelta(hours=1):
                return
            verdict = "error"
        else:
            verdict = scan(content, doc["mime_type"], doc["size_bytes"])
        self.call("/rest/v1/rpc/record_document_scan", {"document_id":doc["id"], "verdict":verdict})
        if verdict != "clean":
            self.remove(expected, doc["id"])

    def remove(self, path, document_id):
        self.call("/storage/v1/object/jcstudio-private", {"prefixes":[path]}, method="DELETE")
        self.call("/rest/v1/rpc/confirm_quarantine_purge", {"document_id":document_id})

    def run(self):
        if time.monotonic() >= self.self_test_due:
            if not scanner_self_test():
                raise RuntimeError("Scanner self-test failed")
            self.report_health(True)
            self.self_test_due = time.monotonic() + 300
        cursor = ""
        while True:
            query = {"select":"id,matter_id,storage_path,scan_status,size_bytes,mime_type,created_at",
                     "scan_status":"in.(pending,error,infected)", "quarantine_purged_at":"is.null", "order":"id.asc", "limit":"50"}
            if cursor:
                query["id"] = "gt."+cursor
            rows = self.call("/rest/v1/practice_documents?"+urllib.parse.urlencode(query))
            for row in rows:
                self.process(row)
            if len(rows) < 50:
                return
            cursor = rows[-1]["id"]


def self_test_main():
    """Credential-free preflight; never contacts Supabase or reports a heartbeat."""
    try:
        if not scanner_self_test():
            raise RuntimeError("Scanner self-test failed")
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print("FAIL scanner engine or signatures:", type(exc).__name__, file=sys.stderr)
        return 1
    print("PASS real ClamAV clean and EICAR self-test; signature age enforced")
    return 0


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        sys.exit(self_test_main())
    if sys.argv[1:]:
        sys.exit("Unsupported argument")
    queue = None
    while True:
        try:
            if queue is None or time.monotonic() >= queue.reauthenticate_at:
                queue = Queue()
            queue.run()
        except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as exc:
            if queue is not None:
                try:
                    queue.report_health(False)
                except (OSError, ValueError, RuntimeError):
                    pass
                queue = None
            print("Scan pass interrupted:", type(exc).__name__, file=sys.stderr, flush=True)
        time.sleep(60)
