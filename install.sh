#!/usr/bin/env bash
#
# One-command bootstrap for the pinned VICIdial Ubuntu/Debian installer.
#
# Default public invocation:
#   curl -fsSL https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh | sudo bash

set -Eeuo pipefail
shopt -s inherit_errexit 2>/dev/null || true
umask 077
export LC_ALL=C
export LANG=C

readonly BOOTSTRAP_VERSION="2026.08.03-1"
readonly RELEASE_TAG="v2026.08.03-5"
readonly REPOSITORY="vicigeek/vicidial-scratch-install-debian-ubuntu"
readonly RAW_BASE="https://raw.githubusercontent.com/${REPOSITORY}/${RELEASE_TAG}"
readonly CORE_FILENAME="install-vicidial-ubuntu.sh"
readonly CORE_SHA256="1b432b9ebb77fcc971e3c2dac0e83af85ff6255cbb6ec552339f3e5741ea3820"
readonly RESUME_FILENAME="resume-install.sh"
readonly RESUME_SHA256="d731f3f06b3a388ec40197f7a56fb6db8ec4eb8c562f8b0b33120cbfe83e757d"
readonly CORE_INSTALL_PATH="/root/install-vicidial-ubuntu.sh"
readonly RESUME_INSTALL_PATH="/usr/local/sbin/vicidial-install-resume"
readonly UNIT_NAME="vicidial-install-resume.service"
readonly UNIT_PATH="/etc/systemd/system/${UNIT_NAME}"
readonly BOOTSTRAP_STATE_DIR="/var/lib/vicidial-bootstrap"
readonly OWNERSHIP_MARKER="${BOOTSTRAP_STATE_DIR}/owned"

AUTO_REBOOT=1
VERIFY_ONLY=0
TEMP_DIR=""
CORE_ARGUMENTS=()

usage() {
    cat <<'USAGE'
VICIdial one-command installer

Usage:
  curl -fsSL URL/install.sh | sudo bash
  curl -fsSL URL/install.sh | sudo bash -s -- [bootstrap options] [installer options]

Bootstrap options:
  --no-auto-reboot  Stop at the kernel boundary instead of rebooting/resuming.
  --verify-only     Download and checksum/syntax-check the pinned scripts only.
  --bootstrap-help  Show this help.
  --                Pass all remaining arguments to the core installer.

Common installer options:
  --public-host HOST
  --server-ip IPV4
  --timezone ZONE
  --build-jobs N
  --skip-firewall
  --skip-upgrade

The default path may reboot the server automatically after its operating-system
upgrade. A systemd oneshot resumes the exact checksummed installer after boot.
At most two automatic installer-requested reboots are allowed.

The target must be a clean Ubuntu 24.04 or Debian 13 x86-64 system. Generated
credentials are written only to /root/VICIDIAL_INITIAL_ACCESS.txt, mode 0600.
USAGE
}

log() {
    printf '[vicidial-bootstrap] %s\n' "$*"
}

die() {
    log "ERROR: $*" >&2
    exit 1
}

cleanup() {
    if [[ -n "$TEMP_DIR" && -d "$TEMP_DIR" ]]; then
        rm -rf -- "$TEMP_DIR"
    fi
}
trap cleanup EXIT

parse_arguments() {
    while (($#)); do
        case "$1" in
            --no-auto-reboot)
                AUTO_REBOOT=0
                shift
                ;;
            --verify-only)
                VERIFY_ONLY=1
                shift
                ;;
            --bootstrap-help|-h|--help)
                usage
                exit 0
                ;;
            --)
                shift
                CORE_ARGUMENTS+=("$@")
                break
                ;;
            *)
                CORE_ARGUMENTS+=("$1")
                shift
                ;;
        esac
    done
}

script_directory() {
    local source_path="${BASH_SOURCE[0]:-}"
    [[ -n "$source_path" && -f "$source_path" && ! -L "$source_path" ]] || return 1
    cd -- "$(dirname -- "$source_path")" && pwd -P
}

fetch_and_verify() {
    local filename="$1" expected_sha="$2" destination="$3"
    local local_directory="" local_candidate="" actual_sha=""

    local_directory="$(script_directory 2>/dev/null || true)"
    if [[ -n "$local_directory" ]]; then
        local_candidate="${local_directory}/${filename}"
    fi

    if [[ -n "$local_candidate" && -f "$local_candidate" && ! -L "$local_candidate" ]]; then
        install -m 0600 "$local_candidate" "$destination"
        log "Using checked-out ${filename}."
    else
        command -v curl >/dev/null 2>&1 || die "curl is required to download ${filename}"
        log "Downloading ${filename} from immutable release ${RELEASE_TAG}."
        curl \
            --fail \
            --silent \
            --show-error \
            --location \
            --proto '=https' \
            --tlsv1.2 \
            --retry 3 \
            --retry-all-errors \
            --connect-timeout 15 \
            --max-time 300 \
            "${RAW_BASE}/${filename}" \
            --output "$destination"
    fi

    actual_sha="$(sha256sum "$destination" | awk '{print $1}')"
    [[ "$actual_sha" == "$expected_sha" ]] \
        || die "${filename} checksum mismatch: expected ${expected_sha}, received ${actual_sha}"
    bash -n "$destination" || die "${filename} failed Bash syntax validation"
}

assert_owned_or_absent() {
    local path="$1"
    [[ ! -e "$path" && ! -L "$path" ]] && return 0
    [[ -f "$OWNERSHIP_MARKER" ]] \
        || die "Refusing to overwrite unowned path: ${path}"
}

install_resume_unit() {
    local temporary_unit="${TEMP_DIR}/vicidial-install-resume.service"
    cat >"$temporary_unit" <<'UNIT'
[Unit]
Description=Resume the pinned VICIdial installation after a kernel upgrade
Wants=network-online.target
After=network-online.target
ConditionPathExists=/var/lib/vicidial-installer/owned
ConditionPathExists=!/var/lib/vicidial-installer/stages/acceptance.done

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/vicidial-install-resume
TimeoutStartSec=infinity
StandardOutput=journal+console
StandardError=journal+console

[Install]
WantedBy=multi-user.target
UNIT
    install -o root -g root -m 0644 "$temporary_unit" "$UNIT_PATH"
    systemctl daemon-reload
}

main() {
    parse_arguments "$@"

    TEMP_DIR="$(mktemp -d)"
    fetch_and_verify "$CORE_FILENAME" "$CORE_SHA256" "${TEMP_DIR}/${CORE_FILENAME}"
    fetch_and_verify "$RESUME_FILENAME" "$RESUME_SHA256" "${TEMP_DIR}/${RESUME_FILENAME}"

    if [[ "$VERIFY_ONLY" == "1" ]]; then
        log "Verified bootstrap ${BOOTSTRAP_VERSION}, core installer ${CORE_SHA256}, and resume helper ${RESUME_SHA256}."
        exit 0
    fi

    [[ "$EUID" -eq 0 ]] || die "Run through sudo or as root"
    [[ -d /run/systemd/system ]] || die "systemd must be PID 1"
    command -v systemctl >/dev/null 2>&1 || die "systemctl is required"

    assert_owned_or_absent "$CORE_INSTALL_PATH"
    assert_owned_or_absent "$RESUME_INSTALL_PATH"
    assert_owned_or_absent "$UNIT_PATH"

    install -d -o root -g root -m 0700 "$BOOTSTRAP_STATE_DIR"
    install -o root -g root -m 0600 /dev/null "$OWNERSHIP_MARKER"
    install -o root -g root -m 0700 "${TEMP_DIR}/${CORE_FILENAME}" "$CORE_INSTALL_PATH"
    install -o root -g root -m 0700 "${TEMP_DIR}/${RESUME_FILENAME}" "$RESUME_INSTALL_PATH"
    install_resume_unit

    if [[ "$AUTO_REBOOT" == "1" ]]; then
        systemctl enable "$UNIT_NAME" >/dev/null
        log "Automatic kernel-boundary reboot/resume is enabled."
    else
        systemctl disable "$UNIT_NAME" >/dev/null 2>&1 || true
        log "Automatic reboot is disabled; a required reboot must be handled manually."
    fi

    log "Starting pinned VICIdial installer ${CORE_SHA256}."
    set +e
    if [[ "$AUTO_REBOOT" == "1" ]]; then
        "$RESUME_INSTALL_PATH" "${CORE_ARGUMENTS[@]}"
    else
        "$RESUME_INSTALL_PATH" --no-auto-reboot "${CORE_ARGUMENTS[@]}"
    fi
    installer_rc=$?
    set -e
    exit "$installer_rc"
}

main "$@"
