#!/usr/bin/env bash
#
# ---------------------------------------------------------------------
# Path:         examples/loopback-web/scripts/teardown.sh
# Project:      disposable-lab-starter
# Description:  Undo setup.sh. lab.sh teardown runs this first, from the
#               module directory, and stops if it fails.
# Revision:     7 (asks the user manager where it loads the unit from on
#               every run, not only when the file is gone: a marked file
#               of this module's does not prove the loaded unit is this
#               module's, so a unit of the same name loaded from anywhere
#               else stops the script before anything is stopped, reset,
#               or removed)
#               6 (reads the marker with head -n 1, so a last line with
#               no line break is still read; with no unit file left, acts
#               only on a unit the user manager loads from this module's
#               path, written or with links resolved, and stops at one
#               defined anywhere else; reloads the user manager on every
#               run; clears a failed state only after checking there is
#               one, and stops when clearing it fails)
#               5 (counts a unit file as its own only when its first
#               line is the marker; removes no directories: the configuration
#               directories setup made stay, empty, and an old record of
#               them from Revision 4 is left alone)
#               4 (stops at a unit file that is a symbolic link; removes
#               the directories setup recorded making, when they are
#               empty)
#               3 (stops whenever the user manager cannot be
#               reached; leaves a unit file it did not write alone; checks
#               the removal and the reload)
# Updated:      December 2026
# Requires:     ss from iproute2, systemctl, and head and realpath from
#               GNU coreutils
# Usage:        bash scripts/teardown.sh   (from the module directory)
# Safe to run twice: each step checks before it acts, so a second run,
# or a run after a setup that stopped halfway, finishes cleanly. It
# stops, instead of reporting success, whenever it cannot check: no ss
# to look at the port, or a user manager it cannot reach.
# ---------------------------------------------------------------------

set -u;

unit_name="lab-web.service";
unit_file="${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user/${unit_name}";
unit_marker="# Written by the loopback-web lab module. Removed by its teardown.sh.";

if ! command -v ss > /dev/null 2>&1; then
    printf 'STOP: ss not found (install iproute2); cannot check port 8765 is free\n' >&2;
    exit 1;
fi;

# Without the user manager, "is-active" fails the same way for a unit
# that is stopped and for one nobody could ask about, so nothing below
# could be trusted.
user_manager_state="$(systemctl --user is-system-running 2> /dev/null)";
case "${user_manager_state}" in
    running|degraded) ;;
    *)
        printf 'STOP: the user manager is not reachable (%s), so lab-web.service cannot be checked\n' "${user_manager_state:-no answer}" >&2;
        exit 1
        ;;
esac;
if [ -L "${unit_file}" ]; then
    printf 'STOP: %s is a symbolic link; its target was not followed or removed. Inspect it before continuing\n' "${unit_file}" >&2;
    exit 1;
fi;
# setup writes the marker as the unit file's first line, so only a file
# whose first line is the marker counts as this module's. head reads a
# last line that has no line break, which read does not.
unit_is_ours=0;
if [ -e "${unit_file}" ]; then
    if [ ! -f "${unit_file}" ] || ! first_line="$(head -n 1 -- "${unit_file}")"; then
        printf 'STOP: %s is not a regular file this script can read; it was left alone\n' "${unit_file}" >&2;
        exit 1;
    fi;
    if [ "${first_line}" != "${unit_marker}" ]; then
        printf 'STOP: %s does not start with the marker line this module writes; it was left alone\n' "${unit_file}" >&2;
        exit 1;
    fi;
    unit_is_ours=1;
fi;
# The file being this module's is one fact; the unit the user manager has
# loaded being this module's is another. The manager is asked on every
# run where it loads the unit from. It is this module's when the manager
# names this module's path, as written or with links resolved (it
# resolves them), and also when this module's marked file is here and the
# manager names no file at all. Loaded from anywhere else, it is someone
# else's unit, and the script stops before it stops, resets, or removes
# anything. With no file and no path, the manager has nothing of ours.
file_is_ours="${unit_is_ours}";
unit_is_ours=0;
if ! fragment_path="$(systemctl --user show --property=FragmentPath --value "${unit_name}")"; then
    printf 'STOP: cannot ask the user manager about %s\n' "${unit_name}" >&2;
    exit 1;
fi;
if ! resolved_unit_file="$(realpath -m -- "${unit_file}")"; then
    printf 'STOP: cannot resolve the links in %s\n' "${unit_file}" >&2;
    exit 1;
fi;
if [ "${fragment_path}" = "${unit_file}" ] || [ "${fragment_path}" = "${resolved_unit_file}" ]; then
    unit_is_ours=1;
elif [ -n "${fragment_path}" ]; then
    if [ "${file_is_ours}" -eq 1 ]; then
        printf 'STOP: %s is loaded from %s, not from this module'"'"'s file %s; nothing was stopped or removed\n' "${unit_name}" "${fragment_path}" "${unit_file}" >&2;
    else
        printf 'STOP: %s is defined by %s, not by this module; it was left alone\n' "${unit_name}" "${fragment_path}" >&2;
    fi;
    exit 1;
elif [ "${file_is_ours}" -eq 1 ]; then
    unit_is_ours=1;
fi;

if [ "${unit_is_ours}" -eq 1 ] && systemctl --user is-active --quiet "${unit_name}"; then
    if ! systemctl --user stop "${unit_name}"; then
        printf 'STOP: could not stop %s\n' "${unit_name}" >&2;
        exit 1;
    fi;
    printf 'Stopped %s\n' "${unit_name}";
fi;

if [ -e "${unit_file}" ]; then
    if ! rm -f -- "${unit_file}" || [ -e "${unit_file}" ]; then
        printf 'STOP: could not remove %s\n' "${unit_file}" >&2;
        exit 1;
    fi;
    printf 'Removed %s\n' "${unit_file}";
fi;
# Every run reloads, so a run after a reload that failed finishes it.
if ! systemctl --user daemon-reload; then
    printf 'STOP: systemctl --user daemon-reload failed; run it, then this script again\n' >&2;
    exit 1;
fi;
# A unit that failed stays listed as failed until it is reset, and the
# snapshot's failed-unit section would report it. reset-failed exits
# nonzero when there is nothing to reset, so the failed state is checked
# first, and a reset that then fails stops the script.
if [ "${unit_is_ours}" -eq 1 ] && systemctl --user is-failed --quiet "${unit_name}"; then
    if ! systemctl --user reset-failed "${unit_name}"; then
        printf 'STOP: could not clear the failed state of %s\n' "${unit_name}" >&2;
        exit 1;
    fi;
    printf 'Cleared the failed state of %s\n' "${unit_name}";
fi;

if ! listener_lines="$(ss -H -l -n -t 'sport = :8765')"; then
    printf 'STOP: ss failed; cannot check port 8765 is free\n' >&2;
    exit 1;
fi;
if [ -n "${listener_lines}" ]; then
    printf 'STOP: something still listens on port 8765:\n%s\n' "${listener_lines}" >&2;
    exit 1;
fi;
printf 'loopback-web is gone: no unit file, nothing on port 8765\n';
exit 0;
