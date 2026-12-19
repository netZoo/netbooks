#!/usr/bin/env bash
# Update the netbooks server from GitHub.
#
#   sudo /home/ubuntu/netbooks/server/deploy.sh           pull main and install
#   sudo /home/ubuntu/netbooks/server/deploy.sh --check   report only, change nothing
#   sudo /home/ubuntu/netbooks/server/deploy.sh --force   also overwrite installed
#                                                          files edited on the server
#
# Changes to the server go through the netZoo/netbooks repo: merge a pull
# request, then run this. It pulls main into /home/ubuntu/netbooks and copies
# the files in server/ to the paths listed in server/README.md. It stops if
# the checkout or an installed file was edited on the server by hand.
set -euo pipefail

REPO=/home/ubuntu/netbooks
MODE=${1:-}
case "$MODE" in
  "" | --check | --force) ;;
  *) echo "usage: $0 [--check | --force]" >&2; exit 2 ;;
esac
[ "$(id -u)" -eq 0 ] || { echo "Run it with sudo." >&2; exit 1; }
cd "$REPO"
git_() { sudo -u ubuntu -H git -C "$REPO" "$@"; }

# File in server/, installed path, mode. Templates are added in files().
STATIC="\
jupyterhub_config.py /home/ubuntu/jupyterhub_config.py 644
jupyterhub.service /etc/systemd/system/jupyterhub.service 644
start_jupyterhub.sh /home/ubuntu/start_jupyterhub.sh 755
add_netbooks_user.sh /usr/local/bin/add_netbooks_user.sh 755
backup_jupyterhub_db.sh /usr/local/bin/backup_jupyterhub_db.sh 755
clean_stale_singleuser_dirs.sh /usr/local/bin/clean_stale_singleuser_dirs.sh 755
jupyterhub-backup.cron /etc/cron.d/jupyterhub-backup 644
le-restart-jupyterhub.sh /etc/letsencrypt/renewal-hooks/deploy/restart-jupyterhub.sh 755
journald-netbooks.conf /etc/systemd/journald.conf.d/netbooks.conf 644
chrony.conf /etc/chrony/chrony.conf 644
logrotate-jupyterhub /etc/logrotate.d/jupyterhub 644"

files() {
  printf '%s\n' "$STATIC"
  for t in server/templates/*.html; do
    if [ -e "$t" ]; then
      echo "templates/${t##*/} /etc/jupyterhub/templates/${t##*/} 644"
    fi
  done
}

# Installed files that don't match the checkout.
differing() {
  files | while read -r src dst _; do
    cmp -s "server/$src" "$dst" || echo "$dst"
  done
}

if [ -n "$(git_ status --porcelain --untracked-files=no)" ]; then
  echo "Files in $REPO were edited on the server:" >&2
  git_ status --short --untracked-files=no >&2
  echo "Put the change in a pull request, then undo it here with: git -C $REPO checkout -- ." >&2
  exit 1
fi

drift=$(differing)
if [ -n "$drift" ]; then
  echo "Installed files that don't match git (edited on the server, or not deployed yet):" >&2
  sed 's/^/  /' <<<"$drift" >&2
  if [ "$MODE" != --force ]; then
    echo "Put the change in a pull request, or rerun with --force to overwrite them." >&2
    exit 1
  fi
fi

git_ fetch -q origin
if [ "$MODE" = --check ]; then
  echo "Server matches $(git_ log -1 --format='%h %s')."
  echo "Commits on GitHub not deployed yet: $(git_ rev-list --count HEAD..origin/main)"
  exit 0
fi

before=$(git_ rev-parse HEAD)
git_ merge -q --ff-only origin/main
git_ log --format='pulled %h %s' "$before..HEAD"

changed=$(files | while read -r src dst mode; do
  if ! cmp -s "server/$src" "$dst"; then
    mkdir -p "$(dirname "$dst")"
    install -o root -g root -m "$mode" "server/$src" "$dst"
    echo "$dst"
  fi
done)
if [ -z "$changed" ]; then
  echo "Installed files already match $(git_ log -1 --format='%h %s')."
  exit 0
fi
sed 's/^/updated /' <<<"$changed"

if grep -qx /etc/systemd/system/jupyterhub.service <<<"$changed"; then
  systemctl daemon-reload
fi
if grep -qx /etc/systemd/journald.conf.d/netbooks.conf <<<"$changed"; then
  systemctl restart systemd-journald
fi
if grep -qx /etc/chrony/chrony.conf <<<"$changed"; then
  # chronyd reads chrony.conf only when it starts, and after a start it steps
  # the clock if it is more than 1 s off (makestep). So chrony is not
  # restarted here. The running chronyd is told not to step, then given the
  # server lines, and it slews the clock: about 12 s for each second it is off.
  if chronyc makestep 1 0 >/dev/null 2>&1; then
    echo "chrony is not restarted. Its running chronyd gets the server lines of chrony.conf:"
    sed -n 's/^server[[:space:]][[:space:]]*//p' /etc/chrony/chrony.conf | while read -r src; do
      # $src is split on purpose: the options of the server are separate words.
      # shellcheck disable=SC2086
      echo "  chronyc add server $src: $(chronyc add server $src 2>&1 </dev/null || true)"
    done
    echo "It corrects the clock gradually, with no jump. What is left shows as System time in: chronyc tracking"
    echo "Other changes in chrony.conf wait for the next start of chrony."
  else
    echo "chronyd is not running. It reads the new chrony.conf when it starts."
  fi
fi
if grep -qxE '/home/ubuntu/jupyterhub_config.py|/etc/systemd/system/jupyterhub.service' <<<"$changed"; then
  echo "The hub's config changed. It takes effect after: sudo systemctl restart jupyterhub"
  echo "A restart stops every running notebook server."
fi
