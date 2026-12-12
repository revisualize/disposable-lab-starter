#!/usr/bin/env bash
#
# ---------------------------------------------------------------------
# Path:         examples/loopback-web/scripts/check.sh
# Project:      disposable-lab-starter
# Description:  Prove the example works and stays inside its boundary:
#               the page answers on 127.0.0.1:8765, and nothing listens
#               on port 8765 on any other address. Read-only.
# Revision:     3 (the page check needs curl to succeed)
# Updated:      November 2026
# Usage:        bash scripts/check.sh      (from the module directory)
# Exit:         0 when both checks pass, 1 otherwise, including when a
#               check cannot run at all
# ---------------------------------------------------------------------

set -u;

check_status=0;
for needed_command in curl ss; do
    if ! command -v "${needed_command}" > /dev/null 2>&1; then
        printf 'FAIL  %s not found; this check cannot run\n' "${needed_command}";
        exit 1;
    fi;
done;

# --fail turns an HTTP error into a nonzero exit; the page only counts
# when curl itself succeeded and the expected text arrived.
if page_text="$(curl --fail --silent --show-error --max-time 5 http://127.0.0.1:8765/ 2>&1)" \
    && [[ "${page_text}" == *"loopback-web lab module"* ]]; then
    printf 'PASS  the page answers on 127.0.0.1:8765\n';
else
    printf 'FAIL  no page on 127.0.0.1:8765: %s\n' "${page_text}";
    check_status=1;
fi;

if ! listener_lines="$(ss -H -l -n -t 'sport = :8765')"; then
    printf 'FAIL  ss failed; cannot check where port 8765 listens\n';
    exit 1;
fi;
local_address_count=0;
other_address_count=0;
while read -r _ _ _ local_address _; do
    [ -n "${local_address}" ] || continue;
    if [ "${local_address}" = "127.0.0.1:8765" ]; then
        local_address_count=$((local_address_count + 1));
    else
        other_address_count=$((other_address_count + 1));
        printf 'FAIL  port 8765 also listens on %s\n' "${local_address}";
    fi;
done <<< "${listener_lines}";
if [ "${local_address_count}" -eq 0 ]; then
    printf 'FAIL  nothing listens on 127.0.0.1:8765\n';
    check_status=1;
elif [ "${other_address_count}" -gt 0 ]; then
    check_status=1;
else
    printf 'PASS  port 8765 listens on 127.0.0.1 only\n';
fi;
exit "${check_status}";
