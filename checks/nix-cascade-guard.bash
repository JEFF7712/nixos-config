#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT
hash=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa

cat >"$tmpdir/nix" <<'STUB'
#!/usr/bin/env bash
[ "$NIX_STUB_FAIL" = 0 ] || exit 1
cat "$NIX_STUB_OUTPUT" >&2
STUB
chmod +x "$tmpdir/nix"

# $1 expected exit, $2 expected count, $3 label; names on stdin, one per line.
expect() {
  local rc=0 out
  {
    echo "these derivations will be built:"
    sed "s|.*|  /nix/store/$hash-&.drv|"
    echo "these 1 paths will be fetched (1.0 MiB download, 2.0 MiB unpacked):"
    echo "  /nix/store/$hash-fetched-1.0"
  } >"$tmpdir/dry"
  out=$(PATH="$tmpdir:$PATH" NIX_STUB_FAIL=${fail:-0} NIX_STUB_OUTPUT="$tmpdir/dry" \
    bash home/scripts/nix-cascade-guard .#x 2>&1) || rc=$?
  if [ "$rc" != "$1" ] || { [ -n "$2" ] && [[ "$out" != *": $2 packages to build"* ]]; }; then
    printf 'FAIL: %s (rc=%s)\n%s\n' "$3" "$rc" "$out" >&2
    exit 1
  fi
}

seq 1000 | sed 's/.*/&/; s/^/pkg-1./' | expect 10 1000 'a cascade of packages must refuse'
{
  seq 500 | sed 's/.*/unit-foo&.service/'
  seq 500 | sed 's/.*/pkg-1.&_fish-completions/'
  seq 500 | sed 's/.*/cargo-package-foo-1.&/'
  seq 500 | sed 's/.*/hm_config&/'
  echo claude-code-2.1.357
} | expect 0 1 'generated derivations must not count'
expect 0 0 'nothing to build must pass' </dev/null
fail=1 expect 2 '' 'a failed dry run must report an error' </dev/null

echo 'nix-cascade-guard ok'
