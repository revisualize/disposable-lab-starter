#!/usr/bin/env bash
#
# ---------------------------------------------------------------------
# Path:         examples/loopback-web/scripts/setup.sh
# Project:      disposable-lab-starter
# Description:  Start a small web server as a systemd user unit,
#               listening on 127.0.0.1 only. The example module for the
#               lab: one service, one port, one way back.
# Revision:     6 (reads the marker with head -n 1, as teardown does)
#               5 (publishes the unit with ln -T, so a directory at the
#               unit's name is refused too; checks the unit's mode is set;
#               makes the configuration directories it needs and leaves
#               them in place, with no record of them)
#               4 (never writes through a link; records each directory
#               it creates so teardown can remove it; checks the unit is
#               still active after it starts)
#               3 (stops when the unit does not start; leaves a
#               unit file it did not write alone)
# Updated:      December 2026
# Usage:        bash scripts/setup.sh      (from the module directory)
# Changes:      writes ~/.config/systemd/user/lab-web.service, creating
#               any of ~/.config, ~/.config/systemd, and
#               ~/.config/systemd/user that is missing; reloads the user
#               manager; starts the unit. Does not enable it, so it never
#               starts on its own at the next login. Teardown removes the
#               unit file and leaves those directories: they hold nothing
#               once it is gone, and the snapshot does not list empty
#               directories.
# ---------------------------------------------------------------------

set -u;

module_directory="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)";
config_directory="${XDG_CONFIG_HOME:-${HOME}/.config}";
unit_directory="${config_directory}/systemd/user";
unit_file="${unit_directory}/lab-web.service";
unit_marker="# Written by the loopback-web lab module. Removed by its teardown.sh.";
python_path="$(command -v python3 || true)";

if [ -z "${python_path}" ]; then
    printf 'STOP: python3 not found; stage it first: bash lab.sh stage loopback-web python3 --apply\n' >&2;
    exit 1;
fi;
user_manager_state="$(systemctl --user is-system-running 2> /dev/null)";
case "${user_manager_state}" in
    running|degraded) ;;
    *)
        printf 'STOP: the systemd user manager is not reachable (%s); run bash lab.sh preflight\n' "${user_manager_state:-no answer}" >&2;
        exit 1
        ;;
esac;
if [ -L "${unit_file}" ]; then
    printf 'STOP: %s is a symbolic link; it was not followed or changed. Inspect it before continuing\n' "${unit_file}" >&2;
    exit 1;
fi;
if [ -e "${unit_file}" ]; then
    first_line="";
    if [ -f "${unit_file}" ] && first_line="$(head -n 1 -- "${unit_file}")" && [ "${first_line}" = "${unit_marker}" ]; then
        printf 'STOP: %s is left from an earlier run; run scripts/teardown.sh first\n' "${unit_file}" >&2;
    else
        printf 'STOP: %s exists and was not written by this module; it was left alone\n' "${unit_file}" >&2;
    fi;
    exit 1;
fi;

# Each missing directory is made one at a time, and none may be a link.
for wanted_directory in "${config_directory}" "${config_directory}/systemd" "${unit_directory}"; do
    if [ -L "${wanted_directory}" ] || { [ -e "${wanted_directory}" ] && [ ! -d "${wanted_directory}" ]; }; then
        printf 'STOP: %s is a symbolic link or not a directory; it was left alone\n' "${wanted_directory}" >&2;
        exit 1;
    fi;
    [ -d "${wanted_directory}" ] && continue;
    if ! mkdir -- "${wanted_directory}"; then
        printf 'STOP: cannot create %s\n' "${wanted_directory}" >&2;
        exit 1;
    fi;
done;
# The unit is written under a temporary name and published with ln -T,
# which refuses any existing name, a link or a directory included, so
# nothing is written through or into.
if ! temporary_unit="$(mktemp "${unit_directory}/.lab-web.XXXXXX")"; then
    printf 'STOP: cannot write in %s\n' "${unit_directory}" >&2;
    exit 1;
fi;
if ! cat > "${temporary_unit}" <<UNIT
${unit_marker}
[Unit]
Description=loopback-web lab module (127.0.0.1:8765)

[Service]
ExecStart=${python_path} -m http.server 8765 --bind 127.0.0.1 --directory ${module_directory}/configuration/site
Restart=no
UNIT
then
    rm -f -- "${temporary_unit}";
    printf 'STOP: cannot write %s\n' "${unit_file}" >&2;
    exit 1;
fi;
if ! chmod 0644 -- "${temporary_unit}"; then
    rm -f -- "${temporary_unit}";
    printf 'STOP: cannot set the mode of the unit file\n' >&2;
    exit 1;
fi;
if ! ln -T -- "${temporary_unit}" "${unit_file}"; then
    rm -f -- "${temporary_unit}";
    printf 'STOP: %s appeared while setup ran; it was left alone\n' "${unit_file}" >&2;
    exit 1;
fi;
rm -f -- "${temporary_unit}";

if ! systemctl --user daemon-reload; then
    printf 'STOP: systemctl --user daemon-reload failed; run scripts/teardown.sh to remove the unit file\n' >&2;
    exit 1;
fi;
if ! systemctl --user start lab-web.service; then
    printf 'STOP: lab-web.service did not start; see journalctl --user -u lab-web.service, then run scripts/teardown.sh\n' >&2;
    exit 1;
fi;
sleep 1;
# A start that succeeds can still be followed by a crash.
if ! systemctl --user is-active --quiet lab-web.service; then
    printf 'STOP: lab-web.service started but is not active a second later; see journalctl --user -u lab-web.service, then run scripts/teardown.sh\n' >&2;
    exit 1;
fi;
systemctl --user --no-pager status lab-web.service | head -n 5;
printf 'Started. Check it with: bash scripts/check.sh\n';
