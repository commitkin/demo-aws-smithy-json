#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
root=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
rustc -vV
cargo -V
unpack() {
  local name=$1 version=$2 checksum=$3
  curl --fail --silent --show-error --location "https://static.crates.io/crates/$name/$name-$version.crate" -o "$name.crate"
  echo "$checksum  $name.crate" | sha256sum -c -
  tar xf "$name.crate"
}
unpack aws-sdk-s3 1.146.1 2cd651b4400d4011b8927b83a9552bf90ff11e6e5da0b9f0a7583247aceec971
unpack aws-smithy-json 0.64.0 b93a3464c314af1800b866605dbbfd5287a4ff1010258dd9c0aca3b142790112
cd aws-sdk-s3-1.146.1
cargo tree --locked -i aws-smithy-json --edges normal
cargo check --lib --locked
cp "$root/s3-candidate.lock" Cargo.lock
cargo tree --locked -i aws-smithy-json --edges normal
set +e
cargo check --lib --locked --message-format=json > "$work/s3.jsonl"
status=$?
set -e
test "$status" -eq 101
python3 - "$work/s3.jsonl" <<'PY'
import json
import sys

expected = {
    ("codec/deserializer.rs", 707, 37, "E0308"),
    ("deserialize/token.rs", 323, 33, "E0308"),
    ("serialize.rs", 36, 15, "E0004"),
}
observed = set()
for line in open(sys.argv[1]):
    event = json.loads(line)
    if event["reason"] != "compiler-message" or event["message"]["level"] != "error":
        continue
    message = event["message"]
    print(message["rendered"])
    for span in message["spans"]:
        if span["is_primary"]:
            observed.add((span["file_name"].split("/aws-smithy-json-0.63.0/src/")[-1], span["line_start"], span["column_start"], message["code"]["code"]))
assert observed == expected, observed
print("Confirmed S3 1.146.1 failed at all three reported positions inside published JSON 0.63.0.")
PY
cd "$work/aws-smithy-json-0.64.0"
cargo tree --locked -p aws-smithy-types --depth 0
cargo test --lib --locked
