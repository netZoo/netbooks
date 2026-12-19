# Production server config

These are the files that run the public JupyterHub at
[netbooks.networkmedicine.org](https://netbooks.networkmedicine.org).
They live on the production EC2 host at the paths in the table below.
This directory is the source of truth: change files here, never on the
server, and deploy them as described in
[Changing the server](#changing-the-server).

Local-development users running netbooks via Vagrant should look at
[`../vagrant/`](../vagrant/) instead.

| File in this dir | Path on EC2 |
|---|---|
| `jupyterhub.service` | `/etc/systemd/system/jupyterhub.service` |
| `jupyterhub_config.py` | `/home/ubuntu/jupyterhub_config.py` |
| `start_jupyterhub.sh` | `/home/ubuntu/start_jupyterhub.sh` (legacy; superseded by systemd unit but kept for manual debugging) |
| `add_netbooks_user.sh` | `/usr/local/bin/add_netbooks_user.sh` |
| `backup_jupyterhub_db.sh` | `/usr/local/bin/backup_jupyterhub_db.sh` (cron `/etc/cron.d/jupyterhub-backup` — **paused 2026-05-19**, uncomment the schedule line to re-enable) |
| `jupyterhub-backup.cron` | `/etc/cron.d/jupyterhub-backup` |
| `le-restart-jupyterhub.sh` | `/etc/letsencrypt/renewal-hooks/deploy/restart-jupyterhub.sh` |
| `journald-netbooks.conf` | `/etc/systemd/journald.conf.d/netbooks.conf` (2 GB cap on journal disk usage) |
| `chrony.conf` | `/etc/chrony/chrony.conf` (time source of the server's clock, see [Clock](#clock)) |
| `logrotate-jupyterhub` | `/etc/logrotate.d/jupyterhub` (rotates `/home/ubuntu/jupyterhub.log` weekly, `/var/log/jupyterhub-backup.log` monthly) |
| `clean_stale_singleuser_dirs.sh` | `/usr/local/bin/clean_stale_singleuser_dirs.sh` (sweeps stale `/run/jupyter-*-singleuser` from old sessions; wired as `ExecStartPre=` on the systemd unit) |
| `.netbooks_env.example` | template for `/home/ubuntu/.netbooks_env` (root:root 0400) |
| `templates/*.html` | `/etc/jupyterhub/templates/` (login page, and the banner in `page.html`; changes show without a restart) |
| `deploy.sh` | run on the server from the checkout, see below |
| `organize_data.sh` | run once on the server to put `/opt/data` in one folder per notebook, see below |

`/home/ubuntu/netbooks` on the server is a clone of this repository.
Each time a user's notebook server starts, the hub replaces their folder
with a fresh copy of its `netbooks/` folder.

## Changing the server

Every change goes through this repository. Nothing is edited or copied
onto the server by hand.

1. Change the file here and open a pull request.
2. After it is merged, run on the server:

   ```bash
   sudo /home/ubuntu/netbooks/server/deploy.sh
   ```

   It pulls `main` into `/home/ubuntu/netbooks` and installs the files
   in the table above that changed. Templates and `add_netbooks_user.sh`
   change at once. Notebook changes reach each user the next time their
   notebook server starts.
3. If `jupyterhub_config.py` or `jupyterhub.service` changed, restart
   the hub with `sudo systemctl restart jupyterhub`. This stops every
   running notebook server.

`deploy.sh` stops without changing anything if the checkout or an
installed file was edited on the server. Put that change in a pull
request first, or rerun with `--force` to overwrite it.
`deploy.sh --check` only reports differences and commits not deployed
yet.

The allow-list (on S3, changed with `add_netbooks_user.sh`) and the
secrets in `/home/ubuntu/.netbooks_env` are not in git.

## Operational basics

```bash
# Service control (replaces the old manual "nohup jupyterhub &" workflow)
sudo systemctl status jupyterhub
sudo systemctl restart jupyterhub
sudo journalctl -u jupyterhub -f          # live logs

# Add a GitHub user to the allow-list (applies within a minute)
add_netbooks_user.sh add <github-username>
add_netbooks_user.sh remove <github-username>
add_netbooks_user.sh list

# Manual backup (cron does this nightly)
/usr/local/bin/backup_jupyterhub_db.sh
```

## Secrets

`GITHUB_CLIENT_ID` and `GITHUB_CLIENT_SECRET` live in
`/home/ubuntu/.netbooks_env` (root:root, mode 0400). The systemd unit
loads them via `EnvironmentFile=`. The file is **not** tracked in
git — only `.netbooks_env.example` is.

Future improvement: migrate to AWS SSM Parameter Store or Secrets
Manager. Blocked today on the IAM user `benguebila@hsph.harvard.edu`
lacking `ssm:*` / `secretsmanager:*` permissions.

## Allow-list

The allow-list is `s3://netzoo/netbooks/netbooks_allowed_users.csv`
(one GitHub username per line under a `users` header, not tracked in
git; bucket versioning keeps its history). The
`S3AllowListGitHubOAuthenticator` defined in `jupyterhub_config.py`
checks the file for changes at most once a minute and matches names
case-insensitively, so adding or removing a user needs no hub restart.
The login-page count ("So far N researchers") follows the list the same
way. Edit it with `add_netbooks_user.sh`, which refuses usernames that
don't exist on GitHub.

If S3 can't be read, the hub keeps using the last list it loaded. After
a hub restart with S3 unreachable, only admins can log in until it comes
back.

Users don't need a Linux account: `SystemdSpawner.dynamic_users` runs
each server under a throwaway uid.

## Notebook data on the server

On netbooks (`runserver=1`) the notebooks read their data from
`/opt/data`. The data is not in git.

- `/opt/data/netZooPy/<notebook>/` and `/opt/data/netZooR/<notebook>/`
  hold the data of `netbooks/netZooPy/<notebook>.ipynb` and
  `netbooks/netZooR/<notebook>.ipynb`. The notebook's `ppath` is that
  folder.
- `/opt/data/shared/` holds the files that several notebooks read. Each
  of those notebooks has a link to the file in its own folder.

The data of a new notebook goes in a folder named after the notebook.
`organize_data.sh` moved the data into these folders, and
`organize_data.sh --undo` moves it back.

## Public tutorial data on S3

The notebooks download their data without AWS credentials, so those
files have to be public. Only what the tutorials use is public (bucket
policies set in December 2026):

- `netzoo`: `netbooks/netZooPy/<notebook>/` and
  `netbooks/netZooR/<notebook>/` hold the data of the 22 tutorials
  marked Open data on the welcome page. They have the same layout as
  `/opt/data`, and a file that several notebooks read is copied into
  each of their folders. Anyone can download and list these folders.
  With `runserver=0`, the Data cell at the top of the notebook downloads
  the files from its folder.
- `netzoo`: anyone can also download from `netZooR/tutorial_datasets/`,
  `netZooR/unittest_datasets/`, `netZooPy/tutorial_datasets/` and
  `netZooPy/unittest_datasets/`, the data of the netZooR and netZooPy
  vignettes and unit tests. No notebook reads from these folders: a
  notebook's figures are in its own folder under `netbooks/`.
- The older copies in `netbooks/` (`regPrior/`, `tissueeqtl/`, `bonobo/`,
  `cobrapy/`, `seahorse/`, `lungcancer/`, `luadsexdiffen/` and
  `tcganets/`) were deleted in December 2026. Their files are in the
  notebook folders above, and bucket versioning keeps the deleted
  versions.
- `granddb`: only the 11 files the tutorials use.
- The hub backups and the allow-list are refused to anyone outside the
  AWS account, even if the rules above are widened later.
- "Block public access" stays on for ACLs. Only bucket policies can make
  files public.

When an open-data notebook reads a new file, put the file in the
notebook's folder on the server and on S3, and add it to the `getdata`
call of the Data cell:

```bash
aws s3 cp /opt/data/netZooR/<notebook>/<file> s3://netzoo/netbooks/netZooR/<notebook>/<file>
```

Any other new tutorial file has to go in one of the folders above, or be
added to the bucket policy. Otherwise it downloads as 403.

```bash
aws s3api get-bucket-policy --bucket netzoo --query Policy --output text
```

## Backups

Daily tarballs of `jupyterhub.sqlite`, `jupyterhub_cookie_secret`, and
`jupyterhub_config.py` are uploaded to
`s3://netzoo/netbooks/backups/jhub-backup-YYYYMMDD-HHMMSS.tgz` (plus a
rolling `latest.tgz`). Anything older than 30 days is pruned.

To restore: `aws s3 cp s3://netzoo/netbooks/backups/latest.tgz -` and
unpack into `/home/ubuntu/`.

## Clock

The server's outbound rule only allows ports 80 and 443, so chrony cannot
reach Ubuntu's default NTP pools. By December 2026 the clock was 135 s
fast. `chrony.conf` is Ubuntu 20.04's file plus the Amazon Time Sync
Service at `169.254.169.123`, which the EC2 host serves and no outbound
rule blocks.

This chrony (3.5) reads its config only when it starts, and after a start
it steps the clock if it is more than a second off. So `deploy.sh` does
not restart it: it tells the running chronyd not to step and gives it the
`server` lines, and the clock is corrected gradually, about 12 s for each
second it is off. `chronyc tracking` shows what is left as "System time".

## TLS

Let's Encrypt cert at `/etc/letsencrypt/live/netbooks.networkmedicine.org/`.
Auto-renewal: `snap.certbot.renew.timer`. The deploy hook in
`/etc/letsencrypt/renewal-hooks/deploy/restart-jupyterhub.sh` restarts
the JupyterHub service when the cert is renewed, so HTTPS picks up the
new cert without manual intervention.
