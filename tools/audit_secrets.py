"""Scan tracked Git history for common credential formats without printing values."""
import collections
import re
import subprocess
import sys

PATTERNS = {
    "quest": rb"\bqk_[A-Za-z0-9]{24,}",
    "github": rb"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})",
    "private-key": rb"-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----",
    "aws": rb"\bAKIA[0-9A-Z]{16}\b",
    "google": rb"\bAIza[0-9A-Za-z_-]{35}\b",
}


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
            for name, pattern in PATTERNS.items():
                if re.search(pattern, data):
                    counts[name] += 1
                    print(f"{name}: {path} ({oid[:10]})")
        proc.stdin.close()
    print("Auditoria concluída.", dict(counts))
    return bool(counts)


if __name__ == "__main__":
    sys.exit(main())
