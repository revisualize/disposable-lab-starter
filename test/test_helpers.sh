#!/usr/bin/env bash
#
# ---------------------------------------------------------------------
# Path:         test/test_helpers.sh
# Project:      disposable-lab-starter
# Description:  The small test harness the suite runs on: a scratch host
#               per test, stand-in commands on PATH, and assertions.
#               Plain Bash, so the suite needs nothing installed.
# Revision:     7 (SHIM_DPKG_NATIVE cleared per test)
#               6 (the dpkg stand-in's two switches cleared per test)
#               5 (two more stand-in switches cleared per test, for the
#               systemctl reload and reset-failed failures)
#               4 (setting names spelled out in full)
#               3 (new stand-in switches cleared per test)
# Updated:      December 2026
# ---------------------------------------------------------------------
#
# Every test gets a new scratch directory with its own HOME, lab home,
# evidence directory, and stand-in state, so no test can see another's
# files or touch the real host. The stand-ins in test/shim/ are copied
# to the scratch area and made executable there: a repository uploaded
# through the GitHub web page loses the executable bit, and PATH lookup
# needs it.

repository_directory="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)";
lab_script="${repository_directory}/lab.sh";
suite_scratch_root="";
test_number=0;
failed_count=0;
skipped_count=0;
current_test_failed=0;
failed_names=();

suite_setup() {
    suite_scratch_root="$(mktemp -d "${TMPDIR:-/tmp}/lab_suite.XXXXXX")" || {
        printf 'Bail out! cannot create a scratch directory\n';
        exit 2;
    };
    mkdir -p "${suite_scratch_root}/shim";
    cp -- "${repository_directory}"/test/shim/* "${suite_scratch_root}/shim/";
    chmod 0755 "${suite_scratch_root}"/shim/*;
    original_path="${PATH}";
};

suite_teardown() {
    rm -rf -- "${suite_scratch_root:?}";
};

# new_host
#
# Builds the scratch host for one test: a healthy WSL2 Ubuntu 24.04 with
# systemd, a small package database, two loopback listeners, and no
# crontab. Tests change what they need from there.
new_host() {
    test_directory="$(mktemp -d "${suite_scratch_root}/test.XXXXXX")";
    export HOME="${test_directory}/home";
    export SHIM_STATE="${test_directory}/state";
    export TMPDIR="${test_directory}/tmp";
    export LAB_OS_RELEASE_FILE="${test_directory}/os-release";
    export LAB_KERNEL_RELEASE_FILE="${test_directory}/osrelease";
    export LAB_SYSTEMD_RUN_DIRECTORY="${test_directory}/run-systemd-system";
    export LAB_APT_LISTS_DIRECTORY="${test_directory}/apt-lists";
    export WSL_DISTRO_NAME="lab-ubuntu-2404";
    export PATH="${suite_scratch_root}/shim:${original_path}";
    export SHIM_REAL_PATH="${original_path}";
    unset LAB_HOME LAB_EVIDENCE_DIRECTORY XDG_CONFIG_HOME;
    unset SHIM_APT_FAIL_AFTER SHIM_DPKG_FAIL SHIM_SS_FAIL SHIM_SYSTEMCTL_FAIL SHIM_SYSTEMCTL_USER_FAIL;
    unset SHIM_SYSTEM_STATE SHIM_USER_STATE SHIM_CRONTAB_FAIL SHIM_DF_AVAILABLE_KB SHIM_CP_DROP SHIM_SS_SLEEP SHIM_APT_PURGE_NOOP SHIM_APT_INSTALL_SKIP;
    unset SHIM_APT_INSTALL_REMOVES SHIM_APT_PURGE_EXTRA SHIM_CP_ALTER SHIM_SYSTEMCTL_START_FAIL SHIM_CURL_EXIT;
    unset SHIM_LN_FAIL SHIM_MV_FAIL_ON SHIM_RMDIR_FAIL_ON LAB_TEST_AS_ROOT;
    unset SHIM_SYSTEMCTL_RELOAD_FAIL SHIM_SYSTEMCTL_RESET_FAILED_FAIL SHIM_DPKG_FOREIGN SHIM_DPKG_ARCH_FAIL SHIM_DPKG_NATIVE;
    unset SHIM_SYSTEMCTL_START_DIES SHIM_SYSTEMCTL_SILENT_EXIT SHIM_APT_PURGE_INSTALLS SHIM_APT_INSTALL_REMOVES_QUIETLY SHIM_APT_PURGE_INSTALLS_QUIETLY;
    mkdir -p "${HOME}" "${SHIM_STATE}" "${TMPDIR}" "${LAB_SYSTEMD_RUN_DIRECTORY}" "${LAB_APT_LISTS_DIRECTORY}";
    : > "${LAB_APT_LISTS_DIRECTORY}/archive.example.invalid_dists_stable_main_binary-amd64_Packages";
    printf 'PRETTY_NAME="Ubuntu 24.04.4 LTS"\nNAME="Ubuntu"\nVERSION_ID="24.04"\nID=ubuntu\nID_LIKE=debian\n' > "${LAB_OS_RELEASE_FILE}";
    printf '6.6.87.2-microsoft-standard-WSL2\n' > "${LAB_KERNEL_RELEASE_FILE}";
    printf 'ii \tbase-files\t13ubuntu10\nii \tbash\t5.2.21-2ubuntu4\nii \tcoreutils\t9.4-3ubuntu6\nii \ttzdata\t2026a-0ubuntu0.24.04\n' > "${SHIM_STATE}/dpkg_db";
    cat > "${SHIM_STATE}/apt_catalog" <<'CATALOG'
base-files 13ubuntu10
bash 5.2.21-2ubuntu4 base-files
coreutils 9.4-3ubuntu6
tzdata 2026a-0ubuntu0.24.04
libonig5 6.9.9-1build1
libjq1 1.7.1-3build1 libonig5
jq 1.7.1-3build1 libjq1
yq 3.1.0-3 jq
tree 2.1.1-2ubuntu3
CATALOG
    printf 'tcp   LISTEN 0 4096 127.0.0.53%%lo:53 0.0.0.0:*\nudp   UNCONN 0 0 127.0.0.53%%lo:53 0.0.0.0:*\n' > "${SHIM_STATE}/ss_output";
    printf 'cron.service enabled enabled\nssh.socket enabled enabled\n' > "${SHIM_STATE}/units_enabled_system";
    : > "${SHIM_STATE}/units_enabled_user";
    : > "${SHIM_STATE}/units_failed_system";
    : > "${SHIM_STATE}/units_failed_user";
    : > "${SHIM_STATE}/calls.log";
    # shellcheck disable=SC2034  # read by run_all_tests.sh, which sources this file
    lab_home_path="${HOME}/disposable-lab";
    # shellcheck disable=SC2034  # read by run_all_tests.sh, which sources this file
    evidence_path="${HOME}/disposable-lab-evidence";
    lab_output="";
    lab_error="";
    lab_status="";
};

# section_lines <snapshot file> <section>: prints the lines of one section.
section_lines() {
    local snapshot_line in_section=0;
    while IFS= read -r snapshot_line; do
        if [ "${snapshot_line}" = "[${2}]" ]; then
            in_section=1;
            continue;
        fi;
        case "${snapshot_line}" in
            "["*"]"|"# end of snapshot") in_section=0 ;;
        esac;
        [ "${in_section}" -eq 1 ] && printf '%s\n' "${snapshot_line}";
    done < "${1}";
    return 0;
};

# install_in_shim_db <name> <version>: a package someone installed outside the lab.
install_in_shim_db() {
    printf 'ii \t%s\t%s\n' "${1}" "${2}" >> "${SHIM_STATE}/dpkg_db";
};

# run_lab <arguments...>
#
# Runs lab.sh and keeps standard output, standard error, and the exit
# status apart in lab_output, lab_error, and lab_status.
run_lab() {
    local error_file="${test_directory}/last_stderr";
    lab_output="$(bash "${lab_script}" "$@" 2> "${error_file}")";
    lab_status="$?";
    lab_error="$(cat -- "${error_file}")";
};

note_failure() {
    current_test_failed=1;
    printf '#   %s\n' "$@";
};

assert_status() {
    if [ "${lab_status}" != "${1}" ]; then
        note_failure "expected exit ${1}, got ${lab_status}" "stdout: ${lab_output}" "stderr: ${lab_error}";
    fi;
};

assert_output_contains() {
    if [[ "${lab_output}" != *"${1}"* ]]; then
        note_failure "stdout lacks: ${1}" "stdout: ${lab_output}" "stderr: ${lab_error}";
    fi;
};

assert_output_lacks() {
    if [[ "${lab_output}" == *"${1}"* ]]; then
        note_failure "stdout should not contain: ${1}" "stdout: ${lab_output}";
    fi;
};

assert_error_contains() {
    if [[ "${lab_error}" != *"${1}"* ]]; then
        note_failure "stderr lacks: ${1}" "stderr: ${lab_error}" "stdout: ${lab_output}";
    fi;
};

assert_error_lacks() {
    if [[ "${lab_error}" == *"${1}"* ]]; then
        note_failure "stderr should not contain: ${1}" "stderr: ${lab_error}";
    fi;
};

assert_path_exists() {
    if [ ! -e "${1}" ]; then
        note_failure "expected to exist: ${1}";
    fi;
};

assert_path_absent() {
    if [ -e "${1}" ] || [ -L "${1}" ]; then
        note_failure "expected not to exist: ${1}";
    fi;
};

assert_file_contains() {
    if ! grep -qF -- "${2}" "${1}" 2> /dev/null; then
        note_failure "${1} lacks: ${2}" "contents: $(cat -- "${1}" 2> /dev/null)";
    fi;
};

assert_file_lacks() {
    if grep -qF -- "${2}" "${1}" 2> /dev/null; then
        note_failure "${1} should not contain: ${2}";
    fi;
};

assert_equal() {
    if [ "${1}" != "${2}" ]; then
        note_failure "expected: ${2}" "actual:   ${1}";
    fi;
};

assert_no_sudo_calls() {
    if grep -q '^sudo ' "${SHIM_STATE}/calls.log"; then
        note_failure "sudo was called: $(grep '^sudo ' "${SHIM_STATE}/calls.log")";
    fi;
};

# run_test <description> <function>
#
# LAB_TEST_ONLY=<text> runs only the tests whose description contains
# that text; the mutation harness uses it to run one named test.
run_test() {
    local test_description="${1}";
    local test_function="${2}";
    if [ -n "${LAB_TEST_ONLY:-}" ] && [[ "${test_description}" != *"${LAB_TEST_ONLY}"* ]]; then
        return 0;
    fi;
    test_number=$((test_number + 1));
    current_test_failed=0;
    new_host;
    "${test_function}";
    if [ "${current_test_failed}" -eq 2 ]; then
        printf 'ok %d - %s # SKIP %s\n' "${test_number}" "${test_description}" "${skip_reason}";
        skipped_count=$((skipped_count + 1));
    elif [ "${current_test_failed}" -eq 0 ]; then
        printf 'ok %d - %s\n' "${test_number}" "${test_description}";
    else
        printf 'not ok %d - %s\n' "${test_number}" "${test_description}";
        failed_count=$((failed_count + 1));
        failed_names+=("${test_description}");
    fi;
};

skip_test() {
    current_test_failed=2;
    skip_reason="${1}";
};
