#!/bin/bash
# Add or remove a GitHub user on the netbooks allow-list.
# The hub re-reads the list whenever it changes, so there is no restart.
#
# Usage:
#   add_netbooks_user.sh add <github-username>
#   add_netbooks_user.sh remove <github-username>
#   add_netbooks_user.sh list

set -euo pipefail

LIST=/etc/jupyterhub/netbooks_allowed_users.csv

# The list is root-owned, and the netbooks-add helpers call this over plain ssh.
if [[ $EUID -ne 0 ]]; then
  exec sudo -- "$0" "$@"
fi

[[ -f "$LIST" ]] || { echo "allow-list not found: $LIST"; exit 1; }

action="${1:-help}"
user="${2:-}"

in_list() {
  tail -n +2 "$LIST" | tr -d '\r' | grep -qixF -- "$1"
}

count() {
  tail -n +2 "$LIST" | grep -c . || true
}

replace_list() {  # new contents on stdin; atomic so the hub never reads half a file
  local tmp
  tmp=$(mktemp "$LIST.XXXXXX")
  cat > "$tmp"
  chmod 644 "$tmp"
  mv "$tmp" "$LIST"
}

exec 9>"$LIST.lock"
flock 9

case "$action" in
  add)
    [[ -z "$user" ]] && { echo "usage: $0 add <github-username>"; exit 2; }
    if [[ ! "$user" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,37}[A-Za-z0-9])?$ ]]; then
      echo "not a valid GitHub username: $user"
      exit 2
    fi
    if in_list "$user"; then
      echo "already in allow-list: $user"
      exit 0
    fi
    status=$(curl -s -o /dev/null -w '%{http_code}' -m 10 "https://api.github.com/users/$user" || true)
    if [[ "$status" == "404" ]]; then
      echo "no GitHub account named $user; nothing added"
      exit 1
    fi
    {
      cat "$LIST"
      if [[ -s "$LIST" && $(tail -c 1 "$LIST" | wc -l) -eq 0 ]]; then echo; fi
      echo "$user"
    } | replace_list
    echo "added $user ($(count) users total). They can log in right away."
    ;;
  remove)
    [[ -z "$user" ]] && { echo "usage: $0 remove <github-username>"; exit 2; }
    if ! in_list "$user"; then
      echo "not in allow-list: $user"
      exit 0
    fi
    { head -n 1 "$LIST"; tail -n +2 "$LIST" | tr -d '\r' | grep -vixF -- "$user" || true; } | replace_list
    echo "removed $user ($(count) users total)."
    ;;
  list)
    tail -n +2 "$LIST" | tr -d '\r' | grep . | sort -f || true
    ;;
  *)
    cat <<EOF
usage:
  $0 add <github-username>     - add user to the netbooks allow-list
  $0 remove <github-username>  - remove user
  $0 list                      - list current users (sorted)

The list is $LIST; the hub picks up changes on the next login.
EOF
    exit 2
    ;;
esac
