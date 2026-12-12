#!/usr/bin/env bash
# shellcheck disable=SC2329,SC2317,SC2016
# (File-wide, so it sits right after the shebang. Each test function is
# called by name through run_test at the end of the file, which shellcheck
# cannot follow: SC2329 from shellcheck 0.10 on, SC2317 before it. The code
# handed to run_library and override_command is single-quoted on purpose,
# so its ${...} expands when that code runs, not when the test is read (SC2016).)
#
# ---------------------------------------------------------------------
# Path:         test/run_all_tests.sh
# Project:      disposable-lab-starter
# Description:  The test suite for lab.sh. Prints one TAP line per test
#               and exits 0 only when every test passed and at least one
#               ran. Runs as an ordinary user; lab.sh refuses every
#               writing command as root, and the tests prove each refusal
#               with LAB_TEST_AS_ROOT=1, which can only add a refusal.
# Revision:     12 (December 2026: the file-wide directive also names
#               SC2317, the name shellcheck before 0.10 gives the check
#               that 0.10 and later call SC2329, so the Ubuntu 24.04
#               runner's shellcheck reads the same rule; no test changed)
#               11 (two tests for lab.sh Revision 11, each failing on
#               Revision 10: a comparison with no section readable in
#               both snapshots is refused, and a stage whose apt-get
#               exits 0 with a requested package left uninstalled exits 1
#               and names it; the apt-get stand-in gains
#               SHIM_APT_INSTALL_SKIP)
#               10 (14 tests for lab.sh Revision 10: 13 fail on
#               Revision 9, and one covers a dpkg that cannot be asked,
#               which Revision 9 already refused; faults reach the array
#               mapfile fills by name, so one test fails on either
#               revision; two tests follow changed wording and one
#               printf, and the dpkg-query stand-in adds an architecture)
#               9 (16 tests for lab.sh Revision 9 and the example
#               module Revision 7, each failing on Revision 8; faults a
#               read loop could hide are injected into both read and
#               mapfile, so each test fails on Revision 8 and checks the
#               count Revision 9 adds; the preflight test's tool list
#               gains dpkg)
#               8 (26 tests for lab.sh Revision 8 and the example
#               module Revision 6: 24 fail on Revision 7 and two guard a
#               fix; three tests tightened so they cannot
#               pass for the wrong reason: the failed merge step must
#               report status 1 after reaching its fault, the directory at
#               the unit name must exist and be listed, and the earlier-
#               addition message names its exceptions)
#               7 (32 tests for lab.sh Revision 7 and the example
#               module Revision 5, each failing on Revision 6 or
#               guarding a fix against a later change; the two
#               same-second log tests freeze the clock instead of hoping
#               for a fast host; snapshot tests read the one snapshot,
#               never the first glob match; the summary line separates
#               passed from skipped)
#               6 (25 tests for lab.sh Revision 6 and the example
#               module Revision 4; two read the snapshot with a glob
#               instead of ls, as shellcheck asks)
#               4 (setting names spelled out in full)
#               3 (28 tests for lab.sh Revision 3 and the
#               example module Revision 3; root refusals tested without
#               sudo, plus one real-root test where sudo needs no password)
# Updated:      December 2026
# Usage:        bash test/run_all_tests.sh
# ---------------------------------------------------------------------

set -u;

# shellcheck source=test/test_helpers.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/test_helpers.sh";

if [ "${EUID}" -eq 0 ]; then
    printf 'Bail out! run the suite as an ordinary user, not root\n';
    exit 2;
fi;
real_sudo="$(command -v sudo || true)";

# ---------------------------------------------------------------------
# Configuration and usage
# ---------------------------------------------------------------------

test_relative_lab_home() {
    LAB_HOME="relative/lab" run_lab init;
    assert_status 2;
    assert_error_contains "LAB_HOME must be an absolute path";
    assert_path_absent "${evidence_path}";
};

test_dot_dot_lab_home() {
    LAB_HOME="${HOME}/lab/../elsewhere" run_lab init;
    assert_status 2;
    assert_error_contains "plain path";
};

test_trailing_slash_lab_home() {
    LAB_HOME="${HOME}/lab/" run_lab init;
    assert_status 2;
    assert_error_contains "plain path";
};

test_home_as_lab_home() {
    LAB_HOME="${HOME}" run_lab init;
    assert_status 2;
    assert_error_contains "must not be your home directory itself";
};

test_evidence_inside_lab_home() {
    LAB_EVIDENCE_DIRECTORY="${lab_home_path}/evidence" run_lab init;
    assert_status 2;
    assert_error_contains "neither inside the other";
    assert_path_absent "${lab_home_path}";
};

test_lab_home_inside_evidence() {
    LAB_HOME="${evidence_path}/lab" run_lab init;
    assert_status 2;
    assert_error_contains "neither inside the other";
};

test_usage_errors() {
    run_lab;
    assert_status 2;
    assert_error_contains "usage:";
    run_lab frobnicate;
    assert_status 2;
    run_lab preflight extra;
    assert_status 2;
    run_lab compare only-one;
    assert_status 2;
};

# ---------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------

test_preflight_healthy_host() {
    run_lab preflight;
    assert_status 0;
    assert_output_contains "PASS  platform               WSL2, distribution lab-ubuntu-2404";
    assert_output_contains "PASS  dedicated distribution lab-ubuntu-2404";
    assert_output_contains "PASS  systemd";
    assert_output_contains "fail";
    assert_output_lacks "FAIL ";
    assert_output_contains "0 fail";
};

test_preflight_changes_nothing() {
    local before after;
    before="$(find "${HOME}" | LC_ALL=C sort)";
    run_lab preflight;
    after="$(find "${HOME}" | LC_ALL=C sort)";
    assert_equal "${after}" "${before}";
    assert_no_sudo_calls;
    assert_output_contains "read-only";
};

test_preflight_default_distribution_name() {
    WSL_DISTRO_NAME="Ubuntu-24.04" run_lab preflight;
    assert_status 0;
    assert_output_contains "WARN  dedicated distribution Ubuntu-24.04 is a default name";
};

test_preflight_without_systemd() {
    rmdir "${LAB_SYSTEMD_RUN_DIRECTORY}";
    run_lab preflight;
    assert_status 0;
    assert_output_contains "WARN  systemd";
    assert_output_contains "[boot] systemd=true";
};

test_preflight_degraded_system() {
    SHIM_SYSTEM_STATE="degraded" run_lab preflight;
    assert_status 0;
    assert_output_contains "WARN  system state";
    assert_output_contains "the baseline records them";
};

test_preflight_user_manager_missing() {
    SHIM_SYSTEMCTL_USER_FAIL=1 run_lab preflight;
    assert_status 0;
    assert_output_contains "WARN  user manager";
    assert_output_contains "Failed to connect to bus";
};

test_preflight_wrong_distribution() {
    printf 'NAME="Fedora Linux"\nID=fedora\nVERSION_ID=41\n' > "${LAB_OS_RELEASE_FILE}";
    run_lab preflight;
    assert_status 1;
    assert_output_contains "FAIL  distribution";
};

test_preflight_windows_drive() {
    LAB_HOME="/mnt/c/Users/lab-user/disposable-lab" run_lab preflight;
    assert_output_contains "WARN  lab on Linux disk";
};

test_preflight_free_space() {
    SHIM_DF_AVAILABLE_KB=524288 run_lab preflight;
    assert_status 1;
    assert_output_contains "FAIL  free space";
    SHIM_DF_AVAILABLE_KB=3145728 run_lab preflight;
    assert_status 0;
    assert_output_contains "WARN  free space";
};

test_preflight_empty_package_lists() {
    rm -f "${LAB_APT_LISTS_DIRECTORY}"/*;
    run_lab preflight;
    assert_output_contains "WARN  package lists";
    assert_output_contains "sudo apt-get update";
};

test_preflight_wsl1() {
    printf '4.4.0-22621-Microsoft\n' > "${LAB_KERNEL_RELEASE_FILE}";
    run_lab preflight;
    assert_output_contains "WARN  platform";
    assert_output_contains "wsl --set-version";
};

# ---------------------------------------------------------------------
# init and snapshots
# ---------------------------------------------------------------------

test_init_records_baseline_before_lab_home() {
    run_lab init;
    assert_status 0;
    assert_path_exists "${evidence_path}/baseline.snapshot";
    assert_file_contains "${evidence_path}/baseline.snapshot" "lab_home absent";
    assert_path_exists "${lab_home_path}/.disposable-lab";
    assert_path_exists "${lab_home_path}/modules";
    assert_equal "$(stat -c '%a' "${evidence_path}")" "700";
    assert_no_sudo_calls;
};

test_init_refuses_existing_baseline() {
    local before_checksum;
    run_lab init;
    before_checksum="$(cksum < "${evidence_path}/baseline.snapshot")";
    run_lab init;
    assert_status 1;
    assert_error_contains "a baseline already exists";
    assert_equal "$(cksum < "${evidence_path}/baseline.snapshot")" "${before_checksum}";
};

test_init_refuses_existing_lab_home() {
    mkdir -p "${lab_home_path}";
    run_lab init;
    assert_status 1;
    assert_error_contains "already exists, and there is no baseline";
    assert_path_absent "${evidence_path}/baseline.snapshot";
};

test_root_is_refused() {
    # LAB_TEST_AS_ROOT=1 makes lab.sh act as if it ran as root; it can
    # only add the refusal, so this test needs no sudo.
    LAB_TEST_AS_ROOT=1 run_lab init;
    assert_status 1;
    assert_error_contains "do not run init as root";
    assert_path_absent "${evidence_path}";
};

test_real_root_is_refused() {
    # The same refusal as a real root user, through sudo. Skipped where
    # sudo asks for a password; the test workflow has passwordless sudo.
    if [ -z "${real_sudo}" ] || ! "${real_sudo}" -n true 2> /dev/null; then
        skip_test "needs passwordless sudo to run lab.sh as root";
        return 0;
    fi;
    lab_output="$("${real_sudo}" -n env HOME="${HOME}" PATH="${PATH}" SHIM_STATE="${SHIM_STATE}" \
        LAB_OS_RELEASE_FILE="${LAB_OS_RELEASE_FILE}" LAB_KERNEL_RELEASE_FILE="${LAB_KERNEL_RELEASE_FILE}" \
        LAB_SYSTEMD_RUN_DIRECTORY="${LAB_SYSTEMD_RUN_DIRECTORY}" bash "${lab_script}" init 2>&1)";
    lab_status="$?";
    lab_error="${lab_output}";
    assert_status 1;
    assert_error_contains "do not run init as root";
    assert_path_absent "${evidence_path}";
};

test_snapshot_is_complete() {
    local snapshot_file section_name;
    run_lab snapshot first;
    assert_status 0;
    snapshot_file="${lab_output}";
    assert_path_exists "${snapshot_file}";
    for section_name in packages listeners units-enabled-system units-enabled-user units-failed-system units-failed-user user-unit-files cron-user groups lab-home; do
        assert_file_contains "${snapshot_file}" "[${section_name}]";
    done;
    assert_file_contains "${snapshot_file}" "# end of snapshot";
    assert_file_contains "${snapshot_file}" "# platform: wsl2";
    assert_file_contains "${snapshot_file}" "tcp 127.0.0.53%lo:53";
    assert_file_contains "${snapshot_file}" "cron.service";
};

test_snapshot_makes_private_directories() {
    local saved_umask;
    saved_umask="$(umask)";
    umask 022;
    run_lab snapshot first;
    umask "${saved_umask}";
    assert_status 0;
    assert_equal "$(stat -c '%a' "${evidence_path}")" "700";
    assert_equal "$(stat -c '%a' "${evidence_path}/snapshots")" "700";
};

test_snapshot_skips_removed_packages() {
    printf 'rc \toldtool\t1.0-1\n' >> "${SHIM_STATE}/dpkg_db";
    run_lab snapshot;
    assert_file_lacks "${lab_output}" "oldtool";
    assert_file_contains "${lab_output}" "tzdata";
};

test_snapshot_marks_unreadable_packages() {
    SHIM_DPKG_FAIL=2 run_lab snapshot;
    assert_status 0;
    assert_file_contains "${lab_output}" "!unavailable dpkg-query exited 2";
};

test_snapshot_marks_unreachable_user_manager() {
    local section_name;
    SHIM_SYSTEMCTL_USER_FAIL=1 run_lab snapshot;
    for section_name in units-enabled-user units-failed-user; do
        assert_equal "$(section_lines "${lab_output}" "${section_name}")" "!unavailable systemctl exited 1: Failed to connect to bus: No medium found";
    done;
    assert_equal "$(section_lines "${lab_output}" units-enabled-system)" "$(printf 'cron.service\nssh.socket')";
};

test_interrupted_run_leaves_no_temporary_file() {
    local lab_process;
    mkdir -p "${evidence_path}/snapshots";
    SHIM_SS_SLEEP=2 bash "${lab_script}" snapshot slow > /dev/null 2>&1 &
    lab_process="$!";
    sleep 0.5;
    if [ "$(find "${evidence_path}/snapshots" -name '.lab_temporary.*' | wc -l)" -eq 0 ]; then
        note_failure "the test did not catch the run in progress";
    fi;
    kill -TERM "${lab_process}";
    wait "${lab_process}" 2> /dev/null;
    assert_equal "$(find "${evidence_path}" "${TMPDIR}" -name '.lab_temporary.*' | wc -l)" "0";
    assert_equal "$(find "${evidence_path}/snapshots" -name '*_slow.snapshot' | wc -l)" "0";
};

test_snapshot_empty_enabled_list() {
    run_lab snapshot;
    assert_equal "$(section_lines "${lab_output}" units-enabled-user)" "";
    assert_file_lacks "${lab_output}" "!unavailable";
    : > "${SHIM_STATE}/units_enabled_system";
    run_lab snapshot empty-system;
    assert_equal "$(section_lines "${lab_output}" units-enabled-system)" "";
};

test_snapshot_without_systemd() {
    rmdir "${LAB_SYSTEMD_RUN_DIRECTORY}";
    run_lab snapshot;
    assert_file_contains "${lab_output}" "!unavailable systemd is not the service manager on this host";
};

test_snapshot_cron() {
    run_lab snapshot no-crontab;
    assert_file_lacks "${lab_output}" "!unavailable crontab";
    printf '# a comment\n\n17 3 * * * bash /home/lab-user/backup.sh\n' > "${SHIM_STATE}/crontab";
    run_lab snapshot with-crontab;
    assert_file_contains "${lab_output}" "17 3 * * * bash /home/lab-user/backup.sh";
    assert_file_lacks "${lab_output}" "a comment";
    SHIM_CRONTAB_FAIL=1 run_lab snapshot broken-crontab;
    assert_file_contains "${lab_output}" "!unavailable crontab -l exited 1";
};

test_snapshot_user_unit_files() {
    mkdir -p "${HOME}/.config/systemd/user/default.target.wants";
    : > "${HOME}/.config/systemd/user/lab-web.service";
    ln -s ../lab-web.service "${HOME}/.config/systemd/user/default.target.wants/lab-web.service";
    run_lab snapshot;
    assert_file_contains "${lab_output}" "lab-web.service";
    assert_file_contains "${lab_output}" "default.target.wants/lab-web.service";
};

test_snapshot_never_overwrites() {
    local target_file before_checksum;
    mkdir -p "${evidence_path}/snapshots";
    target_file="${evidence_path}/snapshots/kept.snapshot";
    printf 'earlier evidence\n' > "${target_file}";
    before_checksum="$(cksum < "${target_file}")";
    lab_output="$(LAB_LIBRARY_ONLY=1 bash -c 'source "$1"; write_snapshot again "$2"; printf "status=%s\n" "$?"; remove_temporary_files' _ "${lab_script}" "${target_file}" 2>&1)";
    assert_equal "$(cksum < "${target_file}")" "${before_checksum}";
    assert_output_contains "never overwritten";
    assert_output_contains "status=1";
};

test_snapshots_in_one_second_get_new_names() {
    mkdir -p "${evidence_path}/snapshots";
    lab_output="$(LAB_LIBRARY_ONLY=1 bash -c 'source "$1"; utc_stamp() { printf "20260101T000000Z\n"; }; for attempt in 1 2 3; do write_new_snapshot verify || exit 9; printf "%s\n" "${written_snapshot_file##*/}"; done; remove_temporary_files' _ "${lab_script}" 2>&1)";
    assert_output_contains "20260101T000000Z_verify.snapshot";
    assert_output_contains "20260101T000000Z_verify-2.snapshot";
    assert_output_contains "20260101T000000Z_verify-3.snapshot";
    assert_output_lacks "ERROR";
};

test_snapshot_label_is_checked() {
    run_lab snapshot "../escape";
    assert_status 2;
    assert_error_contains "invalid label";
};

# ---------------------------------------------------------------------
# compare
# ---------------------------------------------------------------------

take_two_snapshots() {
    run_lab snapshot before;
    first_snapshot="${lab_output}";
    "$@";
    run_lab snapshot after;
    second_snapshot="${lab_output}";
};

do_nothing() {
    :;
};

test_compare_identical() {
    take_two_snapshots do_nothing;
    run_lab compare "${first_snapshot}" "${second_snapshot}";
    assert_status 0;
    assert_output_contains "RESULT: MATCH in all 10 sections compared";
};

add_jq_outside_lab() {
    install_in_shim_db jq 1.7.1-3build1;
};

test_compare_added_package() {
    take_two_snapshots add_jq_outside_lab;
    run_lab compare "${first_snapshot}" "${second_snapshot}";
    assert_status 1;
    assert_output_contains "[packages] DIFFERS: 1 added, 0 removed";
    assert_output_contains "  + jq 1.7.1-3build1";
};

upgrade_tzdata() {
    sed -i 's/2026a-0ubuntu0.24.04/2026b-0ubuntu0.24.04/' "${SHIM_STATE}/dpkg_db";
};

test_compare_version_change_is_not_counted() {
    take_two_snapshots upgrade_tzdata;
    run_lab compare "${first_snapshot}" "${second_snapshot}";
    assert_status 0;
    assert_output_contains "~ tzdata 2026a-0ubuntu0.24.04 -> 2026b-0ubuntu0.24.04 (version change; not counted)";
};

open_two_listeners() {
    printf 'tcp   LISTEN 0 5 0.0.0.0:8765 0.0.0.0:*\ntcp   LISTEN 0 5 127.0.0.1:8080 0.0.0.0:*\ntcp   LISTEN 0 5 [::]:9090 [::]:*\n' >> "${SHIM_STATE}/ss_output";
};

test_compare_marks_wildcard_listeners() {
    take_two_snapshots open_two_listeners;
    run_lab compare "${first_snapshot}" "${second_snapshot}";
    assert_status 1;
    assert_output_contains "  + tcp 0.0.0.0:8765  (wildcard address, wider than loopback)";
    assert_output_contains "  + tcp [::]:9090  (wildcard address, wider than loopback)";
    assert_output_contains "  + tcp 127.0.0.1:8080";
    assert_output_lacks "127.0.0.1:8080  (listens";
};

test_compare_unreadable_in_both() {
    export SHIM_SYSTEMCTL_USER_FAIL=1;
    take_two_snapshots do_nothing;
    run_lab compare "${first_snapshot}" "${second_snapshot}";
    assert_status 0;
    assert_output_contains "[units-enabled-user] not compared: unreadable in both snapshots";
    assert_output_contains "RESULT: MATCH in all 8 sections compared";
    assert_output_contains "NOT COMPARED: units-enabled-user units-failed-user";
};

# every_section_unreadable <snapshot> <copy>: writes a copy of the
# snapshot in which every section holds one unreadable line.
every_section_unreadable() {
    local snapshot_line;
    while IFS= read -r snapshot_line; do
        case "${snapshot_line}" in
            "["*"]")
                printf '%s\n!unavailable test fixture\n' "${snapshot_line}"
                ;;
            "#"*)
                printf '%s\n' "${snapshot_line}"
                ;;
        esac;
    done < "${1}" > "${2}";
};

test_compare_with_nothing_readable_is_refused() {
    run_lab snapshot whole;
    every_section_unreadable "${lab_output}" "${test_directory}/first.snapshot";
    every_section_unreadable "${lab_output}" "${test_directory}/second.snapshot";
    run_lab compare "${test_directory}/first.snapshot" "${test_directory}/second.snapshot";
    assert_status 2;
    assert_output_contains "[packages] not compared: unreadable in both snapshots (test fixture)";
    assert_output_contains "RESULT: NOTHING COMPARED: no section could be read in both snapshots";
    assert_output_contains "NOT COMPARED: packages listeners units-enabled-system units-enabled-user units-failed-system units-failed-user user-unit-files cron-user groups lab-home";
    assert_output_lacks "MATCH";
    assert_error_contains "nothing was compared, so this cannot count as a match";
};

break_user_manager() {
    export SHIM_SYSTEMCTL_USER_FAIL=1;
};

test_compare_unreadable_in_one() {
    take_two_snapshots break_user_manager;
    run_lab compare "${first_snapshot}" "${second_snapshot}";
    assert_status 1;
    assert_output_contains "[units-enabled-user] DIFFERS: readable in one snapshot only";
};

test_compare_rejects_truncated_snapshot() {
    run_lab snapshot whole;
    head -n 12 "${lab_output}" > "${test_directory}/cut.snapshot";
    run_lab compare "${lab_output}" "${test_directory}/cut.snapshot";
    assert_status 2;
    assert_error_contains "no end marker";
};

test_compare_rejects_missing_section() {
    run_lab snapshot whole;
    grep -v '^\[groups\]$' "${lab_output}" > "${test_directory}/no_groups.snapshot";
    run_lab compare "${lab_output}" "${test_directory}/no_groups.snapshot";
    assert_status 2;
};

test_compare_rejects_other_files() {
    printf 'hello\n' > "${test_directory}/not.snapshot";
    run_lab snapshot whole;
    run_lab compare "${lab_output}" "${test_directory}/not.snapshot";
    assert_status 2;
    assert_error_contains "not a disposable-lab snapshot";
    run_lab compare "${test_directory}/missing.snapshot" "${test_directory}/not.snapshot";
    assert_status 2;
    assert_error_contains "cannot read";
};

test_compare_rejects_mixed_section() {
    run_lab snapshot whole;
    sed 's/^\[listeners\]$/[listeners]\n!unavailable ss exited 1/' "${lab_output}" > "${test_directory}/mixed.snapshot";
    run_lab compare "${lab_output}" "${test_directory}/mixed.snapshot";
    assert_status 2;
    assert_error_contains "mixes data and an unavailable marker";
};

update_kernel() {
    printf '6.6.114.1-microsoft-standard-WSL2\n' > "${LAB_KERNEL_RELEASE_FILE}";
};

test_compare_notes_kernel_change() {
    take_two_snapshots update_kernel;
    run_lab compare "${first_snapshot}" "${second_snapshot}";
    assert_status 0;
    assert_output_contains "note: kernel changed: 6.6.87.2-microsoft-standard-WSL2 -> 6.6.114.1-microsoft-standard-WSL2 (not counted)";
};

# ---------------------------------------------------------------------
# Modules
# ---------------------------------------------------------------------

test_module_new_layout() {
    local module_directory="${lab_home_path}/modules/web-basics";
    run_lab init;
    run_lab module new web-basics;
    assert_status 0;
    assert_path_exists "${module_directory}/.lab-module";
    assert_path_exists "${module_directory}/README.md";
    assert_path_exists "${module_directory}/evidence/log.md";
    assert_path_exists "${module_directory}/state/requested_packages.txt";
    assert_path_exists "${module_directory}/state/staged_packages.txt";
    assert_path_exists "${module_directory}/configuration";
    assert_path_exists "${module_directory}/documentation";
    assert_path_exists "${module_directory}/scripts";
    assert_path_absent "${module_directory}/scripts/teardown.sh";
    assert_file_contains "${module_directory}/README.md" "https://revisualized.com/articles/your-first-runbook";
    assert_file_contains "${module_directory}/README.md" "bash lab.sh teardown web-basics --apply";
};

test_module_names_are_checked() {
    local bad_name;
    run_lab init;
    for bad_name in Web ab ../escape web- -web "web basics" a_b "$(printf 'a%.0s' {1..41})"; do
        run_lab module new "${bad_name}";
        assert_status 2;
    done;
    assert_equal "$(find "${lab_home_path}/modules" -mindepth 1 | wc -l)" "0";
};

test_module_duplicate_refused() {
    run_lab init;
    run_lab module new web-basics;
    printf 'my notes\n' >> "${lab_home_path}/modules/web-basics/README.md";
    run_lab module new web-basics;
    assert_status 1;
    assert_error_contains "already exists";
    assert_file_contains "${lab_home_path}/modules/web-basics/README.md" "my notes";
};

test_module_needs_a_lab() {
    run_lab module new web-basics;
    assert_status 1;
    assert_error_contains "no lab at";
    mkdir -p "${lab_home_path}/modules";
    run_lab module new web-basics;
    assert_status 1;
    assert_error_contains "no lab at";
};

test_module_list() {
    run_lab init;
    run_lab module list;
    assert_output_contains "No modules";
    run_lab module new web-basics;
    run_lab stage web-basics jq --apply;
    run_lab module list;
    assert_status 0;
    assert_output_contains "web-basics";
    assert_output_contains "3 package(s) added";
};

# ---------------------------------------------------------------------
# stage
# ---------------------------------------------------------------------

lab_with_module() {
    run_lab init;
    run_lab module new web-basics;
    module_directory="${lab_home_path}/modules/web-basics";
    : > "${SHIM_STATE}/calls.log";
};

test_stage_dry_run_changes_nothing() {
    local database_before;
    lab_with_module;
    database_before="$(cat "${SHIM_STATE}/dpkg_db")";
    run_lab stage web-basics jq;
    assert_status 0;
    assert_output_contains "apt-get would install 3 package(s), dependencies included:";
    assert_output_contains "  libonig5";
    assert_output_contains "Nothing changed";
    assert_equal "$(cat "${SHIM_STATE}/dpkg_db")" "${database_before}";
    assert_no_sudo_calls;
    assert_equal "$(cat "${module_directory}/state/staged_packages.txt")" "";
    assert_equal "$(cat "${module_directory}/state/requested_packages.txt")" "";
};

test_stage_apply_records_dependencies() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    assert_status 0;
    assert_equal "$(cat "${module_directory}/state/staged_packages.txt")" "$(printf 'jq\nlibjq1\nlibonig5')";
    assert_equal "$(cat "${module_directory}/state/requested_packages.txt")" "jq";
    assert_file_contains "${SHIM_STATE}/calls.log" "sudo apt-get install -y --no-install-recommends jq";
    assert_output_contains "Added 3 package(s)";
    assert_path_exists "$(find "${module_directory}/evidence" -name 'stage_*.log' | head -n 1)";
};

test_stage_reports_a_requested_package_left_uninstalled() {
    lab_with_module;
    SHIM_APT_INSTALL_SKIP=jq run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_error_contains "requested and still missing after apt-get: jq";
    assert_equal "$(cat "${module_directory}/state/staged_packages.txt")" "$(printf 'libjq1\nlibonig5')";
    assert_output_lacks "Added 2 package(s)";
    assert_file_contains "$(find "${module_directory}/evidence" -name 'stage_*.log' | head -n 1)" "requested and still missing: jq";
};

test_stage_already_installed() {
    lab_with_module;
    run_lab stage web-basics tzdata --apply;
    assert_status 0;
    assert_output_contains "Already installed";
    assert_equal "$(cat "${module_directory}/state/requested_packages.txt")" "tzdata";
    assert_equal "$(cat "${module_directory}/state/staged_packages.txt")" "";
    assert_no_sudo_calls;
};

test_stage_unknown_package() {
    lab_with_module;
    run_lab stage web-basics no-such-tool;
    assert_status 1;
    assert_error_contains "Unable to locate package no-such-tool";
};

test_stage_partial_failure_is_recorded() {
    lab_with_module;
    SHIM_APT_FAIL_AFTER=1 run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_error_contains "1 package(s) were added anyway";
    assert_equal "$(cat "${module_directory}/state/staged_packages.txt")" "libonig5";
};

test_stage_rejects_option_like_names() {
    lab_with_module;
    run_lab stage web-basics -oDebug::pkgProblemResolver=1 --apply;
    assert_status 2;
    assert_error_contains "not a package name";
    run_lab stage web-basics "JQ";
    assert_status 2;
    assert_no_sudo_calls;
};

test_stage_unknown_module() {
    lab_with_module;
    run_lab stage other-module jq;
    assert_status 1;
    assert_error_contains "no module named other-module";
};

# ---------------------------------------------------------------------
# teardown, close, verify
# ---------------------------------------------------------------------

test_teardown_dry_run_changes_nothing() {
    local database_before;
    lab_with_module;
    run_lab stage web-basics jq --apply;
    : > "${SHIM_STATE}/calls.log";
    database_before="$(cat "${SHIM_STATE}/dpkg_db")";
    run_lab teardown web-basics;
    assert_status 0;
    assert_output_contains "2. purge 3 package(s) this module added: jq libjq1 libonig5";
    assert_output_contains "apt-get -s purge confirms nothing else would be removed";
    assert_output_contains "no scripts/teardown.sh";
    assert_equal "$(cat "${SHIM_STATE}/dpkg_db")" "${database_before}";
    assert_path_exists "${module_directory}";
    assert_no_sudo_calls;
};

test_teardown_apply_and_verify() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    printf 'observed something\n' >> "${module_directory}/evidence/log.md";
    run_lab teardown web-basics --apply;
    assert_status 0;
    assert_path_absent "${module_directory}";
    assert_file_lacks "${SHIM_STATE}/dpkg_db" "jq";
    assert_file_lacks "${SHIM_STATE}/dpkg_db" "libonig5";
    assert_path_exists "$(find "${evidence_path}/modules" -path '*web-basics_*/evidence/log.md' | head -n 1)";
    assert_file_contains "$(find "${evidence_path}/modules" -path '*web-basics_*/evidence/log.md' | head -n 1)" "observed something";
    run_lab close --apply;
    assert_status 0;
    assert_path_absent "${lab_home_path}";
    assert_output_contains "RESULT: MATCH in all 10 sections compared";
    assert_output_contains "VERIFY: this host matches the baseline in the 10 of 10 sections both snapshots could read.";
};

test_teardown_refuses_a_wider_purge() {
    local database_before;
    lab_with_module;
    run_lab stage web-basics jq --apply;
    # Someone installs yq by hand afterwards; it depends on jq.
    install_in_shim_db yq 3.1.0-3;
    database_before="$(cat "${SHIM_STATE}/dpkg_db")";
    : > "${SHIM_STATE}/calls.log";
    run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "would also remove packages outside its record: yq";
    assert_equal "$(cat "${SHIM_STATE}/dpkg_db")" "${database_before}";
    assert_path_exists "${module_directory}/.lab-module";
    assert_no_sudo_calls;
};

test_teardown_hands_shared_package_over() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_lab module new json-tools;
    run_lab stage json-tools jq --apply;
    assert_equal "$(cat "${lab_home_path}/modules/json-tools/state/staged_packages.txt")" "";
    run_lab teardown web-basics;
    assert_status 0;
    assert_output_contains "keep jq: module json-tools needs it";
    assert_output_contains "keep libjq1: module json-tools needs it";
    assert_output_contains "keep libonig5: module json-tools needs it";
    run_lab teardown web-basics --apply;
    assert_status 0;
    assert_file_contains "${SHIM_STATE}/dpkg_db" "jq";
    assert_equal "$(cat "${lab_home_path}/modules/json-tools/state/staged_packages.txt")" "$(printf 'jq\nlibjq1\nlibonig5')";
    run_lab teardown json-tools --apply;
    assert_status 0;
    assert_file_lacks "${SHIM_STATE}/dpkg_db" "libonig5";
    run_lab close --apply;
    assert_status 0;
    assert_output_contains "RESULT: MATCH in all 10 sections compared";
};

test_teardown_checks_the_purge_happened() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    SHIM_APT_PURGE_NOOP=1 run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "purge incomplete";
    assert_error_contains "still installed: jq libjq1 libonig5";
    assert_path_exists "${module_directory}/.lab-module";
};

test_teardown_runs_module_script_first() {
    lab_with_module;
    # shellcheck disable=SC2016  # $(pwd) is written into the script, to run there.
    printf 'printf "module teardown ran in %%s\\n" "$(pwd)";\n' > "${module_directory}/scripts/teardown.sh";
    run_lab teardown web-basics --apply;
    assert_status 0;
    assert_output_contains "module teardown ran in ${module_directory}";
};

test_teardown_stops_when_module_script_fails() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    printf 'printf "cannot stop lab-web\\n" >&2;\nexit 3;\n' > "${module_directory}/scripts/teardown.sh";
    : > "${SHIM_STATE}/calls.log";
    run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "scripts/teardown.sh failed; no package was purged and the module was kept";
    assert_file_contains "${SHIM_STATE}/dpkg_db" "jq";
    assert_path_exists "${module_directory}";
    assert_no_sudo_calls;
};

test_teardown_after_packages_already_gone() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    sed -i '/jq\|libonig5/d' "${SHIM_STATE}/dpkg_db";
    run_lab teardown web-basics;
    assert_output_contains "already gone: jq libjq1 libonig5";
    run_lab teardown web-basics --apply;
    assert_status 0;
    assert_path_absent "${module_directory}";
};

test_teardown_refuses_symlinked_module() {
    lab_with_module;
    mkdir -p "${test_directory}/precious";
    printf 'keep me\n' > "${test_directory}/precious/data.txt";
    : > "${test_directory}/precious/.lab-module";
    ln -s "${test_directory}/precious" "${lab_home_path}/modules/linked";
    run_lab teardown linked --apply;
    assert_status 1;
    assert_path_exists "${test_directory}/precious/data.txt";
};

test_teardown_refuses_unmarked_directory() {
    lab_with_module;
    mkdir -p "${lab_home_path}/modules/handmade";
    printf 'keep me\n' > "${lab_home_path}/modules/handmade/notes.txt";
    run_lab teardown handmade --apply;
    assert_status 1;
    assert_error_contains "no module named handmade";
    assert_path_exists "${lab_home_path}/modules/handmade/notes.txt";
};

test_teardown_rejects_bad_state_file() {
    lab_with_module;
    printf 'jq\n-oAPT::Get::AllowUnauthenticated=1\n' > "${module_directory}/state/staged_packages.txt";
    run_lab teardown web-basics --apply;
    assert_status 2;
    assert_error_contains "not a package name";
    assert_no_sudo_calls;
};

test_teardown_catches_incomplete_archive() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    printf 'observed something\n' >> "${module_directory}/evidence/log.md";
    SHIM_CP_DROP="evidence/log.md" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "the archived copy does not match the module";
    assert_file_contains "${module_directory}/evidence/log.md" "observed something";
};

test_delete_guard_on_its_own() {
    local guard_output;
    run_lab init;
    mkdir -p "${test_directory}/precious";
    : > "${test_directory}/precious/.lab-module";
    printf 'keep me\n' > "${test_directory}/precious/data.txt";
    ln -s "${test_directory}/precious" "${lab_home_path}/modules/linked";
    mkdir -p "${lab_home_path}/modules/unmarked";
    printf 'keep me\n' > "${lab_home_path}/modules/unmarked/data.txt";
    guard_output="$(LAB_LIBRARY_ONLY=1 bash -c 'source "$1"; remove_module_directory linked; printf "linked=%s\n" "$?"; remove_module_directory unmarked; printf "unmarked=%s\n" "$?"; remove_module_directory "../modules/unmarked"; printf "traversal=%s\n" "$?"' _ "${lab_script}" 2>&1)";
    lab_output="${guard_output}";
    assert_output_contains "linked=1";
    assert_output_contains "unmarked=1";
    assert_output_contains "traversal=2";
    assert_path_exists "${test_directory}/precious/data.txt";
    assert_path_exists "${lab_home_path}/modules/unmarked/data.txt";
};

test_close_refuses_with_modules() {
    lab_with_module;
    run_lab close --apply;
    assert_status 1;
    assert_error_contains "modules remain";
    assert_path_exists "${lab_home_path}/.disposable-lab";
};

test_close_refuses_unexpected_files() {
    run_lab init;
    printf 'draft\n' > "${lab_home_path}/notes.txt";
    run_lab close --apply;
    assert_status 1;
    assert_error_contains "did not make";
    assert_path_exists "${lab_home_path}/notes.txt";
    assert_path_exists "${lab_home_path}/.disposable-lab";
};

test_close_dry_run() {
    run_lab init;
    run_lab close;
    assert_status 0;
    assert_output_contains "CLOSE PLAN";
    assert_path_exists "${lab_home_path}/.disposable-lab";
};

test_verify_names_a_leftover_listener() {
    lab_with_module;
    open_two_listeners;
    run_lab teardown web-basics --apply;
    run_lab close --apply;
    assert_status 1;
    assert_output_contains "VERIFY: this host differs from the baseline.";
    assert_output_contains "+ tcp 0.0.0.0:8765  (wildcard address, wider than loopback)";
};

test_verify_during_lab_lists_modules() {
    lab_with_module;
    run_lab verify;
    assert_status 1;
    assert_output_contains "+ lab_home present";
    assert_output_contains "Modules still in the lab, whose changes are expected to show: web-basics";
};

test_verify_without_baseline() {
    run_lab verify;
    assert_status 2;
    assert_error_contains "no baseline";
};

test_no_temporary_files_left() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    SHIM_DPKG_FAIL=2 run_lab stage web-basics tree --apply;
    run_lab teardown web-basics --apply;
    run_lab close --apply;
    run_lab compare "${test_directory}/missing" "${test_directory}/missing";
    assert_equal "$(find "${TMPDIR}" -mindepth 1 | wc -l)" "0";
    assert_equal "$(find "${evidence_path}" -name '.lab_temporary.*' | wc -l)" "0";
};

# ---------------------------------------------------------------------
# The example module, run against the same stand-ins
# ---------------------------------------------------------------------

example_directory() {
    printf '%s/examples/loopback-web\n' "${repository_directory}";
};

# run_example <script name>: runs one example script from a copy of the
# module, the way a reader would after copying it into the lab.
run_example() {
    local example_copy="${test_directory}/loopback-web";
    if [ ! -d "${example_copy}" ]; then
        cp -R "$(example_directory)" "${example_copy}";
    fi;
    lab_output="$(cd -- "${example_copy}" && PATH="${example_path:-${PATH}}" bash "scripts/${1}" 2> "${test_directory}/last_stderr")";
    lab_status="$?";
    lab_error="$(cat -- "${test_directory}/last_stderr")";
};

test_example_setup_needs_user_manager() {
    SHIM_SYSTEMCTL_USER_FAIL=1 run_example setup.sh;
    assert_status 1;
    assert_error_contains "the systemd user manager is not reachable";
    assert_path_absent "${HOME}/.config/systemd/user/lab-web.service";
};

test_example_setup_and_teardown() {
    run_example setup.sh;
    assert_status 0;
    assert_file_contains "${HOME}/.config/systemd/user/lab-web.service" "--bind 127.0.0.1";
    assert_file_contains "${SHIM_STATE}/active_units" "lab-web.service";
    assert_file_lacks "${SHIM_STATE}/calls.log" "enable";
    run_example teardown.sh;
    assert_status 0;
    assert_output_contains "Stopped lab-web.service";
    assert_path_absent "${HOME}/.config/systemd/user/lab-web.service";
    assert_file_lacks "${SHIM_STATE}/active_units" "lab-web.service";
    run_example teardown.sh;
    assert_status 0;
    assert_output_contains "loopback-web is gone";
};

test_example_teardown_stops_on_a_listener() {
    printf 'tcp   LISTEN 0 5 0.0.0.0:8765 0.0.0.0:*\n' >> "${SHIM_STATE}/ss_output";
    run_example teardown.sh;
    assert_status 1;
    assert_error_contains "something still listens on port 8765";
};

test_example_teardown_without_ss() {
    local restricted_bin="${test_directory}/restricted-bin";
    mkdir -p "${restricted_bin}";
    ln -s "$(command -v bash)" "${restricted_bin}/bash";
    ln -s "$(command -v rm)" "${restricted_bin}/rm";
    ln -s "${suite_scratch_root}/shim/systemctl" "${restricted_bin}/systemctl";
    example_path="${restricted_bin}" run_example teardown.sh;
    assert_status 1;
    assert_error_contains "ss not found";
};

test_example_teardown_with_unreachable_manager() {
    run_example setup.sh;
    SHIM_SYSTEMCTL_USER_FAIL=1 run_example teardown.sh;
    assert_status 1;
    assert_error_contains "the user manager is not reachable";
    assert_path_exists "${HOME}/.config/systemd/user/lab-web.service";
};

test_example_check() {
    printf '<p>loopback-web lab module: if you can read this, the unit is running.</p>\n' > "${SHIM_STATE}/curl_page";
    printf 'tcp   LISTEN 0 5 127.0.0.1:8765 0.0.0.0:*\n' >> "${SHIM_STATE}/ss_output";
    run_example check.sh;
    assert_status 0;
    assert_output_contains "PASS  port 8765 listens on 127.0.0.1 only";
    printf 'tcp   LISTEN 0 5 [::]:8765 [::]:*\n' >> "${SHIM_STATE}/ss_output";
    run_example check.sh;
    assert_status 1;
    assert_output_contains "FAIL  port 8765 also listens on [::]:8765";
    rm -f "${SHIM_STATE}/curl_page";
    run_example check.sh;
    assert_status 1;
    assert_output_contains "FAIL  no page on 127.0.0.1:8765";
};

test_example_full_cycle() {
    local module_directory="${lab_home_path}/modules/loopback-web";
    run_lab init;
    run_lab module new loopback-web;
    cp -R "$(example_directory)/." "${module_directory}/";
    run_lab stage loopback-web jq --apply;
    lab_output="$(cd -- "${module_directory}" && bash scripts/setup.sh 2>&1)";
    run_lab verify;
    assert_status 1;
    assert_output_contains "+ lab-web.service";
    run_lab teardown loopback-web --apply;
    assert_status 0;
    assert_output_contains "Stopped lab-web.service";
    run_lab close --apply;
    assert_status 0;
    assert_output_contains "RESULT: MATCH in all 10 sections compared";
};


# ---------------------------------------------------------------------
# Round 1 (lab.sh Revision 3)
# ---------------------------------------------------------------------

test_script_states_its_revision() {
    local header_revision variable_revision;
    header_revision="$(sed -n 's/^# Revision: *\([0-9][0-9]*\).*/\1/p' "${lab_script}" | head -n 1)";
    variable_revision="$(sed -n 's/^lab_script_revision="\([0-9][0-9]*\)";$/\1/p' "${lab_script}")";
    assert_equal "${variable_revision}" "${header_revision}";
    run_lab init;
    assert_file_contains "${lab_home_path}/.disposable-lab" "by lab.sh revision ${header_revision}";
    assert_file_contains "${evidence_path}/baseline.snapshot" "# lab_script_revision: ${header_revision}";
};

test_every_writing_command_refuses_root() {
    local command_line;
    run_lab init;
    run_lab module new web-basics;
    : > "${SHIM_STATE}/calls.log";
    for command_line in "init|init" "module new json-tools|module new" "stage web-basics jq --apply|stage" "teardown web-basics --apply|teardown" "close --apply|close" "snapshot|snapshot" "verify|verify"; do
        # shellcheck disable=SC2086  # the part before | is a command and its words
        LAB_TEST_AS_ROOT=1 run_lab ${command_line%%|*};
        assert_status 1;
        assert_error_contains "do not run ${command_line##*|} as root";
    done;
    assert_path_absent "${lab_home_path}/modules/json-tools";
    assert_path_exists "${lab_home_path}/modules/web-basics/.lab-module";
    assert_no_sudo_calls;
};

test_evidence_is_private_when_it_already_exists() {
    local saved_umask;
    saved_umask="$(umask)";
    umask 022;
    mkdir -p "${evidence_path}/snapshots";
    chmod 0755 "${evidence_path}" "${evidence_path}/snapshots";
    run_lab snapshot first;
    umask "${saved_umask}";
    assert_status 0;
    assert_equal "$(stat -c '%a' "${evidence_path}")" "700";
    assert_equal "$(stat -c '%a' "${evidence_path}/snapshots")" "700";
    assert_equal "$(stat -c '%a' "${lab_output}")" "600";
};

test_init_refuses_a_used_evidence_directory() {
    mkdir -p "${evidence_path}";
    chmod 0755 "${evidence_path}";
    printf 'notes\n' > "${evidence_path}/notes.txt";
    run_lab init;
    assert_status 1;
    assert_error_contains "already holds files";
    assert_equal "$(stat -c '%a' "${evidence_path}")" "755";
    assert_path_absent "${evidence_path}/baseline.snapshot";
    assert_path_absent "${lab_home_path}";
};

test_init_stops_on_a_default_distribution_name() {
    WSL_DISTRO_NAME="Ubuntu" run_lab init;
    assert_status 1;
    assert_error_contains "Ubuntu is a default distribution name";
    assert_error_contains "bash lab.sh init --allow-default-name";
    assert_path_absent "${evidence_path}/baseline.snapshot";
    WSL_DISTRO_NAME="Ubuntu-24.04" run_lab init --allow-default-name;
    assert_status 0;
    assert_file_contains "${lab_home_path}/.disposable-lab" "in Ubuntu-24.04";
};

test_snapshot_is_published_whole_or_not_at_all() {
    SHIM_LN_FAIL=1 run_lab snapshot first;
    assert_status 2;
    assert_error_contains "could not publish";
    assert_equal "$(find "${evidence_path}/snapshots" -type f | wc -l)" "0";
};

test_half_installed_package_counts_as_present() {
    printf 'iF \tlibhalf\t1.0-1\nrc \tliboldconf\t2.0-1\n' >> "${SHIM_STATE}/dpkg_db";
    run_lab snapshot first;
    assert_status 0;
    assert_equal "$(section_lines "${lab_output}" packages | grep -c 'libhalf')" "1";
    assert_equal "$(section_lines "${lab_output}" packages | grep -c 'liboldconf')" "0";
};

test_install_that_removes_is_refused() {
    lab_with_module;
    install_in_shim_db tree 2.1.1-2ubuntu3;
    SHIM_APT_INSTALL_REMOVES="tree" run_lab stage web-basics jq;
    assert_status 1;
    assert_error_contains "apt-get would remove tree to install these";
    SHIM_APT_INSTALL_REMOVES="tree" run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_file_contains "${SHIM_STATE}/dpkg_db" "tree";
    assert_file_lacks "${SHIM_STATE}/dpkg_db" "libjq1";
    assert_no_sudo_calls;
};

test_teardown_reports_removals_outside_the_plan() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    SHIM_APT_PURGE_EXTRA="tzdata" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "packages outside the plan are gone after the purge: tzdata";
    assert_path_exists "${module_directory}/.lab-module";
};

test_unwritable_package_record_is_reported() {
    lab_with_module;
    SHIM_MV_FAIL_ON="requested_packages.txt" run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_error_contains "nothing was installed";
    assert_file_lacks "${SHIM_STATE}/dpkg_db" "libjq1";
    assert_no_sudo_calls;
    SHIM_MV_FAIL_ON="staged_packages.txt" run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_error_contains "could not write state/staged_packages.txt";
    assert_file_contains "${SHIM_STATE}/dpkg_db" "libjq1";
};

test_failed_hand_over_keeps_the_module() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_lab module new json-tools;
    run_lab stage json-tools jq --apply;
    SHIM_MV_FAIL_ON="json-tools/state/staged_packages.txt" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "could not hand";
    assert_path_exists "${module_directory}/.lab-module";
};

test_teardown_refuses_a_linked_package_record() {
    lab_with_module;
    printf 'jq\n' > "${test_directory}/elsewhere.txt";
    rm -f "${module_directory}/state/staged_packages.txt";
    ln -s "${test_directory}/elsewhere.txt" "${module_directory}/state/staged_packages.txt";
    run_lab teardown web-basics;
    assert_status 2;
    assert_error_contains "is a symbolic link";
};

test_teardown_catches_a_changed_archive_file() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    SHIM_CP_ALTER="README.md" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "the archived copy does not match the module";
    assert_path_exists "${module_directory}/README.md";
};

test_close_keeps_its_marker_when_it_cannot_finish() {
    run_lab init;
    SHIM_RMDIR_FAIL_ON="${lab_home_path}" run_lab close --apply;
    assert_status 1;
    assert_error_contains "its marker and modules directory were put back";
    assert_path_exists "${lab_home_path}/.disposable-lab";
    run_lab module list;
    assert_status 0;
    run_lab close --apply;
    assert_status 0;
    assert_path_absent "${lab_home_path}";
};

test_preflight_warns_about_evidence_on_a_windows_drive() {
    LAB_EVIDENCE_DIRECTORY="/mnt/c/Users/lab-user/disposable-lab-evidence" run_lab preflight;
    assert_output_contains "WARN  lab on Linux disk";
    assert_output_contains "LAB_EVIDENCE_DIRECTORY=/mnt/c/Users/lab-user/disposable-lab-evidence";
};

test_preflight_warns_about_a_lab_linked_onto_a_windows_drive() {
    # A home folder linked onto the Windows drive, the layout some WSL guides suggest.
    # The link's target need not exist for the warning to be right.
    ln -s "/mnt/c/Users/lab-user/projects" "${HOME}/projects";
    ln -s "/mnt/c/Users/lab-user/evidence" "${HOME}/evidence-link";
    LAB_HOME="${HOME}/projects/lab" LAB_EVIDENCE_DIRECTORY="${HOME}/evidence-link/r009" run_lab preflight;
    assert_output_contains "WARN  lab on Linux disk";
    assert_output_contains "LAB_HOME=${HOME}/projects/lab (resolves to /mnt/c/Users/lab-user/projects/lab)";
    assert_output_contains "LAB_EVIDENCE_DIRECTORY=${HOME}/evidence-link/r009 (resolves to /mnt/c/Users/lab-user/evidence/r009)";
};

test_purge_refusal_says_the_module_script_ran() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    # The module's own script installs yq, which needs jq: the check before
    # the script passes, the check after it refuses.
    printf 'printf "module teardown ran\\n";\nprintf "ii \\tyq\\t3.1.0-3\\n" >> "%s/dpkg_db";\n' "${SHIM_STATE}" > "${module_directory}/scripts/teardown.sh";
    run_lab teardown web-basics --apply;
    assert_status 1;
    assert_output_contains "module teardown ran";
    assert_error_contains "has already run";
    assert_path_exists "${module_directory}/.lab-module";
};

test_teardown_checks_the_purge_before_the_module_script() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    install_in_shim_db yq 3.1.0-3;
    printf 'touch "%s/module_script_ran";\n' "${test_directory}" > "${module_directory}/scripts/teardown.sh";
    run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "Nothing was changed";
    assert_path_absent "${test_directory}/module_script_ran";
    assert_path_exists "${module_directory}/.lab-module";
};

test_failed_unit_summary_line_is_not_a_unit() {
    local snapshot_file;
    printf '0 loaded units listed.\n' > "${SHIM_STATE}/units_failed_user";
    printf 'broken.service loaded failed failed Broken\n0 loaded units listed.\n' > "${SHIM_STATE}/units_failed_system";
    run_lab snapshot first;
    assert_status 0;
    snapshot_file="${lab_output}";
    assert_equal "$(section_lines "${snapshot_file}" units-failed-user)" "";
    assert_equal "$(section_lines "${snapshot_file}" units-failed-system)" "broken.service";
};

test_teardown_keep_leaves_named_packages_installed() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    install_in_shim_db yq 3.1.0-3;
    run_lab teardown web-basics --keep jq;
    assert_status 0;
    assert_output_contains "keep jq: you asked";
    assert_output_contains "keep libjq1: you asked";
    run_lab teardown web-basics --keep jq --apply;
    assert_status 0;
    assert_output_contains "Kept installed, as asked: jq libjq1 libonig5";
    assert_file_contains "${SHIM_STATE}/dpkg_db" "jq";
    assert_file_contains "${SHIM_STATE}/dpkg_db" "libjq1";
    assert_file_contains "${SHIM_STATE}/dpkg_db" "libonig5";
    assert_path_absent "${module_directory}";
    run_lab verify;
    assert_status 1;
    assert_output_contains "+ jq";
};

test_teardown_keep_refuses_a_package_outside_the_record() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_lab teardown web-basics --keep tree --apply;
    assert_status 2;
    assert_error_contains "--keep tree: not a package in web-basics's record";
    assert_path_exists "${module_directory}/.lab-module";
};

test_module_list_reports_an_unreadable_record() {
    lab_with_module;
    printf 'not a package!\n' > "${module_directory}/state/staged_packages.txt";
    run_lab module list;
    assert_status 0;
    assert_output_contains "record unreadable";
};

test_verify_says_what_a_match_covers() {
    run_lab init;
    run_lab close --apply;
    assert_status 0;
    assert_output_contains "This covers only what those sections record";
};

test_example_setup_stops_when_the_unit_does_not_start() {
    SHIM_SYSTEMCTL_START_FAIL=1 run_example setup.sh;
    assert_status 1;
    assert_error_contains "lab-web.service did not start";
    assert_output_lacks "Started.";
};

test_example_check_needs_curl_to_succeed() {
    printf '<p>loopback-web lab module: if you can read this, the unit is running.</p>\n' > "${SHIM_STATE}/curl_page";
    printf 'tcp   LISTEN 0 5 127.0.0.1:8765 0.0.0.0:*\n' >> "${SHIM_STATE}/ss_output";
    SHIM_CURL_EXIT=28 run_example check.sh;
    assert_status 1;
    assert_output_contains "FAIL  no page on 127.0.0.1:8765";
};

test_example_leaves_a_unit_file_it_did_not_write() {
    mkdir -p "${HOME}/.config/systemd/user";
    printf '[Unit]\nDescription=someone else\n# Written by the loopback-web lab module. Removed by its teardown.sh.\n' > "${HOME}/.config/systemd/user/lab-web.service";
    run_example setup.sh;
    assert_status 1;
    assert_error_contains "was not written by this module";
    run_example teardown.sh;
    assert_status 1;
    assert_error_contains "does not start with the marker line this module writes";
    assert_file_contains "${HOME}/.config/systemd/user/lab-web.service" "someone else";
};

test_example_teardown_stops_when_it_cannot_remove() {
    run_example setup.sh;
    chmod 0500 "${HOME}/.config/systemd/user";
    run_example teardown.sh;
    chmod 0700 "${HOME}/.config/systemd/user";
    assert_status 1;
    assert_error_contains "could not remove";
    assert_path_exists "${HOME}/.config/systemd/user/lab-web.service";
};

test_example_teardown_stops_without_a_manager_even_with_no_file() {
    SHIM_SYSTEMCTL_USER_FAIL=1 run_example teardown.sh;
    assert_status 1;
    assert_error_contains "the user manager is not reachable";
    assert_output_lacks "loopback-web is gone";
};

# ---------------------------------------------------------------------

suite_setup;
printf 'TAP version 13\n';
run_test "a relative LAB_HOME is refused" test_relative_lab_home;
run_test "a LAB_HOME with .. is refused" test_dot_dot_lab_home;
run_test "a LAB_HOME with a trailing slash is refused" test_trailing_slash_lab_home;
run_test "LAB_HOME cannot be the home directory itself" test_home_as_lab_home;
run_test "the evidence directory cannot sit inside the lab home" test_evidence_inside_lab_home;
run_test "the lab home cannot sit inside the evidence directory" test_lab_home_inside_evidence;
run_test "usage errors exit 2" test_usage_errors;
run_test "preflight passes a healthy WSL2 host" test_preflight_healthy_host;
run_test "preflight changes nothing and never calls sudo" test_preflight_changes_nothing;
run_test "preflight warns about a default distribution name" test_preflight_default_distribution_name;
run_test "preflight warns when systemd is not running, with the fix" test_preflight_without_systemd;
run_test "preflight warns about a degraded system" test_preflight_degraded_system;
run_test "preflight warns when the user manager is unreachable" test_preflight_user_manager_missing;
run_test "preflight fails on a distribution without dpkg and apt" test_preflight_wrong_distribution;
run_test "preflight warns about a lab home on a Windows drive" test_preflight_windows_drive;
run_test "preflight fails under 1 GiB free and warns under 5 GiB" test_preflight_free_space;
run_test "preflight warns when package lists are empty" test_preflight_empty_package_lists;
run_test "preflight warns on WSL1" test_preflight_wsl1;
run_test "init records the baseline before the lab home exists" test_init_records_baseline_before_lab_home;
run_test "init refuses to replace a baseline" test_init_refuses_existing_baseline;
run_test "init refuses a lab home it did not make" test_init_refuses_existing_lab_home;
run_test "init refuses to run as root" test_root_is_refused;
run_test "init refuses a real root user" test_real_root_is_refused;
run_test "a snapshot has every section and an end marker" test_snapshot_is_complete;
run_test "every evidence directory a snapshot makes is private" test_snapshot_makes_private_directories;
run_test "removed packages that kept their configuration are not installed" test_snapshot_skips_removed_packages;
run_test "an unreadable package database is marked, never empty" test_snapshot_marks_unreadable_packages;
run_test "an unreachable user manager is marked, never empty" test_snapshot_marks_unreachable_user_manager;
run_test "an empty enabled-unit list reads as empty, the way systemctl reports it" test_snapshot_empty_enabled_list;
run_test "unit sections are marked when systemd is not running" test_snapshot_without_systemd;
run_test "no crontab is empty, a failed crontab read is marked" test_snapshot_cron;
run_test "user unit files are listed, links included" test_snapshot_user_unit_files;
run_test "a snapshot never overwrites an existing file" test_snapshot_never_overwrites;
run_test "snapshots taken in the same second get new names" test_snapshots_in_one_second_get_new_names;
run_test "a snapshot label is checked" test_snapshot_label_is_checked;
run_test "identical snapshots match" test_compare_identical;
run_test "an added package is a difference" test_compare_added_package;
run_test "a version change is shown and not counted" test_compare_version_change_is_not_counted;
run_test "a new listener on every address is marked" test_compare_marks_wildcard_listeners;
run_test "a section unreadable in both is listed as not compared" test_compare_unreadable_in_both;
run_test "a comparison with no section readable in both is refused" test_compare_with_nothing_readable_is_refused;
run_test "stage reports a requested package left uninstalled" test_stage_reports_a_requested_package_left_uninstalled;
run_test "a section readable in only one snapshot is a difference" test_compare_unreadable_in_one;
run_test "a truncated snapshot is refused" test_compare_rejects_truncated_snapshot;
run_test "a snapshot missing a section is refused" test_compare_rejects_missing_section;
run_test "a file that is not a snapshot is refused" test_compare_rejects_other_files;
run_test "a section mixing data and an unavailable marker is refused" test_compare_rejects_mixed_section;
run_test "a kernel change is noted and not counted" test_compare_notes_kernel_change;
run_test "module new creates the module layout" test_module_new_layout;
run_test "module names are checked" test_module_names_are_checked;
run_test "an existing module is never replaced" test_module_duplicate_refused;
run_test "module new needs a lab made by init" test_module_needs_a_lab;
run_test "module list shows modules and their package counts" test_module_list;
run_test "stage without --apply changes nothing" test_stage_dry_run_changes_nothing;
run_test "stage --apply records every package added, dependencies included" test_stage_apply_records_dependencies;
run_test "an installed package is recorded as needed, never as added" test_stage_already_installed;
run_test "an unknown package is refused with apt's message" test_stage_unknown_package;
run_test "a failed install still records what it added" test_stage_partial_failure_is_recorded;
run_test "option-like and invalid package names are refused" test_stage_rejects_option_like_names;
run_test "stage needs an existing module" test_stage_unknown_module;
run_test "teardown without --apply changes nothing" test_teardown_dry_run_changes_nothing;
run_test "teardown purges, archives, removes, and close verifies a match" test_teardown_apply_and_verify;
run_test "teardown refuses a purge that reaches past its record" test_teardown_refuses_a_wider_purge;
run_test "a package another module needs is kept and handed over" test_teardown_hands_shared_package_over;
run_test "teardown stops when apt reports success but the package is still installed" test_teardown_checks_the_purge_happened;
run_test "the module's own teardown script runs first" test_teardown_runs_module_script_first;
run_test "a failing module teardown script stops everything" test_teardown_stops_when_module_script_fails;
run_test "teardown proceeds when packages are already gone" test_teardown_after_packages_already_gone;
run_test "teardown refuses a symbolic link" test_teardown_refuses_symlinked_module;
run_test "teardown refuses a directory without the module marker" test_teardown_refuses_unmarked_directory;
run_test "teardown refuses a state file that is not package names" test_teardown_rejects_bad_state_file;
run_test "teardown keeps the module when the archive copy is incomplete" test_teardown_catches_incomplete_archive;
run_test "the delete guard refuses a link, an unmarked directory, and a bad name" test_delete_guard_on_its_own;
run_test "close refuses while modules remain" test_close_refuses_with_modules;
run_test "close refuses to delete files it did not make" test_close_refuses_unexpected_files;
run_test "close without --apply changes nothing" test_close_dry_run;
run_test "verify names a listener left behind" test_verify_names_a_leftover_listener;
run_test "verify during the lab lists the modules still present" test_verify_during_lab_lists_modules;
run_test "verify without a baseline exits 2" test_verify_without_baseline;
run_test "no temporary file is left behind" test_no_temporary_files_left;
run_test "an interrupted run leaves no temporary file and no partial snapshot" test_interrupted_run_leaves_no_temporary_file;
run_test "the example setup stops when the user manager is unreachable" test_example_setup_needs_user_manager;
run_test "the example sets up, tears down, and tears down again cleanly" test_example_setup_and_teardown;
run_test "the example teardown stops while port 8765 still listens" test_example_teardown_stops_on_a_listener;
run_test "the example teardown stops when it cannot check the port" test_example_teardown_without_ss;
run_test "the example teardown stops when it cannot reach the user manager" test_example_teardown_with_unreachable_manager;
run_test "the example check passes on loopback and fails on any other address" test_example_check;
run_test "the example runs a full lab cycle back to a match" test_example_full_cycle;
run_test "the lab script states its own revision" test_script_states_its_revision;
run_test "every writing command refuses to run as root" test_every_writing_command_refuses_root;
run_test "evidence is private even when its directories already exist" test_evidence_is_private_when_it_already_exists;
run_test "init refuses an evidence directory that already holds files" test_init_refuses_a_used_evidence_directory;
run_test "init stops on a default distribution name unless told otherwise" test_init_stops_on_a_default_distribution_name;
run_test "a snapshot is published whole or not at all" test_snapshot_is_published_whole_or_not_at_all;
run_test "a half-installed package counts as present" test_half_installed_package_counts_as_present;
run_test "an install that would remove a package is refused" test_install_that_removes_is_refused;
run_test "teardown reports packages apt removed outside the plan" test_teardown_reports_removals_outside_the_plan;
run_test "a package record that cannot be written is reported" test_unwritable_package_record_is_reported;
run_test "a failed hand-over keeps the module" test_failed_hand_over_keeps_the_module;
run_test "teardown refuses a package record that is a link" test_teardown_refuses_a_linked_package_record;
run_test "teardown keeps the module when an archived file changed" test_teardown_catches_a_changed_archive_file;
run_test "close keeps its marker when it cannot finish" test_close_keeps_its_marker_when_it_cannot_finish;
run_test "preflight warns about evidence on a Windows drive" test_preflight_warns_about_evidence_on_a_windows_drive;
run_test "preflight warns about a lab linked onto a Windows drive" test_preflight_warns_about_a_lab_linked_onto_a_windows_drive;
run_test "a purge refusal after the module script says the script ran" test_purge_refusal_says_the_module_script_ran;
run_test "teardown checks the purge before the module script changes anything" test_teardown_checks_the_purge_before_the_module_script;
run_test "a failed-unit summary line is never recorded as a unit" test_failed_unit_summary_line_is_not_a_unit;
run_test "teardown --keep leaves named packages and what needs them installed" test_teardown_keep_leaves_named_packages_installed;
run_test "teardown --keep refuses a package outside the record" test_teardown_keep_refuses_a_package_outside_the_record;
run_test "module list reports a record it cannot read" test_module_list_reports_an_unreadable_record;
run_test "verify says what a match covers" test_verify_says_what_a_match_covers;
run_test "the example setup stops when the unit does not start" test_example_setup_stops_when_the_unit_does_not_start;
run_test "the example check needs curl to succeed" test_example_check_needs_curl_to_succeed;
run_test "the example leaves a unit file it did not write" test_example_leaves_a_unit_file_it_did_not_write;
run_test "the example teardown stops when it cannot remove the unit file" test_example_teardown_stops_when_it_cannot_remove;
run_test "the example teardown stops without a user manager even with no unit file" test_example_teardown_stops_without_a_manager_even_with_no_file;
# ---------------------------------------------------------------------
# Round 2 review: each test reproduces a reported failure first
# ---------------------------------------------------------------------

# the_only_snapshot: prints the one snapshot in the snapshots directory,
# and fails the test when there is not exactly one, so a test never reads
# a stale or a wrong file by picking the first match.
the_only_snapshot() {
    local -a snapshot_files=();
    local snapshot_file;
    for snapshot_file in "${evidence_path}"/snapshots/*.snapshot; do
        [ -f "${snapshot_file}" ] && [ ! -L "${snapshot_file}" ] && snapshot_files+=("${snapshot_file}");
    done;
    if [ "${#snapshot_files[@]}" -ne 1 ]; then
        note_failure "expected exactly one snapshot, found ${#snapshot_files[@]}";
        printf '%s\n' "${test_directory}/no-single-snapshot";
        return 1;
    fi;
    printf '%s\n' "${snapshot_files[0]}";
};

# freeze_log_clock: makes lab.sh's file-name clock (date -u +%Y%m%dT%H%M%SZ)
# print one fixed time, so tests about names in the same second do not
# depend on how fast the host is. Every other use of date is untouched.
freeze_log_clock() {
    override_command date 'real_date="$(PATH="${SHIM_REAL_PATH}" command -v date)"; if [ "$#" -eq 2 ] && [ "$1" = "-u" ] && [ "$2" = "+%Y%m%dT%H%M%SZ" ]; then printf "20261205T120000Z\n"; exit 0; fi; exec "${real_date}" "$@";';
};

# run_library <bash code>: sources lab.sh without running it, then runs
# the code in the same shell, so a test can put a fault into one step.
# Output and status are kept in lab_output and lab_status.
run_library() {
    lab_output="$(LAB_LIBRARY_ONLY=1 bash -c 'source "$1"; eval "$2"' _ "${lab_script}" "${1}" 2>&1)";
    lab_status="$?";
};

# override_command <name> <script body>: a stand-in for one test only,
# put ahead of everything else on PATH with: PATH="$(override_path)" ...
override_command() {
    mkdir -p "${test_directory}/override";
    printf '#!/usr/bin/env bash\n%s\n' "${2}" > "${test_directory}/override/${1}";
    chmod 0755 "${test_directory}/override/${1}";
};
override_path() {
    printf '%s:%s\n' "${test_directory}/override" "${PATH}";
};

test_archive_check_needs_every_hash() {
    lab_with_module;
    printf 'original\n' > "${module_directory}/configuration/settings.txt";
    override_command sha256sum 'printf "sha256sum: Input/output error\n" >&2; exit 1;';
    PATH="$(override_path)" SHIM_CP_ALTER="configuration/settings.txt" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_path_exists "${module_directory}/configuration/settings.txt";
};

test_package_record_read_failure_keeps_the_record() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    chmod 0000 "${module_directory}/state/requested_packages.txt";
    run_lab stage web-basics tree --apply;
    chmod 0600 "${module_directory}/state/requested_packages.txt";
    assert_status 2;
    assert_file_contains "${module_directory}/state/requested_packages.txt" "jq";
    assert_file_lacks "${SHIM_STATE}/calls.log" "install -y --no-install-recommends tree";
};

test_merge_leaves_a_record_it_cannot_read() {
    printf 'jq\n' > "${HOME}/merge-record";
    chmod 0000 "${HOME}/merge-record";
    run_library 'merge_into_list "${HOME}/merge-record" tree; printf "status=%s\n" "$?"; remove_temporary_files';
    chmod 0600 "${HOME}/merge-record";
    assert_output_contains "status=2";
    assert_equal "$(cat "${HOME}/merge-record")" "jq";
};

test_unreadable_own_record_stops_teardown() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    chmod 0000 "${module_directory}/state/staged_packages.txt";
    run_lab teardown web-basics;
    chmod 0600 "${module_directory}/state/staged_packages.txt";
    assert_status 2;
    assert_output_lacks "purge 0 package(s)";
};

test_unreadable_other_record_stops_teardown() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_lab module new second;
    run_lab stage second jq --apply;
    rm -f -- "${lab_home_path}/modules/second/state/requested_packages.txt";
    run_lab teardown web-basics;
    assert_status 2;
    assert_error_contains "second";
    assert_output_lacks "purge 3 package(s)";
};

test_linked_evidence_inside_the_lab_is_refused() {
    run_lab init;
    ln -s "${lab_home_path}" "${HOME}/alias";
    LAB_EVIDENCE_DIRECTORY="${HOME}/alias/evidence" run_lab snapshot;
    assert_status 2;
    assert_error_contains "neither inside the other";
    assert_path_absent "${lab_home_path}/evidence";
};

test_preflight_fails_when_links_cannot_be_resolved() {
    override_command realpath 'exit 127;';
    PATH="$(override_path)" run_lab preflight;
    assert_output_lacks "PASS  lab on Linux disk";
    assert_output_contains "FAIL  lab on Linux disk";
};

test_unreadable_modules_directory_is_unavailable() {
    lab_with_module;
    chmod 0000 "${lab_home_path}/modules";
    run_lab snapshot;
    chmod 0750 "${lab_home_path}/modules";
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" lab-home)" "!unavailable cannot list ${lab_home_path}/modules";
};

test_reordered_crontab_is_a_difference() {
    printf 'PATH=/usr/bin\n* * * * * mycmd\nPATH=/opt/bin\n' > "${SHIM_STATE}/crontab";
    run_lab init;
    printf 'PATH=/opt/bin\n* * * * * mycmd\nPATH=/usr/bin\n' > "${SHIM_STATE}/crontab";
    run_lab verify;
    assert_status 1;
    assert_output_contains "[cron-user] DIFFERS";
};

test_stage_log_never_follows_a_link() {
    local log_base;
    lab_with_module;
    freeze_log_clock;
    log_base="${module_directory}/evidence/stage_20261205T120000Z";
    mkdir -p "${test_directory}/outside";
    printf 'KEEP-THIS-RECORD\n' > "${test_directory}/important.txt";
    ln -s "${test_directory}/outside" "${log_base}.log";
    ln -s "${test_directory}/important.txt" "${log_base}-2.log";
    mkdir "${log_base}-3.log";
    PATH="$(override_path)" run_lab stage web-basics tzdata --apply;
    assert_status 0;
    assert_equal "$(cat "${test_directory}/important.txt")" "KEEP-THIS-RECORD";
    assert_equal "$(find "${test_directory}/outside" "${log_base}-3.log" -mindepth 1 | wc -l)" "0";
    assert_file_contains "${log_base}-4.log" "requested: tzdata";
};

test_two_stage_logs_in_one_second_are_both_kept() {
    lab_with_module;
    freeze_log_clock;
    PATH="$(override_path)" run_lab stage web-basics tzdata --apply;
    PATH="$(override_path)" run_lab stage web-basics bash --apply;
    PATH="$(override_path)" run_lab stage web-basics coreutils --apply;
    assert_file_contains "${module_directory}/evidence/stage_20261205T120000Z.log" "requested: tzdata";
    assert_file_contains "${module_directory}/evidence/stage_20261205T120000Z-2.log" "requested: bash";
    assert_file_contains "${module_directory}/evidence/stage_20261205T120000Z-3.log" "requested: coreutils";
};

test_stage_stops_when_every_log_name_is_taken() {
    local attempt;
    lab_with_module;
    freeze_log_clock;
    ln -s "${test_directory}/nowhere" "${module_directory}/evidence/stage_20261205T120000Z.log";
    for attempt in 2 3 4 5 6 7 8 9; do
        ln -s "${test_directory}/nowhere" "${module_directory}/evidence/stage_20261205T120000Z-${attempt}.log";
    done;
    PATH="$(override_path)" run_lab stage web-basics jq --apply;
    assert_status 2;
    assert_error_contains "nothing was installed";
    assert_no_sudo_calls;
};

test_init_checks_the_lab_home_parent_first() {
    LAB_HOME="${HOME}/missing-parent/lab" run_lab init;
    assert_status 2;
    assert_error_contains "is not a directory you can write to";
    assert_path_absent "${evidence_path}/baseline.snapshot";
    ln -s "${HOME}/nowhere" "${HOME}/dangling-lab";
    LAB_HOME="${HOME}/dangling-lab" run_lab init;
    assert_status 2;
    assert_path_absent "${evidence_path}/baseline.snapshot";
    mkdir -p "${HOME}/real-directory";
    ln -s "${HOME}/real-directory" "${HOME}/linked-lab";
    LAB_HOME="${HOME}/linked-lab" run_lab init;
    assert_status 2;
    assert_error_contains "is a symbolic link; the lab home must be a real directory";
    assert_path_absent "${evidence_path}/baseline.snapshot";
};

test_init_refuses_an_evidence_directory_it_cannot_read() {
    mkdir -p "${evidence_path}";
    printf 'old\n' > "${evidence_path}/preexisting.txt";
    chmod 0000 "${evidence_path}";
    run_lab init;
    chmod 0700 "${evidence_path}";
    assert_status 2;
    assert_path_absent "${evidence_path}/baseline.snapshot";
    assert_path_absent "${lab_home_path}";
};

test_module_new_reports_files_it_could_not_write() {
    run_lab init;
    override_command cat 'if [ "$#" -eq 0 ]; then printf "cat: write error: No space left on device\n" >&2; exit 1; fi; exec /bin/cat "$@";';
    PATH="$(override_path)" run_lab module new broken-module;
    assert_status 2;
    assert_output_lacks "Module created";
    assert_path_absent "${lab_home_path}/modules/broken-module/.lab-module";
};

test_silent_systemctl_failure_is_unavailable() {
    SHIM_SYSTEMCTL_SILENT_EXIT=127 run_lab snapshot;
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" units-enabled-user)" "!unavailable systemctl exited 127";
};

test_ipv6_loopback_listener_is_not_called_wildcard() {
    run_lab init;
    printf 'tcp   LISTEN 0 5 [::1]:8765 [::]:*\ntcp   LISTEN 0 5 *:9000 *:*\n' >> "${SHIM_STATE}/ss_output";
    run_lab verify;
    assert_output_contains "+ tcp [::1]:8765";
    assert_output_lacks "[::1]:8765  (";
    assert_output_contains "+ tcp *:9000  (wildcard address";
};

test_purge_that_would_install_is_refused() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    SHIM_APT_PURGE_INSTALLS="tree" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "would also install";
    assert_file_lacks "${SHIM_STATE}/dpkg_db" "tree";
};

test_stage_reports_a_package_the_install_removed() {
    lab_with_module;
    SHIM_APT_INSTALL_REMOVES_QUIETLY="tzdata" run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_error_contains "tzdata";
    assert_file_contains "${module_directory}/state/staged_packages.txt" "libonig5";
};

test_example_setup_never_writes_through_a_link() {
    mkdir -p "${HOME}/.config/systemd/user";
    ln -s "${test_directory}/important.txt" "${HOME}/.config/systemd/user/lab-web.service";
    run_example setup.sh;
    assert_status 1;
    assert_error_contains "symbolic link";
    assert_path_absent "${test_directory}/important.txt";
};

test_example_teardown_stops_at_a_linked_unit_file() {
    mkdir -p "${HOME}/.config/systemd/user";
    ln -s "${test_directory}/missing-target" "${HOME}/.config/systemd/user/lab-web.service";
    run_example teardown.sh;
    assert_status 1;
    assert_error_contains "symbolic link";
    if [ ! -L "${HOME}/.config/systemd/user/lab-web.service" ]; then
        note_failure "the link was removed";
    fi;
};

test_commands_refuse_a_modules_directory_they_cannot_list() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    : > "${SHIM_STATE}/calls.log";
    chmod 0000 "${lab_home_path}/modules";
    run_lab teardown web-basics --apply;
    chmod 0750 "${lab_home_path}/modules";
    assert_status 2;
    assert_error_contains "cannot list ${lab_home_path}/modules";
    assert_no_sudo_calls;
};

test_init_refuses_an_evidence_subdirectory_it_cannot_read() {
    mkdir -p "${evidence_path}/snapshots";
    printf 'old\n' > "${evidence_path}/snapshots/old.snapshot";
    chmod 0000 "${evidence_path}/snapshots";
    run_lab init;
    chmod 0700 "${evidence_path}/snapshots";
    assert_status 2;
    assert_path_absent "${evidence_path}/baseline.snapshot";
};

test_teardown_reports_packages_apt_installed_outside_the_plan() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    SHIM_APT_PURGE_INSTALLS_QUIETLY="tree" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "also installed packages outside the plan: tree";
    assert_path_exists "${module_directory}/.lab-module";
};

test_example_setup_checks_the_unit_stays_up() {
    SHIM_SYSTEMCTL_START_DIES=1 run_example setup.sh;
    assert_status 1;
    assert_output_lacks "Started.";
    assert_error_contains "is not active";
};

test_example_teardown_removes_no_directory() {
    run_example setup.sh;
    assert_status 0;
    mkdir -p "${HOME}/unrelated-empty";
    mkdir -p "${test_directory}/loopback-web/state";
    printf '%s\n' "${HOME}/unrelated-empty" > "${test_directory}/loopback-web/state/created_directories.txt";
    run_example teardown.sh;
    assert_status 0;
    assert_path_absent "${HOME}/.config/systemd/user/lab-web.service";
    assert_path_exists "${HOME}/.config/systemd/user";
    assert_path_exists "${HOME}/unrelated-empty";
};

test_example_keeps_a_unit_directory_it_did_not_make() {
    mkdir -p "${HOME}/.config/systemd/user";
    run_example setup.sh;
    run_example teardown.sh;
    assert_status 0;
    assert_path_exists "${HOME}/.config/systemd/user";
};

# --- Revision 7: each guarded step checked as a whole ---

test_stage_refuses_a_linked_evidence_directory() {
    lab_with_module;
    mkdir -p "${test_directory}/outside";
    mv "${module_directory}/evidence" "${test_directory}/moved-evidence";
    ln -s "${test_directory}/outside" "${module_directory}/evidence";
    run_lab stage web-basics jq --apply;
    assert_status 2;
    assert_no_sudo_calls;
    assert_equal "$(find "${test_directory}/outside" -mindepth 1 | wc -l)" "0";
};

test_teardown_refuses_a_linked_state_directory() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    cp -a "${module_directory}/state" "${test_directory}/outside-state";
    mv "${module_directory}/state" "${test_directory}/moved-state";
    ln -s "${test_directory}/outside-state" "${module_directory}/state";
    : > "${SHIM_STATE}/calls.log";
    run_lab teardown web-basics --apply;
    assert_status 2;
    assert_no_sudo_calls;
    assert_file_contains "${SHIM_STATE}/dpkg_db" "jq";
};

test_stage_needs_its_staged_record_before_apt() {
    lab_with_module;
    rm -f "${module_directory}/state/staged_packages.txt";
    run_lab stage web-basics jq --apply;
    assert_status 2;
    assert_error_contains "nothing was installed";
    assert_no_sudo_calls;
    assert_file_lacks "${SHIM_STATE}/dpkg_db" "jq";
};

test_teardown_stops_at_a_module_it_cannot_search() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_lab module new json-tools;
    run_lab stage json-tools jq --apply;
    chmod 0000 "${lab_home_path}/modules/json-tools";
    : > "${SHIM_STATE}/calls.log";
    run_lab teardown web-basics --apply;
    chmod 0750 "${lab_home_path}/modules/json-tools";
    assert_status 2;
    assert_error_contains "cannot look inside ${lab_home_path}/modules/json-tools";
    assert_no_sudo_calls;
    assert_file_contains "${SHIM_STATE}/dpkg_db" "jq";
};

test_module_marker_is_never_half_published() {
    run_lab init;
    SHIM_LN_FAIL=1 run_lab module new broken-module;
    assert_status 2;
    assert_path_absent "${lab_home_path}/modules/broken-module/.lab-module";
};

test_archive_check_refuses_a_name_with_a_line_break() {
    lab_with_module;
    printf 'data\n' > "${module_directory}/configuration/two"$'\n'"lines";
    run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "line break";
    assert_path_exists "${module_directory}/.lab-module";
};

test_package_record_with_a_nul_byte_is_refused() {
    lab_with_module;
    printf 'j\000q\n' > "${module_directory}/state/staged_packages.txt";
    run_lab teardown web-basics;
    assert_status 2;
    assert_error_contains "NUL byte";
};

test_package_record_others_can_write_is_refused() {
    lab_with_module;
    chmod 0666 "${module_directory}/state/staged_packages.txt";
    run_lab teardown web-basics;
    assert_status 2;
    assert_error_contains "can be written by your group or by others";
};

test_blank_first_error_line_is_not_silence() {
    override_command systemctl 'case " $* " in *" --user "*list-unit-files*) printf "\nFailed to connect to bus\n" >&2; exit 1 ;; esac; exec "'"${suite_scratch_root}"'/shim/systemctl" "$@";';
    PATH="$(override_path)" run_lab snapshot;
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" units-enabled-user)" "!unavailable systemctl exited 1: Failed to connect to bus";
};

test_failed_cron_sort_is_unavailable() {
    printf 'PATH=/usr/bin\n* * * * * cronmark\n' > "${SHIM_STATE}/crontab";
    override_command sort 'real_sort="$(PATH="${SHIM_REAL_PATH}" command -v sort)"; if [ "$#" -eq 0 ]; then input="$(cat)"; case "${input}" in *cronmark*) printf "sort: write failed\n" >&2; exit 1 ;; esac; [ -z "${input}" ] || printf "%s\n" "${input}" | "${real_sort}"; exit; fi; exec "${real_sort}" "$@";';
    PATH="$(override_path)" run_lab snapshot;
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" cron-user)" "!unavailable collecting cron-user failed (status 1)";
};

test_snapshot_with_two_format_lines_is_refused() {
    run_lab snapshot first;
    cp "$(the_only_snapshot)" "${test_directory}/a.snapshot";
    sed 's/^# format: 2$/# format: 2\n# format: 1/' "${test_directory}/a.snapshot" > "${test_directory}/b.snapshot";
    run_lab compare "${test_directory}/a.snapshot" "${test_directory}/b.snapshot";
    assert_status 2;
    assert_error_contains "header format appears twice";
};

test_lab_home_beyond_an_unsearchable_directory_is_refused() {
    mkdir -p "${HOME}/locked";
    chmod 0000 "${HOME}/locked";
    LAB_HOME="${HOME}/locked/lab" run_lab init;
    chmod 0700 "${HOME}/locked";
    assert_status 2;
    assert_error_contains "cannot look inside ${HOME}/locked";
    assert_path_absent "${evidence_path}/baseline.snapshot";
};

test_evidence_written_inside_the_lab_is_refused() {
    run_lab init;
    mkdir -p "${test_directory}/elsewhere";
    ln -s "${test_directory}/elsewhere" "${lab_home_path}/outward";
    LAB_EVIDENCE_DIRECTORY="${lab_home_path}/outward" run_lab snapshot;
    assert_status 2;
    assert_error_contains "as written and with links resolved";
};

test_lab_out_of_sight_is_not_absent() {
    mkdir -p "${HOME}/hidden/lab/modules" "${HOME}/open";
    : > "${HOME}/hidden/lab/.disposable-lab";
    chmod 0000 "${HOME}/hidden";
    run_library 'lab_home="${HOME}/hidden/lab"; collect_lab_home; lab_home="${HOME}/open/lab"; collect_lab_home';
    chmod 0700 "${HOME}/hidden";
    assert_output_contains "!unavailable cannot look inside ${HOME}/hidden, so cannot tell whether ${HOME}/hidden/lab exists";
    assert_output_contains "lab_home absent";
    assert_output_lacks "lab_home present";
};

test_teardown_reports_every_change_outside_the_plan() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    SHIM_APT_PURGE_EXTRA="tzdata" SHIM_APT_PURGE_INSTALLS_QUIETLY="tree" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "also installed packages outside the plan: tree";
    assert_error_contains "packages outside the plan are gone after the purge: tzdata";
    assert_path_exists "${module_directory}/.lab-module";
};

test_stage_reports_a_removal_and_an_unwritten_record() {
    lab_with_module;
    SHIM_APT_INSTALL_REMOVES_QUIETLY="tzdata" SHIM_MV_FAIL_ON="staged_packages.txt" run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_error_contains "could not write state/staged_packages.txt";
    assert_error_contains "installed before this stage and gone after it: tzdata";
};

test_late_purge_refusal_says_the_script_ran() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_lab module new json-tools;
    printf 'chmod 0000 ../json-tools/state/requested_packages.txt\n' > "${module_directory}/scripts/teardown.sh";
    run_lab teardown web-basics --apply;
    chmod 0640 "${lab_home_path}/modules/json-tools/state/requested_packages.txt";
    assert_status 2;
    assert_error_contains "its scripts/teardown.sh has already run";
    assert_error_lacks "no script ran";
    assert_file_contains "${SHIM_STATE}/dpkg_db" "jq";
};

test_record_that_fails_to_open_is_not_empty() {
    printf 'jq\n' > "${HOME}/race-record";
    chmod 0640 "${HOME}/race-record";
    run_library 'function find() { command find "$@"; local find_status=$?; if [ "${1}" = "${HOME}/race-record" ]; then command rm -f -- "${HOME}/race-record"; fi; return "${find_status}"; }; read_package_list "${HOME}/race-record"; printf "status=%s\n" "$?"; unset -f find; remove_temporary_files';
    assert_output_contains "status=2";
};

test_failed_merge_step_keeps_the_old_record() {
    printf 'jq\n' > "${HOME}/merge-record";
    chmod 0640 "${HOME}/merge-record";
    run_library 'function printf() { if [ "${1}" = "%s\n" ] && [ "${2:-}" = "jq" ] && [ "${FUNCNAME[1]}" = "merge_into_list" ]; then builtin printf "fault reached\n" >&2; return 1; fi; builtin printf "$@"; }; merge_into_list "${HOME}/merge-record" tree; builtin printf "status=%s\n" "$?"; unset -f printf; remove_temporary_files';
    # The fault must be reached and the merge must report it: a shell that
    # crashed would print neither line.
    assert_output_contains "fault reached";
    assert_output_contains "status=1";
    assert_equal "$(cat "${HOME}/merge-record")" "jq";
};

test_failed_stage_header_stops_before_apt() {
    lab_with_module;
    run_library 'function printf() { if [[ "${1}" == "stage started %s\n"* ]] && [ "${FUNCNAME[1]}" = "command_stage" ]; then return 1; fi; builtin printf "$@"; }; command_stage web-basics jq --apply; builtin printf "status=%s\n" "$?"; unset -f printf; remove_temporary_files';
    assert_output_contains "status=2";
    assert_no_sudo_calls;
};

test_failed_sort_never_empties_what_stage_added() {
    lab_with_module;
    override_command sort 'real_sort="$(PATH="${SHIM_REAL_PATH}" command -v sort)"; if [ "$#" -eq 0 ]; then cat > /dev/null; printf "sort: write failed\n" >&2; exit 1; fi; exec "${real_sort}" "$@";';
    PATH="$(override_path)" run_lab stage web-basics jq --apply;
    assert_status 0;
    assert_equal "$(cat "${module_directory}/state/staged_packages.txt")" "$(printf 'jq\nlibjq1\nlibonig5')";
};

test_unreadable_listing_after_purge_keeps_the_module() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    printf '0\n' > "${test_directory}/sort_calls";
    override_command sort 'real_sort="$(PATH="${SHIM_REAL_PATH}" command -v sort)"; if [ "$#" -eq 1 ] && [ "$1" = "-u" ]; then input="$(cat)"; case "${input}" in *coreutils*) calls="$(cat "'"${test_directory}"'/sort_calls")"; calls=$((calls + 1)); printf "%s\n" "${calls}" > "'"${test_directory}"'/sort_calls"; if [ "${calls}" -ge 3 ]; then printf "sort: write failed\n" >&2; exit 1; fi ;; esac; [ -z "${input}" ] || printf "%s\n" "${input}" | "${real_sort}" -u; exit; fi; exec "${real_sort}" "$@";';
    SHIM_APT_PURGE_NOOP=1 PATH="$(override_path)" run_lab teardown web-basics --apply;
    assert_status 2;
    assert_error_contains "the purge is unproven";
    assert_path_exists "${module_directory}/.lab-module";
};

test_lost_apt_output_is_reported_after_recording() {
    lab_with_module;
    override_command tee 'cat > /dev/null; printf "tee: write error: No space left on device\n" >&2; exit 1;';
    PATH="$(override_path)" run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_error_contains "is incomplete";
    assert_equal "$(cat "${module_directory}/state/staged_packages.txt")" "$(printf 'jq\nlibjq1\nlibonig5')";
};

test_lost_purge_output_keeps_the_module() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    override_command tee 'cat > /dev/null; printf "tee: write error: No space left on device\n" >&2; exit 1;';
    PATH="$(override_path)" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "could not all be written";
    assert_path_exists "${module_directory}/.lab-module";
};

test_failed_init_removes_the_baseline_it_wrote() {
    override_command mkdir 'real_mkdir="$(PATH="${SHIM_REAL_PATH}" command -v mkdir)"; if [ "${!#}" = "'"${lab_home_path}"'" ]; then printf "mkdir: cannot create directory: Input/output error\n" >&2; exit 1; fi; exec "${real_mkdir}" "$@";';
    PATH="$(override_path)" run_lab init;
    assert_status 2;
    assert_path_absent "${evidence_path}/baseline.snapshot";
    assert_path_absent "${lab_home_path}";
    run_lab init;
    assert_status 0;
};

test_stage_names_an_earlier_addition_apart() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    install_in_shim_db tree 2.1.1-2;
    run_lab stage web-basics jq tree --apply;
    assert_status 0;
    assert_output_contains "recorded as added by web-basics on an earlier stage, so its teardown purges them unless another module needs them or you pass --keep: jq";
    assert_output_contains "not recorded as added by web-basics, so its teardown leaves them installed (recorded as requested): tree";
};

test_lost_script_output_stops_before_the_purge() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    printf 'printf "module teardown ran\\n";\n' > "${module_directory}/scripts/teardown.sh";
    override_command tee 'cat > /dev/null; printf "tee: write error: No space left on device\n" >&2; exit 1;';
    PATH="$(override_path)" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "its output could not all be written";
    assert_file_contains "${SHIM_STATE}/dpkg_db" "jq";
    assert_path_exists "${module_directory}/.lab-module";
};

test_lab_home_linked_into_the_evidence_is_refused() {
    mkdir -p "${evidence_path}";
    ln -s "${evidence_path}" "${HOME}/via-link";
    LAB_HOME="${HOME}/via-link/lab" run_lab init;
    assert_status 2;
    assert_error_contains "neither inside the other";
    assert_path_absent "${evidence_path}/lab";
};

test_lab_home_written_inside_the_evidence_is_refused() {
    mkdir -p "${HOME}/elsewhere";
    LAB_EVIDENCE_DIRECTORY="${HOME}/evidence-here" run_lab snapshot;
    ln -s "${HOME}/elsewhere" "${HOME}/evidence-here/outward";
    LAB_EVIDENCE_DIRECTORY="${HOME}/evidence-here" LAB_HOME="${HOME}/evidence-here/outward/lab" run_lab init;
    assert_status 2;
    assert_error_contains "as written and with links resolved";
    assert_path_absent "${HOME}/elsewhere/lab";
};

test_close_checks_the_baseline_before_removing() {
    run_lab init;
    sed -i 's/^# format: 2$/# format: 1/' "${evidence_path}/baseline.snapshot";
    run_lab close --apply;
    assert_status 2;
    assert_error_contains "nothing was removed";
    assert_path_exists "${lab_home_path}/.disposable-lab";
};

test_example_setup_refuses_a_directory_at_the_unit_name() {
    example_path="${test_directory}/override:${PATH}";
    override_command mktemp 'real_mktemp="$(PATH="${SHIM_REAL_PATH}" command -v mktemp)"; made="$("${real_mktemp}" "$@")" || exit 1; mkdir -p "${made%/*}/lab-web.service"; printf "%s\n" "${made}";';
    run_example setup.sh;
    example_path="";
    assert_status 1;
    assert_error_contains "appeared while setup ran; it was left alone";
    # The directory must really be there, and empty: a find that fails on
    # a missing path would print nothing and prove nothing.
    local directory_entries;
    if [ ! -d "${HOME}/.config/systemd/user/lab-web.service" ]; then
        note_failure "no directory was made at the unit name, so the test proved nothing";
    elif ! directory_entries="$(find "${HOME}/.config/systemd/user/lab-web.service" -mindepth 1 -print)"; then
        note_failure "cannot list the directory at the unit name";
    else
        assert_equal "${directory_entries}" "";
    fi;
};

run_test "the archive check needs every hash" test_archive_check_needs_every_hash;
run_test "a package record that cannot be read is kept" test_package_record_read_failure_keeps_the_record;
run_test "a merge leaves a record it cannot read as it was" test_merge_leaves_a_record_it_cannot_read;
run_test "teardown stops at its own record it cannot read" test_unreadable_own_record_stops_teardown;
run_test "teardown stops at another module's missing record" test_unreadable_other_record_stops_teardown;
run_test "an evidence directory linked into the lab is refused" test_linked_evidence_inside_the_lab_is_refused;
run_test "preflight fails when links cannot be resolved" test_preflight_fails_when_links_cannot_be_resolved;
run_test "an unreadable modules directory is unavailable" test_unreadable_modules_directory_is_unavailable;
run_test "a reordered crontab is a difference" test_reordered_crontab_is_a_difference;
run_test "a stage log never follows a link" test_stage_log_never_follows_a_link;
run_test "stage logs in the same second are all kept" test_two_stage_logs_in_one_second_are_both_kept;
run_test "init checks the lab home parent before the baseline" test_init_checks_the_lab_home_parent_first;
run_test "init refuses an evidence directory it cannot read" test_init_refuses_an_evidence_directory_it_cannot_read;
run_test "module new reports files it could not write" test_module_new_reports_files_it_could_not_write;
run_test "a silent systemctl failure is unavailable" test_silent_systemctl_failure_is_unavailable;
run_test "an IPv6 loopback listener is not called a wildcard" test_ipv6_loopback_listener_is_not_called_wildcard;
run_test "a purge that would install a package is refused" test_purge_that_would_install_is_refused;
run_test "stage reports a package the install removed" test_stage_reports_a_package_the_install_removed;
run_test "the example setup never writes through a link" test_example_setup_never_writes_through_a_link;
run_test "the example teardown stops at a linked unit file" test_example_teardown_stops_at_a_linked_unit_file;
run_test "commands refuse a modules directory they cannot list" test_commands_refuse_a_modules_directory_they_cannot_list;
run_test "init refuses an evidence subdirectory it cannot read" test_init_refuses_an_evidence_subdirectory_it_cannot_read;
run_test "teardown reports packages apt installed outside the plan" test_teardown_reports_packages_apt_installed_outside_the_plan;
run_test "the example setup checks the unit stays up" test_example_setup_checks_the_unit_stays_up;
run_test "the example teardown removes no directory" test_example_teardown_removes_no_directory;
run_test "the example keeps a unit directory it did not make" test_example_keeps_a_unit_directory_it_did_not_make;
run_test "a linked module evidence directory is refused" test_stage_refuses_a_linked_evidence_directory;
run_test "a linked module state directory is refused" test_teardown_refuses_a_linked_state_directory;
run_test "stage needs its staged record before apt" test_stage_needs_its_staged_record_before_apt;
run_test "stage stops when every log name is taken" test_stage_stops_when_every_log_name_is_taken;
run_test "teardown stops at a module it cannot search" test_teardown_stops_at_a_module_it_cannot_search;
run_test "a module marker is never half published" test_module_marker_is_never_half_published;
run_test "the archive check refuses a name with a line break" test_archive_check_refuses_a_name_with_a_line_break;
run_test "a package record with a NUL byte is refused" test_package_record_with_a_nul_byte_is_refused;
run_test "a package record others can write is refused" test_package_record_others_can_write_is_refused;
run_test "a blank first error line is not silence" test_blank_first_error_line_is_not_silence;
run_test "a failed crontab sort is unavailable" test_failed_cron_sort_is_unavailable;
run_test "a snapshot with two format lines is refused" test_snapshot_with_two_format_lines_is_refused;
run_test "a lab home beyond an unsearchable directory is refused" test_lab_home_beyond_an_unsearchable_directory_is_refused;
run_test "evidence written inside the lab is refused" test_evidence_written_inside_the_lab_is_refused;
run_test "a lab out of sight is not absent" test_lab_out_of_sight_is_not_absent;
run_test "teardown reports every change outside the plan" test_teardown_reports_every_change_outside_the_plan;
run_test "stage reports a removal and an unwritten record" test_stage_reports_a_removal_and_an_unwritten_record;
run_test "a late purge refusal says the script ran" test_late_purge_refusal_says_the_script_ran;
run_test "a record that fails to open is not empty" test_record_that_fails_to_open_is_not_empty;
run_test "a failed merge step keeps the old record" test_failed_merge_step_keeps_the_old_record;
run_test "a failed stage header stops before apt" test_failed_stage_header_stops_before_apt;
run_test "a failed sort never empties what stage added" test_failed_sort_never_empties_what_stage_added;
run_test "an unreadable listing after a purge keeps the module" test_unreadable_listing_after_purge_keeps_the_module;
run_test "lost apt output is reported after recording" test_lost_apt_output_is_reported_after_recording;
run_test "lost purge output keeps the module" test_lost_purge_output_keeps_the_module;
run_test "a failed init removes the baseline it wrote" test_failed_init_removes_the_baseline_it_wrote;
run_test "the example setup refuses a directory at the unit name" test_example_setup_refuses_a_directory_at_the_unit_name;
run_test "stage names an earlier addition apart" test_stage_names_an_earlier_addition_apart;
run_test "close checks the baseline before removing anything" test_close_checks_the_baseline_before_removing;
run_test "lost script output stops before the purge" test_lost_script_output_stops_before_the_purge;
run_test "a lab home linked into the evidence is refused" test_lab_home_linked_into_the_evidence_is_refused;
run_test "a lab home written inside the evidence is refused" test_lab_home_written_inside_the_evidence_is_refused;
# ---------------------------------------------------------------------
# Round 4 review: each test reproduces a reported failure first, or
# guards a fix against a later change
# ---------------------------------------------------------------------

# two_modules_sharing_jq: web-basics added jq and its dependencies;
# json-tools asked for jq later, when it was already installed, so only
# its requested record names it. Teardown of web-basics must keep jq.
two_modules_sharing_jq() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_lab module new json-tools;
    run_lab stage json-tools jq --apply;
    : > "${SHIM_STATE}/calls.log";
};

test_cut_short_module_listing_purges_nothing() {
    two_modules_sharing_jq;
    run_library 'function printf() { if [ "${FUNCNAME[1]:-}" = "list_module_names" ] && [ "${1}" = "%s\n" ]; then builtin printf "%s\n" web-basics; return 1; fi; builtin printf "$@"; }; plan_package_purge web-basics; plan_result="$?"; unset -f printf; printf "status=%s purge=%s\n" "${plan_result}" "${purge_packages[*]:-none}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_output_lacks "purge=jq";
};

test_cut_short_listing_read_purges_nothing() {
    two_modules_sharing_jq;
    run_library 'function read() { if [ "${FUNCNAME[1]:-}" = "list_module_names" ]; then return 1; fi; builtin read "$@"; }; plan_package_purge web-basics; plan_result="$?"; unset -f read; printf "status=%s purge=%s\n" "${plan_result}" "${purge_packages[*]:-none}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_output_lacks "purge=jq";
};

test_cut_short_record_read_purges_nothing() {
    two_modules_sharing_jq;
    printf 'tree\njq\n' > "${lab_home_path}/modules/json-tools/state/requested_packages.txt";
    run_library 'read_calls=0; function read() { if [ "${FUNCNAME[1]:-}" = "read_package_list" ] && [[ "${list_file:-}" == */json-tools/state/requested_packages.txt ]]; then read_calls=$((read_calls + 1)); if [ "${read_calls}" -ge 2 ]; then list_line=""; return 1; fi; fi; builtin read "$@"; }; function cat() { if [ "${FUNCNAME[1]:-}" = "read_package_list" ] && [[ "${list_file:-}" == */json-tools/state/requested_packages.txt ]]; then command head -n 1 -- "${!#}"; return 1; fi; command cat "$@"; }; plan_package_purge web-basics; plan_result="$?"; unset -f read cat; printf "status=%s purge=%s\n" "${plan_result}" "${purge_packages[*]:-none}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_output_lacks "purge=jq";
};

test_lost_package_row_after_purge_keeps_the_module() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    # The rows are written in one printf, piped to sort; when that write
    # fails, a sort that succeeds on nothing must not pass for a list.
    install_in_shim_db tree 2.1.1-2ubuntu3;
    : > "${SHIM_STATE}/calls.log";
    SHIM_APT_PURGE_NOOP=1 run_library 'function printf() { if [ "${FUNCNAME[1]:-}" = "collect_packages" ] && [[ "$*" == *jq$'"'"'\t'"'"'* ]] && grep -q "^sudo apt-get purge" "${SHIM_STATE}/calls.log"; then return 1; fi; builtin printf "$@"; }; command_teardown web-basics --apply; teardown_result="$?"; unset -f printf; printf "status=%s\n" "${teardown_result}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_output_contains "the purge is unproven";
    assert_path_exists "${module_directory}/.lab-module";
};

test_display_sort_never_shortens_the_record() {
    lab_with_module;
    override_command sort 'real_sort="$(PATH="${SHIM_REAL_PATH}" command -v sort)"; if [ "$#" -eq 0 ]; then input="$(cat)"; printf "%s\n" "${input%%$'"'"'\n'"'"'*}"; exit 0; fi; exec "${real_sort}" "$@";';
    PATH="$(override_path)" run_lab stage web-basics jq --apply;
    assert_status 0;
    assert_equal "$(cat "${module_directory}/state/staged_packages.txt")" "$(printf 'jq\nlibjq1\nlibonig5')";
    assert_output_contains "Added 3 package(s)";
    # Every name must be on the line, whichever one the stand-in sort kept.
    local added_line package_name;
    added_line="$(grep '^Added ' <<< "${lab_output}")";
    for package_name in jq libjq1 libonig5; do
        if [[ " ${added_line##*: } " != *" ${package_name} "* ]]; then
            note_failure "the Added line lacks ${package_name}: ${added_line}";
        fi;
    done;
};

test_lost_snapshot_section_is_never_published() {
    mkdir -p "${HOME}/probe";
    run_library 'function printf() { if [ "${FUNCNAME[1]:-}" = "collect_section" ] && [[ "${2:-}" == *coreutils* ]]; then return 1; fi; builtin printf "$@"; }; write_snapshot probe "${HOME}/probe/probe.snapshot"; write_result="$?"; unset -f printf; printf "status=%s\n" "${write_result}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_path_absent "${HOME}/probe/probe.snapshot";
};

test_linked_sibling_state_is_never_written() {
    two_modules_sharing_jq;
    mkdir -p "${HOME}/outside";
    mv "${lab_home_path}/modules/json-tools/state" "${HOME}/outside/state";
    ln -s "${HOME}/outside/state" "${lab_home_path}/modules/json-tools/state";
    run_lab teardown web-basics --apply;
    assert_status 2;
    assert_error_contains "json-tools/state is missing, is a symbolic link, or is not yours";
    assert_file_lacks "${HOME}/outside/state/staged_packages.txt" "jq";
    assert_path_exists "${module_directory}/.lab-module";
    assert_no_sudo_calls;
};

test_module_records_are_private_under_a_wide_mask() {
    run_lab init;
    run_library 'umask 0002; command_module new web-basics; printf "status=%s\n" "$?"; remove_temporary_files';
    assert_output_contains "status=0";
    run_lab module list;
    assert_status 0;
    assert_output_contains "0 package(s) added";
    assert_output_lacks "record unreadable";
};

test_lone_line_break_from_systemctl_is_not_an_empty_list() {
    override_command systemctl 'case " $* " in *" --user "*list-unit-files*) printf "\n"; exit 1 ;; esac; exec "'"${suite_scratch_root}"'/shim/systemctl" "$@";';
    PATH="$(override_path)" run_lab snapshot;
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" units-enabled-user)" "!unavailable systemctl exited 1";
};

test_capture_that_cannot_be_written_is_not_an_empty_list() {
    run_library 'function make_temporary_file() { made_temporary_file="$(mktemp "${TMPDIR}/.lab_temporary.XXXXXX")" || return 1; chmod 0400 -- "${made_temporary_file}"; lab_temporary_files+=("${made_temporary_file}"); return 0; }; collect_units user enabled; printf "status=%s\n" "$?"; remove_temporary_files';
    assert_output_contains "!unavailable";
    assert_output_contains "status=0";
};

test_failed_init_says_when_the_baseline_stays() {
    override_command mkdir 'real_mkdir="$(PATH="${SHIM_REAL_PATH}" command -v mkdir)"; if [ "${!#}" = "'"${lab_home_path}"'" ]; then printf "mkdir: cannot create directory: Input/output error\n" >&2; exit 1; fi; exec "${real_mkdir}" "$@";';
    override_command rm 'real_rm="$(PATH="${SHIM_REAL_PATH}" command -v rm)"; if [ "${!#}" = "'"${evidence_path}"'/baseline.snapshot" ]; then printf "rm: cannot remove: Permission denied\n" >&2; exit 1; fi; exec "${real_rm}" "$@";';
    PATH="$(override_path)" run_lab init;
    assert_status 2;
    assert_path_exists "${evidence_path}/baseline.snapshot";
    assert_error_contains "could not be removed";
    assert_error_lacks "the baseline this run wrote was removed";
};

test_unknown_install_outcome_names_every_planned_package() {
    lab_with_module;
    override_command dpkg-query 'if grep -q "$(printf "\\tjq\\t")" "${SHIM_STATE}/dpkg_db"; then printf "dpkg-query: error: parsing file /var/lib/dpkg/status near line 9\n" >&2; exit 2; fi; exec "'"${suite_scratch_root}"'/shim/dpkg-query" "$@";';
    override_command tee 'cat > /dev/null; printf "tee: write error: No space left on device\n" >&2; exit 1;';
    PATH="$(override_path)" run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_error_contains "jq libjq1 libonig5";
    assert_error_contains "is incomplete";
};

test_preflight_needs_every_command_lab_sh_uses() {
    local tools_directory="${test_directory}/tools" command_name command_path;
    mkdir -p "${tools_directory}";
    for command_name in bash dpkg dpkg-query apt-get ss id date cat sort find xargs cp mv ln rm rmdir mkdir chmod tail tee mktemp df sha256sum realpath systemctl sudo; do
        command_path="$(command -v "${command_name}")" && ln -s "${command_path}" "${tools_directory}/${command_name}";
    done;
    PATH="${tools_directory}" run_lab preflight;
    assert_status 1;
    assert_output_contains "missing: cmp tr";
};

test_log_name_needs_a_clock_reading() {
    mkdir -p "${HOME}/logs";
    run_library 'function utc_stamp() { return 1; }; new_evidence_log "${HOME}/logs" stage; printf "status=%s\n" "$?"; remove_temporary_files';
    assert_output_contains "status=1";
    assert_path_absent "${HOME}/logs/stage_.log";
};

test_refusal_without_a_script_says_none_ran() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    : > "${SHIM_STATE}/calls.log";
    printf '0\n' > "${test_directory}/dpkg_calls";
    override_command dpkg-query 'calls="$(cat "'"${test_directory}"'/dpkg_calls")"; calls=$((calls + 1)); printf "%s\n" "${calls}" > "'"${test_directory}"'/dpkg_calls"; if [ "${calls}" -ge 2 ]; then printf "dpkg-query: error: parsing file /var/lib/dpkg/status near line 9\n" >&2; exit 2; fi; exec "'"${suite_scratch_root}"'/shim/dpkg-query" "$@";';
    PATH="$(override_path)" run_lab teardown web-basics --apply;
    assert_status 2;
    assert_error_contains "no script ran, no package was purged, and the module was kept";
    assert_error_lacks "has already run";
    assert_no_sudo_calls;
};

test_stage_reads_its_requested_record_before_its_log() {
    lab_with_module;
    rm -f -- "${module_directory}/state/requested_packages.txt";
    run_lab stage web-basics jq --apply;
    assert_status 2;
    assert_error_contains "requested_packages.txt";
    assert_no_sudo_calls;
    if compgen -G "${module_directory}/evidence/stage_*.log" > /dev/null; then
        note_failure "a stage log was created before the refusal: $(cd -- "${module_directory}/evidence" && printf '%s ' stage_*.log)";
    fi;
};

test_failed_purge_and_lost_log_are_both_reported() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    override_command tee 'cat > /dev/null; printf "tee: write error: No space left on device\n" >&2; exit 1;';
    SHIM_APT_PURGE_NOOP=1 PATH="$(override_path)" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "purge incomplete";
    assert_error_contains "is incomplete";
    assert_path_exists "${module_directory}/.lab-module";
};

test_unwritten_record_and_lost_log_never_say_trust_it() {
    lab_with_module;
    override_command tee 'cat > /dev/null; printf "tee: write error: No space left on device\n" >&2; exit 1;';
    SHIM_MV_FAIL_ON="staged_packages.txt" PATH="$(override_path)" run_lab stage web-basics jq --apply;
    assert_status 1;
    assert_error_contains "could not write state/staged_packages.txt";
    assert_error_contains "is incomplete";
    assert_error_lacks "is what to trust";
};

test_keep_reports_an_untrusted_record() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    chmod 0666 "${module_directory}/state/staged_packages.txt";
    run_lab teardown web-basics --keep jq;
    assert_status 2;
    assert_error_contains "can be written by your group or by others";
    assert_error_lacks "not a package in";
};

test_close_says_what_it_could_not_put_back() {
    run_lab init;
    override_command mkdir 'real_mkdir="$(PATH="${SHIM_REAL_PATH}" command -v mkdir)"; if [ "${!#}" = "'"${lab_home_path}"'/modules" ]; then printf "mkdir: cannot create directory: Input/output error\n" >&2; exit 1; fi; exec "${real_mkdir}" "$@";';
    SHIM_RMDIR_FAIL_ON="${lab_home_path}" PATH="$(override_path)" run_lab close --apply;
    assert_status 1;
    assert_error_contains "could not put back";
    assert_error_lacks "were put back";
};

# example_unit_file: where the example's setup writes its unit.
example_unit_file() {
    printf '%s/.config/systemd/user/lab-web.service\n' "${HOME}";
};

example_marker_line() {
    printf '# Written by the loopback-web lab module. Removed by its teardown.sh.';
};

test_example_teardown_takes_a_marker_without_a_line_break() {
    mkdir -p "${HOME}/.config/systemd/user";
    example_marker_line > "$(example_unit_file)";
    run_example teardown.sh;
    assert_status 0;
    assert_path_absent "$(example_unit_file)";
};

test_example_teardown_leaves_a_unit_defined_elsewhere() {
    printf '/etc/xdg/systemd/user/lab-web.service\n' > "${SHIM_STATE}/fragment_lab-web.service";
    printf 'lab-web.service\n' > "${SHIM_STATE}/active_units";
    run_example teardown.sh;
    assert_status 1;
    assert_error_contains "is defined by /etc/xdg/systemd/user/lab-web.service";
    assert_file_contains "${SHIM_STATE}/active_units" "lab-web.service";
    assert_file_lacks "${SHIM_STATE}/calls.log" "systemctl --user stop";
};

test_example_teardown_reloads_on_every_run() {
    mkdir -p "${HOME}/.config/systemd/user";
    printf '%s\n[Unit]\n' "$(example_marker_line)" > "$(example_unit_file)";
    SHIM_SYSTEMCTL_RELOAD_FAIL=1 run_example teardown.sh;
    assert_status 1;
    # The manager still loads the unit from the removed file until a reload works.
    example_unit_file > "${SHIM_STATE}/fragment_lab-web.service";
    SHIM_SYSTEMCTL_RELOAD_FAIL=1 run_example teardown.sh;
    assert_status 1;
    assert_error_contains "daemon-reload failed";
    assert_output_lacks "loopback-web is gone";
};

test_example_teardown_checks_the_failed_state_reset() {
    mkdir -p "${HOME}/.config/systemd/user";
    printf '%s\n[Unit]\n' "$(example_marker_line)" > "$(example_unit_file)";
    printf 'lab-web.service loaded failed failed loopback-web lab module\n' > "${SHIM_STATE}/units_failed_user";
    SHIM_SYSTEMCTL_RESET_FAILED_FAIL=1 run_example teardown.sh;
    assert_status 1;
    assert_error_contains "could not clear the failed state";
    assert_output_lacks "loopback-web is gone";
};

test_example_teardown_follows_a_linked_configuration_directory() {
    mkdir -p "${HOME}/dotfiles/config/systemd/user";
    ln -s "${HOME}/dotfiles/config" "${HOME}/.config";
    # systemd reports the unit's path with every link resolved.
    realpath -m -- "${HOME}/dotfiles/config/systemd/user/lab-web.service" > "${SHIM_STATE}/fragment_lab-web.service";
    printf 'lab-web.service\n' > "${SHIM_STATE}/active_units";
    run_example teardown.sh;
    assert_status 0;
    assert_file_lacks "${SHIM_STATE}/active_units" "lab-web.service";
};

run_test "a cut-short module listing purges nothing" test_cut_short_module_listing_purges_nothing;
run_test "a cut-short listing read purges nothing" test_cut_short_listing_read_purges_nothing;
run_test "a cut-short record read purges nothing" test_cut_short_record_read_purges_nothing;
run_test "a lost package row after a purge keeps the module" test_lost_package_row_after_purge_keeps_the_module;
run_test "the display sort never shortens the record" test_display_sort_never_shortens_the_record;
run_test "a lost snapshot section is never published" test_lost_snapshot_section_is_never_published;
run_test "a linked sibling state directory is never written" test_linked_sibling_state_is_never_written;
run_test "module records are private under a wide mask" test_module_records_are_private_under_a_wide_mask;
run_test "a lone line break from systemctl is not an empty list" test_lone_line_break_from_systemctl_is_not_an_empty_list;
run_test "a capture that cannot be written is not an empty list" test_capture_that_cannot_be_written_is_not_an_empty_list;
run_test "a failed init says when the baseline stays" test_failed_init_says_when_the_baseline_stays;
run_test "an unknown install outcome names every planned package" test_unknown_install_outcome_names_every_planned_package;
run_test "preflight needs every command lab.sh uses" test_preflight_needs_every_command_lab_sh_uses;
run_test "a log name needs a clock reading" test_log_name_needs_a_clock_reading;
run_test "a refusal without a script says none ran" test_refusal_without_a_script_says_none_ran;
run_test "stage reads its requested record before its log" test_stage_reads_its_requested_record_before_its_log;
run_test "a failed purge and a lost log are both reported" test_failed_purge_and_lost_log_are_both_reported;
run_test "an unwritten record and a lost log never say trust it" test_unwritten_record_and_lost_log_never_say_trust_it;
run_test "--keep reports an untrusted record" test_keep_reports_an_untrusted_record;
run_test "close says what it could not put back" test_close_says_what_it_could_not_put_back;
run_test "the example teardown takes a marker without a line break" test_example_teardown_takes_a_marker_without_a_line_break;
run_test "the example teardown leaves a unit defined elsewhere" test_example_teardown_leaves_a_unit_defined_elsewhere;
run_test "the example teardown reloads on every run" test_example_teardown_reloads_on_every_run;
run_test "the example teardown checks the failed state reset" test_example_teardown_checks_the_failed_state_reset;
run_test "the example teardown follows a linked configuration directory" test_example_teardown_follows_a_linked_configuration_directory;
# ---------------------------------------------------------------------
# Round 5 review: each test reproduces a reported failure on Revision 8
# first. Faults that a read loop could hide are injected twice: into
# read, which Revision 8 parses with, and into mapfile, which Revision 9
# parses with, so the test fails on Revision 8 and proves the check on
# Revision 9.
# ---------------------------------------------------------------------

test_short_listing_read_after_purge_keeps_the_module() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    # The purged packages are the last rows of the listing, so nothing
    # outside the plan sorts after them to give the short read away.
    grep -v "$(printf '\ttzdata\t')" "${SHIM_STATE}/dpkg_db" > "${SHIM_STATE}/dpkg_db.new";
    mv -f -- "${SHIM_STATE}/dpkg_db.new" "${SHIM_STATE}/dpkg_db";
    : > "${SHIM_STATE}/calls.log";
    SHIM_APT_PURGE_NOOP=1 run_library 'function read() { if ! declare -p text_lines > /dev/null 2>&1 && [ "${FUNCNAME[1]:-}" = "load_installed_packages" ] && grep -q "^sudo apt-get purge" "${SHIM_STATE}/calls.log" && [ -n "${installed_packages[coreutils]+set}" ]; then return 1; fi; builtin read "$@"; }; function mapfile() { builtin mapfile "$@"; local mapfile_status="$?" index; local -a kept=(); if [ "${FUNCNAME[2]:-}" = "load_installed_packages" ] && grep -q "^sudo apt-get purge" "${SHIM_STATE}/calls.log"; then for ((index = 0; index < ${#text_lines[@]}; index++)); do kept+=("${text_lines[index]}"); [[ "${text_lines[index]}" == coreutils* ]] && break; done; text_lines=(${kept[@]+"${kept[@]}"}); fi; return "${mapfile_status}"; }; command_teardown web-basics --apply; teardown_result="$?"; unset -f read mapfile; printf "status=%s\n" "${teardown_result}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_output_contains "the purge is unproven";
    assert_path_exists "${module_directory}/.lab-module";
};

test_short_package_listing_is_unavailable() {
    install_in_shim_db jq 1.7.1-3;
    run_library 'read_calls=0; function read() { if ! declare -p text_lines > /dev/null 2>&1 && [ "${FUNCNAME[1]:-}" = "collect_packages" ]; then read_calls=$((read_calls + 1)); [ "${read_calls}" -le 2 ] || return 1; fi; builtin read "$@"; }; function mapfile() { builtin mapfile "$@"; local mapfile_status="$?"; if [ "${FUNCNAME[2]:-}" = "collect_packages" ] && [ "${#text_lines[@]}" -gt 1 ]; then unset "text_lines[$(( ${#text_lines[@]} - 1 ))]"; fi; return "${mapfile_status}"; }; collect_section packages collect_packages; unset -f read mapfile';
    assert_output_contains "[packages]";
    assert_output_contains "!unavailable";
    assert_output_lacks "tzdata";
};

test_short_simulation_read_installs_nothing() {
    lab_with_module;
    install_in_shim_db oldpkg 1.0;
    override_command apt-get 'if [ "${1}" = "-s" ]; then printf "Inst jq (1.7.1-3 stand-in)\nRemv oldpkg [1.0]\n"; exit 0; fi; exec "'"${suite_scratch_root}"'/shim/apt-get" "$@";';
    PATH="$(override_path)" run_library 'function read() { if ! declare -p text_lines > /dev/null 2>&1 && [ "${FUNCNAME[1]:-}" = "simulated_package_actions" ] && [ "${#simulated_names[@]}" -ge 1 ]; then return 1; fi; builtin read "$@"; }; function mapfile() { builtin mapfile "$@"; local mapfile_status="$?"; if [ "${FUNCNAME[2]:-}" = "simulated_package_actions" ] && [ "${#text_lines[@]}" -gt 1 ]; then unset "text_lines[$(( ${#text_lines[@]} - 1 ))]"; fi; return "${mapfile_status}"; }; command_stage web-basics jq --apply; stage_result="$?"; unset -f read mapfile; printf "status=%s\n" "${stage_result}"; remove_temporary_files';
    assert_output_contains "status=1";
    assert_output_lacks "Installing with";
    assert_no_sudo_calls;
};

test_name_apt_resolves_elsewhere_is_refused() {
    lab_with_module;
    install_in_shim_db mawk 1.3.4;
    override_command apt-get 'if [ "${1}" = "-s" ]; then printf "Note, selecting '"'"'mawk'"'"' instead of '"'"'awk'"'"'\nmawk is already the newest version (1.3.4).\n0 upgraded, 0 newly installed, 0 to remove and 0 not upgraded.\n"; exit 0; fi; exec "'"${suite_scratch_root}"'/shim/apt-get" "$@";';
    PATH="$(override_path)" run_lab stage web-basics awk;
    assert_status 1;
    assert_error_contains "would not install awk under that name";
    PATH="$(override_path)" run_lab stage web-basics awk --apply;
    assert_status 1;
    assert_error_contains "would not install awk under that name";
    assert_no_sudo_calls;
    assert_equal "$(cat "${module_directory}/state/requested_packages.txt")" "";
};

test_foreign_architecture_is_refused() {
    lab_with_module;
    SHIM_DPKG_FOREIGN=i386 run_lab stage web-basics jq --apply;
    assert_status 2;
    assert_error_contains "foreign architectures enabled: i386";
    assert_no_sudo_calls;
    run_lab stage web-basics jq --apply;
    assert_status 0;
    : > "${SHIM_STATE}/calls.log";
    SHIM_DPKG_FOREIGN=i386 run_lab teardown web-basics --apply;
    assert_status 2;
    assert_no_sudo_calls;
    assert_path_exists "${module_directory}/.lab-module";
    SHIM_DPKG_FOREIGN=i386 run_lab preflight;
    assert_output_contains "foreign architectures enabled: i386";
};

test_linked_user_unit_directory_is_listed() {
    mkdir -p "${HOME}/.config/systemd" "${HOME}/actual-units";
    ln -s "${HOME}/actual-units" "${HOME}/.config/systemd/user";
    printf '[Unit]\nDescription=Probe\n' > "${HOME}/actual-units/probe.service";
    run_lab snapshot;
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" user-unit-files)" "probe.service";
};

test_unit_file_name_with_a_line_break_is_unavailable() {
    mkdir -p "${HOME}/.config/systemd/user";
    : > "${HOME}/.config/systemd/user/$(printf 'a.service\nb.service')";
    run_lab snapshot;
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" user-unit-files | cut -c1-12)" "!unavailable";
};

test_close_needs_its_marker_read() {
    run_lab init;
    chmod 0000 "${lab_home_path}/.disposable-lab";
    SHIM_RMDIR_FAIL_ON="${lab_home_path}" run_lab close --apply;
    chmod 0600 "${lab_home_path}/.disposable-lab";
    assert_status 2;
    assert_error_contains "nothing was removed";
    assert_path_exists "${lab_home_path}/modules";
    assert_file_contains "${lab_home_path}/.disposable-lab" "disposable-lab home created";
};

test_close_says_its_marker_is_back() {
    run_lab init;
    override_command mkdir 'real_mkdir="$(PATH="${SHIM_REAL_PATH}" command -v mkdir)"; if [ "${!#}" = "'"${lab_home_path}"'/modules" ]; then printf "mkdir: cannot create directory: Input/output error\n" >&2; exit 1; fi; exec "${real_mkdir}" "$@";';
    SHIM_RMDIR_FAIL_ON="${lab_home_path}" PATH="$(override_path)" run_lab close --apply;
    assert_status 1;
    assert_path_exists "${lab_home_path}/.disposable-lab";
    assert_error_contains "its marker is back";
    assert_error_lacks "no longer treats it as a lab";
};

test_missing_error_capture_is_not_silence() {
    run_library 'function failing_probe() { builtin printf "Failed to connect to bus\n" >&2; rm -f -- "${error_file}"; return 1; }; run_capture failing_probe; printf "status=%s\n" "${captured_status}"; remove_temporary_files';
    assert_output_contains "status=125";
};

test_snapshot_needs_a_clock_reading() {
    mkdir -p "${HOME}/probe";
    run_library 'function utc_now() { return 1; }; write_snapshot probe "${HOME}/probe/probe.snapshot"; printf "status=%s\n" "$?"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_path_absent "${HOME}/probe/probe.snapshot";
};

test_stage_log_marks_an_unread_clock() {
    lab_with_module;
    # utc_now runs inside command substitution, so the count lives in a
    # file: the first reading (the stage start) works, later ones fail.
    printf '0\n' > "${HOME}/clock_calls";
    run_library 'function utc_now() { local clock_calls; clock_calls="$(cat "${HOME}/clock_calls")"; clock_calls=$((clock_calls + 1)); printf "%s\n" "${clock_calls}" > "${HOME}/clock_calls"; [ "${clock_calls}" -le 1 ] || return 1; date -u +%Y-%m-%dT%H:%M:%SZ; }; command_stage web-basics jq --apply; printf "status=%s\n" "$?"; remove_temporary_files';
    assert_output_contains "status=1";
    assert_output_contains "is incomplete";
    if ! grep -h -q "^stage finished clock unreadable" "${module_directory}"/evidence/stage_*.log; then
        note_failure "the stage log does not say its clock was unreadable";
    fi;
};

test_failed_end_marker_read_is_never_published() {
    mkdir -p "${HOME}/probe";
    run_library 'function tail() { builtin printf "# end of snapshot\n"; return 1; }; write_snapshot probe "${HOME}/probe/probe.snapshot"; write_result="$?"; unset -f tail; printf "status=%s\n" "${write_result}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_path_absent "${HOME}/probe/probe.snapshot";
};

test_failed_script_and_lost_output_are_both_reported() {
    lab_with_module;
    mkdir -p "${module_directory}/scripts";
    printf 'printf "working\\n";\nexit 7;\n' > "${module_directory}/scripts/teardown.sh";
    override_command tee 'cat > /dev/null; printf "tee: write error: No space left on device\n" >&2; exit 1;';
    PATH="$(override_path)" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_error_contains "scripts/teardown.sh failed";
    assert_error_contains "is incomplete";
    assert_no_sudo_calls;
};

test_dry_run_reads_both_records() {
    lab_with_module;
    rm -f -- "${module_directory}/state/requested_packages.txt";
    run_lab stage web-basics jq;
    assert_status 2;
    assert_error_contains "requested_packages.txt";
    assert_output_lacks "Run again with --apply";
};

test_example_teardown_leaves_a_loaded_unit_defined_elsewhere() {
    mkdir -p "${HOME}/.config/systemd/user";
    printf '%s\n[Unit]\n' "$(example_marker_line)" > "$(example_unit_file)";
    printf '/etc/xdg/systemd/user/lab-web.service\n' > "${SHIM_STATE}/fragment_lab-web.service";
    printf 'lab-web.service\n' > "${SHIM_STATE}/active_units";
    run_example teardown.sh;
    assert_status 1;
    assert_error_contains "is loaded from /etc/xdg/systemd/user/lab-web.service";
    assert_file_lacks "${SHIM_STATE}/calls.log" "systemctl --user stop";
    assert_path_exists "$(example_unit_file)";
};

run_test "a short listing read after a purge keeps the module" test_short_listing_read_after_purge_keeps_the_module;
run_test "a short package listing is unavailable" test_short_package_listing_is_unavailable;
run_test "a short simulation read installs nothing" test_short_simulation_read_installs_nothing;
run_test "a name apt resolves elsewhere is refused" test_name_apt_resolves_elsewhere_is_refused;
run_test "a foreign architecture is refused" test_foreign_architecture_is_refused;
run_test "a linked user unit directory is listed" test_linked_user_unit_directory_is_listed;
run_test "a unit file name with a line break is unavailable" test_unit_file_name_with_a_line_break_is_unavailable;
run_test "close needs its marker read" test_close_needs_its_marker_read;
run_test "close says its marker is back" test_close_says_its_marker_is_back;
run_test "a missing error capture is not silence" test_missing_error_capture_is_not_silence;
run_test "a snapshot needs a clock reading" test_snapshot_needs_a_clock_reading;
run_test "the stage log marks an unread clock" test_stage_log_marks_an_unread_clock;
run_test "a failed end-marker read is never published" test_failed_end_marker_read_is_never_published;
run_test "a failed script and lost output are both reported" test_failed_script_and_lost_output_are_both_reported;
run_test "a dry run reads both records" test_dry_run_reads_both_records;
run_test "the example teardown leaves a loaded unit defined elsewhere" test_example_teardown_leaves_a_loaded_unit_defined_elsewhere;

# --- round 6 review (lab.sh Revision 10) ---
# Each of these fails against Revision 9, except the dpkg one, which
# covers a refusal Revision 9 already made.


# mapfile_fault <caller> <when> <then>: library code that wraps mapfile
# for one caller. When the lines mapfile read, joined by spaces, match
# <when>, the array it filled is set to <then> (a word list). The array
# is named by mapfile's last argument, so the same hook reaches the
# array a revision fills directly and the one text_to_lines fills.
mapfile_fault() {
    printf 'function mapfile() { builtin mapfile "$@"; local mapfile_status="$?" mapped_name="${!#}" mapped_text; if [ "${FUNCNAME[1]:-}" = "%s" ] || [ "${FUNCNAME[2]:-}" = "%s" ]; then eval "mapped_text=\\"\\${${mapped_name}[*]}\\""; if [ "${mapped_text}" = "%s" ]; then eval "${mapped_name}=(%s)"; fi; fi; return "${mapfile_status}"; };' "${1}" "${1}" "${2}" "${3}";
};

# A read that stops partway through the last line keeps the count of
# lines; only the joined text shows that a line was cut short.
test_line_cut_short_is_refused() {
    lab_with_module;
    install_in_shim_db oldpkg 1.0;
    override_command apt-get 'if [ "${1}" = "-s" ]; then printf "Inst jq (1.7.1-3 stand-in)\nRemv oldpkg [1.0]\n"; exit 0; fi; exec "'"${suite_scratch_root}"'/shim/apt-get" "$@";';
    PATH="$(override_path)" run_library "$(mapfile_fault simulated_package_actions 'Inst jq (1.7.1-3 stand-in) Remv oldpkg [1.0]' "'Inst jq (1.7.1-3 stand-in)' 'Re'") command_stage web-basics jq --apply; printf \"status=%s\\n\" \"\$?\"; remove_temporary_files";
    assert_output_contains "status=1";
    assert_output_lacks "Installing with";
    assert_no_sudo_calls;
};

# purge_fault_scenario <list> <cut to>: one teardown with one list in the
# purge plan cut short. web-basics recorded jq, libjq1, and libonig5; bravo
# asks for jq.
purge_fault_scenario() {
    : > "${SHIM_STATE}/calls.log";
    run_library "$(mapfile_fault plan_package_purge "${1}" "${2}") command_teardown web-basics --apply; printf \"status=%s\\n\" \"\$?\"; remove_temporary_files";
    assert_output_contains "status=2";
    if grep -q "^sudo apt-get purge" "${SHIM_STATE}/calls.log"; then
        note_failure "${1}: a list cut short still reached the purge";
    fi;
    assert_path_exists "${module_directory}/.lab-module";
    assert_file_contains "${SHIM_STATE}/dpkg_db" "libonig5";
};

test_purge_plan_reads_every_list_whole() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_lab module new bravo;
    printf 'jq\n' > "${lab_home_path}/modules/bravo/state/requested_packages.txt";
    purge_fault_scenario "jq libjq1 libonig5" "jq libjq1";
    purge_fault_scenario "bravo web-basics" "web-basics";
    purge_fault_scenario "jq" "";
};

test_record_merge_keeps_every_old_name() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_library "$(mapfile_fault merge_into_list 'jq libjq1 libonig5' 'jq libjq1') command_stage web-basics tree --apply; printf \"status=%s\\n\" \"\$?\"; remove_temporary_files";
    assert_output_contains "status=1";
    assert_file_contains "${module_directory}/state/staged_packages.txt" "libonig5";
};

test_init_reads_its_evidence_listing_whole() {
    mkdir -p "${evidence_path}";
    printf 'an earlier run\n' > "${evidence_path}/prior.log";
    run_library 'function read() { if [ "${FUNCNAME[1]:-}" = "command_init" ]; then return 1; fi; builtin read "$@"; }; function mapfile() { builtin mapfile "$@"; local mapfile_status="$?"; if [ "${FUNCNAME[2]:-}" = "command_init" ]; then text_lines=(); fi; return "${mapfile_status}"; }; command_init; init_result="$?"; unset -f read mapfile; printf "status=%s\n" "${init_result}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_path_absent "${evidence_path}/baseline.snapshot";
    assert_path_absent "${lab_home_path}";
};

test_user_unit_directory_out_of_sight_is_unavailable() {
    # Nothing at the path, under a parent that can be searched: empty.
    mkdir -p "${HOME}/.config";
    run_lab snapshot;
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" user-unit-files)" "";
    rm -f -- "${evidence_path}"/snapshots/*.snapshot;
    # A link to nothing.
    mkdir -p "${HOME}/.config/systemd";
    ln -s "${HOME}/moved-units" "${HOME}/.config/systemd/user";
    run_lab snapshot;
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" user-unit-files | cut -c1-12)" "!unavailable";
    rm -f -- "${evidence_path}"/snapshots/*.snapshot "${HOME}/.config/systemd/user";
    # A parent that cannot be searched.
    mkdir -p "${HOME}/.config/systemd/user";
    printf '[Unit]\nDescription=Probe\n' > "${HOME}/.config/systemd/user/probe.service";
    chmod 0000 "${HOME}/.config/systemd";
    run_lab snapshot;
    chmod 0750 "${HOME}/.config/systemd";
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" user-unit-files | cut -c1-12)" "!unavailable";
};

test_unit_file_name_read_as_structure_is_unavailable() {
    mkdir -p "${HOME}/.config/systemd/user";
    : > "${HOME}/.config/systemd/user/[packages]";
    run_lab init;
    assert_status 0;
    assert_equal "$(section_lines "${evidence_path}/baseline.snapshot" user-unit-files | cut -c1-12)" "!unavailable";
    run_lab close;
    assert_status 0;
    rm -f -- "${HOME}/.config/systemd/user/[packages]";
    : > "${HOME}/.config/systemd/user/!unavailable legitimate-name";
    run_lab snapshot;
    assert_status 0;
    assert_file_contains "$(the_only_snapshot)" "reads as part of the snapshot format";
};

test_unreadable_snapshot_is_never_published() {
    mkdir -p "${HOME}/probe";
    run_library 'function collect_groups() { builtin printf "[packages]\n"; }; write_snapshot probe "${HOME}/probe/probe.snapshot"; write_result="$?"; printf "status=%s\n" "${write_result}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_output_contains "cannot be read back";
    assert_path_absent "${HOME}/probe/probe.snapshot";
};

test_package_of_another_architecture_is_unavailable() {
    printf 'ii \tpython3-foo\t1.0-1\tall\n' >> "${SHIM_STATE}/dpkg_db";
    run_lab snapshot;
    assert_status 0;
    assert_file_contains "$(the_only_snapshot)" "python3-foo";
    rm -f -- "${evidence_path}"/snapshots/*.snapshot;
    printf 'ii \tlibfoo\t1.0\ti386\n' >> "${SHIM_STATE}/dpkg_db";
    run_lab snapshot;
    assert_status 0;
    assert_equal "$(section_lines "$(the_only_snapshot)" packages | cut -c1-12)" "!unavailable";
    assert_file_contains "$(the_only_snapshot)" "libfoo:i386";
    rm -rf -- "${evidence_path}";
    run_lab init;
    run_lab module new web-basics;
    run_lab stage web-basics jq --apply;
    assert_status 2;
    assert_no_sudo_calls;
};

test_dpkg_that_cannot_be_asked_is_refused() {
    lab_with_module;
    SHIM_DPKG_ARCH_FAIL=1 run_lab stage web-basics jq --apply;
    assert_status 2;
    assert_error_contains "cannot ask dpkg which architectures are enabled";
    assert_no_sudo_calls;
    SHIM_DPKG_ARCH_FAIL=1 run_lab teardown web-basics --apply;
    assert_status 2;
    assert_no_sudo_calls;
    SHIM_DPKG_ARCH_FAIL=1 run_lab preflight;
    assert_output_contains "cannot ask dpkg which architectures are enabled";
};

# clock_failing <first> <last>: a utc_now that fails on calls <first> to
# <last> and works otherwise, as library code; the count lives in a file,
# since utc_now runs in $( ).
clock_failing() {
    printf '0\n' > "${HOME}/clock_calls";
    printf 'function utc_now() { local clock_calls; clock_calls="$(cat "${HOME}/clock_calls")"; clock_calls=$((clock_calls + 1)); printf "%%s\\n" "${clock_calls}" > "${HOME}/clock_calls"; if [ "${clock_calls}" -ge %s ] && [ "${clock_calls}" -le %s ]; then return 1; fi; date -u +%%Y-%%m-%%dT%%H:%%M:%%SZ; };' "${1}" "${2}";
};

test_markers_need_a_clock_reading() {
    run_library "$(clock_failing 1 1) command_init; printf \"status=%s\\n\" \"\$?\"; remove_temporary_files";
    assert_output_contains "status=2";
    assert_path_absent "${lab_home_path}";
    assert_path_absent "${evidence_path}/baseline.snapshot";
    run_library "$(clock_failing 2 99) command_init; printf \"status=%s\\n\" \"\$?\"; remove_temporary_files";
    if [ -f "${lab_home_path}/.disposable-lab" ] && grep -q "created  by" "${lab_home_path}/.disposable-lab"; then
        note_failure "the lab marker was written without a time";
    fi;
    rm -rf -- "${lab_home_path}" "${evidence_path}";
    run_lab init;
    run_library "$(clock_failing 1 99) command_module new web-basics; printf \"status=%s\\n\" \"\$?\"; remove_temporary_files";
    assert_output_contains "status=2";
    assert_path_absent "${lab_home_path}/modules/web-basics";
};

test_teardown_without_a_clock_marks_its_log_incomplete() {
    lab_with_module;
    run_library "$(clock_failing 1 99) command_teardown web-basics --apply; printf \"status=%s\\n\" \"\$?\"; remove_temporary_files";
    assert_output_contains "status=2";
    assert_output_contains "is incomplete";
    if ! grep -h -q "^teardown not started: clock unreadable" "${module_directory}"/evidence/teardown_*.log; then
        note_failure "the teardown log does not say its clock was unreadable";
    fi;
};

test_log_never_says_archived_before_it_is() {
    lab_with_module;
    override_command cp 'printf "cp: cannot create directory: No space left on device\n" >&2; exit 1;';
    PATH="$(override_path)" run_lab teardown web-basics --apply;
    assert_status 1;
    assert_path_exists "${module_directory}/.lab-module";
    if grep -h -q "archived" "${module_directory}"/evidence/teardown_*.log; then
        note_failure "the teardown log says archived before the archive exists";
    fi;
    if ! grep -h -q "^archive started " "${module_directory}"/evidence/teardown_*.log; then
        note_failure "the teardown log does not say when the archive started";
    fi;
};

test_close_keeps_a_marker_it_could_not_remove() {
    run_lab init;
    chmod 0400 "${lab_home_path}/.disposable-lab";
    run_library 'function rm() { if [ "${!#}" = "${lab_home}/${lab_marker_name}" ]; then return 1; fi; command rm "$@"; }; command_close --apply; close_result="$?"; unset -f rm; printf "status=%s\n" "${close_result}"; lab_is_ready; printf "ready=%s\n" "$?"; remove_temporary_files';
    chmod 0640 "${lab_home_path}/.disposable-lab";
    assert_output_contains "status=1";
    assert_output_contains "ready=0";
    assert_output_contains "still treats ${lab_home_path} as a lab";
    assert_output_lacks "no longer treats it as a lab";
};

test_stage_reads_its_staged_record_whole() {
    lab_with_module;
    run_lab stage web-basics jq --apply;
    run_library 'function read() { if [ "${FUNCNAME[1]:-}" = "command_stage" ]; then return 1; fi; builtin read "$@"; }; function mapfile() { builtin mapfile "$@"; local mapfile_status="$?"; if [ "${FUNCNAME[2]:-}" = "command_stage" ]; then text_lines=(); fi; return "${mapfile_status}"; }; command_stage web-basics jq --apply; stage_result="$?"; unset -f read mapfile; printf "status=%s\n" "${stage_result}"; remove_temporary_files';
    assert_output_contains "status=2";
    assert_output_lacks "not recorded as added";
};

run_test "a line cut short is refused" test_line_cut_short_is_refused;
run_test "the purge plan reads every list whole" test_purge_plan_reads_every_list_whole;
run_test "a record merge keeps every old name" test_record_merge_keeps_every_old_name;
run_test "init reads its evidence listing whole" test_init_reads_its_evidence_listing_whole;
run_test "a user unit directory out of sight is unavailable" test_user_unit_directory_out_of_sight_is_unavailable;
run_test "a unit file name read as structure is unavailable" test_unit_file_name_read_as_structure_is_unavailable;
run_test "an unreadable snapshot is never published" test_unreadable_snapshot_is_never_published;
run_test "a package of another architecture is unavailable" test_package_of_another_architecture_is_unavailable;
run_test "a dpkg that cannot be asked is refused" test_dpkg_that_cannot_be_asked_is_refused;
run_test "the markers need a clock reading" test_markers_need_a_clock_reading;
run_test "a teardown without a clock marks its log incomplete" test_teardown_without_a_clock_marks_its_log_incomplete;
run_test "the log never says archived before it is" test_log_never_says_archived_before_it_is;
run_test "close keeps a marker it could not remove" test_close_keeps_a_marker_it_could_not_remove;
run_test "stage reads its staged record whole" test_stage_reads_its_staged_record_whole;
suite_teardown;

printf '1..%d\n' "${test_number}";
if [ "${failed_count}" -gt 0 ]; then
    printf '# %d of %d tests failed:\n' "${failed_count}" "${test_number}";
    printf '#   %s\n' "${failed_names[@]}";
    exit 1;
fi;
if [ "${test_number}" -eq 0 ]; then
    printf '# no tests ran\n';
    exit 1;
fi;
printf '# %d tests: %d passed, %d skipped, 0 failed\n' "${test_number}" "$((test_number - skipped_count))" "${skipped_count}";
exit 0;
