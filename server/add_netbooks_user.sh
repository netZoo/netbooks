#!/bin/bash
# Add or remove a GitHub user on the netbooks allow-list, the CSV file at
# s3://netzoo/netbooks/netbooks_allowed_users.csv. The hub checks the file for
# changes at most once a minute, so there is no restart.
#
# Usage:
#   add_netbooks_user.sh add <github-username>
#   add_netbooks_user.sh remove <github-username>
#   add_netbooks_user.sh list

set -euo pipefail

S3=s3://netzoo/netbooks/netbooks_allowed_users.csv

# Use ubuntu's AWS key even when run with sudo (sudo resets HOME).
export AWS_SHARED_CREDENTIALS_FILE="${AWS_SHARED_CREDENTIALS_FILE:-/home/ubuntu/.aws/credentials}"
export AWS_CONFIG_FILE="${AWS_CONFIG_FILE:-/home/ubuntu/.aws/config}"

action="${1:-help}"
user="${2:-}"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fetch() {  # current usernames -> $TMP/users (no header, blank lines or CRs)
  aws s3 cp --only-show-errors "$S3" "$TMP/list.csv"
  tail -n +2 "$TMP/list.csv" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' \
    | { grep . || true; } > "$TMP/users"
  if [[ ! -s "$TMP/users" ]]; then
    echo "the allow-list at $S3 came back empty; nothing changed" >&2
    exit 1
  fi
}

in_list() {
  grep -qixF -- "$1" "$TMP/users"
}

upload() {  # usernames on stdin -> S3, with the header and one copy of each name
  { echo users; awk '!seen[tolower($0)]++'; } > "$TMP/new.csv"
  aws s3 cp --only-show-errors --content-type text/csv "$TMP/new.csv" "$S3"
}

count() {
  tail -n +2 "$TMP/new.csv" | grep -c . || true
}

# One edit at a time on this machine (any user can lock the script itself).
exec 9<"$(readlink -f "$0")"
flock 9

case "$action" in
  add)
    [[ -z "$user" ]] && { echo "usage: $0 add <github-username>"; exit 2; }
    if [[ ! "$user" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,37}[A-Za-z0-9])?$ ]]; then
      echo "not a valid GitHub username: $user"
      exit 2
    fi
    fetch
    if in_list "$user"; then
      echo "already in allow-list: $user"
      exit 0
    fi
    status=$(curl -s -o /dev/null -w '%{http_code}' -m 10 "https://api.github.com/users/$user" || true)
    if [[ "$status" == "404" ]]; then
      echo "no GitHub account named $user; nothing added"
      exit 1
    fi
    { cat "$TMP/users"; echo "$user"; } | upload
    echo "added $user ($(count) users total). They can log in within a minute."
    ;;
  remove)
    [[ -z "$user" ]] && { echo "usage: $0 remove <github-username>"; exit 2; }
    fetch
    if ! in_list "$user"; then
      echo "not in allow-list: $user"
      exit 0
    fi
    { grep -vixF -- "$user" "$TMP/users" || true; } | upload
    echo "removed $user ($(count) users total)."
    ;;
  list)
    fetch
    sort -f "$TMP/users"
    ;;
  *)
    cat <<EOF
usage:
  $0 add <github-username>     - add user to the netbooks allow-list
  $0 remove <github-username>  - remove user
  $0 list                      - list current users (sorted)

The list is $S3; the hub picks up changes within a minute.
EOF
    exit 2
    ;;
esac
