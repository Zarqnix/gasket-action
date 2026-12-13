# Verify Gasket receipt

A GitHub Action that checks a [Gasket](https://github.com/Zarqnix/gasket) run receipt offline:
the job fails if the receipt was changed after it was signed, or, when you list allowed keys, if
someone else signed it.

```yaml
name: Check Gasket receipt
on: pull_request

permissions:
  contents: read

jobs:
  receipt:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v5
      - uses: Zarqnix/gasket-action@v1
        with:
          receipt: gasket_receipt.json
          allowed-key-ids: 7f3628f1060d5120   # optional: your Gasket key id
```

Find your key id with `gasket verify gasket_receipt.json` on your own machine: it prints
`key <id>`.

## Inputs

| Input | Required | Meaning |
|---|---|---|
| `receipt` | yes | Path to the `gasket_receipt.json` to check |
| `version` | no | Gasket release to verify with. Default `v0.1.1` |
| `allowed-key-ids` | no | Key ids allowed to sign the receipt, separated by spaces, commas or new lines |

## Outputs

`valid` (`true` or `false`), `key-id` and `payload-sha256`.

## What a valid receipt proves, and what it doesn't

- **It proves** the receipt hasn't been changed since it was signed by the key shown.
- **It doesn't prove who signed it**, unless you set `allowed-key-ids`. Anyone can make a Gasket
  key, so without the list a valid signature only shows the receipt is intact.
- **It doesn't record everything the agent did.** A receipt covers what Gasket enforced and what
  the operating system reported during the run.

The job summary shows the result, the key, the command, its exit code, the number of blocked
attempts and the policy hash.

## How it works

The action downloads the Gasket release you name from this project's GitHub releases and checks
it against a SHA-256 stored in this repository's [`checksums.txt`](checksums.txt), never one
downloaded next to the file. It runs `gasket verify` with an empty home folder, so no key on the
runner affects the result. It needs no token and no network access beyond that download.

Use it on `pull_request` with `permissions: contents: read`. Don't run it on
`pull_request_target`, which would give code from a pull request a token that can write.

## Platforms

| Runner | Status |
|---|---|
| macOS | Works with Gasket v0.1.1 |
| Linux | Needs Gasket v0.1.2, which isn't released yet. Until then the action stops with a clear message |
| Windows | Not supported |

## License

Apache-2.0. Copyright 2026 Zarqnix Private Limited.
