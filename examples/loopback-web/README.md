# loopback-web

An example module, filled in, for the disposable lab. It runs Python's
built-in web server as a systemd user unit on 127.0.0.1, port 8765, and
gives it a setup, a check, and a teardown. Copy it into a module of the
same name to try the whole cycle; see the repository README.

## Objective

Start a service that only this host can reach, prove it answers, prove
it listens nowhere else, and then remove it completely.

## What this module may change

| Change | How it is undone |
|---|---|
| `curl` and `python3`, if missing, through `bash lab.sh stage loopback-web curl python3 --apply` | Purged by `bash lab.sh teardown loopback-web --apply`, unless they were already installed |
| `~/.config/systemd/user/lab-web.service`, written by `scripts/setup.sh` | Removed by `scripts/teardown.sh` |
| A running `lab-web.service` and its listener on 127.0.0.1:8765 | Stopped by `scripts/teardown.sh` |
| Files under this directory | Archived to the evidence directory, then removed, by teardown |

## What it must not change

Anything outside this host. The server binds to 127.0.0.1, so nothing
off this host can connect, and the unit is started, never enabled, so it
does not come back at the next login.

## How success is proven

`bash scripts/check.sh` prints two PASS lines: the page answers on
127.0.0.1:8765, and port 8765 listens on 127.0.0.1 only. After teardown,
`bash lab.sh verify` shows no `lab-web.service` in the user unit files
and no listener on port 8765.

## Procedure

From this module's directory:

```sh
bash scripts/setup.sh;
bash scripts/check.sh;
```

`bash lab.sh teardown loopback-web --apply` runs `scripts/teardown.sh`
for you, then purges what the module staged.

## Evidence

Record what you did in `evidence/log.md` as you go.
