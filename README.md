# disposable-lab-starter

[![ci](https://github.com/revisualize/disposable-lab-starter/actions/workflows/ci.yml/badge.svg)](https://github.com/revisualize/disposable-lab-starter/actions/workflows/ci.yml)
[![test](https://github.com/revisualize/disposable-lab-starter/actions/workflows/test.yml/badge.svg)](https://github.com/revisualize/disposable-lab-starter/actions/workflows/test.yml)
[![shellcheck](https://github.com/revisualize/disposable-lab-starter/actions/workflows/shellcheck.yml/badge.svg)](https://github.com/revisualize/disposable-lab-starter/actions/workflows/shellcheck.yml)
[![bash-compat](https://github.com/revisualize/disposable-lab-starter/actions/workflows/bash-compat.yml/badge.svg)](https://github.com/revisualize/disposable-lab-starter/actions/workflows/bash-compat.yml)
[![mutation](https://github.com/revisualize/disposable-lab-starter/actions/workflows/mutation.yml/badge.svg)](https://github.com/revisualize/disposable-lab-starter/actions/workflows/mutation.yml)
[![markdown-lint](https://github.com/revisualize/disposable-lab-starter/actions/workflows/markdown-lint.yml/badge.svg)](https://github.com/revisualize/disposable-lab-starter/actions/workflows/markdown-lint.yml)
[![links](https://github.com/revisualize/disposable-lab-starter/actions/workflows/links.yml/badge.svg)](https://github.com/revisualize/disposable-lab-starter/actions/workflows/links.yml)
[![content-policy](https://github.com/revisualize/disposable-lab-starter/actions/workflows/content-policy.yml/badge.svg)](https://github.com/revisualize/disposable-lab-starter/actions/workflows/content-policy.yml)
[![license: all rights reserved](https://img.shields.io/badge/license-all%20rights%20reserved-lightgrey)](LICENSE)

One Bash script, `lab.sh`, for running small Linux labs on a WSL2 distribution you can throw away (tested end to end on Ubuntu 24.04, in WSL2 and in a Hyper-V virtual machine).

The simplest way to end a lab is to delete the distribution and import a clean copy of it again. `lab.sh` adds what that reset cannot give you: a record of what the host looked like before the lab, a module directory per exercise, packages installed per module and recorded, and a teardown you can check. `verify`, which `close` runs at the end, compares the host with the record taken at the start and lists each difference in the sections it records. Use it when you want to know what an exercise changed, or to undo one exercise and keep the rest of the lab.

It is written for people building their first labs, and for anyone who has had a "lab" turn into a workstation full of half-removed services nobody remembers installing.

The write-up is on [revisualized.com](https://revisualized.com/projects/disposable-lab-starter), with the **Disposable Lab Field Guide** to keep open while you work: building the dedicated distribution, WSL settings, what "local only" means on WSL2, writing a module, keeping evidence, reading the comparison, troubleshooting, and sheets to print. It is a [PDF](https://revisualized.com/downloads/revisualized.com_disposable_lab_field_guide.pdf).

## The idea in four lines

1. The lab runs somewhere you can delete: a dedicated WSL2 distribution or a virtual machine.
2. Before anything changes, the host is recorded (`init`), so "back to normal" has a definition.
3. Each exercise is a module with a record of the packages installed for it and its own teardown script for everything else it changes.
4. When the lab is done, either throw the distribution away and import the clean copy, or tear the module down and let `verify` compare the host with that record and print each difference it can see.

## Two ways to end a lab

| | Reset the distribution | Tear down and verify |
|---|---|---|
| What you run | `wsl --unregister`, then `wsl --import` from the clean copy (field guide section 13) | `bash lab.sh teardown <module> --apply` for each module, `bash lab.sh verify` whenever you want a comparison, and `bash lab.sh close --apply` after the last module is down |
| What it removes | Everything inside the distribution, whatever installed it | What the module's own teardown script undoes, and the packages `lab.sh` recorded for it |
| What you learn | Nothing about what changed | Each difference from the baseline in the sections `lab.sh` records |
| What you must do first | Copy out the evidence directory, the lab home, and anything else you want to keep | Nothing; teardown archives the module into the evidence directory |
| Best for | Ending any lab, and the choice when in doubt; anything `lab.sh` cannot see, such as an apt source, a container, or a file under `/etc` | Taking one module out while the others stay; showing that an exercise left nothing behind in the sections it records, for a lab whose every change `lab.sh` records or a module's own teardown script undoes |

You do not have to tear modules down before a reset. Tearing down first adds a final comparison to your evidence; a reset without it is still a complete reset.

## Before you start: where the lab runs

A lab is where you break things on purpose, so it belongs on a system whose loss costs you nothing. On Windows, that is a WSL2 distribution made for the lab, separate from the one you use every day. On anything else, it is a virtual machine you can roll back to a snapshot or rebuild.

`lab.sh` cannot tell whether a distribution is your everyday one. `preflight` warns when the distribution has a default name such as `Ubuntu-24.04`, because that is usually the one people use for everything else.

### Make a dedicated WSL2 distribution

If WSL itself is not installed yet, install it alone first, from PowerShell opened as administrator, and restart Windows: `wsl --install --no-distribution;` (field guide section 3.1 covers this, and an older WSL that came with Windows). Then, in PowerShell on Windows:

```powershell
wsl --update;
wsl --install Ubuntu-24.04 --name disposable-lab;
```

`--name` installs a distribution under a name of your choosing, whether or not you already have others; it is documented in [Canonical's Ubuntu on WSL guide](https://documentation.ubuntu.com/wsl/latest/howto/manage-and-configure/). If your WSL rejects it, `wsl --update` brings it to a release that has it. The first start asks you to create a user. Then, inside the new distribution, confirm systemd is running:

```sh
systemctl is-system-running;
```

`running` or `degraded` means systemd is up. Microsoft documents systemd as the default for the current Ubuntu release installed with `wsl --install`. If it shows anything else, add these lines to `/etc/wsl.conf`, run `wsl --terminate disposable-lab` in PowerShell, wait about eight seconds, and open the distribution again ([Microsoft: Use systemd to manage Linux services with WSL](https://learn.microsoft.com/en-us/windows/wsl/systemd)):

```ini
[boot]
systemd=true
```

With two copies of Ubuntu, both prompts look alike. Section 3.4 of the [field guide](https://revisualized.com/downloads/revisualized.com_disposable_lab_field_guide.pdf) gives the commands that put the distribution's name, such as `[disposable-lab]`, at the start of your prompt, so you can tell at a glance which one you are typing into.

`wsl --terminate disposable-lab` stops only the lab. `wsl --shutdown` stops every running WSL distribution and the WSL 2 virtual machine they share, Docker's included, so use it only when a change to `.wslconfig` needs it.

### Keep a clean copy to reset to

A fresh distribution with your user and systemd working is worth keeping as an export to reset to. Section 3.7 of the [field guide](https://revisualized.com/downloads/revisualized.com_disposable_lab_field_guide.pdf) has the two PowerShell blocks for it. The first exports the distribution and refuses to replace an export or record already there. The second imports that export under a throwaway name, checks that it starts as your own user, removes the copy, and records the export's sha256. Until that test import passes, treat the export as unproven.

Resetting the whole distribution deletes everything inside it, evidence included. Section 13 of the field guide gives the order: copy what you want to keep to Windows with the block that checks the copy, and only then run the reset block, which checks the export against its sha256 record before it removes anything. Tearing down modules and closing the lab first is optional; it adds a final comparison to what you copy.

`lab.sh` works one level finer than that: it takes a module out of the lab and checks what is left. The clean copy is for when you want the whole distribution back.

### Get the starter into the lab

Clone it into your Linux home directory, not under `/mnt/c`. Microsoft recommends keeping files on the Linux file system when you work from a Linux shell ([Working across file systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems)), and Linux permissions behave there the way the scripts expect. A folder in your home directory that is a link to `/mnt/c` counts as `/mnt/c`: preflight resolves links and warns.

```sh
cd ~;
git clone https://github.com/revisualize/disposable-lab-starter.git;
cd disposable-lab-starter;
```

Every script is run as `bash name.sh`. That works whether the file kept its executable bit or lost it, which a copy through Windows or a web upload can drop.

## The lab cycle

The walkthrough uses the example module in `examples/loopback-web`: a small web server that runs as a systemd user unit and listens on 127.0.0.1 only. Output below is from a constructed host; your values will differ.

### 1. Check the host

```sh
bash lab.sh preflight;
```

```text
PREFLIGHT (read-only; nothing on this host is changed)
PASS  not root               running as lab-user
PASS  lab paths              LAB_HOME=/home/lab-user/disposable-lab LAB_EVIDENCE_DIRECTORY=/home/lab-user/disposable-lab-evidence
PASS  distribution           ubuntu 24.04
PASS  commands               all required commands found
PASS  architectures          native architecture only
PASS  platform               WSL2, distribution disposable-lab
PASS  dedicated distribution disposable-lab
PASS  systemd                systemd is the service manager
PASS  system state           running
PASS  user manager           running
PASS  lab on Linux disk      /home/lab-user/disposable-lab
PASS  free space             947 GiB free under /home/lab-user
PASS  package lists          present
PASS  sudo                   found (needed only for stage --apply and teardown --apply)
PASS  baseline               none yet; bash lab.sh init records one
PREFLIGHT: 15 pass, 0 warn, 0 fail
```

Each WARN line says what to do about it. A FAIL means stop: the host is missing something the lab depends on, or the run would land somewhere unsafe, such as running as root.

### 2. Record the baseline and create the lab

```sh
bash lab.sh init;
```

`init` takes the baseline snapshot first, before the lab home exists, so the baseline describes the host without the lab. It refuses to run if a baseline already exists, and it never overwrites one. To start over, move the old evidence directory aside yourself; `init` wants an empty one. It also stops in a distribution with a default name such as `Ubuntu` or `Ubuntu-24.04`, which is usually the one you use every day; if that distribution really is disposable, run `bash lab.sh init --allow-default-name`.

### 3. Create a module

```sh
bash lab.sh module new loopback-web;
cp -R examples/loopback-web/. ~/disposable-lab/modules/loopback-web/;
```

A new module has `configuration`, `documentation`, `evidence`, `scripts`, and `state` directories, a README with the questions to answer before it changes anything, and an evidence log. The `cp` replaces that README with the example's filled-in one and adds its scripts.

### 4. Install what the module needs

Look first, then apply:

```sh
bash lab.sh stage loopback-web curl python3;
bash lab.sh stage loopback-web curl python3 --apply;
```

Without `--apply`, `stage` asks apt what it would install (`apt-get -s`, which needs no root) and changes nothing. With `--apply`, it asks apt the same question first and refuses an install that would remove any package, since teardown could not put it back. Both of the module's package records must be readable before anything is installed. Then it runs `sudo apt-get install`, compares the installed package list before and after, and records every package present after that was absent before, dependencies included, in the module's `state/staged_packages.txt`. If a package was installed before and is gone after, though the simulation showed no removal, `stage` names it and exits 1; the comparison shows that it went, not what removed it. A package that was already installed when you stage it is added by nobody this time: if this module recorded adding it on an earlier stage, teardown still purges it, and otherwise it is recorded as requested and teardown leaves it alone. If apt-get reports success and a package you asked for is still missing, `stage` names it and exits 1; what apt added is recorded first, unless an earlier message says the record could not be written. If apt fails partway, whatever it did install is still recorded, as long as the package list can be read afterwards, and a half-installed package counts as installed. If the list cannot be read, `stage` exits 1 and names the packages to check by hand.

### 5. Do the work

```sh
cd ~/disposable-lab/modules/loopback-web;
bash scripts/setup.sh;
bash scripts/check.sh;
```

```text
PASS  the page answers on 127.0.0.1:8765
PASS  port 8765 listens on 127.0.0.1 only
```

Write down what you did as you go, in `evidence/log.md`.

### 6. Tear the module down

```sh
cd ~/disposable-lab-starter;
bash lab.sh teardown loopback-web;
bash lab.sh teardown loopback-web --apply;
```

The first command prints the plan; the second carries it out, in this order, stopping at the first step that fails:

1. Asks apt (`apt-get -s purge`) what purging the module's recorded packages would remove, and refuses, before anything changes, if that includes anything outside the record.
2. Runs the module's own `scripts/teardown.sh`, which undoes what only the module knows about: here, the user unit and its listener.
3. Checks the purge again, then purges. A package another module still needs stays installed, and its record moves to that module. Afterwards it checks that apt removed nothing outside the plan.
4. Copies the whole module directory into the evidence directory and checks the copy, file by file, by sha256.
5. Removes the module directory.

The comparison with the baseline is a separate step: run `bash lab.sh verify` afterwards, or let `close` run it.

If apt says the purge would also remove a package something else on the host needs, the refusal names it. To leave one of the module's packages installed on purpose, add `--keep` and its name; teardown keeps it, and anything apt says it needs, records the choice in the module's teardown log, and `verify` lists it afterwards as added.

### 7. Close the lab and verify

```sh
bash lab.sh close --apply;
```

`close` removes the now-empty lab home and runs `verify`, which takes a new snapshot and compares it with the baseline:

```text
COMPARE baseline.snapshot (2026-11-21T18:02:11Z) with 20261121T184530Z_verify.snapshot (2026-11-21T18:45:30Z)
[packages] no change
  ~ tzdata 2026a-0ubuntu0.24.04 -> 2026b-0ubuntu0.24.04 (version change; not counted)
[listeners] no change
[units-enabled-system] no change
[units-enabled-user] no change
[units-failed-system] no change
[units-failed-user] no change
[user-unit-files] no change
[cron-user] no change
[groups] no change
[lab-home] no change
RESULT: MATCH in all 10 sections compared
VERIFY: this host matches the baseline in the 10 of 10 sections both snapshots could read.
  This covers only what those sections record; version changes are shown above and left out of the count.
```

When something was left behind, `verify` names it:

```text
[listeners] DIFFERS: 1 added, 0 removed
  + tcp 0.0.0.0:8765  (wildcard address, wider than loopback)
```

## Extending the lab with your own work

A module is a directory for one exercise, made by `bash lab.sh module new <name>`. What goes in it is yours: an application, a service, configuration, test data. The field guide's section 8 gives the module contract and a teardown skeleton.

- **Packages.** Install them with `bash lab.sh stage <module> <package>... --apply` when you want `lab.sh` to record them and remove them at teardown. A package that dpkg tracks but `stage` did not install, such as one from `apt-get` by hand or a `.deb`, still works; `verify` shows it as a new package, and teardown leaves it in place. A newer version of a package already there counts as a version change, and packages from `pip`, `npm`, or a downloaded archive are outside the snapshot: remove those in the module's teardown script, or reset.
- **Services.** Run them as systemd user units from the module, as the example does, and stop and remove them in the module's `scripts/teardown.sh`.
- **Changes outside the snapshot.** An apt source, a file under `/etc`, a container image, a firewall rule: `verify` cannot see these, so either undo them in the module's teardown script or plan to reset the distribution.
- **Several modules at once.** Each keeps its own package record. A package two modules both requested stays installed until the last of them is torn down, and `--keep` leaves a recorded package installed on purpose.

## What a snapshot covers, and what it cannot see

| Section | What it records | How |
|---|---|---|
| `packages` | Installed packages and versions | `dpkg-query`, installed state only |
| `listeners` | Listening TCP and UDP addresses and ports | `ss -H -l -n -t -u` |
| `units-enabled-system`, `units-enabled-user` | Enabled systemd units | `systemctl [--user] list-unit-files --state=enabled` |
| `units-failed-system`, `units-failed-user` | Units in the failed state | `systemctl [--user] list-units --failed` |
| `user-unit-files` | Files in your systemd user directory, enabled or not | `find ~/.config/systemd/user` |
| `cron-user` | Your crontab, without comments | `crontab -l` |
| `groups` | Your group memberships in the group database | `id -Gn <your name>` |
| `lab-home` | Whether the lab home exists, and its modules | the lab home itself |

It cannot see a file a module wrote outside its own directory, an edit to a file under `/etc`, a system user it created, a running process that listens on nothing, a container, a firewall rule, or anything on the Windows side. A module that makes such a change has to undo it in its own `scripts/teardown.sh`. `verify` reports a match only for what it can see.

When a section cannot be read, such as the user unit lists on a host where the user manager is unreachable, the snapshot records the reason instead of an empty list. An empty list would claim "nothing here", and a failed read proves nothing of the kind. When both snapshots have a section unreadable, the comparison lists it as not compared; when only one does, that counts as a compared section and a difference, because something changed, so the result is `DIFFERS` with exit 1. The `RESULT` line counts how many sections it actually compared. When every section is unreadable in both snapshots, there is nothing to compare: `compare`, `verify`, and `close` print `RESULT: NOTHING COMPARED: no section could be read in both snapshots` and exit 2. Revision 10 reported `MATCH in all 0 sections compared` with exit 0 there; Revision 11 changes that verdict, and one result of `stage`: an apt-get that exits 0 with a requested package still missing.

This is the rule the author's other tools follow, written once for all of them: what could not be read is reported and never counts as agreement; a run that checked nothing never reports success; a partial result says what it left out. [baseline-drift-reporter](https://github.com/revisualize/baseline-drift-reporter) and [preflight-check](https://github.com/revisualize/preflight-check) stop or fail rather than skip a section they cannot capture or a check they cannot verify. `lab.sh` skips one kind, a section unreadable in both snapshots, so a lab host without systemd, `ss`, or cron still compares what it can read, and its output names every section it left out.

`lab.sh` keeps its own preflight, snapshot, comparison, and temporary-file code on purpose. baseline-drift-reporter stops a whole run when one section cannot be captured, which suits a nightly check of a trusted host and would stop a lab without systemd before it compared anything; [script-reliability-library](https://github.com/revisualize/script-reliability-library) needs Bash 4.3, and `lab.sh` runs on 4.2; and one self-contained script needs no second repository installed beside it. What the tools share is the rule, its words, and the exit codes below.

Package version changes are printed and left out of the count. A host that installs its own updates changes versions while the lab runs, and what the lab has to account for is which packages exist. Changes to the kernel, OS release, and platform lines are noted the same way.

## Commands

| Command | Changes | Notes |
|---|---|---|
| `bash lab.sh preflight` | Nothing | Exit 1 on any FAIL |
| `bash lab.sh init [--allow-default-name]` | Creates the evidence directory, the baseline, and the lab home | Refuses if a baseline, a lab home, or a used evidence directory exists, and on a default distribution name unless told otherwise |
| `bash lab.sh module new <name>` | One new module directory | Name: 3 to 40 lowercase letters, digits, and hyphens, starting with a letter and ending with a letter or digit |
| `bash lab.sh module list` | Nothing | |
| `bash lab.sh stage <module> <package>... [--apply]` | With `--apply`: installs and records packages | Uses sudo for the install only |
| `bash lab.sh teardown <module> [--keep <package>]... [--apply]` | With `--apply`: undoes the module | Uses sudo for the purge only; `--keep` leaves a recorded package installed |
| `bash lab.sh close [--apply]` | With `--apply`: removes the empty lab home, then verifies | Refuses while modules remain or unknown files are present |
| `bash lab.sh verify` | Writes one new snapshot | Compares it with the baseline |
| `bash lab.sh snapshot [label]` | Writes one new snapshot | |
| `bash lab.sh compare <a> <b>` | Nothing | Any two snapshots |

Exit codes: 0 means success, or no differences for `compare` and `verify`. 1 means a check failed, differences were found, or `lab.sh` refused an unsafe step. A refusal stops the command at that step; an `--apply` command may already have finished earlier steps, and its output says which. 2 means a usage error, that `lab.sh` cannot trust its inputs, or, for `compare`, `verify`, and `close`, that every section was unreadable in both snapshots.

`LAB_HOME` (default `~/disposable-lab`) and `LAB_EVIDENCE_DIRECTORY` (default `~/disposable-lab-evidence`) move the two directories. Each must be an absolute path without whitespace, `.`, `..`, or a trailing slash, and neither may sit inside the other.

## Safety rules built into lab.sh

- Run it as yourself. Every command that writes refuses to run as root, and `lab.sh` asks for sudo itself only for the apt step.
- `stage`, `teardown`, and `close` change nothing without `--apply`.
- It deletes only directories it made. The lab home carries a marker file written by `init`, each module carries one written by `module new`, and nothing is removed without its marker. Symbolic links are refused, including a marker, a package record, or a module's `evidence` or `state` directory that is a link. A package record that your group or others can write is refused too.
- Each step a guard depends on is checked as a whole, not only its last command. A package record is read once, byte for byte, and a read that fails partway is never taken for a short record. A listing that fails, or a module directory that cannot be searched, stops the command instead of being read as "no modules". A path under a directory you cannot search is never called absent.
- `close` removes the lab home with `rmdir`, which only removes empty directories, and refuses first if anything inside is something it never made. If the last step fails, it tries to put the marker and the modules directory back and says whether that worked.
- A purge is checked with `apt-get -s purge` before the module's own teardown script runs and again before the purge, and refused if it would remove anything outside the module's record. The check is a forecast, so teardown also compares the package list after the purge and stops if apt removed anything outside the plan.
- Snapshots and logs are written to a private temporary file and published with `ln -T`, which refuses any existing name, a link or a directory included. A snapshot is never overwritten and never half written under its final name. Up to nine snapshots, or nine logs of one kind, in the same second get `-2` to `-9`; a tenth is refused before anything changes.
- After apt runs, `stage` and `teardown` record what changed before they decide whether they succeeded. If apt's output could not all be written to the log, the command says so and exits 1, and teardown keeps the module so it can be run again and recorded in full.
- The evidence directory and its subdirectories are made readable only by you, and snapshots are written that way, even when the directories already existed.
- Teardown copies a module into the evidence directory and checks every file of the copy by sha256 before it removes anything; a name or link target with a line break is refused, because it could make two different trees list alike. The evidence directory itself is never deleted. If `init` cannot make the lab home after writing its baseline, it removes what it made and then that baseline, so the next `init` can run; if it cannot remove what it made, it keeps the baseline and says to move both aside.
- `close` checks that the baseline can be read before it removes anything, since it ends with `verify`.

## Known limitations

- Debian and Ubuntu only: packages are read with `dpkg-query` and installed with `apt-get`.
- Packages are tracked by name, so `lab.sh` needs a distribution with only its native architecture: while `dpkg --print-foreign-architectures` prints anything, preflight fails and `stage` and `teardown` refuse, because `libfoo:amd64` and `libfoo:i386` would share one name. dpkg prints nothing when it cannot read its own list of architectures, so a snapshot also marks its packages section unavailable while any installed package is of an architecture other than the native one or `all`, and `stage` and `teardown` refuse then too.
- A package is staged by its own name. When `apt-get` would install a different package for a name (a virtual package such as `awk`) or nothing at all, `stage` refuses, so a record never names something that is no package.
- The user unit section records file names one per line. A name with a line break, or one that would read as part of the snapshot format (such as `[packages]`), makes that section unavailable rather than recorded wrongly; so does a user unit directory that is a broken link, a file, or under a directory you cannot search.
- A module that changes something outside the snapshot's sections has to undo it in its own `scripts/teardown.sh`; see the table above. A match covers only those sections. The user unit section lists file names, not their contents, so a module that edits an existing unit file in place has to restore and check it itself.
- Anything else that installs or removes packages while `stage --apply` runs, such as unattended upgrades, can change what `stage` records as added. apt holds a lock while it works, so the two never run at the same moment, but one can finish between the before and after lists.
- `verify` compares the host with one moment in time. A change made and undone between snapshots leaves nothing to find.
- `lab.sh` is written for one person using their own account, with nothing else changing the lab home or the evidence directory while a command runs. It does not defend against another process racing it, and a module's own scripts run as you and can change anything you can.
- The example module's setup makes `~/.config/systemd/user` if it is missing, and its teardown leaves that directory in place, empty. The snapshot does not list empty directories.
- A full cycle has run on Ubuntu 24.04 with systemd, in dedicated WSL2 distributions on two computers and in a Hyper-V virtual machine; see Evidence. It has yet to run on a Debian release.

## Evidence

`bash test/run_all_tests.sh` runs the test suite: 229 tests in Bash, using the ordinary Linux tools `lab.sh` itself needs, each on a scratch host built from stand-ins for `apt-get`, `dpkg`, `dpkg-query`, `sudo`, `systemctl`, `ss`, `crontab`, `df`, `cp`, `ln`, `mv`, `rmdir`, and `curl` in `test/shim/`. The example module's scripts run against the same stand-ins, including a full lab cycle with it. Its apt stand-in models dependencies, so the suite reproduces a purge that reaches past a module's record, a package shared between modules, a failed install that left packages behind, and an apt run that reports success without removing anything. The stand-ins never touch the real package system.

As a check on the tests themselves, `bash test/mutation_controls.sh` first proves the untouched suite passes, then puts 235 registered defects back into copies of `lab.sh` and the example scripts one at a time, such as a guard removed, a failed read recorded as an empty list, a hash failure taken for a match, a dry run that installs, or a port check that passes without `ss`, and requires a named test to fail for each. In the sandbox, on `lab.sh` Revision 11 with passwordless sudo, 229 of 229 tests pass with none skipped, and all 235 defects are caught. Where sudo asks for a password, the one test that runs `lab.sh` as real root is skipped, and so is the one defect only that test can catch: in the sandbox without passwordless sudo, 228 tests pass with one skipped, and 234 defects are caught with one skipped.

With the real commands, on Ubuntu 24.04 without systemd, a full cycle ran as an ordinary user. `apt-get -s purge` refused the purge of a module recorded as having added `jq`, `libjq1`, and `libonig5`, because on that host `yq` depends on `jq` and `php8.3-mbstring` depends on `libonig5`. A unit file left in the user unit directory after teardown showed up in `verify`.

On the lab workstation, in a distribution made with `wsl --install Ubuntu-24.04 --name disposable-lab` (WSL 3.0.3, Ubuntu 24.04.5, systemd 255, Bash 5.2), the example module ran the whole cycle: preflight, init, staging `curl`, `python3`, and `jq` (three packages added, two recorded as already present), the service on 127.0.0.1:8765, a mid-lab `verify` that found the lab's eight differences in four sections (three packages, one listener, one user unit file, and three lines in the lab-home section), teardown, and `close`, which reported a match in all 10 sections. The same cycle passed again on `lab.sh` Revision 2 later that day, after shellcheck 0.11 on the same machine found evidence directories made with `mkdir -p -m 0700`, which sets the mode only on the last directory it creates. Revision 3 added a test for each change it made and ran the same full cycle in that distribution, back to a match in all 10 sections. Revision 4 spells the setting names and the module's directory names out in full. In November 2026, on WSL 3.0.5, Revision 4 ran the same cycle there: the same eight differences mid-lab and a match in all 10 sections after close. The same month, the suite passed under Bash 4.2, 4.3, 4.4, 5.0, 5.1, 5.2, and 5.3, each built from its GNU release tarball the way the `bash-compat` workflow builds it, in a throwaway Ubuntu 24.04 distribution, with the one test that needs passwordless sudo skipped. Revision 5 makes preflight resolve links before it checks for a Windows drive, so a lab under a home folder linked to `/mnt/c` is warned about. Later that month Revision 5 ran the same cycle back to a match, its preflight warned on the workstation for a lab under a real link to `/mnt/c`, and its 114 tests passed under the same seven Bash builds, the same one skipped. Revision 6 fixes what a second review found: a hash that failed while the archive check still passed, package records that could not be read and were treated as empty or replaced, a log that could be written through a link, a crontab whose lines changed order, and others, each with a test that fails on Revision 5. In December 2026 Revision 6 ran the same full cycle back to a match in all 10 sections, its preflight warned on the workstation for a lab under a real link to `/mnt/c`, and its suite of 139 tests ran under the same seven Bash builds, 138 passing and the same one skipped. That run's shellcheck also caught two tests reading a snapshot with `ls | head`; both now read it through a glob. Revision 7 fixes what a third review found: steps whose failure was hidden because only their last command was checked, among them a package listing whose sort failed and was read as empty after a purge, a log published into a directory, a module nobody could search being left out of the purge plan, and a header that failed to write while apt ran anyway. Each has a test that fails on Revision 6. In December 2026 an earlier build of Revision 7 ran the same full cycle on the workstation, back to a match in all 10 sections. Revision 8 fixes what a fourth review found: a line of a snapshot or a package listing that failed to write while a later line succeeded, a package record or the module listing read only in part, another module's state directory linked outside the lab and written to by a teardown, package records that a default ACL left writable by the group, and a command that printed only a line break being read as an empty list. Each has a test that fails on Revision 7. In December 2026 Revision 8 ran the same full cycle on the workstation, back to a match in all 10 sections, and its suite passed under the same seven Bash builds. Revision 9 fixes what a fifth review found: a package listing, an apt simulation, or a command's output read only in part and taken as complete, after which a teardown could remove a module whose package was still installed; a name apt installs as a different package; two architectures of one package sharing a name; a linked user unit directory recorded as empty; a snapshot published without its time; and a close that put back an empty marker. Each has a test that fails on Revision 8. In December 2026, on the workstation, shellcheck 0.11 found nothing in Revision 9, the same full cycle came back to a match in all 10 sections, and its suite passed under the same seven Bash builds and the distribution's own Bash, 213 tests: 212 passed, 1 skipped, under each; the harness caught 214 of the 215 defects, the one skipped being the defect only the root test can catch. Revision 10 fixes what a sixth review found: `mapfile` can stop partway through a line and still succeed, which keeps the count of lines Revision 9 checked, so each list is now joined again and compared with the text it came from; the purge plan, a record merge, and `init`'s look at the evidence directory still read three lists without that check; an installed package of a second architecture was recorded under its name alone; a user unit directory that was a broken link or out of sight was recorded as empty, and a unit file named `[packages]` produced a baseline that `close` could not read; the lab and module markers could be written without a time; a teardown log said "archived" before the copy was made; and `close` reported a marker lost that was still in place. Each has a test that fails on Revision 9. In December 2026, on the lab workstation, shellcheck 0.11.0 found nothing in Revision 10; the suite reported 227 tests: 226 passed, 1 skipped, under the distribution's own Bash and each of Bash 4.2, 4.3, 4.4, 5.0, 5.1, 5.2, and 5.3; the harness caught 232 of the 233 defects, the one skipped being the defect only the root test can catch; and the full cycle in the dedicated distribution (Ubuntu 24.04.5, systemd 255.4, Bash 5.2.21) came back to a match in all 10 sections. Later that month, on a second computer, Revision 10 ran the same cycle twice more. In a Hyper-V virtual machine (Ubuntu 24.04.5, systemd 255.4, Bash 5.2.21) it came back to a match in all 10 sections; `curl`, `python3`, and `jq` came with that installation, so nothing was staged or purged there. In a new dedicated distribution under WSL 2.6.3 it staged `jq`, `libjq1`, and `libonig5`, found the same eight differences in four sections mid-lab, purged all three, and came back to a match in all 10 sections. Those runs used the repository as it stood before this README recorded them; shellcheck, the suite, and the harness then ran again on that repository, with the same counts. Revision 11 refuses a comparison in which every section was unreadable in both snapshots, which Revision 10 reported as a match in all 0 sections, and makes `stage` exit 1, naming the package, when apt-get exits 0 with a requested package still missing, which Revision 10 reported as success; each has a new test that fails on Revision 10. In December 2026, on the lab workstation, shellcheck 0.11.0 found nothing in Revision 11; the suite reported 229 tests: 228 passed, 1 skipped, under the distribution's own Bash and each of the same seven Bash builds; the harness caught 234 of the 235 defects, the one skipped being the defect only the root test can catch; and the full cycle in the dedicated distribution, where `stage` added `jq`, `libjq1`, and `libonig5` and found every requested package installed, came back to a match in all 10 sections. The two runs on the second computer used Revision 10, with every section readable in both snapshots and every requested package installed, the paths Revision 11 leaves as they were.

## Requirements

Bash 4.2 or newer, on Debian or Ubuntu with only its native architecture enabled, with `dpkg`, `dpkg-query`, `apt-get`, `ss` (from iproute2), `cmp` (from diffutils), `find` and `xargs` (from findutils), and from GNU coreutils `id`, `date`, `cat`, `sort`, `cp`, `mv` and `ln` (for `-T`), `rm`, `rmdir`, `mkdir`, `chmod`, `tail`, `tee`, `tr`, `mktemp`, `df`, `sha256sum`, and `realpath`. Preflight checks for each one. `sudo` for `stage --apply` and `teardown --apply`. systemd is optional; without it, the unit sections are recorded as unreadable. The example module also uses `python3` and `curl`, and its teardown uses `head` and `realpath`.

## Continuous integration

Each badge above is its own GitHub Actions workflow in `.github/workflows/`. Every workflow runs on each push and pull request, can be re-run by hand from the Actions tab, and links to its run history.

| Workflow | A green badge means |
|---|---|
| [`ci`](https://github.com/revisualize/disposable-lab-starter/actions/workflows/ci.yml) | The test suite passed, shellcheck found nothing at style severity, and the publishing rules hold. |
| [`test`](https://github.com/revisualize/disposable-lab-starter/actions/workflows/test.yml) | `bash test/run_all_tests.sh` passed as an ordinary user with no test skipped, including the one that needs sudo to run `lab.sh` as root. |
| [`shellcheck`](https://github.com/revisualize/disposable-lab-starter/actions/workflows/shellcheck.yml) | Every shell script and test stand-in parses with `bash -n` and has no shellcheck findings at style severity. |
| [`bash-compat`](https://github.com/revisualize/disposable-lab-starter/actions/workflows/bash-compat.yml) | The suite passed under Bash 4.2, 4.3, 4.4, 5.0, 5.1, 5.2, and 5.3, each built from its GNU release tarball and checked against its recorded sha256. |
| [`mutation`](https://github.com/revisualize/disposable-lab-starter/actions/workflows/mutation.yml) | Every listed defect, put back one at a time, made a named test fail. |
| [`markdown-lint`](https://github.com/revisualize/disposable-lab-starter/actions/workflows/markdown-lint.yml) | Every Markdown file passes markdownlint. |
| [`links`](https://github.com/revisualize/disposable-lab-starter/actions/workflows/links.yml) | Every link the workflow checks, in every Markdown file, resolved on the latest run. It also runs weekly, because a link can break with no commit here. |
| [`content-policy`](https://github.com/revisualize/disposable-lab-starter/actions/workflows/content-policy.yml) | Every tracked file meets the publishing rules: UTF-8, LF line endings, no em dashes, scripts documented as `bash name.sh`, and "server" or "host" for a machine. |

A badge reports the latest run of those checks. What the tool needs on your own host is listed under Requirements.

## License

See [LICENSE](LICENSE). All rights reserved, with one permission: you may clone this repository and run its code in a lab of your own, as the project page and field guide describe.
