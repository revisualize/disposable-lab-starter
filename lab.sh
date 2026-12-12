#!/usr/bin/env bash
#
# ---------------------------------------------------------------------
# Path:         lab.sh
# Filename:     lab.sh
# Project:      disposable-lab-starter
# Description:  Set up, record, and tear down a disposable Linux lab on a
#               dedicated WSL2 distribution or virtual machine, and show
#               whether the host went back to the state it was in before
#               the lab existed.
# Status:       lab-tested: full cycle run on Ubuntu 24.04 with systemd
#               255 in a dedicated WSL2 distribution (October 2026); the
#               test suite runs with stand-in commands
# Revision:     11 (two results that could claim more than was checked:
#               compare, and so verify and close, refuses with exit 2
#               when no section could be read in both snapshots, where
#               Revision 10 reported a match in all 0 sections; and
#               stage looks for every package it was asked to install
#               once apt-get is done, and exits 1 naming any apt-get left
#               uninstalled while exiting 0. A section that could not be
#               read is reported and never counts as agreement, a run
#               that checked nothing never reports success, a partial
#               comparison still names the sections it left out, and an
#               install is judged by what is installed)
#               10 (a list is accepted only when its lines put back
#               together give the text that was read, so a read that
#               stops partway through a line is refused like one that
#               stops between lines; the purge plan, a record merge, and
#               init's look at the evidence directory read their lists
#               that way too; the packages section is unavailable when
#               an installed package is of another architecture; a user
#               unit directory that is a broken link, not a directory,
#               or out of sight is unavailable, never empty; a unit file
#               name that reads as snapshot structure makes its section
#               unavailable, and a snapshot is parsed before it is
#               published; the lab and module markers need a clock
#               reading; a teardown whose clock cannot be read marks its
#               log incomplete; the log says the archive started, not
#               that it finished; close checks that its marker was
#               removed before it says what it put back; stage names a
#               package it did not record without saying when it came)
#               9 (every list lab.sh parses, from apt, dpkg-query, ss,
#               systemctl, crontab, or a file it wrote, is read in full or
#               refused, so a short read never passes for a short list; a
#               name apt-get would install as another package is refused;
#               the lab records native-architecture packages only, and
#               refuses a dpkg with foreign architectures enabled; a linked
#               user unit directory is followed, and a unit file name with
#               a line break makes that section unavailable; standard error
#               is read back in full; a snapshot needs a clock reading and
#               a successful read of its end marker; a log line whose clock
#               cannot be read says so and marks the log incomplete; close
#               reads its marker before it removes anything and says
#               exactly what it put back; a failed module script with lost
#               output reports both; a dry run checks both records)
#               8 (every line a collector, the module listing, or a
#               snapshot writes is checked, not only the last; a package
#               record is read back whole or refused; a sibling module's
#               state directory is checked before it is read or written;
#               module new sets its records to 0640 itself, whatever the
#               umask or a default ACL would give; a command whose output
#               cannot be captured, or that prints only a line break, is
#               never read as an empty list; sorting for display never
#               changes the list that is recorded; stage reads both of its
#               records before it creates its log; a log, snapshot, or
#               archive name needs a clock reading; a refusal says whether
#               a module script ran, and that the log is incomplete when it
#               is; close says what it could not put back; preflight checks
#               every command the script runs)
#               7 (each step a guard depends on is checked as a whole,
#               not only its last command: package records are read,
#               merged, and published in checked steps; collectors that
#               fail mark their section unavailable; a module directory
#               that cannot be searched stops the command; a path that
#               cannot be looked up is never called absent; logs and
#               snapshots are published with ln -T; output that cannot be
#               written to a log is reported, after the package changes
#               are recorded; archives are compared as files, and a name
#               with a line break is refused; failed init removes the
#               baseline it wrote; each run keeps its temporary files in
#               one private directory that the exit trap removes whole)
#               6 (every read, write, and listing that a guard depends on
#               is checked: archive hashes, package records, the modules
#               directory, the evidence directory, and module files; logs
#               are created without following a link; paths are compared
#               after links are resolved; the crontab's line order is
#               recorded; a purge that would install, and an install that
#               removed a package, are reported)
#               5 (preflight resolves links before it checks for a lab or
#               evidence directory on a Windows drive)
#               4 (setting names spelled out in full: LAB_EVIDENCE_DIRECTORY,
#               LAB_LIBRARY_ONLY, LAB_SYSTEMD_RUN_DIRECTORY,
#               LAB_APT_LISTS_DIRECTORY)
#               3 (evidence files and directories private even
#               when they exist; snapshots published atomically; every
#               writing command refuses root; init stops on a default
#               distribution name and on a used evidence directory;
#               installs that remove packages refused; checked record
#               writes; archive compared by content; close keeps its
#               marker until the lab home is gone; teardown checks the
#               purge before the module script runs; --keep; failed-unit
#               lists read only unit names)
# Updated:      December 2026
# Requires:     Bash 4.2 or newer; Debian or Ubuntu (dpkg, dpkg-query,
#               apt-get), with only the native architecture enabled;
#               ss from iproute2; cmp from diffutils; find and xargs from
#               findutils; and from GNU coreutils: id, date, cat, sort,
#               cp, mv, ln, rm, rmdir, mkdir, chmod, tail, tee, tr,
#               mktemp, df, sha256sum, realpath (ln -T and mv -T)
# Scope:        written for one person using their own account on a lab
#               host, with nothing else changing the lab home or the
#               evidence directory while a command runs. Within that,
#               every read, write, and listing a guard depends on is
#               checked. It does not defend against another process
#               racing it, and a module's own scripts run as you and can
#               change anything you can
# Included by:  standalone command line tool; sourceable for testing
# ---------------------------------------------------------------------
#
# Usage:
#   bash lab.sh preflight
#   bash lab.sh init [--allow-default-name]
#   bash lab.sh module new <name>
#   bash lab.sh module list
#   bash lab.sh stage <module> <package>... [--apply]
#   bash lab.sh teardown <module> [--keep <package>]... [--apply]
#   bash lab.sh close [--apply]
#   bash lab.sh verify
#   bash lab.sh snapshot [label]
#   bash lab.sh compare <snapshot_a> <snapshot_b>
#
# Run it as yourself, never with sudo. Only two steps need root, and they
# ask for it themselves through sudo: installing packages (stage --apply)
# and purging them (teardown --apply).
#
# What each command changes:
#   preflight, module list, compare   nothing
#   snapshot, verify                  write one new file in the evidence
#                                     directory; never overwrite one
#   init                              the evidence directory, the baseline
#                                     snapshot, and the lab home
#   module new                        one new directory under the lab home
#   stage --apply                     installs packages with apt-get and
#                                     records every package present after
#                                     the install that was absent before
#   teardown --apply                  runs the module's own teardown script,
#                                     purges the packages it recorded,
#                                     archives the module, removes it
#   close --apply                     removes the empty lab home
#
# Without --apply, stage, teardown, and close print what they would do
# and change nothing. The evidence directory is never deleted by this
# script: tearing the lab down must not destroy the record of it.
#
# Exit codes:
#   0  success; for compare and verify, no differences
#   1  a check failed, differences were found, or the script refused an
#      unsafe step. A refusal stops the command at that step; an --apply
#      command may already have finished earlier steps, and its output
#      says which
#   2  usage error, or the script cannot trust its inputs (bad path,
#      unreadable snapshot, missing command)
#
# Environment:
#   LAB_HOME                lab directory (default: ~/disposable-lab)
#   LAB_EVIDENCE_DIRECTORY  evidence directory (default: ~/disposable-lab-evidence)
#   LAB_LIBRARY_ONLY        set to 1 to source the functions without running
#   Test-only overrides, so the suite can describe a host it is not on:
#   LAB_OS_RELEASE_FILE, LAB_KERNEL_RELEASE_FILE, LAB_SYSTEMD_RUN_DIRECTORY,
#   LAB_APT_LISTS_DIRECTORY, and LAB_TEST_AS_ROOT=1, which can only make the
#   root refusal fire (it never lets root through)
#

set -u;

lab_script_revision="11";
lab_snapshot_format="2";
lab_home="${LAB_HOME:-${HOME}/disposable-lab}";
lab_evidence_directory="${LAB_EVIDENCE_DIRECTORY:-${HOME}/disposable-lab-evidence}";
lab_os_release_file="${LAB_OS_RELEASE_FILE:-/etc/os-release}";
lab_kernel_release_file="${LAB_KERNEL_RELEASE_FILE:-/proc/sys/kernel/osrelease}";
lab_systemd_run_directory="${LAB_SYSTEMD_RUN_DIRECTORY:-/run/systemd/system}";
lab_apt_lists_directory="${LAB_APT_LISTS_DIRECTORY:-/var/lib/apt/lists}";
lab_marker_name=".disposable-lab";
module_marker_name=".lab-module";

# The sections of a snapshot, in the order they are written and compared.
lab_snapshot_sections=(
    packages
    listeners
    units-enabled-system
    units-enabled-user
    units-failed-system
    units-failed-user
    user-unit-files
    cron-user
    groups
    lab-home
);

lab_temporary_files=();

# ---------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------

say() {
    printf '%s\n' "$*";
};

fail() {
    printf 'ERROR: %s\n' "$*" >&2;
};

utc_now() {
    date -u +%Y-%m-%dT%H:%M:%SZ;
};

utc_stamp() {
    date -u +%Y%m%dT%H%M%SZ;
};

# make_temporary_file [directory]
#
# Creates a temporary file, sets made_temporary_file to its path, and
# registers it so the exit trap removes it if the run is interrupted.
# Without a directory, the file goes in this run's own private directory,
# which the exit trap removes whole: a file made inside $( ), where the
# list is a copy the trap never sees, is removed with it. A file made in
# a named directory (to be published there with ln or mv) must be made
# directly, never inside $( ).
made_temporary_file="";
lab_run_directory="";
lab_run_process="";
make_temporary_file() {
    local temporary_directory="${1:-${lab_run_directory:-${TMPDIR:-/tmp}}}";
    made_temporary_file="$(mktemp "${temporary_directory}/.lab_temporary.XXXXXX")" || return 1;
    lab_temporary_files+=("${made_temporary_file}");
    return 0;
};

# new_evidence_log <directory> <prefix>
#
# Creates <directory>/<prefix>_<UTC time>.log for a new record and sets
# made_log_file to it. The file is made private under a temporary name and
# published with ln -T, like a snapshot, so an existing name, a link or a
# directory included, is never written through or into; a second log in
# the same second gets -2 to -9.
made_log_file="";
new_evidence_log() {
    local log_directory="${1}";
    local log_prefix="${2}";
    local base_name candidate_file attempt=1 temporary_file name_stamp;
    made_log_file="";
    # The name carries the time; a clock that cannot be read gives no name.
    if ! name_stamp="$(utc_stamp)" || [ -z "${name_stamp}" ]; then
        return 1;
    fi;
    make_temporary_file "${log_directory}" || return 1;
    temporary_file="${made_temporary_file}";
    base_name="${log_directory}/${log_prefix}_${name_stamp}";
    while [ "${attempt}" -le 9 ]; do
        if [ "${attempt}" -eq 1 ]; then
            candidate_file="${base_name}.log";
        else
            candidate_file="${base_name}-${attempt}.log";
        fi;
        if ln -T -- "${temporary_file}" "${candidate_file}" 2> /dev/null; then
            rm -f -- "${temporary_file}";
            made_log_file="${candidate_file}";
            return 0;
        fi;
        attempt=$((attempt + 1));
    done;
    rm -f -- "${temporary_file}";
    return 1;
};

# append_evidence <file> <format> [arguments...]
#
# Appends one formatted entry to a log. A failed write sets
# evidence_write_failed, so a command that has already changed the host
# can finish recording what changed and still report that its log is
# incomplete, instead of stopping halfway or calling itself successful.
evidence_write_failed=0;
append_evidence() {
    local evidence_file="${1}";
    shift;
    # shellcheck disable=SC2059  # the format is always a literal in this script.
    if ! printf "$@" >> "${evidence_file}"; then
        evidence_write_failed=1;
        return 1;
    fi;
    return 0;
};

# note_incomplete_log <file>
#
# Says that the log is incomplete when any write to it failed. Every
# return after a log exists goes through this, so a refusal for one
# reason never hides that its own record is short.
note_incomplete_log() {
    [ "${evidence_write_failed}" -eq 1 ] || return 0;
    fail "${1} is incomplete: some of what this run did could not be written to it";
    return 0;
};

# sorted_display <name>...
#
# Prints the names sorted, on one line, for messages and logs. The list
# it was given is never changed: if the sort fails or gives back fewer
# names than it was given, the names are printed as they came.
sorted_display() {
    local sorted_text;
    local -a sorted_list=();
    if sorted_text="$(set -o pipefail; printf '%s\n' "$@" | LC_ALL=C sort)" && [ -n "${sorted_text}" ]; then
        mapfile -t sorted_list <<< "${sorted_text}";
        if [ "${#sorted_list[@]}" -eq "$#" ]; then
            printf '%s\n' "${sorted_list[*]}";
            return 0;
        fi;
    fi;
    printf '%s\n' "$*";
    return 0;
};

# text_to_lines <text>
#
# Fills text_lines with the lines of the text, a line break being the
# separator, and returns 0; returns 1 when the lines read back are not
# the text. A loop of read stops at the first failed read as if it were
# the end, and mapfile can stop partway through a line and still return
# 0, so every list a guard or a snapshot depends on is split here: the
# count of lines is checked against the count of line breaks, and the
# lines joined again must give back the text exactly. The text comes
# from $( ), which drops trailing line breaks; a text that still ends in
# one gets an empty last line.
text_lines=();
text_to_lines() {
    local line_breaks joined_text newline=$'\n';
    text_lines=();
    [ -n "${1}" ] || return 0;
    line_breaks="${1//[!${newline}]/}";
    mapfile -t text_lines <<< "${1}" || return 1;
    [ "${#text_lines[@]}" -eq "$(( ${#line_breaks} + 1 ))" ] || return 1;
    printf -v joined_text '%s\n' "${text_lines[@]}" || return 1;
    [ "${joined_text%"${newline}"}" = "${1}" ] || return 1;
    return 0;
};

# directory_is_empty <directory>
#
# Returns 0 when the directory has no entries, 1 when it has some, and 2
# when it cannot be listed: a directory that cannot be read is never
# taken for an empty one.
directory_is_empty() {
    local first_entry;
    first_entry="$(find "${1}" -mindepth 1 -maxdepth 1 -print -quit)" || return 2;
    [ -z "${first_entry}" ];
};

# make_private_directories <directory>...
#
# Makes the evidence directory and each directory named, readable only by
# you, whether they are new or already there. mkdir -p -m sets the mode
# only on the last directory it creates, so each one is made and set on
# its own. A path that is a symbolic link, is not a directory, or belongs
# to someone else is refused rather than changed.
make_private_directories() {
    local directory_path;
    for directory_path in "${lab_evidence_directory}" "$@"; do
        if [ -L "${directory_path}" ] || { [ -e "${directory_path}" ] && [ ! -d "${directory_path}" ]; }; then
            fail "${directory_path} is a symbolic link or not a directory; evidence goes only in a real directory";
            return 2;
        fi;
        if [ ! -d "${directory_path}" ] && ! mkdir -p -- "${directory_path}"; then
            fail "cannot create ${directory_path}";
            return 2;
        fi;
        if [ ! -O "${directory_path}" ]; then
            fail "${directory_path} belongs to another user; evidence must be yours";
            return 2;
        fi;
        if ! chmod 0700 -- "${directory_path}"; then
            fail "cannot make ${directory_path} private (chmod 0700 failed)";
            return 2;
        fi;
    done;
    return 0;
};

# refuse_root <command>
#
# Every command that writes refuses to run as root: the lab and its
# evidence belong to your own user, and root-owned files in them would
# break the next run. LAB_TEST_AS_ROOT=1 lets the suite prove each
# refusal without sudo; it can only add a refusal, never remove one.
refuse_root() {
    if [ "${EUID}" -eq 0 ] || [ "${LAB_TEST_AS_ROOT:-0}" = "1" ]; then
        fail "do not run ${1} as root: the lab and its evidence belong to your own user";
        return 0;
    fi;
    return 1;
};

remove_temporary_files() {
    local temporary_file;
    for temporary_file in ${lab_temporary_files[@]+"${lab_temporary_files[@]}"}; do
        rm -f -- "${temporary_file}";
    done;
    lab_temporary_files=();
    # Only the process that made the run directory removes it, and only
    # when it is still a real directory with the name this run gave it.
    if [ -n "${lab_run_directory}" ] && [ "${BASHPID}" = "${lab_run_process}" ] \
        && [[ "${lab_run_directory}" == */.lab_temporary.* ]] && [ -d "${lab_run_directory}" ] && [ ! -L "${lab_run_directory}" ]; then
        rm -rf -- "${lab_run_directory}";
        lab_run_directory="";
    fi;
};

# run_capture <command> [arguments...]
#
# Runs a command once and keeps its standard output, the first line of
# its standard error that is not blank, and its exit status apart, in
# captured_output, captured_error, and captured_status. Keeping them
# apart matters: a warning printed on standard error must never be read
# as data. Both streams go to files first. captured_output_present and
# captured_error_present are 1 when that stream held anything at all,
# a lone line break included, so silence is never inferred from what is
# left after the shell drops trailing line breaks. A command whose
# output cannot be captured or read back never ran as far as anyone can
# tell, so it gets status 125 and a reason, never an empty answer.
run_capture() {
    local output_file error_file error_line error_text command_status="";
    captured_output="";
    captured_error="";
    captured_output_present=0;
    captured_error_present=1;
    captured_status=125;
    if ! make_temporary_file; then
        captured_error="could not create a temporary file";
        return 0;
    fi;
    output_file="${made_temporary_file}";
    if ! make_temporary_file; then
        rm -f -- "${output_file}";
        captured_error="could not create a temporary file";
        return 0;
    fi;
    error_file="${made_temporary_file}";
    # The braces run in this shell, so command_status is set only when the
    # command ran: a redirection that fails runs nothing inside them.
    { "$@"; command_status="$?"; } > "${output_file}" 2> "${error_file}";
    if [ -z "${command_status}" ]; then
        rm -f -- "${output_file}" "${error_file}";
        captured_error="could not capture the output of ${1}";
        return 0;
    fi;
    if ! captured_output="$(cat -- "${output_file}")"; then
        rm -f -- "${output_file}" "${error_file}";
        captured_output="";
        captured_error="could not read back the output of ${1}";
        return 0;
    fi;
    # Standard error is read back the same way: a file that cannot be read,
    # or is gone, says nothing about whether the command was silent.
    if ! error_text="$(cat -- "${error_file}")" || ! text_to_lines "${error_text}"; then
        rm -f -- "${output_file}" "${error_file}";
        captured_output="";
        captured_error="could not read back the error output of ${1}";
        return 0;
    fi;
    [ ! -s "${output_file}" ] || captured_output_present=1;
    [ -s "${error_file}" ] || captured_error_present=0;
    for error_line in ${text_lines[@]+"${text_lines[@]}"}; do
        if [[ "${error_line}" =~ [^[:space:]] ]]; then
            captured_error="${error_line}";
            break;
        fi;
    done;
    rm -f -- "${output_file}" "${error_file}";
    captured_status="${command_status}";
    return 0;
};

# read_os_release_field <field>
#
# Prints one field of os-release without sourcing the file, so nothing
# in it is ever executed.
read_os_release_field() {
    local wanted_field="${1}";
    local release_line field_value;
    [ -r "${lab_os_release_file}" ] || return 1;
    while IFS= read -r release_line || [ -n "${release_line}" ]; do
        case "${release_line}" in
            "${wanted_field}="*)
                field_value="${release_line#*=}";
                field_value="${field_value#\"}";
                field_value="${field_value%\"}";
                printf '%s\n' "${field_value}";
                return 0
                ;;
        esac;
    done < "${lab_os_release_file}";
    return 1;
};

# platform_description
#
# Prints "wsl2", "wsl1", or "not-wsl", from the kernel release string.
# WSL2 kernels carry "microsoft-standard-WSL2"; WSL1 reports a release
# ending in "-Microsoft".
platform_description() {
    local kernel_release="";
    [ -r "${lab_kernel_release_file}" ] && IFS= read -r kernel_release < "${lab_kernel_release_file}";
    case "${kernel_release}" in
        *[Mm]icrosoft-standard-WSL2*|*WSL2*) printf 'wsl2\n' ;;
        *-Microsoft) printf 'wsl1\n' ;;
        *[Mm]icrosoft*) printf 'wsl2\n' ;;
        *) printf 'not-wsl\n' ;;
    esac;
};

systemd_is_running() {
    # sd_booted(3): systemd is the service manager when this directory exists.
    [ -d "${lab_systemd_run_directory}" ];
};

# ---------------------------------------------------------------------
# Paths and names
# ---------------------------------------------------------------------

# lab_path_problem <label> <path>
#
# Prints why a configured path cannot be used and returns 1, or returns
# 0 and prints nothing. The script deletes things under the lab home,
# so the rules are strict on purpose.
lab_path_problem() {
    local path_label="${1}";
    local path_value="${2}";
    if [ -z "${path_value}" ]; then
        printf '%s is empty\n' "${path_label}";
        return 1;
    fi;
    case "${path_value}" in
        /*) ;;
        *)
            printf '%s must be an absolute path: %s\n' "${path_label}" "${path_value}";
            return 1
            ;;
    esac;
    if [[ "${path_value}" =~ [[:space:]] ]]; then
        printf '%s must not contain whitespace: %s\n' "${path_label}" "${path_value}";
        return 1;
    fi;
    if [[ "${path_value}/" == *"/./"* || "${path_value}/" == *"/../"* || "${path_value}" == *"//"* || "${path_value}" == */ ]]; then
        printf '%s must be a plain path without ., .., //, or a trailing /: %s\n' "${path_label}" "${path_value}";
        return 1;
    fi;
    if [ "${path_value}" = "${HOME}" ]; then
        printf '%s must not be your home directory itself: %s\n' "${path_label}" "${path_value}";
        return 1;
    fi;
    return 0;
};

# resolve_configured_path <path>
#
# Prints the path with every link in its existing part resolved. The
# longest part that exists is resolved with realpath -e, and the missing
# rest is added back; that rest holds no links, because it does not
# exist yet. A component that cannot be looked up (a parent you cannot
# search) is no proof that the rest is missing, so that returns 1.
resolve_configured_path() {
    local wanted_path="${1}";
    local existing_part="${1}" missing_part="" resolved_part shorter_part;
    case "${wanted_path}" in
        /*) ;;
        *)
            printf 'cannot resolve %s: it is not an absolute path\n' "${wanted_path}";
            return 1
            ;;
    esac;
    while [ ! -e "${existing_part}" ] && [ ! -L "${existing_part}" ]; do
        shorter_part="${existing_part%/*}";
        [ -n "${shorter_part}" ] || shorter_part="/";
        # Each step drops one component; a step that drops none would
        # loop forever, so it stops instead.
        if [ "${shorter_part}" = "${existing_part}" ]; then
            printf 'cannot resolve %s\n' "${wanted_path}";
            return 1;
        fi;
        missing_part="/${existing_part##*/}${missing_part}";
        existing_part="${shorter_part}";
    done;
    if [ -n "${missing_part}" ] && { [ ! -d "${existing_part}" ] || [ ! -x "${existing_part}" ]; }; then
        printf 'cannot look inside %s, so the links in %s cannot all be resolved\n' "${existing_part}" "${wanted_path}";
        return 1;
    fi;
    if ! resolved_part="$(realpath -e -- "${existing_part}" 2> /dev/null)" || [ -z "${resolved_part}" ]; then
        printf 'cannot resolve the links in %s (realpath failed)\n' "${wanted_path}";
        return 1;
    fi;
    [ "${resolved_part}" != "/" ] || resolved_part="";
    printf '%s%s\n' "${resolved_part}" "${missing_part}";
    return 0;
};

# check_lab_configuration
#
# Both paths must be usable, and neither may sit inside the other:
# removing the lab must never remove the evidence, and the evidence
# directory must never be counted as part of the lab. The rule holds for
# the paths as written and again with every link resolved.
check_lab_configuration() {
    local problem;
    if ! problem="$(lab_path_problem LAB_HOME "${lab_home}")"; then
        fail "${problem}";
        return 2;
    fi;
    if ! problem="$(lab_path_problem LAB_EVIDENCE_DIRECTORY "${lab_evidence_directory}")"; then
        fail "${problem}";
        return 2;
    fi;
    local resolved_home resolved_evidence;
    if ! resolved_home="$(resolve_configured_path "${lab_home}")"; then
        fail "${resolved_home}";
        return 2;
    fi;
    if ! resolved_evidence="$(resolve_configured_path "${lab_evidence_directory}")"; then
        fail "${resolved_evidence}";
        return 2;
    fi;
    # Compared as written and with every link resolved, so neither a
    # linked path nor a path written inside the other can put the
    # evidence inside the lab, or the lab inside it.
    if [ "${lab_home}" = "${lab_evidence_directory}" ] \
        || [[ "${lab_evidence_directory}" == "${lab_home}/"* ]] \
        || [[ "${lab_home}" == "${lab_evidence_directory}/"* ]] \
        || [ "${resolved_home}" = "${resolved_evidence}" ] \
        || [[ "${resolved_evidence}" == "${resolved_home}/"* ]] \
        || [[ "${resolved_home}" == "${resolved_evidence}/"* ]]; then
        fail "LAB_HOME and LAB_EVIDENCE_DIRECTORY must be separate directories, neither inside the other, as written and with links resolved";
        return 2;
    fi;
    return 0;
};

module_name_is_valid() {
    [[ "${1}" =~ ^[a-z][a-z0-9-]{1,38}[a-z0-9]$ ]];
};

snapshot_label_is_valid() {
    [[ "${1}" =~ ^[a-z0-9][a-z0-9-]{0,30}$ ]];
};

# Debian policy: lowercase letters, digits, +, -, and ., at least two
# characters, starting with a letter or digit. Starting with a letter or
# digit also means a name can never be read as an apt-get option.
package_name_is_valid() {
    [[ "${1}" =~ ^[a-z0-9][a-z0-9+.-]+$ ]];
};

baseline_path() {
    printf '%s/baseline.snapshot\n' "${lab_evidence_directory}";
};

module_path() {
    printf '%s/modules/%s\n' "${lab_home}" "${1}";
};

# lab_is_ready
#
# The lab home counts as ours only when init made it: the marker file is
# the proof. A directory without it is never treated as the lab, so a
# wrong LAB_HOME can never make this script delete something else.
lab_is_ready() {
    if [ ! -d "${lab_home}" ] || [ -L "${lab_home}" ] || [ ! -f "${lab_home}/${lab_marker_name}" ] || [ -L "${lab_home}/${lab_marker_name}" ]; then
        fail "no lab at ${lab_home} (run: bash lab.sh init)";
        return 1;
    fi;
    if [ -L "${lab_home}/modules" ] || [ ! -d "${lab_home}/modules" ]; then
        fail "${lab_home}/modules is missing or is a symbolic link";
        return 1;
    fi;
    # A modules directory that cannot be listed would look empty, and a
    # module nobody can see is a module whose packages could be purged.
    if [ ! -r "${lab_home}/modules" ] || [ ! -x "${lab_home}/modules" ]; then
        fail "cannot list ${lab_home}/modules; restore its permissions (chmod 0750) first";
        return 2;
    fi;
    return 0;
};

# module_is_ready <name>
module_is_ready() {
    local module_name="${1}";
    local module_directory;
    if ! module_name_is_valid "${module_name}"; then
        fail "invalid module name: ${module_name} (3 to 40 characters: lowercase letters, digits, and hyphens, starting with a letter)";
        return 2;
    fi;
    module_directory="$(module_path "${module_name}")";
    if [ ! -d "${module_directory}" ] || [ -L "${module_directory}" ] || [ ! -f "${module_directory}/${module_marker_name}" ] || [ -L "${module_directory}/${module_marker_name}" ]; then
        fail "no module named ${module_name} in ${lab_home}/modules";
        return 1;
    fi;
    # stage and teardown write in these two, so a link or anything but a
    # real directory of yours would send their writes somewhere else.
    local module_subdirectory;
    for module_subdirectory in evidence state; do
        if [ -L "${module_directory}/${module_subdirectory}" ] || [ ! -d "${module_directory}/${module_subdirectory}" ] \
            || [ ! -O "${module_directory}/${module_subdirectory}" ]; then
            fail "${module_directory}/${module_subdirectory} is missing, is a symbolic link, or is not yours; the module's records must stay inside it";
            return 2;
        fi;
    done;
    return 0;
};

# list_module_names
#
# Prints the name of every module directory that carries the module
# marker, one per line, sorted. Returns 2, after saying why, when the
# modules directory cannot be listed or a directory in it cannot be
# searched: a module nobody can see is a module whose packages could be
# purged. The listing ends with an entry named "/", which no file name
# can be, so a read that stops early is told apart from the end; and the
# names are printed and sorted in one checked step. Callers capture the
# list once and check this status.
list_module_names() {
    local listing_file entry_name module_directory listing_problem="" listing_complete=0;
    local -a module_names=();
    [ -d "${lab_home}/modules" ] || return 0;
    if [ ! -r "${lab_home}/modules" ] || [ ! -x "${lab_home}/modules" ]; then
        fail "cannot list ${lab_home}/modules; restore its permissions (chmod 0750) first";
        return 2;
    fi;
    make_temporary_file || {
        fail "cannot create a temporary file";
        return 2;
    };
    listing_file="${made_temporary_file}";
    if ! find "${lab_home}/modules" -mindepth 1 -maxdepth 1 -printf '%f\0' > "${listing_file}" \
        || ! printf '/\0' >> "${listing_file}"; then
        rm -f -- "${listing_file}";
        fail "cannot list ${lab_home}/modules (find failed)";
        return 2;
    fi;
    while IFS= read -r -d '' entry_name; do
        if [ "${entry_name}" = "/" ]; then
            listing_complete=1;
            break;
        fi;
        module_directory="${lab_home}/modules/${entry_name}";
        [ -d "${module_directory}" ] || continue;
        if [ ! -x "${module_directory}" ]; then
            listing_problem="cannot look inside ${module_directory}, so lab.sh cannot tell whether it is a module; restore its permissions (chmod 0750) first";
            break;
        fi;
        [ -f "${module_directory}/${module_marker_name}" ] || continue;
        if ! module_name_is_valid "${entry_name}"; then
            listing_problem="${module_directory} carries a module marker but its name is not a valid module name; rename or move it first";
            break;
        fi;
        module_names+=("${entry_name}");
    done < "${listing_file}";
    rm -f -- "${listing_file}";
    if [ -n "${listing_problem}" ]; then
        fail "${listing_problem}";
        return 2;
    fi;
    if [ "${listing_complete}" -ne 1 ]; then
        fail "cannot read the listing of ${lab_home}/modules";
        return 2;
    fi;
    [ "${#module_names[@]}" -gt 0 ] || return 0;
    if ! ( set -o pipefail; printf '%s\n' "${module_names[@]}" | LC_ALL=C sort ); then
        fail "cannot print the list of modules in ${lab_home}/modules";
        return 2;
    fi;
    return 0;
};

# ---------------------------------------------------------------------
# Snapshot collectors
#
# Each prints the lines of one section. When it cannot read what it
# needs, it prints a single "!unavailable <reason>" line instead of an
# empty section: an empty section claims "there is nothing here", and a
# failed read proves no such thing. A collector that fails in any other
# step (its sort, or writing any one of its lines) returns nonzero, and
# collect_section then replaces whatever it printed with an unavailable
# line. Each line is checked as it is written, because a loop's status
# is only that of its last line.
# ---------------------------------------------------------------------

print_unavailable() {
    printf '!unavailable %s\n' "${1}";
};

# line_is_snapshot_structure <line>
#
# Returns 0 when parse_snapshot would read the line as something other
# than an item: a section header, a header line, the end marker, or an
# unavailable line. The cases are the ones parse_snapshot tests, in the
# same words.
line_is_snapshot_structure() {
    case "${1}" in
        "# end of snapshot"|"# "*": "*|"["*"]"|"!unavailable "*) return 0 ;;
    esac;
    return 1;
};

# Installed packages as "name<TAB>version". Only packages in the
# installed state (ii) count: a package that was removed but kept its
# configuration files (rc) is listed by dpkg-query too, and is not
# installed. Packages are recorded by name, and two architectures of one
# package share a name, so an installed package of any architecture but
# the native one or "all" makes the section unavailable: dpkg answers
# "no foreign architectures" when it cannot read its own list of them,
# and what is installed is the fact the record depends on.
collect_packages() {
    local status_field package_name package_version package_architecture package_line native_architecture;
    local -a package_rows=() other_architectures=();
    if ! command -v dpkg-query > /dev/null 2>&1; then
        print_unavailable "dpkg-query not found" || return 1;
        return 0;
    fi;
    if ! native_architecture="$(dpkg --print-architecture)" || [ -z "${native_architecture}" ]; then
        print_unavailable "cannot ask dpkg for the native architecture" || return 1;
        return 0;
    fi;
    # shellcheck disable=SC2016  # dpkg-query expands these fields itself.
    run_capture dpkg-query -W -f='${db:Status-Abbrev}\t${Package}\t${Version}\t${Architecture}\n';
    if [ "${captured_status}" -ne 0 ]; then
        print_unavailable "dpkg-query exited ${captured_status}${captured_error:+: ${captured_error}}" || return 1;
        return 0;
    fi;
    # The second letter of the status is the package's state: n (not
    # installed) and c (only its configuration files remain) mean absent.
    # Every other state means files are on disk: i installed, and the
    # half-done states U, F, H, W, t that an interrupted apt run leaves.
    text_to_lines "${captured_output}" || return 1;
    for package_line in ${text_lines[@]+"${text_lines[@]}"}; do
        IFS=$'\t' read -r status_field package_name package_version package_architecture <<< "${package_line}" || return 1;
        [[ "${status_field:1:1}" =~ ^[iUFHWt]$ ]] || continue;
        [ -n "${package_name}" ] || continue;
        if [ "${package_architecture}" != "${native_architecture}" ] && [ "${package_architecture}" != "all" ]; then
            other_architectures+=("${package_name}:${package_architecture}");
            continue;
        fi;
        package_rows+=("${package_name}"$'\t'"${package_version}");
    done;
    if [ "${#other_architectures[@]}" -gt 0 ]; then
        print_unavailable "installed packages of another architecture than ${native_architecture}: ${other_architectures[*]:0:5}; lab.sh records packages by name and cannot tell two architectures of one package apart" || return 1;
        return 0;
    fi;
    [ "${#package_rows[@]}" -gt 0 ] || return 0;
    printf '%s\n' "${package_rows[@]}" | LC_ALL=C sort -u;
};

# Listening TCP and UDP sockets as "<protocol> <address:port>". The
# owning process is left out: it needs root to see for other users'
# sockets, and its process ID changes on every restart.
collect_listeners() {
    local netid_field local_address listener_line;
    if ! command -v ss > /dev/null 2>&1; then
        print_unavailable "ss not found (install iproute2)" || return 1;
        return 0;
    fi;
    run_capture ss -H -l -n -t -u;
    if [ "${captured_status}" -ne 0 ]; then
        print_unavailable "ss exited ${captured_status}${captured_error:+: ${captured_error}}" || return 1;
        return 0;
    fi;
    text_to_lines "${captured_output}" || return 1;
    for listener_line in ${text_lines[@]+"${text_lines[@]}"}; do
        read -r netid_field _ _ _ local_address _ <<< "${listener_line}" || return 1;
        [ -n "${local_address}" ] || continue;
        printf '%s %s\n' "${netid_field}" "${local_address}" || return 1;
    done | LC_ALL=C sort -u;
};

# collect_units <system|user> <enabled|failed>
collect_units() {
    local unit_scope="${1}";
    local unit_kind="${2}";
    local unit_name unit_line;
    if ! systemd_is_running; then
        print_unavailable "systemd is not the service manager on this host" || return 1;
        return 0;
    fi;
    if [ "${unit_scope}" = "user" ] && [ "${unit_kind}" = "enabled" ]; then
        run_capture systemctl --user list-unit-files --no-legend --no-pager --state=enabled;
    elif [ "${unit_scope}" = "user" ]; then
        run_capture systemctl --user list-units --failed --all --no-legend --no-pager --plain;
    elif [ "${unit_kind}" = "enabled" ]; then
        run_capture systemctl list-unit-files --no-legend --no-pager --state=enabled;
    else
        run_capture systemctl list-units --failed --all --no-legend --no-pager --plain;
    fi;
    if [ "${captured_status}" -ne 0 ]; then
        # list-unit-files exits 1 when no unit file matches, and
        # prints nothing on either stream (systemd's verb_list_unit_files
        # returns -ENOENT for zero matches). That silence is an empty
        # list. A manager that cannot be reached says why on stderr, so
        # any failure that prints something, a lone line break included,
        # stays unreadable. Only exit status 1 is that answer; any other
        # silent failure stays unreadable.
        if [ "${unit_kind}" = "enabled" ] && [ "${captured_status}" -eq 1 ] && [ "${captured_output_present}" -eq 0 ] && [ "${captured_error_present}" -eq 0 ]; then
            return 0;
        fi;
        print_unavailable "systemctl exited ${captured_status}${captured_error:+: ${captured_error}}" || return 1;
        return 0;
    fi;
    # Every unit name ends in its type (.service, .socket, .timer), so a
    # line without a dot is not a unit: a summary such as "0 loaded units
    # listed." can never be recorded as one.
    text_to_lines "${captured_output}" || return 1;
    for unit_line in ${text_lines[@]+"${text_lines[@]}"}; do
        read -r unit_name _ <<< "${unit_line}" || return 1;
        [[ "${unit_name}" == ?*.?* ]] || continue;
        printf '%s\n' "${unit_name}" || return 1;
    done | LC_ALL=C sort -u;
};

# Unit files in your own systemd user directory, enabled or not. A
# module can leave a unit file behind without ever enabling it. The
# directory is "absent" only when the nearest part of its path that
# exists is a directory you can search: a broken link, a file in its
# place, or a parent you cannot search is out of sight, not empty.
collect_user_unit_files() {
    local user_unit_directory="${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user";
    local newline=$'\n' existing_part unit_file_name;
    if [ ! -e "${user_unit_directory}" ] && [ ! -L "${user_unit_directory}" ]; then
        existing_part="${user_unit_directory}";
        while [ -n "${existing_part}" ] && [ ! -e "${existing_part}" ] && [ ! -L "${existing_part}" ]; do
            existing_part="${existing_part%/*}";
        done;
        [ -n "${existing_part}" ] || existing_part="/";
        if [ -d "${existing_part}" ] && [ -x "${existing_part}" ]; then
            return 0;
        fi;
        print_unavailable "cannot look inside ${existing_part}, so cannot tell whether ${user_unit_directory} exists" || return 1;
        return 0;
    fi;
    if [ ! -d "${user_unit_directory}" ]; then
        print_unavailable "${user_unit_directory} exists but is not a directory, or is a link to nothing" || return 1;
        return 0;
    fi;
    # -H follows the directory itself when it is a link (a dotfiles
    # layout), and nothing below it. One name per line cannot record a
    # name that holds a line break, so such a name makes the section
    # unavailable rather than two names that are not there.
    run_capture find -H "${user_unit_directory}" -mindepth 1 -name "*${newline}*" -print -quit;
    if [ "${captured_status}" -ne 0 ]; then
        print_unavailable "find exited ${captured_status}${captured_error:+: ${captured_error}}" || return 1;
        return 0;
    fi;
    if [ "${captured_output_present}" -eq 1 ]; then
        print_unavailable "a name under ${user_unit_directory} holds a line break, which this list cannot record" || return 1;
        return 0;
    fi;
    run_capture find -H "${user_unit_directory}" -mindepth 1 \( -type f -o -type l \) -printf '%P\n';
    if [ "${captured_status}" -ne 0 ]; then
        print_unavailable "find exited ${captured_status}${captured_error:+: ${captured_error}}" || return 1;
        return 0;
    fi;
    [ -n "${captured_output}" ] || return 0;
    # A name the snapshot reader would take for a section, a header, the
    # end marker, or an unavailable line cannot be recorded as a name.
    text_to_lines "${captured_output}" || return 1;
    for unit_file_name in ${text_lines[@]+"${text_lines[@]}"}; do
        if line_is_snapshot_structure "${unit_file_name}"; then
            print_unavailable "a name under ${user_unit_directory} reads as part of the snapshot format, which this list cannot record" || return 1;
            return 0;
        fi;
    done;
    printf '%s\n' "${captured_output}" | LC_ALL=C sort -u;
};

# Your own crontab, without comments or blank lines. "no crontab for"
# means an empty crontab, which is a real answer; any other failure is
# not. Lines are listed sorted, and with two or more lines one more item
# records their order in the file, so moving lines is a difference too:
# a variable setting and the commands around it can depend on order.
collect_cron() {
    local cron_line order_text="" order_hash line_count=0;
    if ! command -v crontab > /dev/null 2>&1; then
        print_unavailable "crontab not found (cron is not installed)" || return 1;
        return 0;
    fi;
    run_capture crontab -l;
    if [ "${captured_status}" -ne 0 ]; then
        if [[ "${captured_error}" == "no crontab for "* ]]; then
            return 0;
        fi;
        print_unavailable "crontab -l exited ${captured_status}${captured_error:+: ${captured_error}}" || return 1;
        return 0;
    fi;
    text_to_lines "${captured_output}" || return 1;
    for cron_line in ${text_lines[@]+"${text_lines[@]}"}; do
        [[ "${cron_line}" =~ ^[[:space:]]*(#|$) ]] && continue;
        order_text="${order_text}${cron_line}"$'\n';
        line_count=$((line_count + 1));
    done;
    [ "${line_count}" -gt 0 ] || return 0;
    if [ "${line_count}" -ge 2 ]; then
        if ! order_hash="$(printf '%s' "${order_text}" | sha256sum)" || [ -z "${order_hash}" ]; then
            print_unavailable "sha256sum failed on the crontab" || return 1;
            return 0;
        fi;
        printf '%s' "${order_text}" | LC_ALL=C sort || return 1;
        printf '!order sha256 %s\n' "${order_hash%% *}" || return 1;
        return 0;
    fi;
    printf '%s' "${order_text}";
};

# Your group memberships as the group database records them. "id -Gn"
# with no name reports the groups of the running shell, which miss a
# membership added since you logged in; with your name it reads the
# database.
collect_groups() {
    local user_name group_name;
    user_name="$(id -un)" || {
        print_unavailable "id -un failed" || return 1;
        return 0;
    };
    run_capture id -Gn "${user_name}";
    if [ "${captured_status}" -ne 0 ]; then
        print_unavailable "id -Gn exited ${captured_status}" || return 1;
        return 0;
    fi;
    for group_name in ${captured_output}; do
        printf '%s\n' "${group_name}" || return 1;
    done | LC_ALL=C sort -u;
};

# The lab home is "absent" only when its parent can be searched and holds
# no such name: a lab under a directory you cannot search is not absent,
# it is out of sight.
collect_lab_home() {
    local module_name module_names lab_parent="${lab_home%/*}";
    [ -n "${lab_parent}" ] || lab_parent="/";
    if [ ! -e "${lab_home}" ] && [ ! -L "${lab_home}" ]; then
        if [ -d "${lab_parent}" ] && [ -x "${lab_parent}" ]; then
            printf 'lab_home absent\n' || return 1;
        else
            print_unavailable "cannot look inside ${lab_parent}, so cannot tell whether ${lab_home} exists" || return 1;
        fi;
        return 0;
    fi;
    if [ ! -d "${lab_home}" ]; then
        print_unavailable "${lab_home} exists but is not a directory" || return 1;
        return 0;
    fi;
    if [ ! -r "${lab_home}" ] || [ ! -x "${lab_home}" ]; then
        print_unavailable "cannot list ${lab_home}" || return 1;
        return 0;
    fi;
    if [ -d "${lab_home}/modules" ] && { [ ! -r "${lab_home}/modules" ] || [ ! -x "${lab_home}/modules" ]; }; then
        print_unavailable "cannot list ${lab_home}/modules" || return 1;
        return 0;
    fi;
    if ! module_names="$(list_module_names 2> /dev/null)"; then
        print_unavailable "cannot list every module in ${lab_home}/modules" || return 1;
        return 0;
    fi;
    printf 'lab_home present\n' || return 1;
    [ -n "${module_names}" ] || return 0;
    text_to_lines "${module_names}" || return 1;
    for module_name in ${text_lines[@]+"${text_lines[@]}"}; do
        printf 'module %s\n' "${module_name}" || return 1;
    done;
    return 0;
};

# collect_section <section> <collector> [arguments...]
#
# Prints a section header and what the collector printed. A collector
# that returns nonzero may have printed only part of its section, so its
# output is dropped and the section is marked unavailable instead. That
# is a failed reading. A failed write is different: a section header or
# section text that cannot be written returns 1, so the snapshot is not
# published at all, instead of reading as a section with less in it.
collect_section() {
    local section_name="${1}";
    shift;
    local section_text section_status;
    # pipefail, inside this subshell only, so a collector's pipeline
    # fails when any step of it fails, not only its last.
    section_text="$(set -o pipefail; "$@")";
    section_status="$?";
    printf '[%s]\n' "${section_name}" || return 1;
    if [ "${section_status}" -ne 0 ]; then
        print_unavailable "collecting ${section_name} failed (status ${section_status})" || return 1;
        return 0;
    fi;
    if [ -n "${section_text}" ]; then
        printf '%s\n' "${section_text}" || return 1;
    fi;
    return 0;
};

# collect_snapshot <label>
#
# Writes a whole snapshot to standard output and returns 1 as soon as
# any line of it cannot be written: the end marker alone proves only
# that the last write worked.
collect_snapshot() {
    local snapshot_label="${1}";
    local kernel_release="unknown";
    local os_identifier os_version snapshot_time;
    [ -r "${lab_kernel_release_file}" ] && IFS= read -r kernel_release < "${lab_kernel_release_file}";
    os_identifier="$(read_os_release_field ID)" || os_identifier="unknown";
    os_version="$(read_os_release_field VERSION_ID)" || os_version="unknown";
    # A snapshot records when it was taken; without a clock reading it
    # is not written at all.
    if ! snapshot_time="$(utc_now)" || [ -z "${snapshot_time}" ]; then
        fail "cannot read the clock for the snapshot's taken_utc line";
        return 1;
    fi;

    printf '# disposable-lab snapshot\n' || return 1;
    printf '# format: %s\n' "${lab_snapshot_format}" || return 1;
    printf '# label: %s\n' "${snapshot_label}" || return 1;
    printf '# taken_utc: %s\n' "${snapshot_time}" || return 1;
    printf '# os: %s %s\n' "${os_identifier}" "${os_version}" || return 1;
    printf '# kernel: %s\n' "${kernel_release}" || return 1;
    printf '# platform: %s\n' "$(platform_description)" || return 1;
    printf '# lab_script_revision: %s\n' "${lab_script_revision}" || return 1;
    collect_section packages collect_packages || return 1;
    collect_section listeners collect_listeners || return 1;
    collect_section units-enabled-system collect_units system enabled || return 1;
    collect_section units-enabled-user collect_units user enabled || return 1;
    collect_section units-failed-system collect_units system failed || return 1;
    collect_section units-failed-user collect_units user failed || return 1;
    collect_section user-unit-files collect_user_unit_files || return 1;
    collect_section cron-user collect_cron || return 1;
    collect_section groups collect_groups || return 1;
    collect_section lab-home collect_lab_home || return 1;
    printf '# end of snapshot\n' || return 1;
    return 0;
};

# write_snapshot <label> <destination>
#
# Writes to a temporary file first and copies it into place only if the
# destination does not exist yet (the shell's noclobber option), so a
# snapshot is never overwritten and never left half written.
write_snapshot() {
    local snapshot_label="${1}";
    local destination_file="${2}";
    local temporary_file final_line;
    if ! make_temporary_file "${destination_file%/*}"; then
        fail "cannot create a temporary file in ${destination_file%/*}";
        return 2;
    fi;
    temporary_file="${made_temporary_file}";
    # mktemp makes the file readable only by you; the snapshot is written
    # there in full, checked for its end marker, then published under its
    # final name with a hard link. ln -T refuses an existing name, a
    # directory included, and either
    # creates the name or does not, so a snapshot is never overwritten
    # and never half written under its final name.
    if ! collect_snapshot "${snapshot_label}" > "${temporary_file}" \
        || ! final_line="$(tail -n 1 -- "${temporary_file}")" \
        || [ "${final_line}" != "# end of snapshot" ]; then
        rm -f -- "${temporary_file}";
        fail "could not write a complete snapshot in ${destination_file%/*}";
        return 2;
    fi;
    # The snapshot is read back as verify and close will read it, in a
    # subshell so the reader's tables are left as they were: one that
    # cannot be read is never published.
    if ! ( parse_snapshot "${temporary_file}" || { fail "${parse_error}"; exit 2; } ); then
        rm -f -- "${temporary_file}";
        fail "the snapshot written in ${destination_file%/*} cannot be read back, so it was not published";
        return 2;
    fi;
    if ! ln -T -- "${temporary_file}" "${destination_file}" 2> /dev/null; then
        rm -f -- "${temporary_file}";
        if [ -e "${destination_file}" ] || [ -L "${destination_file}" ]; then
            fail "${destination_file} already exists; snapshots are never overwritten";
            return 1;
        fi;
        fail "could not publish ${destination_file}";
        return 2;
    fi;
    rm -f -- "${temporary_file}";
    return 0;
};

# ---------------------------------------------------------------------
# Reading and comparing snapshots
# ---------------------------------------------------------------------

# parse_snapshot <file>
#
# Fills parsed_order (keys in file order), parsed_values (key to value),
# parsed_unavailable (section to reason), and parsed_headers. A key is
# "<section><US><item>": for packages the item is the name and the value
# the version; elsewhere the item is the whole line. Returns 2, with the
# reason in parse_error, for anything that is not a complete snapshot.
parse_snapshot() {
    local snapshot_file="${1}";
    local snapshot_line current_section="" line_number=0;
    local first_line_seen=0 format_seen=0 end_seen=0;
    local item_key item_name item_value known_section;
    local -A section_seen=();
    local unit_separator=$'\037';

    parsed_order=();
    parsed_values=();
    parsed_unavailable=();
    parsed_headers=();
    parse_error="";

    if [ ! -f "${snapshot_file}" ] || [ ! -r "${snapshot_file}" ]; then
        parse_error="cannot read ${snapshot_file}";
        return 2;
    fi;
    while IFS= read -r snapshot_line || [ -n "${snapshot_line}" ]; do
        line_number=$((line_number + 1));
        if [ "${end_seen}" -eq 1 ]; then
            parse_error="${snapshot_file}: line ${line_number}: content after the end marker";
            return 2;
        fi;
        if [ "${first_line_seen}" -eq 0 ]; then
            if [ "${snapshot_line}" != "# disposable-lab snapshot" ]; then
                parse_error="${snapshot_file}: not a disposable-lab snapshot";
                return 2;
            fi;
            first_line_seen=1;
            continue;
        fi;
        case "${snapshot_line}" in
            "# end of snapshot")
                end_seen=1;
                continue
                ;;
            "# "*": "*)
                if [ -n "${current_section}" ]; then
                    parse_error="${snapshot_file}: line ${line_number}: header inside a section";
                    return 2;
                fi;
                item_name="${snapshot_line#\# }";
                # Each header appears once: a second format line could
                # otherwise change what the first one promised.
                if [ -n "${parsed_headers[${item_name%%: *}]+set}" ]; then
                    parse_error="${snapshot_file}: line ${line_number}: header ${item_name%%: *} appears twice";
                    return 2;
                fi;
                parsed_headers["${item_name%%: *}"]="${item_name#*: }";
                if [ "${item_name}" = "format: ${lab_snapshot_format}" ]; then
                    format_seen=1;
                fi;
                continue
                ;;
            "["*"]")
                current_section="${snapshot_line#[}";
                current_section="${current_section%]}";
                known_section=0;
                for item_name in "${lab_snapshot_sections[@]}"; do
                    [ "${item_name}" = "${current_section}" ] && known_section=1;
                done;
                if [ "${known_section}" -eq 0 ]; then
                    parse_error="${snapshot_file}: line ${line_number}: unknown section ${current_section}";
                    return 2;
                fi;
                if [ -n "${section_seen[${current_section}]:-}" ]; then
                    parse_error="${snapshot_file}: line ${line_number}: section ${current_section} appears twice";
                    return 2;
                fi;
                section_seen["${current_section}"]=1;
                continue
                ;;
        esac;
        if [ -z "${current_section}" ]; then
            parse_error="${snapshot_file}: line ${line_number}: data before the first section";
            return 2;
        fi;
        [ -n "${snapshot_line}" ] || continue;
        if [[ "${snapshot_line}" == "!unavailable "* ]]; then
            if [ "${section_seen[${current_section}]}" != "1" ]; then
                parse_error="${snapshot_file}: line ${line_number}: section ${current_section} mixes data and an unavailable marker";
                return 2;
            fi;
            parsed_unavailable["${current_section}"]="${snapshot_line#!unavailable }";
            section_seen["${current_section}"]="unavailable";
            continue;
        fi;
        if [ "${section_seen[${current_section}]}" = "unavailable" ]; then
            parse_error="${snapshot_file}: line ${line_number}: section ${current_section} mixes data and an unavailable marker";
            return 2;
        fi;
        section_seen["${current_section}"]="data";
        if [ "${current_section}" = "packages" ]; then
            item_name="${snapshot_line%%$'\t'*}";
            item_value="${snapshot_line#*$'\t'}";
        else
            item_name="${snapshot_line}";
            item_value="";
        fi;
        item_key="${current_section}${unit_separator}${item_name}";
        if [ -z "${parsed_values[${item_key}]+set}" ]; then
            parsed_order+=("${item_key}");
        fi;
        parsed_values["${item_key}"]="${item_value}";
    done < "${snapshot_file}";

    if [ "${first_line_seen}" -eq 0 ]; then
        parse_error="${snapshot_file}: empty file";
        return 2;
    fi;
    if [ "${format_seen}" -eq 0 ]; then
        parse_error="${snapshot_file}: missing or unsupported format line (expected format: ${lab_snapshot_format})";
        return 2;
    fi;
    if [ "${end_seen}" -eq 0 ]; then
        parse_error="${snapshot_file}: no end marker; the snapshot is incomplete";
        return 2;
    fi;
    for item_name in "${lab_snapshot_sections[@]}"; do
        if [ -z "${section_seen[${item_name}]:-}" ]; then
            parse_error="${snapshot_file}: section ${item_name} is missing";
            return 2;
        fi;
    done;
    return 0;
};

last_compared_sections=0;
declare -gA parsed_values=();
declare -gA parsed_unavailable=();
declare -gA parsed_headers=();
parsed_order=();

# compare_snapshots <snapshot_a> <snapshot_b>
#
# Prints every difference, section by section, and returns 0 when the
# two match in every section both could read, 1 when they differ, and 2
# when either file is not a complete snapshot or no section could be
# read in both, since a comparison that read nothing is never a match.
# Package version changes are printed but not counted: a host that
# installs its own updates changes versions without anyone touching the
# lab, and what the lab has to account for is which packages are
# installed.
compare_snapshots() {
    local snapshot_a="${1}";
    local snapshot_b="${2}";
    local -a order_a=() order_b=();
    local -A values_a=() values_b=() unavailable_a=() unavailable_b=() headers_a=();
    local item_key section_name item_name address_part;
    local difference_count=0 differing_sections=0 compared_sections=0;
    local section_added section_removed;
    local -a section_lines=() not_compared=();
    local unit_separator=$'\037';

    if ! parse_snapshot "${snapshot_a}"; then
        fail "${parse_error}";
        return 2;
    fi;
    # Bash before 4.4 treats an empty array as unset under set -u, so
    # every loop over a list that can be empty is guarded.
    order_a=(${parsed_order[@]+"${parsed_order[@]}"});
    if [ "${#parsed_values[@]}" -gt 0 ]; then
        for item_key in "${!parsed_values[@]}"; do values_a["${item_key}"]="${parsed_values[${item_key}]}"; done;
    fi;
    if [ "${#parsed_unavailable[@]}" -gt 0 ]; then
        for item_key in "${!parsed_unavailable[@]}"; do unavailable_a["${item_key}"]="${parsed_unavailable[${item_key}]}"; done;
    fi;
    if [ "${#parsed_headers[@]}" -gt 0 ]; then
        for item_key in "${!parsed_headers[@]}"; do headers_a["${item_key}"]="${parsed_headers[${item_key}]}"; done;
    fi;

    if ! parse_snapshot "${snapshot_b}"; then
        fail "${parse_error}";
        return 2;
    fi;
    order_b=(${parsed_order[@]+"${parsed_order[@]}"});
    if [ "${#parsed_values[@]}" -gt 0 ]; then
        for item_key in "${!parsed_values[@]}"; do values_b["${item_key}"]="${parsed_values[${item_key}]}"; done;
    fi;
    if [ "${#parsed_unavailable[@]}" -gt 0 ]; then
        for item_key in "${!parsed_unavailable[@]}"; do unavailable_b["${item_key}"]="${parsed_unavailable[${item_key}]}"; done;
    fi;

    say "COMPARE ${snapshot_a##*/} (${headers_a[taken_utc]:-unknown}) with ${snapshot_b##*/} (${parsed_headers[taken_utc]:-unknown})";
    for item_name in os kernel platform; do
        if [ "${headers_a[${item_name}]:-}" != "${parsed_headers[${item_name}]:-}" ]; then
            say "  note: ${item_name} changed: ${headers_a[${item_name}]:-unknown} -> ${parsed_headers[${item_name}]:-unknown} (not counted)";
        fi;
    done;

    for section_name in "${lab_snapshot_sections[@]}"; do
        if [ -n "${unavailable_a[${section_name}]+set}" ] && [ -n "${unavailable_b[${section_name}]+set}" ]; then
            say "[${section_name}] not compared: unreadable in both snapshots (${unavailable_b[${section_name}]})";
            not_compared+=("${section_name}");
            continue;
        fi;
        if [ -n "${unavailable_a[${section_name}]+set}" ] || [ -n "${unavailable_b[${section_name}]+set}" ]; then
            say "[${section_name}] DIFFERS: readable in one snapshot only (${unavailable_a[${section_name}]:-${unavailable_b[${section_name}]}})";
            difference_count=$((difference_count + 1));
            differing_sections=$((differing_sections + 1));
            compared_sections=$((compared_sections + 1));
            continue;
        fi;
        compared_sections=$((compared_sections + 1));
        section_added=0;
        section_removed=0;
        section_lines=();
        for item_key in ${order_a[@]+"${order_a[@]}"}; do
            [ "${item_key%%"${unit_separator}"*}" = "${section_name}" ] || continue;
            item_name="${item_key#*"${unit_separator}"}";
            if [ -z "${values_b[${item_key}]+set}" ]; then
                section_removed=$((section_removed + 1));
                section_lines+=("  - ${item_name}${values_a[${item_key}]:+ ${values_a[${item_key}]}}");
            elif [ "${values_a[${item_key}]}" != "${values_b[${item_key}]}" ]; then
                section_lines+=("  ~ ${item_name} ${values_a[${item_key}]} -> ${values_b[${item_key}]} (version change; not counted)");
            fi;
        done;
        for item_key in ${order_b[@]+"${order_b[@]}"}; do
            [ "${item_key%%"${unit_separator}"*}" = "${section_name}" ] || continue;
            [ -z "${values_a[${item_key}]+set}" ] || continue;
            item_name="${item_key#*"${unit_separator}"}";
            section_added=$((section_added + 1));
            if [ "${section_name}" = "listeners" ]; then
                address_part="${item_name#* }";
                case "${address_part}" in
                    0.0.0.0:*|"[::]:"*|"*:"*)
                        item_name="${item_name}  (wildcard address, wider than loopback)"
                        ;;
                esac;
            fi;
            section_lines+=("  + ${item_name}${values_b[${item_key}]:+ ${values_b[${item_key}]}}");
        done;
        if [ $((section_added + section_removed)) -eq 0 ]; then
            say "[${section_name}] no change";
        else
            say "[${section_name}] DIFFERS: ${section_added} added, ${section_removed} removed";
            difference_count=$((difference_count + section_added + section_removed));
            differing_sections=$((differing_sections + 1));
        fi;
        if [ "${#section_lines[@]}" -gt 0 ]; then
            printf '%s\n' "${section_lines[@]}";
        fi;
    done;

    last_compared_sections="${compared_sections}";
    # A comparison that read nothing is never a match: a section that
    # could not be read never counts as agreement, so with no section
    # readable in both snapshots there is nothing to agree on.
    if [ "${compared_sections}" -eq 0 ]; then
        say "RESULT: NOTHING COMPARED: no section could be read in both snapshots";
        say "NOT COMPARED: ${not_compared[*]}";
        fail "nothing was compared, so this cannot count as a match; each section's reason is listed above";
        return 2;
    fi;
    if [ "${difference_count}" -eq 0 ]; then
        say "RESULT: MATCH in all ${compared_sections} sections compared";
    else
        say "RESULT: DIFFERS: ${difference_count} difference(s) in ${differing_sections} of ${compared_sections} sections compared";
    fi;
    if [ "${#not_compared[@]}" -gt 0 ]; then
        say "NOT COMPARED: ${not_compared[*]} (a match says nothing about these)";
    fi;
    [ "${difference_count}" -eq 0 ] && return 0;
    return 1;
};

# ---------------------------------------------------------------------
# Packages
# ---------------------------------------------------------------------

# load_installed_packages
#
# Fills installed_packages (name to version) from dpkg-query. Returns 2
# when the package database cannot be read.
declare -gA installed_packages=();
load_installed_packages() {
    local listing_file listing_text listing_line package_name package_version unreadable_reason="";
    installed_packages=();
    make_temporary_file || {
        fail "cannot create a temporary file";
        return 2;
    };
    listing_file="${made_temporary_file}";
    # An empty list is a real answer only when collecting it succeeded:
    # a failed sort, or a listing that cannot be read back, says nothing
    # about what is installed.
    if ! ( set -o pipefail; collect_packages ) > "${listing_file}"; then
        unreadable_reason="collecting the package list failed";
    elif ! listing_text="$(cat -- "${listing_file}")" || ! text_to_lines "${listing_text}"; then
        # A loop of read would take a read that failed partway for the
        # end of the list, and a package missing from the map reads as
        # purged; the list is read whole, then counted.
        unreadable_reason="cannot read back the whole package list";
    else
        for listing_line in ${text_lines[@]+"${text_lines[@]}"}; do
            package_name="${listing_line%%$'\t'*}";
            package_version="";
            [[ "${listing_line}" != *$'\t'* ]] || package_version="${listing_line#*$'\t'}";
            if [ "${package_name}" = "!unavailable" ] || [[ "${package_name}" == "!unavailable "* ]]; then
                unreadable_reason="${package_name#!unavailable }${package_version:+ ${package_version}}";
                break;
            fi;
            [ -n "${package_name}" ] || continue;
            installed_packages["${package_name}"]="${package_version}";
        done;
    fi;
    rm -f -- "${listing_file}";
    if [ -n "${unreadable_reason}" ]; then
        installed_packages=();
        fail "cannot read the package database: ${unreadable_reason}";
        return 2;
    fi;
    return 0;
};

# simulated_package_actions <install|purge> <package>...
#
# Asks apt-get what it would do, without doing it (-s needs no root).
# Fills simulated_names with the package of every Inst line for an
# install, or every Purg and Remv line for a purge. For an install, any
# Remv or Purg line goes into simulated_removals instead, because an
# install that removes a package is one teardown cannot undo. For a purge,
# any Inst line goes into simulated_installs: a purge that installs
# something leaves the host with a package no module recorded. Returns 1, with
# apt's message in captured_error, when apt refuses. It sets globals, so
# call it directly, never inside $( ).
simulated_names=();
simulated_removals=();
simulated_installs=();
teardown_script_ran=0;
simulated_package_actions() {
    local simulated_action="${1}";
    shift;
    local apt_verb apt_package simulation_line;
    local -A simulated_seen=();
    simulated_names=();
    simulated_removals=();
    simulated_installs=();
    if [ "${simulated_action}" = "install" ]; then
        run_capture apt-get -s install --no-install-recommends "$@";
    else
        run_capture apt-get -s purge "$@";
    fi;
    if [ "${captured_status}" -ne 0 ]; then
        return 1;
    fi;
    # The whole simulation is read, or none of it counts: a removal line
    # after a read that failed is the line this check exists for.
    if ! text_to_lines "${captured_output}"; then
        captured_error="could not read the whole apt-get simulation";
        return 1;
    fi;
    for simulation_line in ${text_lines[@]+"${text_lines[@]}"}; do
        if ! read -r apt_verb apt_package _ <<< "${simulation_line}"; then
            captured_error="could not read the whole apt-get simulation";
            return 1;
        fi;
        case "${simulated_action}:${apt_verb}" in
            install:Inst|purge:Purg|purge:Remv)
                apt_package="${apt_package%%:*}";
                if [ -z "${simulated_seen[${apt_package}]:-}" ]; then
                    simulated_seen["${apt_package}"]=1;
                    simulated_names+=("${apt_package}");
                fi
                ;;
            install:Remv|install:Purg)
                simulated_removals+=("${apt_package%%:*}")
                ;;
            purge:Inst)
                simulated_installs+=("${apt_package%%:*}")
                ;;
        esac;
    done;
    return 0;
};

# check_install_plan_names <name>...
#
# Returns 0 when apt-get's install simulation names every requested
# package that is not installed in an Inst line of its own. apt-get can
# install another package for a name (a virtual package such as awk) or
# nothing at all; the module would then record a name that is no real
# package, and the package apt-get did choose would have no record to
# protect it from another module's teardown.
check_install_plan_names() {
    local package_name;
    local -A planned_seen=();
    local -a not_planned=();
    for package_name in ${simulated_names[@]+"${simulated_names[@]}"}; do
        planned_seen["${package_name}"]=1;
    done;
    for package_name in "$@"; do
        [ -n "${planned_seen[${package_name}]:-}" ] || not_planned+=("${package_name}");
    done;
    [ "${#not_planned[@]}" -eq 0 ] && return 0;
    fail "apt-get would not install ${not_planned[*]} under that name: it chose another package for it, or nothing (a virtual package name does this). Stage the package apt-get chooses, by its own name, so the module's record names a real package; nothing was installed";
    return 1;
};

# read_package_list <file>
#
# Prints the valid package names in a state file, one per line. Returns 2
# if the file is missing (module new makes both records), is a link, is
# writable by anyone but you, cannot be read, holds a NUL byte, or holds
# a line that is not a package name: a record that cannot be trusted
# must not decide what apt removes. The file is copied once, byte for
# byte, and only that checked copy is read, whole and in one checked
# step, so a read that fails partway is never taken for a short record.
read_package_list() {
    local list_file="${1}";
    local list_line list_text copy_file others_can_write;
    local -a list_names=();
    if [ -L "${list_file}" ]; then
        fail "${list_file} is a symbolic link; a package record must be a regular file";
        return 2;
    fi;
    if [ ! -f "${list_file}" ] || [ ! -r "${list_file}" ]; then
        fail "cannot read ${list_file}; module new makes it, so without it the module's record cannot be trusted";
        return 2;
    fi;
    if ! others_can_write="$(find "${list_file}" -maxdepth 0 -perm /022 -print)"; then
        fail "cannot check who can write ${list_file}";
        return 2;
    fi;
    if [ -n "${others_can_write}" ]; then
        fail "${list_file} can be written by your group or by others; make it yours alone to write (chmod 0640) before lab.sh trusts it";
        return 2;
    fi;
    make_temporary_file || {
        fail "cannot create a temporary file";
        return 2;
    };
    copy_file="${made_temporary_file}";
    if ! LC_ALL=C tr -d '\000' < "${list_file}" > "${copy_file}"; then
        rm -f -- "${copy_file}";
        fail "cannot read ${list_file}";
        return 2;
    fi;
    if ! cmp -s -- "${copy_file}" "${list_file}"; then
        rm -f -- "${copy_file}";
        fail "${list_file} holds a NUL byte or changed while it was read; a package record holds one name per line and nothing else";
        return 2;
    fi;
    # A loop of read cannot tell a read that failed from the end of the
    # file, so the whole copy is read by cat, whose status says which.
    if ! list_text="$(cat -- "${copy_file}")"; then
        rm -f -- "${copy_file}";
        fail "cannot read ${list_file}";
        return 2;
    fi;
    rm -f -- "${copy_file}";
    while [ -n "${list_text}" ]; do
        if [[ "${list_text}" == *$'\n'* ]]; then
            list_line="${list_text%%$'\n'*}";
            list_text="${list_text#*$'\n'}";
        else
            list_line="${list_text}";
            list_text="";
        fi;
        [ -n "${list_line}" ] || continue;
        if ! package_name_is_valid "${list_line}"; then
            fail "${list_file}: not a package name: ${list_line}";
            return 2;
        fi;
        list_names+=("${list_line}");
    done;
    [ "${#list_names[@]}" -eq 0 ] || printf '%s\n' "${list_names[@]}";
};

# merge_into_list <file> <name>...
#
# Adds names to a package record. The record is read and checked first;
# if it cannot be read, it is left as it is and this returns 2. The new
# record is built in two checked steps (write the names, then sort them)
# and published with mv -T only when both succeed; the result is read
# back and must hold every old and new name. Otherwise the old record is
# left as it was and this returns 1.
merge_into_list() {
    local list_file="${1}";
    shift;
    local unsorted_file temporary_file existing_names merged_names package_name;
    local -a merge_names=();
    local -A merged_seen=();
    existing_names="$(read_package_list "${list_file}")" || return 2;
    # Every old name goes into the check below, so it is read back whole:
    # a name lost here would be missing from the new record unseen.
    text_to_lines "${existing_names}" || return 2;
    merge_names=(${text_lines[@]+"${text_lines[@]}"});
    merge_names+=("$@");
    make_temporary_file "${list_file%/*}" || return 1;
    unsorted_file="${made_temporary_file}";
    make_temporary_file "${list_file%/*}" || {
        rm -f -- "${unsorted_file}";
        return 1;
    };
    temporary_file="${made_temporary_file}";
    if [ "${#merge_names[@]}" -gt 0 ] && ! printf '%s\n' "${merge_names[@]}" > "${unsorted_file}"; then
        rm -f -- "${unsorted_file}" "${temporary_file}";
        return 1;
    fi;
    if ! LC_ALL=C sort -u -- "${unsorted_file}" > "${temporary_file}"; then
        rm -f -- "${unsorted_file}" "${temporary_file}";
        return 1;
    fi;
    rm -f -- "${unsorted_file}";
    if ! merged_names="$(read_package_list "${temporary_file}" 2> /dev/null)"; then
        rm -f -- "${temporary_file}";
        return 1;
    fi;
    [ -z "${merged_names}" ] || while IFS= read -r package_name; do
        merged_seen["${package_name}"]=1;
    done <<< "${merged_names}";
    for package_name in ${merge_names[@]+"${merge_names[@]}"}; do
        if [ -z "${merged_seen[${package_name}]:-}" ]; then
            rm -f -- "${temporary_file}";
            return 1;
        fi;
    done;
    if ! mv -f -T -- "${temporary_file}" "${list_file}"; then
        rm -f -- "${temporary_file}";
        return 1;
    fi;
    return 0;
};

# ---------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------

command_preflight() {
    local pass_count=0 warn_count=0 fail_count=0;
    local os_identifier os_like platform_name distribution_name foreign_architectures missing_commands="";
    local command_name system_state user_state free_kilobytes available_field parent_directory baseline_file windows_paths unresolved_paths;
    local setting_name written_path resolved_path;

    report() {
        printf '%-5s %-22s %s\n' "${1}" "${2}" "${3}";
        case "${1}" in
            PASS) pass_count=$((pass_count + 1)) ;;
            WARN) warn_count=$((warn_count + 1)) ;;
            FAIL) fail_count=$((fail_count + 1)) ;;
        esac;
    };

    say "PREFLIGHT (read-only; nothing on this host is changed)";

    if [ "${EUID}" -eq 0 ]; then
        report FAIL "not root" "running as root; run as your own user, and the script asks for sudo where it needs it";
    else
        report PASS "not root" "running as $(id -un)";
    fi;

    if check_lab_configuration 2> /dev/null; then
        report PASS "lab paths" "LAB_HOME=${lab_home} LAB_EVIDENCE_DIRECTORY=${lab_evidence_directory}";
    else
        report FAIL "lab paths" "$(check_lab_configuration 2>&1)";
    fi;

    os_identifier="$(read_os_release_field ID)" || os_identifier="unknown";
    os_like="$(read_os_release_field ID_LIKE)" || os_like="";
    if [ "${os_identifier}" = "ubuntu" ] || [ "${os_identifier}" = "debian" ] || [[ " ${os_like} " == *" debian "* ]]; then
        report PASS "distribution" "${os_identifier} $(read_os_release_field VERSION_ID || printf 'unknown')";
    else
        report FAIL "distribution" "${os_identifier}: this starter needs dpkg and apt (Debian, Ubuntu, or a derivative)";
    fi;

    for command_name in dpkg dpkg-query apt-get ss id date cat sort find xargs cp mv ln rm rmdir mkdir chmod tail tee cmp tr mktemp df sha256sum realpath; do
        command -v "${command_name}" > /dev/null 2>&1 || missing_commands="${missing_commands} ${command_name}";
    done;
    if [ -z "${missing_commands}" ]; then
        report PASS "commands" "all required commands found";
    else
        report FAIL "commands" "missing:${missing_commands}";
    fi;
    if ! foreign_architectures="$(dpkg --print-foreign-architectures 2> /dev/null)"; then
        report FAIL "architectures" "cannot ask dpkg which architectures are enabled";
    elif [ -n "${foreign_architectures//[[:space:]]/}" ]; then
        report FAIL "architectures" "foreign architectures enabled: ${foreign_architectures//$'\n'/ }; lab.sh records packages by name and needs the native architecture alone";
    else
        report PASS "architectures" "native architecture only";
    fi;

    platform_name="$(platform_description)";
    distribution_name="${WSL_DISTRO_NAME:-}";
    case "${platform_name}" in
        wsl2)
            report PASS "platform" "WSL2${distribution_name:+, distribution ${distribution_name}}"
            ;;
        wsl1)
            report WARN "platform" "WSL1: no systemd and a translated kernel; convert with: wsl --set-version <distribution> 2"
            ;;
        *)
            report PASS "platform" "not WSL; use a virtual machine you can rebuild or roll back to a snapshot"
            ;;
    esac;
    if [ "${platform_name}" != "not-wsl" ]; then
        if [ -z "${distribution_name}" ]; then
            report WARN "dedicated distribution" "WSL_DISTRO_NAME is not set; confirm with: wsl.exe --list --verbose";
        elif [[ "${distribution_name}" =~ ^(Ubuntu|Debian)(-[0-9.]+)?$ ]]; then
            report WARN "dedicated distribution" "${distribution_name} is a default name; if it is your everyday distribution, make a separate one for the lab (init stops here unless you pass --allow-default-name)";
        else
            report PASS "dedicated distribution" "${distribution_name}";
        fi;
    fi;

    if systemd_is_running; then
        report PASS "systemd" "systemd is the service manager";
        run_capture systemctl is-system-running;
        system_state="${captured_output:-unknown}";
        case "${system_state}" in
            running) report PASS "system state" "running" ;;
            degraded) report WARN "system state" "degraded: failed units exist before the lab; the baseline records them, so verify compares against them instead of counting them as lab changes; list them with systemctl --failed" ;;
            *) report WARN "system state" "${system_state}" ;;
        esac;
        run_capture systemctl --user is-system-running;
        user_state="${captured_output:-unknown}";
        case "${user_state}" in
            running|degraded) report PASS "user manager" "${user_state}" ;;
            *) report WARN "user manager" "${user_state}${captured_error:+ (${captured_error})}; user units will not be available" ;;
        esac;
    else
        report WARN "systemd" "not running; on WSL2 add [boot] systemd=true to /etc/wsl.conf, then run wsl.exe --shutdown from Windows";
    fi;

    # Compare the path as written and with every link resolved: a home folder linked
    # onto the Windows drive puts the lab there while the path still looks like Linux.
    # realpath -m resolves links even when the lab directory does not exist yet.
    windows_paths="";
    unresolved_paths="";
    for setting_name in LAB_HOME LAB_EVIDENCE_DIRECTORY; do
        if [ "${setting_name}" = "LAB_HOME" ]; then
            written_path="${lab_home}";
        else
            written_path="${lab_evidence_directory}";
        fi;
        if ! resolved_path="$(realpath -m -- "${written_path}" 2> /dev/null)" || [ -z "${resolved_path}" ]; then
            unresolved_paths="${unresolved_paths} ${setting_name}";
            continue;
        fi;
        case "${written_path}" in
            /mnt/[a-z]/*) windows_paths="${windows_paths} ${setting_name}=${written_path}" ;;
            *) case "${resolved_path}" in
                   /mnt/[a-z]/*) windows_paths="${windows_paths} ${setting_name}=${written_path} (resolves to ${resolved_path})" ;;
               esac ;;
        esac;
    done;
    if [ -n "${unresolved_paths}" ]; then
        report FAIL "lab on Linux disk" "cannot resolve the links in${unresolved_paths} (realpath failed), so a Windows drive cannot be ruled out";
    elif [ -n "${windows_paths}" ]; then
        report WARN "lab on Linux disk" "on a Windows drive:${windows_paths}; keep the lab and its evidence on the Linux file system";
    else
        report PASS "lab on Linux disk" "${lab_home}";
    fi;

    parent_directory="${lab_home}";
    while [ ! -d "${parent_directory}" ] && [ "${parent_directory}" != "/" ]; do
        parent_directory="${parent_directory%/*}";
        [ -n "${parent_directory}" ] || parent_directory="/";
    done;
    run_capture df -Pk "${parent_directory}";
    free_kilobytes="";
    if [ "${captured_status}" -eq 0 ]; then
        # df -P prints a header, then one line; the fourth field is free space.
        while read -r _ _ _ available_field _; do
            free_kilobytes="${available_field}";
        done <<< "${captured_output}";
    fi;
    if ! [[ "${free_kilobytes}" =~ ^[0-9]+$ ]]; then
        report WARN "free space" "could not read free space for ${parent_directory}";
    elif [ "${free_kilobytes}" -lt 1048576 ]; then
        report FAIL "free space" "$((free_kilobytes / 1024)) MiB free under ${parent_directory}; under 1 GiB";
    elif [ "${free_kilobytes}" -lt 5242880 ]; then
        report WARN "free space" "$((free_kilobytes / 1024)) MiB free under ${parent_directory}; under 5 GiB";
    else
        report PASS "free space" "$((free_kilobytes / 1048576)) GiB free under ${parent_directory}";
    fi;

    if compgen -G "${lab_apt_lists_directory}/*_Packages*" > /dev/null 2>&1; then
        report PASS "package lists" "present";
    else
        report WARN "package lists" "none in ${lab_apt_lists_directory}; run sudo apt-get update before staging packages";
    fi;

    if command -v sudo > /dev/null 2>&1; then
        report PASS "sudo" "found (needed only for stage --apply and teardown --apply)";
    else
        report WARN "sudo" "not found; stage --apply and teardown --apply will fail";
    fi;

    baseline_file="$(baseline_path)";
    if [ -f "${baseline_file}" ]; then
        report PASS "baseline" "exists: ${baseline_file}";
    else
        report PASS "baseline" "none yet; bash lab.sh init records one";
    fi;

    unset -f report;
    say "PREFLIGHT: ${pass_count} pass, ${warn_count} warn, ${fail_count} fail";
    [ "${fail_count}" -eq 0 ] && return 0;
    return 1;
};

command_init() {
    local baseline_file allow_default_name=0 evidence_entry evidence_listing lab_parent created_time;
    case "${1:-}" in
        "") ;;
        --allow-default-name) allow_default_name=1 ;;
        *) print_usage; return 2 ;;
    esac;
    [ "$#" -le 1 ] || { print_usage; return 2; };
    check_lab_configuration || return 2;
    if refuse_root init; then
        return 1;
    fi;
    if [ "${allow_default_name}" -eq 0 ] && [ "$(platform_description)" != "not-wsl" ] \
        && [[ "${WSL_DISTRO_NAME:-}" =~ ^(Ubuntu|Debian)(-[0-9.]+)?$ ]]; then
        fail "${WSL_DISTRO_NAME} is a default distribution name, which usually means the one you use every day";
        fail "make a dedicated distribution for the lab (field guide section 3); if this one is disposable, run: bash lab.sh init --allow-default-name";
        return 1;
    fi;
    baseline_file="$(baseline_path)";
    if [ -e "${baseline_file}" ]; then
        fail "a baseline already exists: ${baseline_file}";
        fail "the lab is compared against it. To start over, move it aside yourself; this script never deletes evidence from an earlier run";
        return 1;
    fi;
    if [ -L "${lab_home}" ]; then
        fail "${lab_home} is a symbolic link; the lab home must be a real directory that init makes";
        return 2;
    fi;
    if [ -e "${lab_home}" ]; then
        fail "${lab_home} already exists, and there is no baseline";
        fail "a baseline taken now would record the old lab as part of the host. Close or move it first";
        return 1;
    fi;
    # The lab home is made after the baseline, so check now that it can
    # be: a baseline left by an init that then failed would block the next.
    lab_parent="${lab_home%/*}";
    [ -n "${lab_parent}" ] || lab_parent="/";
    if [ ! -d "${lab_parent}" ] || [ ! -w "${lab_parent}" ] || [ ! -x "${lab_parent}" ]; then
        fail "cannot create ${lab_home}: ${lab_parent} is not a directory you can write to. Create it first";
        return 2;
    fi;
    # A new lab starts with an empty evidence directory, so init never
    # mixes its record into a directory that holds something else. A
    # directory that cannot be listed is refused, never taken for empty.
    if [ -d "${lab_evidence_directory}" ]; then
        if ! evidence_listing="$(cd -- "${lab_evidence_directory}" && find . -mindepth 1 -maxdepth 1 -print)"; then
            fail "cannot list ${lab_evidence_directory}, so init cannot tell whether it is empty; restore its permissions or move it aside";
            return 2;
        fi;
        if ! text_to_lines "${evidence_listing}"; then
            fail "cannot read back the listing of ${lab_evidence_directory}, so init cannot tell whether it is empty";
            return 2;
        fi;
        for evidence_entry in ${text_lines[@]+"${text_lines[@]}"}; do
            [ -n "${evidence_entry}" ] || continue;
            case "${evidence_entry}" in
                ./snapshots|./modules)
                    if [ ! -L "${lab_evidence_directory}/${evidence_entry#./}" ]; then
                        directory_is_empty "${lab_evidence_directory}/${evidence_entry#./}";
                        case "$?" in
                            0) continue ;;
                            2)
                                fail "cannot list ${lab_evidence_directory}/${evidence_entry#./}, so init cannot tell whether it is empty";
                                return 2
                                ;;
                        esac;
                    fi
                    ;;
            esac;
            fail "${lab_evidence_directory} already holds files; a new lab needs an empty evidence directory. Move it aside first";
            return 1;
        done;
    fi;
    # The lab marker records when the lab was made; without a clock
    # reading nothing is made.
    if ! created_time="$(utc_now)" || [ -z "${created_time}" ]; then
        fail "cannot read the clock for the lab marker; nothing was created";
        return 2;
    fi;
    make_private_directories "${lab_evidence_directory}/snapshots" "${lab_evidence_directory}/modules" || return 2;
    # The baseline is taken before the lab home exists, so it describes
    # the host without the lab.
    write_snapshot baseline "${baseline_file}" || return "$?";
    # If the lab home cannot be made in full, this run's baseline and
    # whatever part of the lab home it made are removed, so the next init
    # starts from the same place this one did.
    if ! mkdir -m 0750 "${lab_home}" || ! mkdir -m 0750 "${lab_home}/modules" \
        || ! printf 'disposable-lab home created %s by lab.sh revision %s%s\n' "${created_time}" "${lab_script_revision}" "${WSL_DISTRO_NAME:+ in ${WSL_DISTRO_NAME}}" > "${lab_home}/${lab_marker_name}"; then
        rm -f -- "${lab_home}/${lab_marker_name}" 2> /dev/null;
        rmdir -- "${lab_home}/modules" 2> /dev/null;
        rmdir -- "${lab_home}" 2> /dev/null;
        if [ -e "${lab_home}" ] || [ -L "${lab_home}" ]; then
            fail "cannot create ${lab_home} in full, and could not remove what was made; the baseline ${baseline_file} was kept, so move both aside before init runs again";
            return 2;
        fi;
        if ! rm -f -- "${baseline_file}" || [ -e "${baseline_file}" ] || [ -L "${baseline_file}" ]; then
            fail "cannot create ${lab_home}, and the baseline this run wrote could not be removed; move ${baseline_file} aside before init runs again";
            return 2;
        fi;
        fail "cannot create ${lab_home}; the baseline this run wrote was removed, so init can run again once the cause is fixed";
        return 2;
    fi;
    say "Baseline recorded: ${baseline_file}";
    say "Lab home created:  ${lab_home}";
    say "Next: bash lab.sh module new <name>";
    return 0;
};

write_module_files() {
    local module_name="${1}";
    local module_directory="${2}";
    local created_time="${3}";

    # Every write is checked, and the marker comes last: a module whose
    # files could not all be written has no marker, so lab.sh never
    # treats it as a module. The two records are set to 0640 here, and
    # read back as a record would be: a default ACL on a parent directory
    # can make new files group-writable whatever the umask says, and a
    # record that can be written by others is one lab.sh refuses.
    local record_name;
    for record_name in requested_packages.txt staged_packages.txt; do
        : > "${module_directory}/state/${record_name}" || return 1;
        chmod 0640 -- "${module_directory}/state/${record_name}" || return 1;
        read_package_list "${module_directory}/state/${record_name}" > /dev/null || return 1;
    done;

    cat > "${module_directory}/README.md" <<MODULE_README || return 1
# ${module_name}

Created ${created_time} by lab.sh. Fill in every section before this
module changes anything on the host. A section you cannot fill in yet is
the part of the exercise nobody has worked out; leave it visible.

## Objective

One thing this module lets you observe, build, break, or practice.

## What this module may change

| Change | How it is undone |
|---|---|
| Packages installed with \`bash lab.sh stage ${module_name} <package>... --apply\` | Purged by \`bash lab.sh teardown ${module_name} --apply\` |
| Files under this directory | Archived to the evidence directory, then removed, by teardown |
| Anything else: a user unit, a listener, a cron line, a file elsewhere | \`scripts/teardown.sh\`, which you write and teardown runs first |

## What it must not change

Anything outside this host. No real credentials, real recipients, real
customer data, or production endpoints. Services listen on 127.0.0.1
unless this section says why not.

## How success is proven

The command to run, and the output that shows it worked.

## Procedure

If someone else will follow this module's steps, write them as a runbook:
https://revisualized.com/articles/your-first-runbook has the fields and a
template to copy.

## Evidence

Record what you did in \`evidence/log.md\` as you go.
MODULE_README

    cat > "${module_directory}/evidence/log.md" <<'MODULE_LOG' || return 1
# Evidence log

Write each entry when it happens, in UTC, and label what kind of entry it
is. The label keeps a guess from turning into a fact on the next read.

| Label | Meaning | Example |
|---|---|---|
| observed | A command and its output, pasted | `ss -H -ltn` shows 127.0.0.1:8080 |
| changed | An action you took that changed state | Started lab-web.service |
| verified | A named check passed after a change | `curl -fsS 127.0.0.1:8080/health` printed ok |
| suspected | A hypothesis you have not tested yet | The unit may start before its configuration file exists |

| Time (UTC) | Label | Entry | Command or file |
|---|---|---|---|
MODULE_LOG
    # The marker is written in full under a temporary name, then
    # published with ln -T, so a marker either does not exist or is whole.
    local marker_temporary;
    make_temporary_file "${module_directory}" || return 1;
    marker_temporary="${made_temporary_file}";
    if ! printf 'module %s created %s by lab.sh revision %s\n' "${module_name}" "${created_time}" "${lab_script_revision}" > "${marker_temporary}" \
        || ! ln -T -- "${marker_temporary}" "${module_directory}/${module_marker_name}"; then
        rm -f -- "${marker_temporary}";
        return 1;
    fi;
    rm -f -- "${marker_temporary}";
    return 0;
};

command_module() {
    local subcommand="${1:-}";
    local module_name module_directory created_line created_time;
    local -a staged_list=();
    case "${subcommand}" in
        new)
            [ "$#" -eq 2 ] || { print_usage; return 2; };
            module_name="${2}";
            check_lab_configuration || return 2;
            if refuse_root "module new"; then
                return 1;
            fi;
            lab_is_ready || return "$?";
            if ! module_name_is_valid "${module_name}"; then
                fail "invalid module name: ${module_name} (3 to 40 characters: lowercase letters, digits, and hyphens, starting with a letter)";
                return 2;
            fi;
            module_directory="$(module_path "${module_name}")";
            if [ -e "${module_directory}" ]; then
                fail "module ${module_name} already exists";
                return 1;
            fi;
            # The module marker records when the module was made; without
            # a clock reading nothing is made.
            if ! created_time="$(utc_now)" || [ -z "${created_time}" ]; then
                fail "cannot read the clock for the module marker; nothing was created";
                return 2;
            fi;
            if ! mkdir -m 0750 "${module_directory}"; then
                fail "cannot create ${module_directory}";
                return 2;
            fi;
            if ! mkdir -m 0750 "${module_directory}/configuration" "${module_directory}/documentation" "${module_directory}/evidence" "${module_directory}/scripts" "${module_directory}/state"; then
                fail "cannot create the directories of ${module_directory}; it is incomplete, so remove it before trying again";
                return 2;
            fi;
            if ! write_module_files "${module_name}" "${module_directory}" "${created_time}"; then
                fail "could not write the files of ${module_directory}; it has no module marker, so lab.sh will not treat it as a module. Remove it, then run module new again";
                return 2;
            fi;
            say "Module created: ${module_directory}";
            say "Next: fill in ${module_directory}/README.md, then stage what it needs:";
            say "  bash lab.sh stage ${module_name} <package>...";
            return 0
            ;;
        list)
            [ "$#" -eq 1 ] || { print_usage; return 2; };
            check_lab_configuration || return 2;
            lab_is_ready || return "$?";
            local module_names staged_names;
            module_names="$(list_module_names)" || return 2;
            if [ -z "${module_names}" ]; then
                say "No modules. Create one with: bash lab.sh module new <name>";
                return 0;
            fi;
            while IFS= read -r module_name; do
                module_directory="$(module_path "${module_name}")";
                IFS= read -r created_line < "${module_directory}/${module_marker_name}" || created_line="";
                if staged_names="$(read_package_list "${module_directory}/state/staged_packages.txt" 2> /dev/null)"; then
                    staged_list=();
                    [ -z "${staged_names}" ] || mapfile -t staged_list <<< "${staged_names}";
                    printf '%-40s %s package(s) added  (%s)\n' "${module_name}" "${#staged_list[@]}" "${created_line#module "${module_name}" }";
                else
                    printf '%-40s record unreadable: state/staged_packages.txt  (%s)\n' "${module_name}" "${created_line#module "${module_name}" }";
                fi;
            done <<< "${module_names}";
            return 0
            ;;
        *)
            print_usage;
            return 2
            ;;
    esac;
};

# check_native_architecture_only
#
# Returns 0 when dpkg has no foreign architecture enabled. lab.sh records
# packages by name, and two architectures of one package (libfoo:amd64
# and libfoo:i386) have the same name, so with a foreign architecture one
# instance could be added, kept, or left behind unseen. Returns 2, after
# saying why, when one is enabled or dpkg cannot be asked.
check_native_architecture_only() {
    local foreign_architectures;
    if ! foreign_architectures="$(dpkg --print-foreign-architectures)"; then
        fail "cannot ask dpkg which architectures are enabled";
        return 2;
    fi;
    if [ -n "${foreign_architectures//[[:space:]]/}" ]; then
        fail "dpkg has foreign architectures enabled: ${foreign_architectures//$'\n'/ }. lab.sh records packages by name, and two architectures of one package share a name, so it works only in a distribution with its native architecture alone; nothing was changed";
        return 2;
    fi;
    return 0;
};

command_stage() {
    local apply_mode=0 module_name="" argument package_name module_directory;
    local -a requested_packages=() missing_packages=() present_packages=() added_packages=();
    local -A requested_seen=() before_packages=();
    local stage_log apt_status log_status merge_status stage_started finished_time stage_result=0 staged_recorded=1;
    local added_display removed_display missing_display;
    local -a removed_packages=() planned_install=() still_missing=();

    for argument in "$@"; do
        if [ "${argument}" = "--apply" ]; then
            apply_mode=1;
        elif [ -z "${module_name}" ]; then
            module_name="${argument}";
        else
            if ! package_name_is_valid "${argument}"; then
                fail "not a package name: ${argument}";
                return 2;
            fi;
            if [ -z "${requested_seen[${argument}]:-}" ]; then
                requested_seen["${argument}"]=1;
                requested_packages+=("${argument}");
            fi;
        fi;
    done;
    if [ -z "${module_name}" ] || [ "${#requested_packages[@]}" -eq 0 ]; then
        print_usage;
        return 2;
    fi;
    check_lab_configuration || return 2;
    lab_is_ready || return "$?";
    module_is_ready "${module_name}" || return "$?";
    module_directory="$(module_path "${module_name}")";
    if refuse_root stage; then
        return 1;
    fi;
    check_native_architecture_only || return 2;

    load_installed_packages || return 2;
    for package_name in "${requested_packages[@]}"; do
        if [ -n "${installed_packages[${package_name}]+set}" ]; then
            present_packages+=("${package_name}");
        else
            missing_packages+=("${package_name}");
        fi;
    done;

    # A package already installed is added by nobody this time. Whether
    # teardown purges it depends on whether this module recorded adding it
    # on an earlier stage, so the two cases are named apart. Even one this
    # module added stays installed when another module needs it or the
    # teardown is told to keep it, and the message says so.
    if [ "${#present_packages[@]}" -gt 0 ]; then
        local staged_names already_recorded=() never_added=();
        local -A staged_seen=();
        if ! staged_names="$(read_package_list "${module_directory}/state/staged_packages.txt")"; then
            fail "nothing was installed";
            return 2;
        fi;
        if ! text_to_lines "${staged_names}"; then
            fail "cannot read back ${module_directory}/state/staged_packages.txt in full; nothing was installed";
            return 2;
        fi;
        for package_name in ${text_lines[@]+"${text_lines[@]}"}; do
            staged_seen["${package_name}"]=1;
        done;
        for package_name in "${present_packages[@]}"; do
            if [ -n "${staged_seen[${package_name}]:-}" ]; then
                already_recorded+=("${package_name}");
            else
                never_added+=("${package_name}");
            fi;
        done;
        [ "${#already_recorded[@]}" -eq 0 ] || say "Already installed, and recorded as added by ${module_name} on an earlier stage, so its teardown purges them unless another module needs them or you pass --keep: ${already_recorded[*]}";
        [ "${#never_added[@]}" -eq 0 ] || say "Already installed, and not recorded as added by ${module_name}, so its teardown leaves them installed (recorded as requested): ${never_added[*]}";
    fi;

    # Both records must be readable before anything changes, the stage log
    # included, and a dry run checks them too, so it never says --apply
    # would work when --apply would refuse: the staged record is where the install is written down,
    # and an install with nowhere to record it is one teardown could not
    # undo; the requested record is where this request is written down.
    local record_name;
    for record_name in requested_packages.txt staged_packages.txt; do
        if ! read_package_list "${module_directory}/state/${record_name}" > /dev/null; then
            fail "nothing was installed";
            return 2;
        fi;
    done;
    if [ "${apply_mode}" -eq 0 ]; then
        if [ "${#missing_packages[@]}" -eq 0 ]; then
            say "Nothing to install. With --apply, the request is recorded and nothing else changes.";
            return 0;
        fi;
        if ! simulated_package_actions install "${missing_packages[@]}"; then
            fail "apt-get cannot install these as named: ${captured_error:-apt-get exited ${captured_status}}";
            return 1;
        fi;
        if [ "${#simulated_removals[@]}" -gt 0 ]; then
            fail "apt-get would remove ${simulated_removals[*]} to install these; lab.sh refuses an install that removes packages, because teardown could not put them back";
            return 1;
        fi;
        check_install_plan_names "${missing_packages[@]}" || return 1;
        say "Requested and not installed: ${missing_packages[*]}";
        say "apt-get would install ${#simulated_names[@]} package(s), dependencies included:";
        for package_name in ${simulated_names[@]+"${simulated_names[@]}"}; do
            say "  ${package_name}";
        done;
        say "Nothing changed. Run again with --apply to install and record them.";
        return 0;
    fi;

    if [ "${#missing_packages[@]}" -gt 0 ]; then
        if ! simulated_package_actions install "${missing_packages[@]}"; then
            fail "apt-get cannot install these as named: ${captured_error:-apt-get exited ${captured_status}}";
            return 1;
        fi;
        if [ "${#simulated_removals[@]}" -gt 0 ]; then
            fail "apt-get would remove ${simulated_removals[*]} to install these; lab.sh refuses an install that removes packages, because teardown could not put them back";
            return 1;
        fi;
        check_install_plan_names "${missing_packages[@]}" || return 1;
        # Kept for the one case where what was added cannot be read back
        # afterwards: the plan, dependencies included, is then the best
        # list of what to check.
        planned_install=(${simulated_names[@]+"${simulated_names[@]}"});
    fi;
    if ! new_evidence_log "${module_directory}/evidence" stage; then
        fail "cannot create a stage log in ${module_directory}/evidence; nothing was installed";
        return 2;
    fi;
    stage_log="${made_log_file}";
    merge_into_list "${module_directory}/state/requested_packages.txt" "${requested_packages[@]}";
    merge_status="$?";
    if [ "${merge_status}" -ne 0 ]; then
        fail "cannot update ${module_directory}/state/requested_packages.txt; it was left as it was, and nothing was installed";
        return "${merge_status}";
    fi;
    if ! stage_started="$(utc_now)" || [ -z "${stage_started}" ]; then
        fail "cannot read the clock; the request was recorded, and nothing was installed";
        return 2;
    fi;
    # One write for the whole header, so a header that is not all there
    # stops the stage before apt-get runs.
    if ! printf 'stage started %s\nrequested: %s\nalready installed: %s\nto install: %s\n' \
        "${stage_started}" "${requested_packages[*]}" "${present_packages[*]:-none}" "${missing_packages[*]:-none}" >> "${stage_log}"; then
        fail "cannot write ${stage_log}; the request was recorded in state/requested_packages.txt, and nothing was installed";
        return 2;
    fi;
    if [ "${#missing_packages[@]}" -eq 0 ]; then
        say "Nothing to install; request recorded in ${stage_log}";
        return 0;
    fi;

    if [ "${#installed_packages[@]}" -gt 0 ]; then
        for package_name in "${!installed_packages[@]}"; do
            before_packages["${package_name}"]=1;
        done;
    fi;
    say "Installing with: sudo apt-get install -y --no-install-recommends ${missing_packages[*]}";
    evidence_write_failed=0;
    sudo apt-get install -y --no-install-recommends "${missing_packages[@]}" 2>&1 | tee -a "${stage_log}";
    local -a pipe_statuses=("${PIPESTATUS[@]}");
    apt_status="${pipe_statuses[0]}";
    log_status="${pipe_statuses[1]}";
    [ "${log_status}" -eq 0 ] || evidence_write_failed=1;

    # Whatever apt-get reported, and whether or not its output reached the
    # log, record what actually changed: a failed run can still have
    # installed some packages before it stopped.
    if ! load_installed_packages; then
        append_evidence "${stage_log}" 'could not read the package database after apt-get exited %s\n' "${apt_status}";
        fail "apt-get exited ${apt_status}, and the package database could not be read afterwards; nothing was recorded as added. apt-get planned to install these, dependencies included: $(sorted_display ${planned_install[@]+"${planned_install[@]}"}). Check with dpkg-query which of them are installed, and add each to ${module_directory}/state/staged_packages.txt before any teardown. A package's own scripts can install more than the plan shows; if you cannot tell what was added, reset the lab's distribution instead";
        note_incomplete_log "${stage_log}";
        return 1;
    fi;
    if [ "${#installed_packages[@]}" -gt 0 ]; then
        for package_name in "${!installed_packages[@]}"; do
            [ -n "${before_packages[${package_name}]:-}" ] || added_packages+=("${package_name}");
        done;
    fi;
    # apt-get can exit 0 and leave a requested package uninstalled, as a
    # held package can, so each one asked for is looked for afterwards:
    # an install is judged by what is installed, never by the exit status
    # alone.
    for package_name in ${missing_packages[@]+"${missing_packages[@]}"}; do
        [ -n "${installed_packages[${package_name}]+set}" ] || still_missing+=("${package_name}");
    done;
    # The simulation showed no removal, but a package's own scripts can
    # still remove another one while apt runs.
    if [ "${#before_packages[@]}" -gt 0 ]; then
        for package_name in "${!before_packages[@]}"; do
            [ -n "${installed_packages[${package_name}]+set}" ] || removed_packages+=("${package_name}");
        done;
    fi;
    # Sorted for reading only, into separate text: the lists themselves
    # are what is recorded, and no sort ever changes them.
    added_display="$(sorted_display ${added_packages[@]+"${added_packages[@]}"})";
    removed_display="$(sorted_display ${removed_packages[@]+"${removed_packages[@]}"})";
    missing_display="$(sorted_display ${still_missing[@]+"${still_missing[@]}"})";
    # Every outcome is recorded and reported before the result is decided,
    # so one problem never hides another.
    if [ "${#added_packages[@]}" -gt 0 ] && ! merge_into_list "${module_directory}/state/staged_packages.txt" "${added_packages[@]}"; then
        append_evidence "${stage_log}" 'could not record added packages: %s\n' "${added_display}";
        fail "installed ${added_display} but could not write state/staged_packages.txt; add those names to it, one per line, before any teardown";
        stage_result=1;
        staged_recorded=0;
    fi;
    append_evidence "${stage_log}" 'apt-get exit status: %s\nadded (dependencies included): %s\n' "${apt_status}" "${added_display:-none}";
    [ "${#removed_packages[@]}" -eq 0 ] || append_evidence "${stage_log}" 'installed before and gone after: %s\n' "${removed_display}";
    [ "${#still_missing[@]}" -eq 0 ] || append_evidence "${stage_log}" 'requested and still missing: %s\n' "${missing_display}";
    # A log line whose time cannot be read says so, and the log is then
    # incomplete, as it is after any failed write.
    if ! finished_time="$(utc_now)" || [ -z "${finished_time}" ]; then
        finished_time="clock unreadable";
        evidence_write_failed=1;
    fi;
    append_evidence "${stage_log}" 'stage finished %s\n' "${finished_time}";

    if [ "${#removed_packages[@]}" -gt 0 ]; then
        fail "installed before this stage and gone after it: ${removed_display}. The simulation showed no removal, and the comparison cannot say what removed it; teardown cannot put it back, so reinstall it if you need it (sudo apt-get install ${removed_display})";
        stage_result=1;
    fi;
    if [ "${apt_status}" -ne 0 ]; then
        fail "apt-get exited ${apt_status}; ${#added_packages[@]} package(s) were added anyway: ${added_display:-none}";
        stage_result=1;
    elif [ "${#still_missing[@]}" -gt 0 ]; then
        fail "requested and still missing after apt-get: ${missing_display}. apt-get exited 0, and what it added is recorded; check why with apt-cache policy and dpkg --audit before the module relies on them";
        stage_result=1;
    fi;
    if [ "${evidence_write_failed}" -eq 1 ]; then
        if [ "${staged_recorded}" -eq 1 ]; then
            fail "${stage_log} is incomplete: apt-get's output or the result could not all be written to it. The package record above is what to trust";
        else
            fail "${stage_log} is incomplete too: apt-get's output or the result could not all be written to it. Neither the log nor the package record holds what was added; the names above are the only list";
        fi;
        stage_result=1;
    fi;
    if [ "${stage_result}" -ne 0 ]; then
        [ "${#added_packages[@]}" -eq 0 ] || [ "${staged_recorded}" -eq 0 ] || say "Recorded as added, for teardown: ${added_display}";
        return 1;
    fi;
    say "Added ${#added_packages[@]} package(s), dependencies included: ${added_display:-none}";
    say "Recorded in ${module_directory}/state/staged_packages.txt and ${stage_log}";
    return 0;
};

# plan_package_purge <module>
#
# Works out which recorded packages teardown would purge, and checks with
# apt-get that purging them removes nothing else. Sets purge_packages,
# kept_packages with kept_for (another module still needs them, so they
# are handed to that module's record instead), and gone_packages
# (already not installed). Returns 1 when the purge would reach further
# than the module's own record, and 2 when it cannot tell.
purge_packages=();
kept_packages=();
gone_packages=();
declare -gA kept_for=();
# Packages the person asked teardown to leave installed (--keep), and the
# ones apt says they need. They are not purged and not handed to another
# module; verify lists them afterwards, which is the point: the choice
# stays visible.
declare -gA keep_requested=();
user_kept_packages=();
# what_changed_so_far
#
# The sentence a refusal in plan_package_purge ends with. Until the
# module's own teardown script runs, nothing has changed, and a module
# with no script never gets past that; once the script has run, only the
# purge and the removal were held back.
what_changed_so_far() {
    if [ "${teardown_script_ran:-0}" -eq 1 ]; then
        printf 'no package was purged and the module was kept; its scripts/teardown.sh has already run\n';
    else
        printf 'no script ran, no package was purged, and the module was kept\n';
    fi;
};

plan_package_purge() {
    local module_name="${1}";
    local module_directory other_module package_name simulated_name;
    local -A needed_elsewhere=() purge_set=();
    local -a recorded_packages=() other_packages=() beyond_record=() would_install=() other_modules=();
    local other_record other_names recorded_names module_names;

    purge_packages=();
    kept_packages=();
    gone_packages=();
    kept_for=();
    user_kept_packages=();
    module_directory="$(module_path "${module_name}")";
    if ! recorded_names="$(read_package_list "${module_directory}/state/staged_packages.txt")"; then
        fail "$(what_changed_so_far)";
        return 2;
    fi;
    [ -n "${recorded_names}" ] || return 0;
    # Each list the plan acts on is read back whole: a name lost from
    # one would leave a package behind unrecorded, or purge one another
    # module needs.
    if ! text_to_lines "${recorded_names}"; then
        fail "cannot read back ${module_name}'s state/staged_packages.txt in full; $(what_changed_so_far)";
        return 2;
    fi;
    recorded_packages=(${text_lines[@]+"${text_lines[@]}"});

    # Every module is listed once, and a listing that fails stops the
    # plan: a module nobody can see could still need these packages.
    if ! module_names="$(list_module_names)"; then
        fail "cannot list every module, so a package another module needs could be purged; $(what_changed_so_far)";
        return 2;
    fi;
    if ! text_to_lines "${module_names}"; then
        fail "cannot read back the list of modules in full, so a package another module needs could be purged; $(what_changed_so_far)";
        return 2;
    fi;
    other_modules=(${text_lines[@]+"${text_lines[@]}"});
    for other_module in ${other_modules[@]+"${other_modules[@]}"}; do
        [ "${other_module}" != "${module_name}" ] || continue;
        # Another module's records are read here, and a package it needs
        # is handed to its staged record after the purge, so its state
        # directory must pass the same checks as this module's own.
        if ! module_is_ready "${other_module}"; then
            fail "cannot trust module ${other_module}'s records; $(what_changed_so_far)";
            return 2;
        fi;
        # Another module's record that cannot be read is no proof that it
        # needs nothing, so the plan stops instead of guessing.
        for other_record in requested_packages.txt staged_packages.txt; do
            if ! other_names="$(read_package_list "$(module_path "${other_module}")/state/${other_record}")"; then
                fail "cannot read module ${other_module}'s state/${other_record}, so a package it needs could be purged; $(what_changed_so_far)";
                return 2;
            fi;
            if ! text_to_lines "${other_names}"; then
                fail "cannot read back module ${other_module}'s state/${other_record} in full, so a package it needs could be purged; $(what_changed_so_far)";
                return 2;
            fi;
            other_packages=(${text_lines[@]+"${text_lines[@]}"});
            for package_name in ${other_packages[@]+"${other_packages[@]}"}; do
                if [ -z "${needed_elsewhere[${package_name}]:-}" ]; then
                    needed_elsewhere["${package_name}"]="${other_module}";
                fi;
            done;
        done;
    done;

    if ! load_installed_packages; then
        fail "$(what_changed_so_far)";
        return 2;
    fi;
    for package_name in "${recorded_packages[@]}"; do
        if [ -z "${installed_packages[${package_name}]+set}" ]; then
            gone_packages+=("${package_name}");
        elif [ -n "${needed_elsewhere[${package_name}]:-}" ]; then
            kept_packages+=("${package_name}");
            kept_for["${package_name}"]="${needed_elsewhere[${package_name}]}";
        elif [ -n "${keep_requested[${package_name}]:-}" ]; then
            user_kept_packages+=("${package_name}");
        else
            purge_packages+=("${package_name}");
        fi;
    done;

    # A kept package needs its dependencies too. Rather than guess at the
    # dependency graph, ask apt: purge each candidate alone, in simulation,
    # and keep any candidate whose purge would take a kept package with it.
    # Repeat until nothing more moves, since keeping one can pull in another.
    if [ "${#kept_packages[@]}" -gt 0 ] || [ "${#user_kept_packages[@]}" -gt 0 ]; then
        local keep_changed=1 candidate_name;
        local -A kept_on_request=();
        for package_name in ${user_kept_packages[@]+"${user_kept_packages[@]}"}; do
            kept_on_request["${package_name}"]=1;
        done;
        local -a remaining_candidates=();
        while [ "${keep_changed}" -eq 1 ]; do
            keep_changed=0;
            remaining_candidates=();
            for candidate_name in ${purge_packages[@]+"${purge_packages[@]}"}; do
                if ! simulated_package_actions purge "${candidate_name}"; then
                    fail "apt-get refused to simulate the purge: ${captured_error:-exit ${captured_status}}; $(what_changed_so_far)";
                    return 2;
                fi;
                for simulated_name in ${simulated_names[@]+"${simulated_names[@]}"}; do
                    if [ "${simulated_name}" != "${candidate_name}" ] && [ -n "${kept_for[${simulated_name}]:-}" ]; then
                        kept_packages+=("${candidate_name}");
                        kept_for["${candidate_name}"]="${kept_for[${simulated_name}]}";
                        keep_changed=1;
                        continue 2;
                    fi;
                    if [ "${simulated_name}" != "${candidate_name}" ] && [ -n "${kept_on_request[${simulated_name}]:-}" ]; then
                        user_kept_packages+=("${candidate_name}");
                        kept_on_request["${candidate_name}"]=1;
                        keep_changed=1;
                        continue 2;
                    fi;
                done;
                remaining_candidates+=("${candidate_name}");
            done;
            purge_packages=(${remaining_candidates[@]+"${remaining_candidates[@]}"});
        done;
    fi;
    [ "${#purge_packages[@]}" -gt 0 ] || return 0;
    for package_name in "${purge_packages[@]}"; do
        purge_set["${package_name}"]=1;
    done;

    if ! simulated_package_actions purge "${purge_packages[@]}"; then
        fail "apt-get refused to simulate the purge: ${captured_error:-exit ${captured_status}}; $(what_changed_so_far)";
        return 2;
    fi;
    for simulated_name in ${simulated_names[@]+"${simulated_names[@]}"}; do
        [ -n "${purge_set[${simulated_name}]:-}" ] || beyond_record+=("${simulated_name}");
    done;
    would_install=(${simulated_installs[@]+"${simulated_installs[@]}"});
    if [ "${#would_install[@]}" -gt 0 ]; then
        fail "purging ${module_name}'s packages would also install packages no module records: ${would_install[*]}";
        fail "$(what_changed_so_far)";
        return 1;
    fi;
    if [ "${#beyond_record[@]}" -gt 0 ]; then
        fail "purging ${module_name}'s packages would also remove packages outside its record: ${beyond_record[*]}";
        if [ "${teardown_script_ran:-0}" -eq 1 ]; then
            fail "other installed packages depend on them. No package was purged and the module was kept; its scripts/teardown.sh has already run. To leave a package installed on purpose, run teardown again with --keep and its name, once for each package (field guide section 11)";
        else
            fail "other installed packages depend on them. Nothing was changed. To leave a package installed on purpose, run teardown again with --keep and its name, once for each package (field guide section 11)";
        fi;
        return 1;
    fi;
    return 0;
};

# module_listing <directory> <listing file>
#
# Writes one line per entry under the directory to the listing file: its
# type and path, the target of a symbolic link after a NUL byte (which no
# path or target can hold), and the sha256 of a regular file. Sorted, so
# two copies of the same tree give the same bytes; compare the files with
# cmp. A name or link target with a line break is refused, because it
# could make two different trees list alike. Returns 1, after saying why,
# if anything failed: a listing without its hashes proves nothing.
module_listing() {
    local listing_directory="${1}";
    local listing_file="${2}";
    local unsorted_file line_break_name;
    if ! line_break_name="$(cd -- "${listing_directory}" && find . -mindepth 1 \( -name $'*\n*' -o -lname $'*\n*' \) -print -quit)"; then
        fail "cannot list ${listing_directory}";
        return 1;
    fi;
    if [ -n "${line_break_name}" ]; then
        fail "${listing_directory} holds a name or link target with a line break, which lab.sh cannot compare reliably; rename it first";
        return 1;
    fi;
    make_temporary_file || {
        fail "cannot create a temporary file";
        return 1;
    };
    unsorted_file="${made_temporary_file}";
    if ! (
        set -o pipefail;
        cd -- "${listing_directory}" || exit 1;
        find . -mindepth 1 \( -type l -printf 'l %P\0%l\n' \) -o \( -type f -printf 'f %P\n' \) -o -printf '%y %P\n' || exit 1;
        find . -type f -print0 | xargs -0 -r sha256sum || exit 1;
    ) > "${unsorted_file}"; then
        rm -f -- "${unsorted_file}";
        fail "could not list or hash every file under ${listing_directory}";
        return 1;
    fi;
    if ! LC_ALL=C sort -- "${unsorted_file}" > "${listing_file}"; then
        rm -f -- "${unsorted_file}";
        fail "could not sort the listing of ${listing_directory}";
        return 1;
    fi;
    rm -f -- "${unsorted_file}";
    return 0;
};

# remove_module_directory <module>
#
# The one recursive delete in this script, with every guard in front of
# it: a valid name, the exact path under the lab home, no symbolic
# links, and the module marker inside.
remove_module_directory() {
    local module_name="${1}";
    local module_directory;
    module_name_is_valid "${module_name}" || return 2;
    module_directory="$(module_path "${module_name}")";
    if [ -L "${lab_home}" ] || [ -L "${lab_home}/modules" ] || [ -L "${module_directory}" ] \
        || [ ! -f "${lab_home}/${lab_marker_name}" ] || [ ! -f "${module_directory}/${module_marker_name}" ] \
        || [ -L "${lab_home}/${lab_marker_name}" ] || [ -L "${module_directory}/${module_marker_name}" ]; then
        fail "refusing to remove ${module_directory}: a guard did not hold";
        return 1;
    fi;
    rm -rf -- "${module_directory}";
};

command_teardown() {
    local apply_mode=0 module_name="" argument module_directory archive_directory;
    local teardown_script teardown_log teardown_started archived_time plan_status apt_status log_status package_name source_listing archive_listing purge_result=0;
    local -a still_installed=();

    local -a keep_arguments=();
    local -A recorded_seen=();
    local recorded_names;
    keep_requested=();
    teardown_script_ran=0;
    while [ "$#" -gt 0 ]; do
        if [ "${1}" = "--apply" ]; then
            apply_mode=1;
        elif [ "${1}" = "--keep" ]; then
            [ "$#" -ge 2 ] || { print_usage; return 2; };
            keep_arguments+=("${2}");
            shift;
        elif [ -z "${module_name}" ]; then
            module_name="${1}";
        else
            print_usage;
            return 2;
        fi;
        shift;
    done;
    [ -n "${module_name}" ] || { print_usage; return 2; };
    check_lab_configuration || return 2;
    lab_is_ready || return "$?";
    module_is_ready "${module_name}" || return "$?";
    module_directory="$(module_path "${module_name}")";
    teardown_script="${module_directory}/scripts/teardown.sh";
    if refuse_root teardown; then
        return 1;
    fi;
    check_native_architecture_only || return 2;
    if [ "${#keep_arguments[@]}" -gt 0 ]; then
        # The record decides what --keep may name, so a record that cannot
        # be trusted stops here with its own reason.
        if ! recorded_names="$(read_package_list "${module_directory}/state/staged_packages.txt")"; then
            fail "no script ran, no package was purged, and the module was kept";
            return 2;
        fi;
        [ -z "${recorded_names}" ] || while IFS= read -r package_name; do
            recorded_seen["${package_name}"]=1;
        done <<< "${recorded_names}";
        for package_name in "${keep_arguments[@]}"; do
            if ! package_name_is_valid "${package_name}" || [ -z "${recorded_seen[${package_name}]:-}" ]; then
                fail "--keep ${package_name}: not a package in ${module_name}'s record (state/staged_packages.txt)";
                return 2;
            fi;
            keep_requested["${package_name}"]=1;
        done;
    fi;

    if [ "${apply_mode}" -eq 0 ]; then
        say "TEARDOWN PLAN for ${module_name} (nothing is changed without --apply)";
        if [ -f "${teardown_script}" ]; then
            say "  1. run bash scripts/teardown.sh from ${module_directory}; stop if it fails";
        else
            say "  1. no scripts/teardown.sh: anything this module changed outside its packages and its directory stays behind, and verify will show it";
        fi;
        plan_package_purge "${module_name}";
        plan_status="$?";
        [ "${plan_status}" -eq 0 ] || return "${plan_status}";
        say "  2. purge ${#purge_packages[@]} package(s) this module added: ${purge_packages[*]:-none}";
        for package_name in ${kept_packages[@]+"${kept_packages[@]}"}; do
            say "     keep ${package_name}: module ${kept_for[${package_name}]} needs it, so it moves to that module's record";
        done;
        for package_name in ${user_kept_packages[@]+"${user_kept_packages[@]}"}; do
            say "     keep ${package_name}: you asked (--keep, or a kept package needs it); it stays installed and verify will list it";
        done;
        [ "${#gone_packages[@]}" -eq 0 ] || say "     already gone: ${gone_packages[*]}";
        [ "${#purge_packages[@]}" -eq 0 ] || say "     apt-get -s purge confirms nothing else would be removed";
        say "  3. copy ${module_directory} to ${lab_evidence_directory}/modules/${module_name}_<UTC time>";
        say "  4. remove ${module_directory}";
        return 0;
    fi;

    if ! new_evidence_log "${module_directory}/evidence" teardown; then
        fail "cannot create a teardown log in ${module_directory}/evidence; no script ran and no package was purged";
        return 2;
    fi;
    teardown_log="${made_log_file}";
    evidence_write_failed=0;
    if ! teardown_started="$(utc_now)" || [ -z "${teardown_started}" ]; then
        evidence_write_failed=1;
        append_evidence "${teardown_log}" 'teardown not started: clock unreadable\n';
        fail "cannot read the clock for ${teardown_log}; no script ran and no package was purged";
        note_incomplete_log "${teardown_log}";
        return 2;
    fi;
    if ! append_evidence "${teardown_log}" 'teardown started %s\n' "${teardown_started}" \
        || { [ "${#keep_requested[@]}" -gt 0 ] && ! append_evidence "${teardown_log}" 'keep requested: %s\n' "${keep_arguments[*]}"; }; then
        fail "cannot write ${teardown_log}; no script ran and no package was purged";
        return 2;
    fi;

    # Check the purge before anything changes, so a refusal here leaves
    # the host as it was. It is planned again after the module script,
    # which may change what is installed.
    plan_package_purge "${module_name}";
    plan_status="$?";
    if [ "${plan_status}" -ne 0 ]; then
        append_evidence "${teardown_log}" 'package purge refused before the module script ran (status %s); no script ran and no package was purged\n' "${plan_status}";
        note_incomplete_log "${teardown_log}";
        return "${plan_status}";
    fi;

    if [ -f "${teardown_script}" ]; then
        say "Running the module's own teardown: bash scripts/teardown.sh";
        teardown_script_ran=1;
        ( cd -- "${module_directory}" && bash scripts/teardown.sh ) 2>&1 | tee -a "${teardown_log}";
        local -a script_statuses=("${PIPESTATUS[@]}");
        # Both statuses count before either decides the return: a failed
        # script whose output was also lost reports both.
        [ "${script_statuses[1]}" -eq 0 ] || evidence_write_failed=1;
        if [ "${script_statuses[0]}" -ne 0 ]; then
            append_evidence "${teardown_log}" 'module teardown script failed\n';
            fail "scripts/teardown.sh failed; no package was purged and the module was kept";
            note_incomplete_log "${teardown_log}";
            return 1;
        fi;
        # The evidence of what the script did is part of the teardown; a
        # script whose output is lost stops here, with the module kept.
        if [ "${script_statuses[1]}" -ne 0 ]; then
            append_evidence "${teardown_log}" 'module teardown script output could not all be written here\n';
            fail "scripts/teardown.sh ran, but its output could not all be written to ${teardown_log}; no package was purged and the module was kept";
            return 1;
        fi;
    elif ! append_evidence "${teardown_log}" 'no module teardown script\n'; then
        fail "cannot write ${teardown_log}; no script ran and no package was purged";
        return 2;
    fi;

    plan_package_purge "${module_name}";
    plan_status="$?";
    if [ "${plan_status}" -ne 0 ]; then
        if [ "${teardown_script_ran}" -eq 1 ]; then
            append_evidence "${teardown_log}" 'package purge refused or not planned (status %s); the module script had already run\n' "${plan_status}";
        else
            append_evidence "${teardown_log}" 'package purge refused or not planned (status %s); there was no module script to run\n' "${plan_status}";
        fi;
        note_incomplete_log "${teardown_log}";
        return "${plan_status}";
    fi;
    if [ "${#purge_packages[@]}" -gt 0 ]; then
        local -A planned_purge=() before_purge=();
        local -a removed_outside=() installed_outside=();
        for package_name in "${purge_packages[@]}"; do
            planned_purge["${package_name}"]=1;
        done;
        for package_name in "${!installed_packages[@]}"; do
            before_purge["${package_name}"]=1;
        done;
        say "Purging with: sudo apt-get purge -y ${purge_packages[*]}";
        sudo apt-get purge -y "${purge_packages[@]}" 2>&1 | tee -a "${teardown_log}";
        local -a pipe_statuses=("${PIPESTATUS[@]}");
        apt_status="${pipe_statuses[0]}";
        log_status="${pipe_statuses[1]}";
        [ "${log_status}" -eq 0 ] || evidence_write_failed=1;
        # The purge is proven by reading the package database again; a
        # database that cannot be read proves nothing, so the module stays.
        if ! load_installed_packages; then
            append_evidence "${teardown_log}" 'could not read the package database after apt-get exited %s\n' "${apt_status}";
            fail "apt-get exited ${apt_status}, and the package database could not be read afterwards, so the purge is unproven; the module was left in place";
            note_incomplete_log "${teardown_log}";
            return 2;
        fi;
        for package_name in "${purge_packages[@]}"; do
            [ -z "${installed_packages[${package_name}]+set}" ] || still_installed+=("${package_name}");
        done;
        # The simulation was a forecast. If the package database changed
        # between it and the real purge, apt may have removed more.
        for package_name in "${!before_purge[@]}"; do
            if [ -z "${installed_packages[${package_name}]+set}" ] && [ -z "${planned_purge[${package_name}]:-}" ]; then
                removed_outside+=("${package_name}");
            fi;
        done;
        for package_name in "${!installed_packages[@]}"; do
            [ -n "${before_purge[${package_name}]:-}" ] || installed_outside+=("${package_name}");
        done;
        # Every outcome is reported before the result is decided, so one
        # problem never hides another.
        local outside_display;
        if [ "${#installed_outside[@]}" -gt 0 ]; then
            outside_display="$(sorted_display "${installed_outside[@]}")";
            append_evidence "${teardown_log}" 'apt also installed, outside the plan: %s\n' "${outside_display}";
            fail "apt-get also installed packages outside the plan: ${outside_display}. No module records them; remove them if you do not need them";
            purge_result=1;
        fi;
        if [ "${#removed_outside[@]}" -gt 0 ]; then
            outside_display="$(sorted_display "${removed_outside[@]}")";
            append_evidence "${teardown_log}" 'gone after the purge, outside the plan: %s\n' "${outside_display}";
            fail "packages outside the plan are gone after the purge: ${outside_display}. The package database changed after the check; reinstall them if you need them (sudo apt-get install ${outside_display})";
            purge_result=1;
        fi;
        if [ "${apt_status}" -ne 0 ] || [ "${#still_installed[@]}" -gt 0 ]; then
            append_evidence "${teardown_log}" 'purge incomplete: apt-get exit %s; still installed: %s\n' "${apt_status}" "${still_installed[*]:-none}";
            fail "purge incomplete (apt-get exited ${apt_status}; still installed: ${still_installed[*]:-none})";
            purge_result=1;
        fi;
        if [ "${purge_result}" -ne 0 ]; then
            fail "the module was left in place";
            note_incomplete_log "${teardown_log}";
            return 1;
        fi;
    fi;
    # A package another module still needs stays installed, and that
    # module's teardown becomes responsible for it. The plan just checked
    # that module's state directory (module_is_ready), and only the purge
    # ran since.
    for package_name in ${kept_packages[@]+"${kept_packages[@]}"}; do
        if ! merge_into_list "$(module_path "${kept_for[${package_name}]}")/state/staged_packages.txt" "${package_name}"; then
            append_evidence "${teardown_log}" 'could not hand %s to module %s\n' "${package_name}" "${kept_for[${package_name}]}";
            fail "could not hand ${package_name} to module ${kept_for[${package_name}]} (its state/staged_packages.txt is not writable); ${module_name} was left in place so the record is not lost";
            note_incomplete_log "${teardown_log}";
            return 1;
        fi;
        append_evidence "${teardown_log}" 'kept %s: handed to module %s\n' "${package_name}" "${kept_for[${package_name}]}";
    done;
    if ! archived_time="$(utc_now)" || [ -z "${archived_time}" ]; then
        archived_time="clock unreadable";
        evidence_write_failed=1;
    fi;
    append_evidence "${teardown_log}" 'purged: %s\nalready gone: %s\nkept on request: %s\narchive started %s\n' \
        "${purge_packages[*]:-none}" "${gone_packages[*]:-none}" "${user_kept_packages[*]:-none}" "${archived_time}";
    # The log is archived with the module and is the record of what this
    # teardown did; an incomplete one keeps the module, so the teardown can
    # be run again and recorded in full.
    if [ "${evidence_write_failed}" -eq 1 ]; then
        fail "${teardown_log} could not all be written. Packages were purged as shown above; the module was left in place, so run teardown again to finish it";
        return 1;
    fi;

    local archive_stamp;
    if ! archive_stamp="$(utc_stamp)" || [ -z "${archive_stamp}" ]; then
        fail "cannot read the clock to name the archive; the module was left in place, so run teardown again";
        return 1;
    fi;
    archive_directory="${lab_evidence_directory}/modules/${module_name}_${archive_stamp}";
    if [ -e "${archive_directory}" ]; then
        fail "${archive_directory} already exists; wait a second and run teardown again";
        return 1;
    fi;
    make_private_directories "${lab_evidence_directory}/modules" || return 2;
    if ! cp -a -- "${module_directory}" "${archive_directory}"; then
        fail "could not copy the module to ${archive_directory}; the module was left in place";
        return 1;
    fi;
    # Paths, types, link targets, and each file's sha256 must agree.
    # Directory sizes depend on the file system's history, so directories
    # are compared by path and type only.
    if ! make_temporary_file; then
        fail "cannot create a temporary file; the module was left in place";
        return 1;
    fi;
    source_listing="${made_temporary_file}";
    if ! make_temporary_file; then
        fail "cannot create a temporary file; the module was left in place";
        return 1;
    fi;
    archive_listing="${made_temporary_file}";
    if ! module_listing "${module_directory}" "${source_listing}" || ! module_listing "${archive_directory}" "${archive_listing}"; then
        fail "the archived copy is unchecked; the module was left in place";
        return 1;
    fi;
    if [ ! -s "${source_listing}" ] || ! cmp -s -- "${source_listing}" "${archive_listing}"; then
        fail "the archived copy does not match the module; the module was left in place";
        return 1;
    fi;
    remove_module_directory "${module_name}" || return 1;
    say "Module ${module_name} archived to ${archive_directory} and removed.";
    if [ "${#user_kept_packages[@]}" -gt 0 ]; then
        say "Kept installed, as asked: ${user_kept_packages[*]}. No module records them now; verify will list them as added.";
    fi;
    say "Next: bash lab.sh verify";
    return 0;
};

command_close() {
    local apply_mode=0 entry_name marker_line;
    local -a unexpected_entries=() remaining_modules=();
    case "${1:-}" in
        "") ;;
        --apply) apply_mode=1 ;;
        *) print_usage; return 2 ;;
    esac;
    [ "$#" -le 1 ] || { print_usage; return 2; };
    check_lab_configuration || return 2;
    if refuse_root close; then
        return 1;
    fi;
    lab_is_ready || return "$?";
    local module_names;
    module_names="$(list_module_names)" || return 2;
    [ -z "${module_names}" ] || mapfile -t remaining_modules <<< "${module_names}";
    if [ "${#remaining_modules[@]}" -gt 0 ]; then
        fail "modules remain; tear each down first: ${remaining_modules[*]}";
        return 1;
    fi;
    for entry_name in "${lab_home}"/* "${lab_home}"/.[!.]* "${lab_home}"/..?* "${lab_home}"/modules/* "${lab_home}"/modules/.[!.]* "${lab_home}"/modules/..?*; do
        [ -e "${entry_name}" ] || [ -L "${entry_name}" ] || continue;
        case "${entry_name}" in
            "${lab_home}/${lab_marker_name}"|"${lab_home}/modules") continue ;;
        esac;
        unexpected_entries+=("${entry_name}");
    done;
    if [ "${#unexpected_entries[@]}" -gt 0 ]; then
        fail "the lab home holds things this script did not make; move or delete them yourself:";
        printf '  %s\n' "${unexpected_entries[@]}" >&2;
        return 1;
    fi;
    # close ends with verify, which compares against the baseline. A
    # baseline that verify could not read is found now, before anything
    # is removed, not after the lab home is gone.
    if ! parse_snapshot "$(baseline_path)"; then
        fail "${parse_error}";
        fail "close needs a baseline that verify can read, and this one cannot be; nothing was removed. A baseline from an older lab.sh revision is finished with that revision, or kept as evidence while a new lab starts";
        return 2;
    fi;
    if [ "${apply_mode}" -eq 0 ]; then
        say "CLOSE PLAN: remove the empty lab home ${lab_home}, then run verify. Nothing changed; add --apply.";
        return 0;
    fi;
    # rmdir removes only empty directories, so nothing unexpected can go.
    # The marker stays until the last step: if that step fails, it is put
    # back, so the lab is still a lab and close can be run again.
    if ! marker_line="$(cat -- "${lab_home}/${lab_marker_name}")"; then
        fail "cannot read ${lab_home}/${lab_marker_name}, which close puts back if its last step fails; nothing was removed";
        return 2;
    fi;
    if ! rmdir -- "${lab_home}/modules"; then
        fail "could not remove ${lab_home}/modules; the lab was left as it was";
        return 1;
    fi;
    if ! rm -f -- "${lab_home:?}/${lab_marker_name}"; then
        if mkdir -m 0750 -- "${lab_home}/modules" 2> /dev/null; then
            fail "could not remove ${lab_marker_name}; it and the modules directory are still there, so lab.sh still treats ${lab_home} as a lab and close can run again";
        else
            fail "could not remove ${lab_marker_name}, which is still there, so lab.sh still treats ${lab_home} as a lab; could not put back its modules directory (mkdir -m 0750 ${lab_home}/modules) before close runs again";
        fi;
        return 1;
    fi;
    if ! rmdir -- "${lab_home}"; then
        local modules_back=1 marker_back=1;
        mkdir -m 0750 -- "${lab_home}/modules" 2> /dev/null || modules_back=0;
        printf '%s\n' "${marker_line}" > "${lab_home}/${lab_marker_name}" || marker_back=0;
        if [ "${marker_back}" -eq 0 ]; then
            if [ "${modules_back}" -eq 0 ]; then
                fail "could not remove ${lab_home}, and could not put back its marker ${lab_marker_name} or its modules directory; lab.sh no longer treats it as a lab, so move ${lab_home} aside yourself before the next init";
            else
                fail "could not remove ${lab_home}, and could not put back its marker ${lab_marker_name}; lab.sh no longer treats it as a lab, so move ${lab_home} aside yourself before the next init";
            fi;
            return 1;
        fi;
        if [ "${modules_back}" -eq 0 ]; then
            fail "could not remove ${lab_home}, and could not put back its modules directory; its marker is back, so lab.sh still treats it as a lab, but it cannot list modules until the directory exists again (mkdir -m 0750 ${lab_home}/modules); run close again once ${lab_home} is empty";
            return 1;
        fi;
        fail "could not remove ${lab_home}; its marker and modules directory were put back, so run close again once it is empty";
        return 1;
    fi;
    say "Lab home removed: ${lab_home}";
    command_verify;
    return "$?";
};

command_snapshot() {
    local snapshot_label="${1:-manual}";
    local snapshot_file;
    [ "$#" -le 1 ] || { print_usage; return 2; };
    if ! snapshot_label_is_valid "${snapshot_label}"; then
        fail "invalid label: ${snapshot_label} (lowercase letters, digits, hyphens; up to 31 characters)";
        return 2;
    fi;
    check_lab_configuration || return 2;
    if refuse_root snapshot; then
        return 1;
    fi;
    make_private_directories "${lab_evidence_directory}/snapshots" || return 2;
    write_new_snapshot "${snapshot_label}" || return "$?";
    say "${written_snapshot_file}";
    return 0;
};

# write_new_snapshot <label>
#
# Writes a snapshot named <UTC time>_<label>.snapshot in the snapshots
# directory and sets written_snapshot_file. Two snapshots in the same
# second get -2, -3, and so on, instead of one refusing the other.
written_snapshot_file="";
write_new_snapshot() {
    local snapshot_label="${1}";
    local base_name candidate_file attempt=1 write_status name_stamp;
    if ! name_stamp="$(utc_stamp)" || [ -z "${name_stamp}" ]; then
        fail "cannot read the clock to name the snapshot";
        return 2;
    fi;
    base_name="${lab_evidence_directory}/snapshots/${name_stamp}_${snapshot_label}";
    while [ "${attempt}" -le 9 ]; do
        if [ "${attempt}" -eq 1 ]; then
            candidate_file="${base_name}.snapshot";
        else
            candidate_file="${base_name}-${attempt}.snapshot";
        fi;
        if [ ! -e "${candidate_file}" ]; then
            write_snapshot "${snapshot_label}" "${candidate_file}";
            write_status="$?";
            if [ "${write_status}" -eq 0 ]; then
                written_snapshot_file="${candidate_file}";
                return 0;
            fi;
            [ "${write_status}" -eq 1 ] || return "${write_status}";
        fi;
        attempt=$((attempt + 1));
    done;
    fail "nine snapshots named ${base_name##*/} already exist this second";
    return 1;
};

command_verify() {
    local baseline_file snapshot_file compare_status;
    local -a remaining_modules=();
    [ "$#" -eq 0 ] || { print_usage; return 2; };
    check_lab_configuration || return 2;
    if refuse_root verify; then
        return 1;
    fi;
    baseline_file="$(baseline_path)";
    if [ ! -f "${baseline_file}" ]; then
        fail "no baseline at ${baseline_file}; nothing to verify against (bash lab.sh init records one)";
        return 2;
    fi;
    make_private_directories "${lab_evidence_directory}/snapshots" || return 2;
    write_new_snapshot verify || return "$?";
    snapshot_file="${written_snapshot_file}";
    compare_snapshots "${baseline_file}" "${snapshot_file}";
    compare_status="$?";
    if [ "${compare_status}" -eq 0 ]; then
        say "VERIFY: this host matches the baseline in the ${last_compared_sections} of ${#lab_snapshot_sections[@]} sections both snapshots could read.";
        say "  This covers only what those sections record; version changes are shown above and left out of the count.";
    elif [ "${compare_status}" -eq 1 ]; then
        say "VERIFY: this host differs from the baseline.";
        local module_names;
        if ! module_names="$(list_module_names 2> /dev/null)"; then
            say "  The modules directory could not be listed, so this cannot say which modules remain.";
        elif [ -n "${module_names}" ]; then
            mapfile -t remaining_modules <<< "${module_names}";
            say "  Modules still in the lab, whose changes are expected to show: ${remaining_modules[*]}";
        fi;
    fi;
    say "Snapshot kept: ${snapshot_file}";
    return "${compare_status}";
};

print_usage() {
    cat >&2 <<'USAGE'
usage: bash lab.sh preflight
       bash lab.sh init [--allow-default-name]
       bash lab.sh module new <name>
       bash lab.sh module list
       bash lab.sh stage <module> <package>... [--apply]
       bash lab.sh teardown <module> [--keep <package>]... [--apply]
       bash lab.sh close [--apply]
       bash lab.sh verify
       bash lab.sh snapshot [label]
       bash lab.sh compare <snapshot_a> <snapshot_b>
USAGE
};

main() {
    local lab_command="${1:-}";
    local command_status;
    trap remove_temporary_files EXIT;
    trap 'remove_temporary_files; exit 2' INT TERM HUP;
    # Files lab.sh makes are never writable by your group or by others;
    # read_package_list refuses a record that is.
    umask 0027;
    lab_run_process="${BASHPID}";
    if ! lab_run_directory="$(mktemp -d "${TMPDIR:-/tmp}/.lab_temporary.XXXXXX")" || [ -z "${lab_run_directory}" ]; then
        lab_run_directory="";
        fail "cannot create a private temporary directory in ${TMPDIR:-/tmp}";
        return 2;
    fi;
    [ "$#" -gt 0 ] && shift;
    case "${lab_command}" in
        preflight)
            [ "$#" -eq 0 ] || { print_usage; return 2; };
            command_preflight
            ;;
        init) command_init "$@" ;;
        module) command_module "$@" ;;
        stage) command_stage "$@" ;;
        teardown) command_teardown "$@" ;;
        close) command_close "$@" ;;
        verify) command_verify "$@" ;;
        snapshot) command_snapshot "$@" ;;
        compare)
            [ "$#" -eq 2 ] || { print_usage; return 2; };
            compare_snapshots "${1}" "${2}"
            ;;
        *)
            print_usage;
            return 2
            ;;
    esac;
    command_status="$?";
    return "${command_status}";
};

if [ "${LAB_LIBRARY_ONLY:-0}" != "1" ]; then
    main "$@";
    exit "$?";
fi;
