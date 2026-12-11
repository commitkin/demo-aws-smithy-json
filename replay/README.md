# The September 2026 Smithy Rust build regression

The published `aws-sdk-s3 1.146.1` library depended on `aws-smithy-json 0.63.0`. That JSON crate accepted `aws-smithy-types = "1.6.1"`, a Cargo requirement that also admitted 1.7.0. The September 14 producer release changed `Document::Object(HashMap<String, Document>)` to `Document::Object(DocumentObject)`, added four variants, and marked the enum `#[non_exhaustive]`. The unchanged JSON source therefore had two invalid constructor calls and an exhaustive match that Rust could no longer accept. [Original compiler report](https://github.com/awslabs/aws-sdk-rust/issues/1459) · [Release and migration notes](https://github.com/smithy-lang/smithy-rs/releases/tag/release-2026-09-14)

## What the App tests

The [production App check](https://github.com/commitkin/demo-aws-smithy-types/pull/1/checks?check_run_id=150004800344) recorded 127 passing tests on the baseline. On both candidate attempts, Rust rejected the two reported constructors at `codec/deserializer.rs:707` and `deserialize/token.rs:323` (E0308) and the match at `serialize.rs:36` (E0004). Compiling the unit tests also exposed the same constructor error at two test call sites, lines 798 and 805. All three attempts selected the packaged producer and recorded the same dependency fingerprint. [Comparison job](https://github.com/commitkin/demo-aws-smithy-json/actions/runs/48791311627/job/150004823839) · [Signed-out runner log](production.log) · [Check identity, revisions, and digests](production-check.json)

Commitkin tests the published JSON crate's own `cargo test --lib` command on a single frozen downstream commit. Its source and tests are unmodified. We updated the shipped consumer lock from types 1.6.1 to the maintainers' recommended 1.6.3 baseline and pinned indexmap 2.14.1 as a demo dev dependency so the offline runner can build both sides.

The [producer PR](https://github.com/commitkin/demo-aws-smithy-types/pull/1) reconstructs standalone crates from the checksummed 1.6.3 and 1.7.0 releases. Its baseline manifest already declares the candidate's indexmap dependency, so a change to the dependency graph cannot account for the regression. Both complete `src/` trees match [upstream PR 4721](https://github.com/smithy-lang/smithy-rs/pull/4721) before and after the change. The candidate also matches the release tag. Both crates retain their upstream Apache-2.0 licenses.

| Producer revision | Upstream commit | Git tree of the complete crate source directory |
| --- | --- | --- |
| Parent | `55dbc5dd46a180f2fd8d3ecf3dfedd6b7d427f58` | `e6f7d0554ad461fbeac0d3ebe4b32319481f21ea` |
| Change | `a01910409d413fcde7786b22bc342228ebcaf3d0` | `7eb8baca69bf7572dd97d45b51dd409545923aaf` |
| September 14 release | `4f57319f1bfbeb74a27f84db1c2d13e924e90567` | `7eb8baca69bf7572dd97d45b51dd409545923aaf` |

## Reproduce the S3 build and compatible release

On Linux, S3 compiled with its shipped dependency versions. With the reported S3 dependency versions, the build stopped on exactly the three errors in the original issue. The compatible JSON release passed 262 library tests with one ignored. [Controls job](https://github.com/commitkin/demo-aws-smithy-json/actions/runs/48790564005/job/150002215054) · [Signed-out S3 compiler log](s3-controls.log)

From the root of this repository, run the same command as the [public controls workflow](../.github/workflows/historical-controls.yml).

```sh
docker run --rm --platform linux/amd64 -v "$PWD:/demo:ro" -w /demo \
  rust:1.100.1-bookworm@sha256:544d4010f765adba2f996d292a7c7e17ba6e980e9e55752568d861fa292bd601 \
  bash replay/controls.sh
```

The script checks the downloaded S3 and JSON archives against their registry SHA-256 checksums. It runs `cargo check --lib --locked` with the published S3 crate's default features and shipped lockfile, then repeats with the AWS versions in the reported S3 graph. The second lockfile was reconstructed from the published 1.146.1 and 1.147.0 S3 locks and retains the registry checksums of the yanked releases. It covers the S3 library build and its dependencies. The reporter also had an application, aws-config, and SSO dependencies outside that build. Finally, the script runs the published JSON 0.64.0 unit tests with the matching types 1.7.0 from its shipped lockfile. No AWS credentials or live S3 calls are needed.

| Published crate | Archive SHA-256 |
| --- | --- |
| aws-smithy-types 1.6.3 | `8f94d16e797ec62cd999fc9d5942b48fa7050c3093ddadff48e4d7528d16fcb9` |
| aws-smithy-types 1.7.0 (yanked) | `2f19a6fe75fb623f92a8d00a63314e097b26e1e6ad2b3cb2389446d28b9cacf1` |
| aws-smithy-json 0.63.0 | `3dc65a121adb4b33729919fcfa14fa36fb33c1555a8f06bb0e2188dbfdc1d9ef` |
| aws-smithy-json 0.64.0 (yanked) | `b93a3464c314af1800b866605dbbfd5287a4ff1010258dd9c0aca3b142790112` |
| aws-sdk-s3 1.146.1 | `2cd651b4400d4011b8927b83a9552bf90ff11e6e5da0b9f0a7583247aceec971` |
| aws-sdk-s3 1.147.0 (lockfile source, yanked) | `b98164e2308c5adb46dd8e4303c9ced9fc360745d8ddf23c39debe574127f4d8` |
