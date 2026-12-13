#!/usr/bin/env bash
# Verify RECEIPT with the installed Gasket, check the signing key against ALLOWED_KEY_IDS when it
# is set, and write the result to the job summary.
set -uo pipefail

summary=${GITHUB_STEP_SUMMARY:-/dev/null}
out=${GITHUB_OUTPUT:-/dev/null}

# Text from the receipt is untrusted: show it as plain text on one line (at most 200 characters),
# with HTML and Markdown characters escaped so it cannot add links, images or table cells.
clean() {
  printf '%s' "$1" | tr '\n\r\t' '   ' | cut -c1-200 |
    sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/|/\&#124;/g' -e 's/`/\&#96;/g' \
        -e 's/\[/\&#91;/g' -e 's/\]/\&#93;/g' -e 's/\*/\&#42;/g' -e 's/_/\&#95;/g' -e 's/\\/\&#92;/g'
}

finish() { # valid key_id payload_sha message
  echo "valid=$1" >> "$out"
  echo "key-id=$2" >> "$out"
  echo "payload-sha256=$3" >> "$out"
  if [ "$1" = true ]; then exit 0; fi
  echo "::error title=Gasket receipt::$4"
  exit 1
}

if [ ! -f "$RECEIPT" ]; then
  { echo "## Gasket receipt: INVALID"; echo; echo "No file at $(clean "$RECEIPT")."; } >> "$summary"
  finish false "" "" "receipt not found: $RECEIPT"
fi

# Verify with an empty HOME, so no signing key on this runner can affect the result.
home=$(mktemp -d "${RUNNER_TEMP:-/tmp}/gasket-home.XXXXXX")
result=$(HOME="$home" "$GASKET_BIN" verify "$RECEIPT" 2>&1); rc=$?
echo "$result"

if [ $rc -ne 0 ]; then
  reason=$(printf '%s' "$result" | sed -n 's/.*INVALID — //p' | head -n 1)
  { echo "## Gasket receipt: INVALID"
    echo
    echo "$(clean "$RECEIPT") failed verification: $(clean "${reason:-$result}")"
  } >> "$summary"
  finish false "" "" "receipt is not valid: ${reason:-$result}"
fi

# Gasket rejects a receipt whose key_id does not match its public key, so after a VALID result
# the printed key id is the real signer's.
key_id=$(printf '%s' "$result" | sed -n 's/.* key \([0-9a-f]\{16\}\) .*/\1/p' | head -n 1)
payload_sha=$(printf '%s' "$result" | sed -n 's/.*payload sha256 \([0-9a-f]\{64\}\).*/\1/p' | head -n 1)
[ -n "$key_id" ] && [ -n "$payload_sha" ] || finish false "" "" "could not read the verify result: $result"

field() { jq -r ".payload.$1 // empty | if type == \"array\" then join(\" \") else tostring end" "$RECEIPT" 2>/dev/null; }

allowed_note="Any key: allowed-key-ids is not set, so this shows the receipt was not changed after signing, not who signed it."
key_ok=true
if [ -n "${ALLOWED_KEY_IDS//[[:space:],]/}" ]; then
  key_ok=false
  for k in $(printf '%s' "$ALLOWED_KEY_IDS" | tr ',' ' '); do
    if [ "$(printf '%s' "$k" | tr 'A-F' 'a-f')" = "$key_id" ]; then key_ok=true; fi
  done
  if [ "$key_ok" = true ]; then allowed_note="Yes: $key_id is in allowed-key-ids."
  else allowed_note="**No:** $key_id is not in allowed-key-ids."; fi
fi

verdict=VALID
[ "$key_ok" = true ] || verdict="INVALID (signer not allowed)"
{
  echo "## Gasket receipt: $verdict"
  echo
  echo "| | |"
  echo "|---|---|"
  echo "| Receipt | $(clean "$RECEIPT") |"
  echo "| Signature | Valid, ECDSA P-256, key \`$key_id\` |"
  echo "| Signer allowed | $allowed_note |"
  echo "| Command | $(clean "$(field command)") |"
  echo "| Exit code | $(clean "$(field exit_code)") |"
  echo "| Blocked attempts | $(clean "$(field violation_count)") |"
  echo "| Policy SHA-256 | $(clean "$(field policy_sha256)") |"
  echo "| Gasket version | $(clean "$(field gasket_version)") |"
  echo "| Run at | $(clean "$(field timestamp)") |"
  echo
  echo "A valid receipt shows that this record has not been changed since it was signed. It covers what Gasket enforced and what the operating system reported during the run; it is not a record of every action the agent took."
} >> "$summary"

[ "$key_ok" = true ] || finish false "$key_id" "$payload_sha" "receipt signed by key $key_id, which is not in allowed-key-ids"
finish true "$key_id" "$payload_sha" ""
