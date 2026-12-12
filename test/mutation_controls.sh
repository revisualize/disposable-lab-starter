#!/usr/bin/env bash
# shellcheck disable=SC2016,SC1003
# (File-wide, so it sits right after the shebang. The mutation table holds
# lab.sh source text to find and replace, so ${...} inside single quotes is
# meant literally, and two entries end in a backslash on purpose.)
#
# ---------------------------------------------------------------------
# Path:         test/mutation_controls.sh
# Project:      disposable-lab-starter
# Description:  A check on the tests themselves. Proves the untouched
#               suite passes, then puts each defect listed below into a
#               scratch copy of lab.sh or an example script, one at a
#               time, and requires the
#               named test to fail for it. A defect no test notices is a
#               test that only looked like it was checking something.
# Revision:     11 (M222 and M223 for lab.sh Revision 11: one removes
#               the refusal of a comparison that read nothing, the other
#               stage's check that each requested package is installed;
#               211 lab.sh and 24 example controls in all)
#               10 (M204 to M221 for lab.sh Revision 10; M167 moved
#               to the pipefail its test now depends on, since the rows
#               are written in one printf; 209 lab.sh and 24 example
#               controls in all)
#               9 (M186 to M203 for lab.sh Revision 9 and E24 for the
#               example module Revision 7; M88, M92, M142, and M185 moved
#               with the code; 191 lab.sh and 24 example controls in all)
#               8 (M164 to M185 for lab.sh Revision 8 and E19 to E23 for
#               the example module Revision 6; 23 targets moved with the
#               code; timeout sends KILL 10 seconds after TERM, and a run
#               that was stopped or never reached its plan line is
#               reported before its output is read; 173 lab.sh and 23
#               example controls in all)
#               7 (M133 to M162 for lab.sh Revision 7, and E16 to E18
#               rewritten for the example module Revision 5; M05 and M06
#               now remove the check on the paths as written, so no two
#               controls make the same change; each run of the suite is
#               stopped after 600 seconds, so a defect that hangs is
#               reported instead of stopping the harness; M163 for the run
#               directory; 151 lab.sh and
#               18 example controls in all)
#               6 (M112 to M132 and E13 to E18 for lab.sh Revision 6
#               and the example module Revision 4; eleven targets moved
#               with the code; 120 lab.sh and 18 example defects in all)
#               3 (M70 to M92, M105 to M110, and E08 to E12
#               for lab.sh Revision 3 and the example module Revision 3;
#               eleven targets moved with the code; 98 lab.sh and 12
#               example defects in all)
# Updated:      December 2026
# Usage:        bash test/mutation_controls.sh
# Exit:         0 when every defect was caught (defects whose test needs
#               passwordless sudo are reported as skipped where it is not
#               available); 1 otherwise
# ---------------------------------------------------------------------

set -u;

repository_directory="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)";
scratch_directory="$(mktemp -d "${TMPDIR:-/tmp}/lab_mutation.XXXXXX")";
trap 'rm -rf -- "${scratch_directory:?}"' EXIT;

mutation_ids=();
mutation_tests=();
mutation_from=();
mutation_to=();
mutation_files=();

# mutation <id> <name of the test that must fail> <original text> <defective text> [file]
# The file defaults to lab.sh and is relative to the repository.
mutation() {
    mutation_ids+=("${1}");
    mutation_tests+=("${2}");
    mutation_from+=("${3}");
    mutation_to+=("${4}");
    mutation_files+=("${5:-lab.sh}");
};

# --- configuration and paths ---
mutation M01 "a relative LAB_HOME is refused" \
    $'printf \'%s must be an absolute path: %s\\n\' "${path_label}" "${path_value}";\n            return 1' \
    $'return 0';
mutation M02 "a LAB_HOME with .. is refused" \
    '"${path_value}/" == *"/../"* || ' \
    '';
mutation M03 "a LAB_HOME with a trailing slash is refused" \
    ' || "${path_value}" == */ ]]' \
    ' ]]';
mutation M04 "LAB_HOME cannot be the home directory itself" \
    'if [ "${path_value}" = "${HOME}" ]; then' \
    'if false; then';
mutation M05 "evidence written inside the lab is refused" \
    '|| [[ "${lab_evidence_directory}" == "${lab_home}/"* ]]' \
    '';
mutation M06 "a lab home written inside the evidence is refused" \
    '|| [[ "${lab_home}" == "${lab_evidence_directory}/"* ]]' \
    '';
mutation M07 "module new needs a lab made by init" \
    ' || [ ! -f "${lab_home}/${lab_marker_name}" ] || [ -L "${lab_home}/${lab_marker_name}" ]; then' \
    '; then';
mutation M08 "module names are checked" \
    '^[a-z][a-z0-9-]{1,38}[a-z0-9]$' \
    '^.+$';
mutation M09 "option-like and invalid package names are refused" \
    '^[a-z0-9][a-z0-9+.-]+$' \
    '^.+$';

# --- preflight ---
mutation M10 "preflight fails on a distribution without dpkg and apt" \
    '[[ " ${os_like} " == *" debian "* ]]' \
    'true';
mutation M11 "preflight fails under 1 GiB free and warns under 5 GiB" \
    '-lt 1048576 ]' \
    '-lt 1 ]';
mutation M12 "preflight warns about a default distribution name" \
    'elif [[ "${distribution_name}" =~ ^(Ubuntu|Debian)(-[0-9.]+)?$ ]]; then' \
    'elif false; then';
mutation M13 "preflight warns on WSL1" \
    '*-Microsoft) printf '"'"'wsl1\n'"'"' ;;' \
    '*-Microsoft) printf '"'"'wsl2\n'"'"' ;;';
mutation M14 "preflight warns about a lab home on a Windows drive" \
    'written_path="${lab_home}";' \
    'written_path="/home/nowhere";';

# --- init ---
mutation M15 "init refuses to replace a baseline" \
    'if [ -e "${baseline_file}" ]; then' \
    'if false; then';
mutation M16 "init refuses a lab home it did not make" \
    'if [ -e "${lab_home}" ]; then' \
    'if false; then';
mutation M17 "init refuses to run as root" \
    'if refuse_root init; then' \
    'if false; then';
mutation M18 "init records the baseline before the lab home exists" \
    'make_private_directories "${lab_evidence_directory}/snapshots" "${lab_evidence_directory}/modules" || return 2;' \
    ':;';

# --- snapshots ---
mutation M19 "a snapshot never overwrites an existing file" \
    $'if ! ln -T -- "${temporary_file}" "${destination_file}" 2> /dev/null; then' \
    $'if ! cp -f -- "${temporary_file}" "${destination_file}" 2> /dev/null; then';
mutation M20 "removed packages that kept their configuration are not installed" \
    '[[ "${status_field:1:1}" =~ ^[iUFHWt]$ ]] || continue;' \
    ':;';
mutation M21 "an unreadable package database is marked, never empty" \
    $'run_capture dpkg-query -W -f=\'${db:Status-Abbrev}\\t${Package}\\t${Version}\\t${Architecture}\\n\';' \
    $'run_capture dpkg-query -W -f=\'${db:Status-Abbrev}\\t${Package}\\t${Version}\\t${Architecture}\\n\'; captured_status=0;';
mutation M22 "an unreachable user manager is marked, never empty" \
    'run_capture systemctl --user list-unit-files --no-legend --no-pager --state=enabled;' \
    'run_capture systemctl --user list-unit-files --no-legend --no-pager --state=enabled; captured_status=0;';
mutation M23 "unit sections are marked when systemd is not running" \
    '[ -d "${lab_systemd_run_directory}" ];' \
    'true;';
mutation M24 "no crontab is empty, a failed crontab read is marked" \
    'if [[ "${captured_error}" == "no crontab for "* ]]; then' \
    'if false; then';
mutation M25 "no crontab is empty, a failed crontab read is marked" \
    'print_unavailable "crontab -l exited ${captured_status}${captured_error:+: ${captured_error}}" || return 1;' \
    ':;';
mutation M26 "a snapshot has every section and an end marker" \
    'printf '"'"'%s %s\n'"'"' "${netid_field}" "${local_address}" || return 1;' \
    'printf '"'"'%s\n'"'"' "${netid_field}" || return 1;';
mutation M27 "user unit files are listed, links included" \
    '\( -type f -o -type l \)' \
    '-type f';
mutation M28 "an unreachable user manager is marked, never empty" \
    '{ "$@"; command_status="$?"; } > "${output_file}" 2> "${error_file}";' \
    '{ "$@"; command_status="$?"; } > "${output_file}" 2>&1;';
mutation M65 "an empty enabled-unit list reads as empty, the way systemctl reports it" \
    $'if [ "${unit_kind}" = "enabled" ] && [ "${captured_status}" -eq 1 ] && [ "${captured_output_present}" -eq 0 ] && [ "${captured_error_present}" -eq 0 ]; then' \
    $'if false; then';
mutation M66 "an unreachable user manager is marked, never empty" \
    $'if [ "${unit_kind}" = "enabled" ] && [ "${captured_status}" -eq 1 ] && [ "${captured_output_present}" -eq 0 ] && [ "${captured_error_present}" -eq 0 ]; then' \
    $'if [ "${unit_kind}" = "enabled" ]; then';
mutation M29 "an unreadable package database is marked, never empty" \
    'captured_status="${command_status}";' \
    'captured_status=0;';
mutation M30 "an interrupted run leaves no temporary file and no partial snapshot" \
    $'trap remove_temporary_files EXIT;\n    trap \'remove_temporary_files; exit 2\' INT TERM HUP;' \
    ':;';

# --- compare ---
mutation M31 "an added package is a difference" \
    'section_added=$((section_added + 1));' \
    ':;';
mutation M32 "a version change is shown and not counted" \
    'section_lines+=("  ~ ${item_name}' \
    'section_removed=$((section_removed + 1)); section_lines+=("  ~ ${item_name}';
mutation M33 "a new listener on every address is marked" \
    '0.0.0.0:*|"[::]:"*|"*:"*)' \
    'none)';
mutation M34 "a section unreadable in both is listed as not compared" \
    'not_compared+=("${section_name}");' \
    ':;';
mutation M35 "a section readable in only one snapshot is a difference" \
    'if [ -n "${unavailable_a[${section_name}]+set}" ] || [ -n "${unavailable_b[${section_name}]+set}" ]; then' \
    'if false; then';
mutation M36 "a truncated snapshot is refused" \
    'if [ "${end_seen}" -eq 0 ]; then' \
    'if false; then';
mutation M37 "a snapshot missing a section is refused" \
    'if [ -z "${section_seen[${item_name}]:-}" ]; then' \
    'if false; then';
mutation M38 "a section mixing data and an unavailable marker is refused" \
    'if [ "${section_seen[${current_section}]}" = "unavailable" ]; then' \
    'if false; then';
mutation M39 "a file that is not a snapshot is refused" \
    'if [ "${snapshot_line}" != "# disposable-lab snapshot" ]; then' \
    'if false; then';
mutation M40 "a kernel change is noted and not counted" \
    'for item_name in os kernel platform; do' \
    'for item_name in os platform; do';

# --- modules ---
mutation M41 "module list shows modules and their package counts" \
    '"${#staged_list[@]}"' \
    '0';
mutation M42 "verify during the lab lists the modules still present" \
    'printf '"'"'lab_home present\n'"'"' || return 1;' \
    'printf '"'"'lab_home absent\n'"'"' || return 1;';
mutation M43 "teardown refuses a directory without the module marker" \
    $'[ -L "${module_directory}" ] || [ ! -f "${module_directory}/${module_marker_name}" ] || [ -L "${module_directory}/${module_marker_name}" ]; then\n        fail "no module named' \
    $'[ -L "${module_directory}" ]; then\n        fail "no module named';
mutation M44 "the delete guard refuses a link, an unmarked directory, and a bad name" \
    ' || [ -L "${module_directory}" ] \' \
    ' \';
mutation M45 "the delete guard refuses a link, an unmarked directory, and a bad name" \
    $'module_name_is_valid "${module_name}" || return 2;\n    module_directory="$(module_path "${module_name}")";\n    if [ -L "${lab_home}" ]' \
    $'module_directory="$(module_path "${module_name}")";\n    if [ -L "${lab_home}" ]';

# --- stage ---
mutation M46 "stage without --apply changes nothing" \
    $'if [ "${apply_mode}" -eq 0 ]; then\n        if [ "${#missing_packages[@]}" -eq 0 ]; then' \
    $'if [ "${apply_mode}" -eq 2 ]; then\n        if [ "${#missing_packages[@]}" -eq 0 ]; then';
mutation M47 "stage --apply records every package added, dependencies included" \
    'merge_into_list "${module_directory}/state/staged_packages.txt" "${added_packages[@]}";' \
    'merge_into_list "${module_directory}/state/staged_packages.txt" "${missing_packages[@]}";';
mutation M48 "a failed install still records what it added" \
    $'    [ "${log_status}" -eq 0 ] || evidence_write_failed=1;\n\n    # Whatever' \
    $'    [ "${log_status}" -eq 0 ] || evidence_write_failed=1; [ "${apt_status}" -eq 0 ] || return 1;\n\n    # Whatever';
mutation M49 "an installed package is recorded as needed, never as added" \
    'present_packages+=("${package_name}");' \
    'missing_packages+=("${package_name}");';

# --- teardown and close ---
mutation M50 "teardown without --apply changes nothing" \
    $'if [ "${apply_mode}" -eq 0 ]; then\n        say "TEARDOWN PLAN' \
    $'if [ "${apply_mode}" -eq 2 ]; then\n        say "TEARDOWN PLAN';
mutation M51 "teardown refuses a purge that reaches past its record" \
    '[ -n "${purge_set[${simulated_name}]:-}" ] || beyond_record+=("${simulated_name}");' \
    ':;';
mutation M52 "a package another module needs is kept and handed over" \
    'merge_into_list "$(module_path "${kept_for[${package_name}]}")/state/staged_packages.txt" "${package_name}";' \
    ':;';
mutation M53 "a package another module needs is kept and handed over" \
    $'if [ "${#kept_packages[@]}" -gt 0 ] || [ "${#user_kept_packages[@]}" -gt 0 ]; then\n        local keep_changed=1' \
    $'if false; then\n        local keep_changed=1';
mutation M54 "a package another module needs is kept and handed over" \
    'elif [ -n "${needed_elsewhere[${package_name}]:-}" ]; then' \
    'elif false; then';
mutation M55 "a failing module teardown script stops everything" \
    $'if [ "${script_statuses[0]}" -ne 0 ]; then\n            append_evidence "${teardown_log}" \'module teardown script failed' \
    $'if false; then\n            append_evidence "${teardown_log}" \'module teardown script failed';
mutation M56 "the module's own teardown script runs first" \
    '( cd -- "${module_directory}" && bash scripts/teardown.sh ) 2>&1 | tee -a "${teardown_log}";' \
    'true | tee -a "${teardown_log}";';
mutation M57 "teardown proceeds when packages are already gone" \
    'gone_packages+=("${package_name}");' \
    'purge_packages+=("${package_name}");';
mutation M58 "teardown keeps the module when the archive copy is incomplete" \
    $'if [ ! -s "${source_listing}" ] || ! cmp -s -- "${source_listing}" "${archive_listing}"; then' \
    $'if false; then';
mutation M59 "teardown refuses a state file that is not package names" \
    $'if ! package_name_is_valid "${list_line}"; then\n            fail "${list_file}: not a package name' \
    $'if false; then\n            fail "${list_file}: not a package name';
mutation M60 "teardown stops when apt reports success but the package is still installed" \
    ' || [ "${#still_installed[@]}" -gt 0 ]; then' \
    '; then';
mutation M61 "close refuses to delete files it did not make" \
    'if [ "${#unexpected_entries[@]}" -gt 0 ]; then' \
    'if false; then';
mutation M62 "close refuses while modules remain" \
    $'if [ "${#remaining_modules[@]}" -gt 0 ]; then\n        fail "modules remain' \
    $'if false; then\n        fail "modules remain';
mutation M63 "close without --apply changes nothing" \
    $'if [ "${apply_mode}" -eq 0 ]; then\n        say "CLOSE PLAN' \
    $'if [ "${apply_mode}" -eq 2 ]; then\n        say "CLOSE PLAN';
mutation M64 "verify without a baseline exits 2" \
    $'if [ ! -f "${baseline_file}" ]; then\n        fail "no baseline' \
    $'if false; then\n        fail "no baseline';

mutation M67 "snapshots taken in the same second get new names" \
    'candidate_file="${base_name}-${attempt}.snapshot";' \
    'candidate_file="${base_name}.snapshot";';
mutation M68 "every evidence directory a snapshot makes is private" \
    'if ! chmod 0700 -- "${directory_path}"; then' \
    'if false; then';
mutation M69 "every evidence directory a snapshot makes is private" \
    'for directory_path in "${lab_evidence_directory}" "$@"; do' \
    'for directory_path in "$@"; do';

# --- added with lab.sh Revision 3 ---
mutation M70 "init stops on a default distribution name unless told otherwise" \
    '&& [[ "${WSL_DISTRO_NAME:-}" =~ ^(Ubuntu|Debian)(-[0-9.]+)?$ ]]; then' \
    '&& false; then';
mutation M71 "preflight warns about evidence on a Windows drive" \
    'written_path="${lab_evidence_directory}";' \
    'written_path="/home/nowhere";';
mutation M72 "every writing command refuses to run as root" \
    'if refuse_root "module new"; then' \
    'if false; then';
mutation M73 "every writing command refuses to run as root" \
    'if refuse_root stage; then' \
    'if false; then';
mutation M74 "every writing command refuses to run as root" \
    'if refuse_root teardown; then' \
    'if false; then';
mutation M75 "every writing command refuses to run as root" \
    'if refuse_root close; then' \
    'if false; then';
mutation M76 "every writing command refuses to run as root" \
    'if refuse_root snapshot; then' \
    'if false; then';
mutation M77 "every writing command refuses to run as root" \
    'if refuse_root verify; then' \
    'if false; then';
mutation M78 "evidence is private even when its directories already exist" \
    'if [ ! -d "${directory_path}" ] && ! mkdir -p -- "${directory_path}"; then' \
    $'[ -d "${directory_path}" ] && continue;\n        if ! mkdir -p -- "${directory_path}"; then';
mutation M79 "a snapshot is published whole or not at all" \
    $'fail "could not publish ${destination_file}";\n        return 2;' \
    'return 0;';
mutation M80 "a half-installed package counts as present" \
    '=~ ^[iUFHWt]$ ]]' \
    '=~ ^i$ ]]';
mutation M81 "teardown keeps the module when an archived file changed" \
    $'        find . -type f -print0 | xargs -0 -r sha256sum || exit 1;\n' \
    '';
mutation M82 "an install that would remove a package is refused" \
    $'install:Remv|install:Purg)\n                simulated_removals+=("${apt_package%%:*}")' \
    $'install:Remv|install:Purg)\n                :';
mutation M83 "teardown reports packages apt removed outside the plan" \
    'if [ "${#removed_outside[@]}" -gt 0 ]; then' \
    'if false; then';
mutation M84 "a package record that cannot be written is reported" \
    'if [ "${merge_status}" -ne 0 ]; then' \
    'if false; then';
mutation M85 "a package record that cannot be written is reported" \
    $'if [ "${#added_packages[@]}" -gt 0 ] && ! merge_into_list "${module_directory}/state/staged_packages.txt" "${added_packages[@]}"; then' \
    $'if false; then';
mutation M86 "a failed hand-over keeps the module" \
    'if ! merge_into_list "$(module_path "${kept_for[${package_name}]}")/state/staged_packages.txt" "${package_name}"; then' \
    'if ! true; then';
mutation M87 "teardown refuses a package record that is a link" \
    'if [ -L "${list_file}" ]; then' \
    'if false; then';
mutation M88 "close keeps its marker when it cannot finish" \
    $'printf \'%s\\n\' "${marker_line}" > "${lab_home}/${lab_marker_name}" || marker_back=0;' \
    ':;';
mutation M89 "a purge refusal after the module script says the script ran" \
    $'if [ "${teardown_script_ran:-0}" -eq 1 ]; then\n            fail "other installed packages depend on them.' \
    $'if false; then\n            fail "other installed packages depend on them.';
mutation M90 "module list reports a record it cannot read" \
    $'if staged_names="$(read_package_list "${module_directory}/state/staged_packages.txt" 2> /dev/null)"; then' \
    $'if staged_names="$(read_package_list "${module_directory}/state/staged_packages.txt" 2> /dev/null)" || true; then';
mutation M91 "verify says what a match covers" \
    'say "  This covers only what those sections record; version changes are shown above and left out of the count.";' \
    ':;';
mutation M92 "the lab script states its own revision" \
    $'lab_script_revision="11";' \
    $'lab_script_revision="9";';

mutation M105 "teardown checks the purge before the module script changes anything" \
    $'    plan_package_purge "${module_name}";\n    plan_status="$?";\n    if [ "${plan_status}" -ne 0 ]; then\n        append_evidence "${teardown_log}" \'package purge refused before' \
    $'    plan_status=0;\n    if [ "${plan_status}" -ne 0 ]; then\n        append_evidence "${teardown_log}" \'package purge refused before';
mutation M106 "a failed-unit summary line is never recorded as a unit" \
    '[[ "${unit_name}" == ?*.?* ]] || continue;' \
    '[ -n "${unit_name}" ] || continue;';
mutation M107 "teardown --keep leaves named packages and what needs them installed" \
    'elif [ -n "${keep_requested[${package_name}]:-}" ]; then' \
    'elif false; then';
mutation M108 "teardown --keep leaves named packages and what needs them installed" \
    '[ "${simulated_name}" != "${candidate_name}" ] && [ -n "${kept_on_request[${simulated_name}]:-}" ]' \
    'false';
mutation M109 "teardown --keep refuses a package outside the record" \
    ' || [ -z "${recorded_seen[${package_name}]:-}" ]; then' \
    '; then';
mutation M110 "init refuses a real root user" \
    'if [ "${EUID}" -eq 0 ] || [ "${LAB_TEST_AS_ROOT:-0}" = "1" ]; then' \
    'if [ "${LAB_TEST_AS_ROOT:-0}" = "1" ]; then';
mutation M111 "preflight warns about a lab linked onto a Windows drive" \
    'resolved_path="$(realpath -m -- "${written_path}" 2> /dev/null)"' \
    'resolved_path="${written_path}"';

# --- Revision 6: checked reads, writes, and listings (round 2) ---
mutation M112 "the archive check needs every hash" \
    $'    ) > "${unsorted_file}"; then' \
    $'    ) > "${unsorted_file}" && false; then';
mutation M113 "teardown stops at its own record it cannot read" \
    $'    if [ ! -f "${list_file}" ] || [ ! -r "${list_file}" ]; then' \
    $'    [ -r "${list_file}" ] || return 0;\n    if [ ! -f "${list_file}" ] || [ ! -r "${list_file}" ]; then';
mutation M114 "teardown stops at another module's missing record" \
    $'    if [ ! -f "${list_file}" ] || [ ! -r "${list_file}" ]; then' \
    $'    [ -e "${list_file}" ] || return 0;\n    if [ ! -f "${list_file}" ] || [ ! -r "${list_file}" ]; then';
mutation M115 "a merge leaves a record it cannot read as it was" \
    'existing_names="$(read_package_list "${list_file}")" || return 2;' \
    'existing_names="$(cat -- "${list_file}" 2> /dev/null)";';
mutation M116 "teardown stops at another module's missing record" \
    'if ! other_names="$(read_package_list "$(module_path "${other_module}")/state/${other_record}")"; then' \
    'if ! other_names="$(cat -- "$(module_path "${other_module}")/state/${other_record}" 2> /dev/null)" && false; then';
mutation M117 "an evidence directory linked into the lab is refused" \
    '|| [[ "${resolved_evidence}" == "${resolved_home}/"* ]]' \
    '';
mutation M118 "preflight fails when links cannot be resolved" \
    $'unresolved_paths="${unresolved_paths} ${setting_name}";\n            continue;' \
    'resolved_path="${written_path}";';
mutation M119 "commands refuse a modules directory they cannot list" \
    $'if [ ! -r "${lab_home}/modules" ] || [ ! -x "${lab_home}/modules" ]; then\n        fail "cannot list ${lab_home}/modules; restore its permissions (chmod 0750) first";\n        return 2;\n    fi;\n    return 0;' \
    $'if false; then\n        fail "cannot list ${lab_home}/modules; restore its permissions (chmod 0750) first";\n        return 2;\n    fi;\n    return 0;';
mutation M120 "an unreadable modules directory is unavailable" \
    'if [ -d "${lab_home}/modules" ] && { [ ! -r' \
    'if false && { [ ! -r';
mutation M121 "a reordered crontab is a difference" \
    $'printf \'!order sha256 %s\\n\' "${order_hash%% *}" || return 1;' \
    ':;';
mutation M122 "a stage log never follows a link" \
    $'if ln -T -- "${temporary_file}" "${candidate_file}" 2> /dev/null; then' \
    $'if cat -- "${temporary_file}" > "${candidate_file}" 2> /dev/null; then';
mutation M123 "stage logs in the same second are all kept" \
    'candidate_file="${base_name}-${attempt}.log";' \
    'candidate_file="${base_name}.log";';
mutation M124 "init checks the lab home parent before the baseline" \
    'if [ ! -d "${lab_parent}" ] || [ ! -w "${lab_parent}" ] || [ ! -x "${lab_parent}" ]; then' \
    'if false; then';
mutation M125 "init checks the lab home parent before the baseline" \
    $'if [ -L "${lab_home}" ]; then\n        fail "${lab_home} is a symbolic link; the lab home' \
    $'if false; then\n        fail "${lab_home} is a symbolic link; the lab home';
mutation M126 "init refuses an evidence directory it cannot read" \
    'if ! evidence_listing="$(cd -- "${lab_evidence_directory}" && find . -mindepth 1 -maxdepth 1 -print)"; then' \
    'evidence_listing="$(cd -- "${lab_evidence_directory}" 2> /dev/null && find . -mindepth 1 -maxdepth 1 -print 2> /dev/null)"; if false; then';
mutation M127 "init refuses an evidence subdirectory it cannot read" \
    'first_entry="$(find "${1}" -mindepth 1 -maxdepth 1 -print -quit)" || return 2;' \
    'first_entry="$(find "${1}" -mindepth 1 -maxdepth 1 -print -quit 2> /dev/null)";';
mutation M128 "module new reports files it could not write" \
    'if ! write_module_files "${module_name}" "${module_directory}" "${created_time}"; then' \
    'if ! write_module_files "${module_name}" "${module_directory}" "${created_time}" && false; then';
mutation M129 "a silent systemctl failure is unavailable" \
    '[ "${unit_kind}" = "enabled" ] && [ "${captured_status}" -eq 1 ] && [ "${captured_output_present}"' \
    '[ "${unit_kind}" = "enabled" ] && [ "${captured_output_present}"';
mutation M130 "a purge that would install a package is refused" \
    'if [ "${#would_install[@]}" -gt 0 ]; then' \
    'if false; then';
mutation M131 "teardown reports packages apt installed outside the plan" \
    'if [ "${#installed_outside[@]}" -gt 0 ]; then' \
    'if false; then';
mutation M132 "stage reports a package the install removed" \
    $'if [ "${#removed_packages[@]}" -gt 0 ]; then\n        fail "installed before this stage and gone after it' \
    $'if false; then\n        fail "installed before this stage and gone after it';
# --- lab.sh Revision 7: each guarded step checked as a whole ---
mutation M163 "an interrupted run leaves no temporary file and no partial snapshot" \
    '        rm -rf -- "${lab_run_directory}";' \
    '        :;';
mutation M133 "a stage log never follows a link" \
    $'ln -T -- "${temporary_file}" "${candidate_file}"' \
    $'ln -- "${temporary_file}" "${candidate_file}"';
mutation M135 "a linked module state directory is refused" \
    'for module_subdirectory in evidence state; do' \
    'for module_subdirectory in evidence; do';
mutation M134 "a linked module evidence directory is refused" \
    $'for module_subdirectory in evidence state; do' \
    $'for module_subdirectory in state; do';
mutation M136 "stage needs its staged record before apt" \
    $'    for record_name in requested_packages.txt staged_packages.txt; do\n        if ! read_package_list' \
    $'    for record_name in requested_packages.txt; do\n        if ! read_package_list';
mutation M137 "teardown stops at a module it cannot search" \
    $'        if [ ! -x "${module_directory}" ]; then' \
    $'        if false; then';
mutation M138 "a module marker is never half published" \
    $'> "${marker_temporary}" \\' \
    $'> "${module_directory}/${module_marker_name}" \\';
mutation M139 "the archive check refuses a name with a line break" \
    $'    if [ -n "${line_break_name}" ]; then' \
    $'    if false; then';
mutation M140 "a package record with a NUL byte is refused" \
    $'    if ! cmp -s -- "${copy_file}" "${list_file}"; then' \
    $'    if false; then';
mutation M141 "a package record others can write is refused" \
    $'    if [ -n "${others_can_write}" ]; then' \
    $'    if false; then';
mutation M142 "a blank first error line is not silence" \
    $'    [ -s "${error_file}" ] || captured_error_present=0;\n    for error_line in' \
    $'    captured_error_present=0;\n    for error_line in';
mutation M143 "a failed crontab sort is unavailable" \
    $'        printf \'%s\' "${order_text}" | LC_ALL=C sort || return 1;' \
    $'        printf \'%s\' "${order_text}" | LC_ALL=C sort;';
mutation M144 "a failed crontab sort is unavailable" \
    $'    if [ "${section_status}" -ne 0 ]; then' \
    $'    if false; then';
mutation M145 "a snapshot with two format lines is refused" \
    $'                if [ -n "${parsed_headers[${item_name%%: *}]+set}" ]; then' \
    $'                if false; then';
mutation M146 "a lab home beyond an unsearchable directory is refused" \
    $'    if [ -n "${missing_part}" ] && { [ ! -d "${existing_part}" ] || [ ! -x "${existing_part}" ]; }; then' \
    $'    if false; then';
mutation M147 "a lab out of sight is not absent" \
    $'        if [ -d "${lab_parent}" ] && [ -x "${lab_parent}" ]; then' \
    $'        if true; then';
mutation M148 "teardown reports every change outside the plan" \
    $'            purge_result=1;\n        fi;\n        if [ "${#removed_outside[@]}" -gt 0 ]; then' \
    $'            fail "the module was left in place";\n            return 1;\n        fi;\n        if [ "${#removed_outside[@]}" -gt 0 ]; then';
mutation M149 "stage reports a removal and an unwritten record" \
    $'        stage_result=1;\n        staged_recorded=0;' \
    $'        return 1;';
mutation M150 "a late purge refusal says the script ran" \
    $'    if [ "${teardown_script_ran:-0}" -eq 1 ]; then\n        printf \'no package was purged' \
    $'    if false; then\n        printf \'no package was purged';
mutation M151 "a record that fails to open is not empty" \
    $'    if ! LC_ALL=C tr -d \'\\000\' < "${list_file}" > "${copy_file}"; then\n        rm -f -- "${copy_file}";\n        fail "cannot read ${list_file}";\n        return 2;\n    fi;\n    if ! cmp -s -- "${copy_file}" "${list_file}"; then\n        rm -f -- "${copy_file}";\n        fail "${list_file} holds a NUL byte or changed while it was read; a package record holds one name per line and nothing else";\n        return 2;\n    fi;\n' \
    $'    LC_ALL=C tr -d \'\\000\' < "${list_file}" > "${copy_file}";\n';
mutation M152 "a failed merge step keeps the old record" \
    $'    if [ "${#merge_names[@]}" -gt 0 ] && ! printf \'%s\\n\' "${merge_names[@]}" > "${unsorted_file}"; then\n        rm -f -- "${unsorted_file}" "${temporary_file}";\n        return 1;\n    fi;\n    if ! LC_ALL=C sort -u -- "${unsorted_file}" > "${temporary_file}"; then\n        rm -f -- "${unsorted_file}" "${temporary_file}";\n        return 1;\n    fi;\n    rm -f -- "${unsorted_file}";\n    if ! merged_names="$(read_package_list "${temporary_file}" 2> /dev/null)"; then\n        rm -f -- "${temporary_file}";\n        return 1;\n    fi;\n    [ -z "${merged_names}" ] || while IFS= read -r package_name; do\n        merged_seen["${package_name}"]=1;\n    done <<< "${merged_names}";\n    for package_name in ${merge_names[@]+"${merge_names[@]}"}; do\n        if [ -z "${merged_seen[${package_name}]:-}" ]; then\n            rm -f -- "${temporary_file}";\n            return 1;\n        fi;\n    done;\n' \
    $'    printf \'%s\\n\' "${merge_names[@]}" > "${unsorted_file}";\n    LC_ALL=C sort -u -- "${unsorted_file}" > "${temporary_file}";\n    rm -f -- "${unsorted_file}";\n';
mutation M153 "a failed stage header stops before apt" \
    $'"${missing_packages[*]:-none}" >> "${stage_log}"; then' \
    $'"${missing_packages[*]:-none}" >> "${stage_log}" && false; then';
mutation M154 "a failed sort never empties what stage added" \
    'added_display="$(sorted_display ${added_packages[@]+"${added_packages[@]}"})";' \
    'mapfile -t added_packages < <(printf '"'"'%s\n'"'"' "${added_packages[@]}" | LC_ALL=C sort); added_display="${added_packages[*]}";';
mutation M155 "an unreadable listing after a purge keeps the module" \
    $'    if ! ( set -o pipefail; collect_packages ) > "${listing_file}"; then' \
    $'    if ! { ( set -o pipefail; collect_packages ) > "${listing_file}"; true; }; then';
mutation M156 "lost apt output is reported after recording" \
    $'\n    [ "${log_status}" -eq 0 ] || evidence_write_failed=1;' \
    $'\n    true;';
mutation M157 "lost purge output keeps the module" \
    $'    if [ "${evidence_write_failed}" -eq 1 ]; then\n        fail "${teardown_log} could not all be written.' \
    $'    if false; then\n        fail "${teardown_log} could not all be written.';
mutation M158 "lost script output stops before the purge" \
    $'        if [ "${script_statuses[1]}" -ne 0 ]; then' \
    $'        if false; then';
mutation M159 "a failed init removes the baseline it wrote" \
    'if ! rm -f -- "${baseline_file}" || [ -e' \
    'if ! true || [ -e';
mutation M160 "stage names an earlier addition apart" \
    $'                already_recorded+=("${package_name}");' \
    $'                never_added+=("${package_name}");';
mutation M161 "close checks the baseline before removing anything" \
    $'    if ! parse_snapshot "$(baseline_path)"; then' \
    $'    if false; then';
mutation M162 "a lab home linked into the evidence is refused" \
    $'|| [[ "${resolved_home}" == "${resolved_evidence}/"* ]]; then' \
    $'; then';

# --- the example module ---
# --- round 4 review (lab.sh Revision 8) ---
mutation M164 "a cut-short module listing purges nothing" \
    $'if ! ( set -o pipefail; printf \'%s\\n\' "${module_names[@]}" | LC_ALL=C sort ); then' \
    $'if ! ( printf \'%s\\n\' "${module_names[@]}" | LC_ALL=C sort ); then';
mutation M165 "a cut-short listing read purges nothing" \
    'if [ "${listing_complete}" -ne 1 ]; then' \
    'if false; then';
mutation M166 "a cut-short record read purges nothing" \
    'if ! list_text="$(cat -- "${copy_file}")"; then' \
    'list_text="$(cat -- "${copy_file}")"; if false; then';
mutation M167 "a lost package row after a purge keeps the module" \
    'if ! ( set -o pipefail; collect_packages ) > "${listing_file}"; then' \
    'if ! ( collect_packages ) > "${listing_file}"; then';
mutation M168 "the display sort never shortens the record" \
    'if [ "${#sorted_list[@]}" -eq "$#" ]; then' \
    'if true; then';
mutation M169 "a lost snapshot section is never published" \
    $'printf \'%s\\n\' "${section_text}" || return 1;' \
    $'printf \'%s\\n\' "${section_text}";';
mutation M170 "a lost snapshot section is never published" \
    'collect_section packages collect_packages || return 1;' \
    'collect_section packages collect_packages;';
mutation M171 "a linked sibling state directory is never written" \
    'if ! module_is_ready "${other_module}"; then' \
    'if false; then';
mutation M172 "module records are private under a wide mask" \
    'chmod 0640 -- "${module_directory}/state/${record_name}" || return 1;' \
    ':;';
mutation M173 "a lone line break from systemctl is not an empty list" \
    '[ "${captured_output_present}" -eq 0 ] && [ "${captured_error_present}" -eq 0 ]; then' \
    '[ -z "${captured_output}" ] && [ "${captured_error_present}" -eq 0 ]; then';
mutation M174 "a capture that cannot be written is not an empty list" \
    'if [ -z "${command_status}" ]; then' \
    'if false; then command_status=1; fi; if false; then';
mutation M175 "a failed init says when the baseline stays" \
    'if ! rm -f -- "${baseline_file}" || [ -e "${baseline_file}" ] || [ -L "${baseline_file}" ]; then' \
    'rm -f -- "${baseline_file}"; if false; then';
mutation M176 "an unknown install outcome names every planned package" \
    'dependencies included: $(sorted_display ${planned_install[@]+"${planned_install[@]}"})' \
    'dependencies included: ${missing_packages[*]}';
mutation M177 "an unknown install outcome names every planned package" \
    $'reset the lab\'s distribution instead";\n        note_incomplete_log "${stage_log}";' \
    $'reset the lab\'s distribution instead";';
mutation M178 "preflight needs every command lab.sh uses" \
    ' tee cmp tr mktemp ' \
    ' tee mktemp ';
mutation M179 "a log name needs a clock reading" \
    $'if ! name_stamp="$(utc_stamp)" || [ -z "${name_stamp}" ]; then\n        return 1;' \
    $'if false; then\n        return 1;';
mutation M180 "a refusal without a script says none ran" \
    $'elif ! append_evidence "${teardown_log}" \'no module teardown script\\n\'; then' \
    $'elif teardown_script_ran=1; ! append_evidence "${teardown_log}" \'no module teardown script\\n\'; then';
mutation M181 "stage reads its requested record before its log" \
    $'    for record_name in requested_packages.txt staged_packages.txt; do\n        if ! read_package_list "${module_directory}/state/${record_name}" > /dev/null; then\n            fail "nothing was installed";' \
    $'    for record_name in staged_packages.txt; do\n        if ! read_package_list "${module_directory}/state/${record_name}" > /dev/null; then\n            fail "nothing was installed";';
mutation M182 "a failed purge and a lost log are both reported" \
    $'            fail "the module was left in place";\n            note_incomplete_log "${teardown_log}";' \
    $'            fail "the module was left in place";';
mutation M183 "an unwritten record and a lost log never say trust it" \
    $'        if [ "${staged_recorded}" -eq 1 ]; then\n            fail "${stage_log} is incomplete:' \
    $'        if true; then\n            fail "${stage_log} is incomplete:';
mutation M184 "--keep reports an untrusted record" \
    $'if ! recorded_names="$(read_package_list "${module_directory}/state/staged_packages.txt")"; then\n            fail "no script ran' \
    $'recorded_names="$(read_package_list "${module_directory}/state/staged_packages.txt" 2> /dev/null)"; if false; then\n            fail "no script ran';
mutation M185 "close says what it could not put back" \
    'mkdir -m 0750 -- "${lab_home}/modules" 2> /dev/null || modules_back=0;' \
    'mkdir -m 0750 -- "${lab_home}/modules" 2> /dev/null;';

# --- round 5 review (lab.sh Revision 9) ---
mutation M186 "a short listing read after a purge keeps the module" \
    'elif ! listing_text="$(cat -- "${listing_file}")" || ! text_to_lines "${listing_text}"; then' \
    'elif ! listing_text="$(cat -- "${listing_file}")" || ! { text_to_lines "${listing_text}"; true; }; then';
mutation M187 "a short package listing is unavailable" \
    $'    text_to_lines "${captured_output}" || return 1;\n    for package_line in' \
    $'    text_to_lines "${captured_output}";\n    for package_line in';
mutation M188 "a short simulation read installs nothing" \
    $'    if ! text_to_lines "${captured_output}"; then\n        captured_error="could not read the whole apt-get simulation";' \
    $'    text_to_lines "${captured_output}";\n    if false; then\n        captured_error="could not read the whole apt-get simulation";';
mutation M189 "a name apt resolves elsewhere is refused" \
    $'        check_install_plan_names "${missing_packages[@]}" || return 1;\n        # Kept for the one case' \
    $'        # Kept for the one case';
mutation M190 "a name apt resolves elsewhere is refused" \
    $'        check_install_plan_names "${missing_packages[@]}" || return 1;\n        say "Requested and not installed:' \
    $'        say "Requested and not installed:';
mutation M191 "a foreign architecture is refused" \
    $'    if refuse_root stage; then\n        return 1;\n    fi;\n    check_native_architecture_only || return 2;' \
    $'    if refuse_root stage; then\n        return 1;\n    fi;';
mutation M192 "a foreign architecture is refused" \
    $'    if refuse_root teardown; then\n        return 1;\n    fi;\n    check_native_architecture_only || return 2;' \
    $'    if refuse_root teardown; then\n        return 1;\n    fi;';
mutation M193 "a foreign architecture is refused" \
    $'    elif [ -n "${foreign_architectures//[[:space:]]/}" ]; then\n        report FAIL "architectures"' \
    $'    elif false; then\n        report FAIL "architectures"';
mutation M194 "a linked user unit directory is listed" \
    'run_capture find -H "${user_unit_directory}" -mindepth 1 \( -type f -o -type l \)' \
    'run_capture find "${user_unit_directory}" -mindepth 1 \( -type f -o -type l \)';
mutation M195 "a unit file name with a line break is unavailable" \
    $'    if [ "${captured_output_present}" -eq 1 ]; then\n        print_unavailable "a name under' \
    $'    if false; then\n        print_unavailable "a name under';
mutation M196 "close needs its marker read" \
    'if ! marker_line="$(cat -- "${lab_home}/${lab_marker_name}")"; then' \
    'marker_line="$(cat -- "${lab_home}/${lab_marker_name}" 2> /dev/null)"; if false; then';
mutation M197 "close says its marker is back" \
    $'        if [ "${modules_back}" -eq 0 ]; then\n            fail "could not remove ${lab_home}, and could not put back its modules directory; its marker is back' \
    $'        if false; then\n            fail "could not remove ${lab_home}, and could not put back its modules directory; its marker is back';
mutation M198 "a missing error capture is not silence" \
    'if ! error_text="$(cat -- "${error_file}")" || ! text_to_lines "${error_text}"; then' \
    'error_text="$(cat -- "${error_file}" 2> /dev/null)"; text_to_lines "${error_text}"; if false; then';
mutation M199 "a snapshot needs a clock reading" \
    $'    if ! snapshot_time="$(utc_now)" || [ -z "${snapshot_time}" ]; then\n        fail "cannot read the clock for the snapshot' \
    $'    if false; then\n        fail "cannot read the clock for the snapshot';
mutation M200 "the stage log marks an unread clock" \
    $'        finished_time="clock unreadable";\n        evidence_write_failed=1;' \
    $'        finished_time="";';
mutation M201 "a failed end-marker read is never published" \
    '|| ! final_line="$(tail -n 1 -- "${temporary_file}")" \' \
    '|| ! { final_line="$(tail -n 1 -- "${temporary_file}")"; true; } \';
mutation M202 "a failed script and lost output are both reported" \
    '[ "${script_statuses[1]}" -eq 0 ] || evidence_write_failed=1;' \
    ':;';
mutation M203 "a dry run reads both records" \
    $'        if ! read_package_list "${module_directory}/state/${record_name}" > /dev/null; then\n            fail "nothing was installed";' \
    $'        if [ "${apply_mode}" -eq 1 ] && ! read_package_list "${module_directory}/state/${record_name}" > /dev/null; then\n            fail "nothing was installed";';

# --- round 6 review (lab.sh Revision 10) ---
mutation M204 "a line cut short is refused" \
    '    [ "${joined_text%"${newline}"}" = "${1}" ] || return 1;' \
    '    true;';
mutation M205 "the purge plan reads every list whole" \
    '    if ! text_to_lines "${recorded_names}"; then' \
    '    text_to_lines "${recorded_names}"; if false; then';
mutation M206 "the purge plan reads every list whole" \
    $'    if ! text_to_lines "${module_names}"; then\n        fail "cannot read back the list of modules' \
    $'    text_to_lines "${module_names}"; if false; then\n        fail "cannot read back the list of modules';
mutation M207 "the purge plan reads every list whole" \
    '            if ! text_to_lines "${other_names}"; then' \
    '            text_to_lines "${other_names}"; if false; then';
mutation M208 "a record merge keeps every old name" \
    '    text_to_lines "${existing_names}" || return 2;' \
    '    text_to_lines "${existing_names}";';
mutation M209 "init reads its evidence listing whole" \
    '        if ! text_to_lines "${evidence_listing}"; then' \
    '        text_to_lines "${evidence_listing}"; if false; then';
mutation M210 "a user unit directory out of sight is unavailable" \
    $'        if [ -d "${existing_part}" ] && [ -x "${existing_part}" ]; then\n            return 0;' \
    $'        if true; then\n            return 0;';
mutation M211 "a user unit directory out of sight is unavailable" \
    $'    if [ ! -d "${user_unit_directory}" ]; then\n        print_unavailable "${user_unit_directory} exists but is not a directory' \
    $'    if false; then\n        print_unavailable "${user_unit_directory} exists but is not a directory';
mutation M212 "a unit file name read as structure is unavailable" \
    '        if line_is_snapshot_structure "${unit_file_name}"; then' \
    '        if false; then';
mutation M213 "an unreadable snapshot is never published" \
    '    if ! ( parse_snapshot "${temporary_file}" || { fail "${parse_error}"; exit 2; } ); then' \
    '    if false; then';
mutation M214 "a package of another architecture is unavailable" \
    '        if [ "${package_architecture}" != "${native_architecture}" ] && [ "${package_architecture}" != "all" ]; then' \
    '        if false; then';
mutation M215 "a dpkg that cannot be asked is refused" \
    '    if ! foreign_architectures="$(dpkg --print-foreign-architectures)"; then' \
    '    foreign_architectures="$(dpkg --print-foreign-architectures)"; if false; then';
mutation M216 "the markers need a clock reading" \
    $'    if ! created_time="$(utc_now)" || [ -z "${created_time}" ]; then\n        fail "cannot read the clock for the lab marker' \
    $'    created_time="$(utc_now)"; if false; then\n        fail "cannot read the clock for the lab marker';
mutation M217 "the markers need a clock reading" \
    $'            if ! created_time="$(utc_now)" || [ -z "${created_time}" ]; then\n                fail "cannot read the clock for the module marker' \
    $'            created_time="$(utc_now)"; if false; then\n                fail "cannot read the clock for the module marker';
mutation M218 "a teardown without a clock marks its log incomplete" \
    $'        evidence_write_failed=1;\n        append_evidence "${teardown_log}" \'teardown not started' \
    $'        append_evidence "${teardown_log}" \'teardown not started';
mutation M219 "the log never says archived before it is" \
    'archive started %s' \
    'teardown archived %s';
mutation M220 "close keeps a marker it could not remove" \
    '    if ! rm -f -- "${lab_home:?}/${lab_marker_name}"; then' \
    '    rm -f -- "${lab_home:?}/${lab_marker_name}"; if false; then';
mutation M221 "stage reads its staged record whole" \
    '        if ! text_to_lines "${staged_names}"; then' \
    '        text_to_lines "${staged_names}"; if false; then';
mutation M222 "a comparison with no section readable in both is refused" \
    '    if [ "${compared_sections}" -eq 0 ]; then' \
    '    if false; then';
mutation M223 "stage reports a requested package left uninstalled" \
    '        [ -n "${installed_packages[${package_name}]+set}" ] || still_missing+=("${package_name}");' \
    '        :;';

example_teardown="examples/loopback-web/scripts/teardown.sh";
example_check="examples/loopback-web/scripts/check.sh";
example_setup="examples/loopback-web/scripts/setup.sh";
mutation E01 "the example teardown stops when it cannot check the port" \
    'if ! command -v ss > /dev/null 2>&1; then' \
    'if false; then' "${example_teardown}";
mutation E02 "the example teardown stops while port 8765 still listens" \
    'if [ -n "${listener_lines}" ]; then' \
    'if false; then' "${example_teardown}";
mutation E03 "the example teardown stops when it cannot reach the user manager" \
    $'printf \'STOP: the user manager is not reachable (%s), so lab-web.service cannot be checked\\n\' "${user_manager_state:-no answer}" >&2;\n        exit 1' \
    'true' "${example_teardown}";
mutation E04 "the example sets up, tears down, and tears down again cleanly" \
    'if ! systemctl --user stop "${unit_name}"; then' \
    'if false; then' "${example_teardown}";
mutation E05 "the example check passes on loopback and fails on any other address" \
    'other_address_count=$((other_address_count + 1));' \
    ':;' "${example_check}";
mutation E06 "the example setup stops when the user manager is unreachable" \
    '    running|degraded) ;;' \
    '    *) ;;' "${example_setup}";
mutation E07 "the example sets up, tears down, and tears down again cleanly" \
    '--bind 127.0.0.1 --directory' \
    '--directory' "${example_setup}";

mutation E08 "the example setup stops when the unit does not start" \
    'if ! systemctl --user start lab-web.service; then' \
    'systemctl --user start lab-web.service; if false; then' "${example_setup}";
mutation E09 "the example check needs curl to succeed" \
    $'if page_text="$(curl --fail --silent --show-error --max-time 5 http://127.0.0.1:8765/ 2>&1)" \\' \
    $'page_text="$(curl --fail --silent --show-error --max-time 5 http://127.0.0.1:8765/ 2>&1)"; if true \\' "${example_check}";
mutation E10 "the example leaves a unit file it did not write" \
    $'if [ -e "${unit_file}" ]; then\n    if [ ! -f "${unit_file}" ] || ! first_line=' \
    $'if false; then\n    if [ ! -f "${unit_file}" ] || ! first_line=' "${example_teardown}";
mutation E11 "the example leaves a unit file it did not write" \
    $'    if [ -f "${unit_file}" ] && first_line="$(head -n 1 -- "${unit_file}")" && [ "${first_line}" = "${unit_marker}" ]; then' \
    $'    if true; then' "${example_setup}";
mutation E12 "the example teardown stops when it cannot remove the unit file" \
    'if ! rm -f -- "${unit_file}" || [ -e "${unit_file}" ]; then' \
    'if false; then' "${example_teardown}";
mutation E13 "the example setup never writes through a link" \
    $'if [ -L "${unit_file}" ]; then\n    printf \'STOP: %s is a symbolic link; it was not followed' \
    $'if false; then\n    printf \'STOP: %s is a symbolic link; it was not followed' "${example_setup}";
mutation E14 "the example teardown stops at a linked unit file" \
    $'if [ -L "${unit_file}" ]; then\n    printf \'STOP: %s is a symbolic link; its target' \
    $'if false; then\n    printf \'STOP: %s is a symbolic link; its target' "${example_teardown}";
mutation E15 "the example setup checks the unit stays up" \
    'if ! systemctl --user is-active --quiet lab-web.service; then' \
    'if false; then' "${example_setup}";
mutation E16 "the example teardown removes no directory" \
    $'if ! listener_lines="$(ss' \
    $'rmdir -- "${unit_file%/*}" 2> /dev/null;\nif ! listener_lines="$(ss' "${example_teardown}";
mutation E17 "the example setup refuses a directory at the unit name" \
    $'if ! ln -T -- "${temporary_unit}" "${unit_file}"; then' \
    $'if ! ln -- "${temporary_unit}" "${unit_file}"; then' "${example_setup}";
mutation E18 "the example leaves a unit file it did not write" \
    $'    if [ "${first_line}" != "${unit_marker}" ]; then\n        printf \'STOP: %s does not start with the marker line' \
    $'    if ! grep -qxF -- "${unit_marker}" "${unit_file}"; then\n        printf \'STOP: %s does not start with the marker line' "${example_teardown}";

mutation E19 "the example teardown takes a marker without a line break" \
    'if [ ! -f "${unit_file}" ] || ! first_line="$(head -n 1 -- "${unit_file}")"; then' \
    'if [ ! -f "${unit_file}" ] || ! IFS= read -r first_line < "${unit_file}"; then' "${example_teardown}";
mutation E20 "the example teardown leaves a unit defined elsewhere" \
    'elif [ -n "${fragment_path}" ]; then' \
    'elif false; then' "${example_teardown}";
mutation E21 "the example teardown reloads on every run" \
    $'# Every run reloads, so a run after a reload that failed finishes it.\nif ! systemctl --user daemon-reload; then' \
    $'# Every run reloads, so a run after a reload that failed finishes it.\nif [ -e "${unit_file}" ] && ! systemctl --user daemon-reload; then' "${example_teardown}";
mutation E22 "the example teardown checks the failed state reset" \
    'if ! systemctl --user reset-failed "${unit_name}"; then' \
    'systemctl --user reset-failed "${unit_name}" > /dev/null 2>&1 || true; if false; then' "${example_teardown}";
mutation E23 "the example teardown follows a linked configuration directory" \
    'if [ "${fragment_path}" = "${unit_file}" ] || [ "${fragment_path}" = "${resolved_unit_file}" ]; then' \
    'if [ "${fragment_path}" = "${unit_file}" ]; then' "${example_teardown}";
mutation E24 "the example teardown leaves a loaded unit defined elsewhere" \
    'if ! fragment_path="$(systemctl --user show --property=FragmentPath --value "${unit_name}")"; then' \
    'if [ "${file_is_ours}" -eq 1 ]; then fragment_path=""; elif ! fragment_path="$(systemctl --user show --property=FragmentPath --value "${unit_name}")"; then' "${example_teardown}";

# ---------------------------------------------------------------------

count_occurrences() {
    local whole_text="${1}";
    local pattern_text="${2}";
    local without_pattern="${whole_text//"${pattern_text}"/}";
    printf '%s\n' $(( (${#whole_text} - ${#without_pattern}) / ${#pattern_text} ));
};

prepare_copy() {
    rm -rf -- "${scratch_directory}/copy";
    mkdir -p "${scratch_directory}/copy";
    cp -R -- "${repository_directory}/lab.sh" "${repository_directory}/test" "${repository_directory}/examples" "${scratch_directory}/copy/";
};

printf 'Proving the untouched suite passes first.\n';
prepare_copy;
if ! bash "${scratch_directory}/copy/test/run_all_tests.sh" > "${scratch_directory}/baseline_run.txt" 2>&1; then
    cat -- "${scratch_directory}/baseline_run.txt";
    printf 'mutation controls: not run, because the untouched suite fails\n';
    exit 1;
fi;
printf '%s\n' "$(tail -n 1 "${scratch_directory}/baseline_run.txt")";

caught_count=0;
missed_count=0;
skipped_count=0;
broken_count=0;
for mutation_index in "${!mutation_ids[@]}"; do
    mutation_id="${mutation_ids[${mutation_index}]}";
    expected_test="${mutation_tests[${mutation_index}]}";
    from_text="${mutation_from[${mutation_index}]}";
    to_text="${mutation_to[${mutation_index}]}";
    target_file="${mutation_files[${mutation_index}]}";
    original_script="$(cat -- "${repository_directory}/${target_file}"; printf 'x')";
    original_script="${original_script%x}";
    occurrence_count="$(count_occurrences "${original_script}" "${from_text}")";
    if [ "${occurrence_count}" -ne 1 ]; then
        printf 'BROKEN  %s  the text to replace occurs %s times in %s, not once\n' "${mutation_id}" "${occurrence_count}" "${target_file}";
        broken_count=$((broken_count + 1));
        continue;
    fi;
    prepare_copy;
    printf '%s' "${original_script/"${from_text}"/"${to_text}"}" > "${scratch_directory}/copy/${target_file}";
    # timeout sends TERM at 600 seconds and KILL 10 seconds later, so a
    # run that ignores TERM still stops. A run stopped either way, or one
    # that did not reach its plan line, is reported as such before its
    # output is read: a partial run proves nothing about the named test.
    run_output="$(LAB_TEST_ONLY="${expected_test}" timeout -k 10 600 bash "${scratch_directory}/copy/test/run_all_tests.sh" 2>&1)";
    run_status="$?";
    if [ "${run_status}" -eq 124 ] || [ "${run_status}" -eq 137 ]; then
        printf 'CRASHED %s  the suite was stopped after 600 seconds (status %s) running "%s"\n' "${mutation_id}" "${run_status}" "${expected_test}";
        missed_count=$((missed_count + 1));
    elif ! grep -qE '^1\.\.[0-9]+$' <<< "${run_output}"; then
        printf 'CRASHED %s  the suite stopped before reporting "%s"\n' "${mutation_id}" "${expected_test}";
        missed_count=$((missed_count + 1));
    elif grep -qE "^not ok [0-9]+ - .*$(printf '%s' "${expected_test}" | sed 's/[][\.*^$/]/\\&/g')" <<< "${run_output}"; then
        printf 'CAUGHT  %s  by "%s"\n' "${mutation_id}" "${expected_test}";
        caught_count=$((caught_count + 1));
    elif grep -q '# SKIP' <<< "${run_output}"; then
        printf 'SKIPPED %s  "%s" was skipped here: %s\n' "${mutation_id}" "${expected_test}" "$(grep -o '# SKIP.*' <<< "${run_output}" | head -n 1)";
        skipped_count=$((skipped_count + 1));
    else
        printf 'MISSED  %s  "%s" passed with the defect in place\n' "${mutation_id}" "${expected_test}";
        missed_count=$((missed_count + 1));
    fi;
done;

total_count="${#mutation_ids[@]}";
printf 'mutation controls: %d of %d defects caught by a named test (%d skipped, %d missed, %d broken)\n' \
    "${caught_count}" "${total_count}" "${skipped_count}" "${missed_count}" "${broken_count}";
[ "${missed_count}" -eq 0 ] && [ "${broken_count}" -eq 0 ];
