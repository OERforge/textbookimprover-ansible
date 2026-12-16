#!/bin/bash
# Started as "sh script", which may not be bash: start again with bash.
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi
# Run every check whose needs are met, and say which were skipped and why.
# A summary at the end names each check with how it ended, the lines that
# say why a failed one failed, and what was skipped.
#
#   tests/run-all.sh                  the quick checks
#   tests/run-all.sh --containers     and the playbook in a fresh container of
#                                     each image in TI_TEST_IMAGES
#   tests/run-all.sh --suites         and TextbookImprover's suites in each
#                                     container afterward (implies --containers)
#   tests/run-all.sh --no-skip        a check that can't run fails (the
#                                     containers only when asked for)
#
# The checks, and what each needs:
#   secrets     tests/check-secrets.py: python3 and git
#   bindep      tests/unit/test_bindep.py: bindep importable by python3, or a
#               folder holding it named by TI_TEST_BINDEP, and ansible-core
#               importable by the same python3
#   pins        tests/unit/test_update_pins.py: python3 and PyYAML
#   skips       tests/unit/test_check_skips.py: python3
#   retry       tests/unit/test_retryable.py: python3
#   lint        ansible-lint on PATH (run offline, at its production profile)
#   shell       dash and shellcheck on PATH, for the scripts in POSIX sh
#   containers  tests/run-scenarios.sh: Docker, and the network
# DEVELOPING.md says how to install them, with a virtual environment for
# ansible-lint and bindep. That venv, where DEVELOPING.md puts it, goes first
# on PATH here, whichever venv is active, so there's none to activate;
# TI_TEST_VENV names another, and TI_TEST_VENV= (empty) leaves PATH alone.
#
# TI_TEST_IMAGES is "ubuntu:24.04 ubuntu:26.04" if unset. Everything else
# tests/scenario.sh reads (TI_TEST_CA, TI_TEST_SOURCES, TI_TEST_BINDEP,
# TI_TEST_EXTRA, TI_TEST_BOOTSTRAP, TI_TEST_SKIPS) is passed on to the
# containers as it is.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)

venv=${TI_TEST_VENV-$HOME/.local/share/textbookimprover-ansible-dev}
if [ -n "$venv" ]; then
    if [ -x "$venv/bin/python3" ]; then
        PATH=$venv/bin:$PATH
        VIRTUAL_ENV=$venv
        export PATH VIRTUAL_ENV
        unset PYTHONHOME
        printf 'Using the venv at %s.\n' "$venv"
    elif [ -n "${TI_TEST_VENV-}" ]; then
        printf 'TI_TEST_VENV names %s, which has no bin/python3.\n' "$venv" >&2
        exit 2
    fi
fi

containers=false
suites=false
no_skip=false
for arg in "$@"; do
    case $arg in
        --containers) containers=true ;;
        --suites) containers=true; suites=true ;;
        --no-skip) no_skip=true ;;
        -h|--help) sed -n '/^# Run every check/,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
        *) echo "run-all.sh: unknown option $arg (try --help)" >&2; exit 2 ;;
    esac
done

passed=()
failed=()
failed_names=()
skipped=()
logs=$(mktemp -d) || exit 1
trap 'rm -rf "$logs"' EXIT
why="$logs/why"
: > "$why"

skip() {
    if $no_skip && [ "${3:-}" != asked ]; then
        printf 'FAIL %s: can'"'"'t run: %s\n' "$1" "$2"
        failed+=("$1 (can't run: $2)")
        failed_names+=("$1")
    else
        printf 'skip %s: %s\n' "$1" "$2"
        skipped+=("$1 ($2)")
    fi
}

# A check's output is shown as it runs and kept, so that the summary can
# count its checks and, if it failed, give the lines that say why, at most
# 40: its FAIL and ERROR lines; from a scenario, a play's "fatal:" lines, its
# own "== FAIL" lines and its FAILED line for an image, and the count of
# TextbookImprover's suites that failed with each one's FAIL and ERROR lines;
# or, where it printed none of those, its last 15 lines.
why_lines='^ *(FAIL|FAILED|ERROR)\b|^== FAIL\b|^[0-9]+ suite\(s\) failed:|^ +[^ ]+\.(py|sh): +(FAIL|ERROR)\b|^fatal:'
run() {
    local name=$1 log status count
    shift
    log="$logs/$name"
    printf '\n######## %s\n' "$name"
    "$@" 2>&1 | tee "$log"
    status=${PIPESTATUS[0]}
    count=$(grep -c '^ok ' "$log")
    if [ "$status" -eq 0 ]; then
        if [ "$count" -gt 0 ]; then
            passed+=("$name ($count checks)")
        else
            passed+=("$name")
        fi
        return
    fi
    printf 'FAIL %s\n' "$name"
    failed+=("$name")
    failed_names+=("$name")
    {
        printf 'FAIL %s, exit status %s:\n' "$name" "$status"
        if grep -Eq "$why_lines" "$log"; then
            grep -E "$why_lines" "$log" | head -n 40
        else
            tail -n 15 "$log"
        fi | sed 's/^/    /'
    } >> "$why"
}

have() { command -v "$1" >/dev/null 2>&1; }

# secrets
if ! have python3; then
    skip secrets "no python3"
elif ! have git || ! git -C "$here" rev-parse --git-dir >/dev/null 2>&1; then
    skip secrets "not in a git clone, or no git"
else
    run secrets python3 "$here/tests/check-secrets.py"
fi

# bindep
bindep_path=${TI_TEST_BINDEP:+$TI_TEST_BINDEP${PYTHONPATH:+:$PYTHONPATH}}
bindep_path=${bindep_path:-${PYTHONPATH:-}}
if ! have python3; then
    skip bindep "no python3"
elif ! PYTHONPATH=$bindep_path python3 -c 'import bindep.depends' >/dev/null 2>&1; then
    skip bindep "python3 can't import bindep; DEVELOPING.md's venv has it, or name a folder holding it in TI_TEST_BINDEP"
elif ! PYTHONPATH=$bindep_path python3 -c 'import ansible.plugins.lookup' >/dev/null 2>&1; then
    # The check loads the collection's lookup plugin, which is Ansible's
    # code: a python3 with bindep and no Ansible, as where ansible-lint
    # was installed as a tool of its own, can't run it.
    skip bindep "python3 can import bindep but not Ansible, which the lookup plugin needs; run with a python3 that has both, such as DEVELOPING.md's venv"
else
    run bindep env PYTHONPATH="$bindep_path" python3 "$here/tests/unit/test_bindep.py"
fi

# pins: util/update-pins.py's parts that need no network
if ! have python3; then
    skip pins "no python3"
elif ! python3 -c 'import yaml' >/dev/null 2>&1; then
    skip pins "python3 can't import yaml; apt install python3-yaml"
else
    run pins python3 "$here/tests/unit/test_update_pins.py"
fi

# skips: tests/check-skips.py, and the lists of skips each playbook allows
if have python3; then
    run skips python3 "$here/tests/unit/test_check_skips.py"
else
    skip skips "no python3"
fi

# retry: the rule for trying a download again, against the results downloads
# really give
if have python3; then
    run retry python3 "$here/tests/unit/test_retryable.py"
else
    skip retry "no python3"
fi

# lint: ansible-lint wants the collection where Ansible would find it, so it
# gets a link in a folder of its own.
lint() {
    local top status
    top=$(mktemp -d) || return 1
    mkdir -p "$top/ansible_collections/oerforge"
    ln -s "$here" "$top/ansible_collections/oerforge/textbookimprover"
    (cd "$top/ansible_collections/oerforge/textbookimprover" &&
        ANSIBLE_COLLECTIONS_PATH=$top ansible-lint --offline)
    status=$?
    rm -rf "$top"
    return $status
}
if ! have ansible-lint; then
    skip lint "no ansible-lint on PATH; DEVELOPING.md says how to install it"
else
    run lint lint
fi

# shell: bootstrap.sh and the textbookimprover role's man-pages.sh are POSIX
# sh throughout, so dash, which is Debian's and Ubuntu's sh, has to parse
# them, and ShellCheck finds nothing in them as sh. And bootstrap.sh is one
# group, read whole before any of it runs, so every copy of it cut short at
# a line's end, from its first command on, fails to parse, and runs nothing.
shell_check() {
    local script
    for script in bootstrap.sh roles/textbookimprover/files/man-pages.sh; do
        dash -n "$here/$script" && shellcheck -s sh "$here/$script" || return 1
    done
    local lines first n
    lines=$(wc -l < "$here/bootstrap.sh")
    first=$(grep -n -v -m 1 -e '^#' -e '^$' "$here/bootstrap.sh" | cut -d: -f1)
    for ((n = first; n < lines; n++)); do
        if head -n "$n" "$here/bootstrap.sh" | dash -n 2>/dev/null; then
            echo "bootstrap.sh cut short after line $n of $lines parses, so it would run" >&2
            return 1
        fi
    done
}
if ! have dash; then
    skip shell "no dash; apt install dash"
elif ! have shellcheck; then
    skip shell "no shellcheck on PATH; DEVELOPING.md says how to install it"
else
    run shell shell_check
fi

# containers
if ! $containers; then
    skip containers "not asked for; --containers runs them" asked
elif ! have docker; then
    skip containers "no docker; DEVELOPING.md says how to install it"
elif ! docker_said=$(docker info 2>&1 >/dev/null); then
    # docker info's own last line says which: no daemon to connect to, or
    # permission denied on its socket.
    docker_said=$(printf '%s\n' "$docker_said" | sed '/^[[:space:]]*$/d' | tail -n 1)
    skip containers "docker info failed${docker_said:+ (\"$docker_said\")}: its daemon isn't running, or this user may not use it yet; see DEVELOPING.md"
else
    read -r -a images <<<"${TI_TEST_IMAGES:-ubuntu:24.04 ubuntu:26.04}"
    if $suites; then
        run containers env TI_TEST_SUITES=all "$here/tests/run-scenarios.sh" "${images[@]}"
    else
        run containers env -u TI_TEST_SUITES "$here/tests/run-scenarios.sh" "${images[@]}"
    fi
fi

printf '\n######## summary\n'
for name in ${passed[@]+"${passed[@]}"}; do printf 'ok   %s\n' "$name"; done
for name in ${skipped[@]+"${skipped[@]}"}; do printf 'skip %s\n' "$name"; done
for name in ${failed[@]+"${failed[@]}"}; do printf 'FAIL %s\n' "$name"; done
if [ ${#failed[@]} -gt 0 ]; then
    # The names alone, one list: the FAIL lines above give each with why.
    joined=$(printf ', %s' "${failed_names[@]}")
    printf '\n%d check(s) failed: %s.\n' "${#failed[@]}" "${joined#, }"
    cat "$why"
    exit 1
fi
if [ ${#passed[@]} -eq 0 ]; then
    echo "Nothing ran."
    exit 1
fi
if [ ${#skipped[@]} -gt 0 ]; then
    printf '\nEvery check that ran passed; %d skipped, which passing doesn'"'"'t cover.\n' "${#skipped[@]}"
else
    printf '\nEvery check passed.\n'
fi
