"""Scan tracked Git history for common credential formats without printing values."""
import base64
import binascii
import collections
import json
import re
import subprocess
import sys

PATTERNS = {
    "quest": rb"\bqk_[A-Za-z0-9]{24,}",
    "github": rb"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})",
    "private-key": rb"-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----",
    "aws": rb"\bAKIA[0-9A-Z]{16}\b",
    "supabase-secret": rb"\bsb_secret_[A-Za-z0-9_-]{20,}",
    "google": rb"\bAIza[0-9A-Za-z_-]{35}\b",
}


JWT_PATTERN = re.compile(rb"\beyJ[A-Za-z0-9_-]+\.([A-Za-z0-9_-]+)\.[A-Za-z0-9_-]+\b")


def secret_types(data):
    """Return categories only. Never expose matching credential material."""
    found = {name for name, pattern in PATTERNS.items() if re.search(pattern, data)}
    for match in JWT_PATTERN.finditer(data):
        payload = match.group(1)
        try:
            decoded = base64.urlsafe_b64decode(payload + b"=" * (-len(payload) % 4))
            claims = json.loads(decoded)
        except (ValueError, binascii.Error, UnicodeDecodeError):
            continue
        if isinstance(claims, dict) and claims.get("role") == "service_role":
            found.add("supabase-service-role")
    return found


def main():
    entries = subprocess.check_output(["git", "rev-list", "--all", "--objects"]).decode().splitlines()
    counts = collections.Counter()
    with subprocess.Popen(["git", "cat-file", "--batch"], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as proc:
        for entry in entries:
            if " " not in entry:
                continue
            oid, path = entry.split(" ", 1)
            proc.stdin.write((oid + "\n").encode())
            proc.stdin.flush()
            header = proc.stdout.readline().split()
            if len(header) != 3:
                raise RuntimeError("Falha ao ler objeto Git")
            data = proc.stdout.read(int(header[2]))
            proc.stdout.read(1)
            if header[1] != b"blob":
                continue
            for name in sorted(secret_types(data)):
                counts[name] += 1
                print(f"{name}: {path} ({oid[:10]})")
        proc.stdin.close()
    print("Auditoria concluída.", dict(counts))
    return bool(counts)


if __name__ == "__main__":
    sys.exit(main())
