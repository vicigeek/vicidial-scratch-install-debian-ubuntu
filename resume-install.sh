#!/usr/bin/env bash
#
# Persistent runner used by install.sh to resume the VICIdial installer after
# an intentional kernel-upgrade reboot.

set -u -o pipefail
umask 077
export LC_ALL=C
export LANG=C

readonly CORE_INSTALLER="/root/install-vicidial-ubuntu.sh"
readonly STATE_DIR="/var/lib/vicidial-bootstrap"
readonly REBOOT_COUNT_FILE="${STATE_DIR}/automatic-reboot-count"
readonly UNIT_NAME="vicidial-install-resume.service"
readonly MAX_AUTOMATIC_REBOOTS=2

AUTO_REBOOT=1

log() {
    printf '[vicidial-bootstrap] %s\n' "$*"
}

disable_resume_service() {
    systemctl disable "$UNIT_NAME" >/dev/null 2>&1 || true
}

read_reboot_count() {
    local count="0"
    if [[ -r "$REBOOT_COUNT_FILE" ]]; then
        IFS= read -r count <"$REBOOT_COUNT_FILE" || true
    fi
    [[ "$count" =~ ^[0-9]+$ ]] || count="0"
    printf '%s\n' "$count"
}

write_reboot_count() {
    local count="$1" temporary
    mkdir -p "$STATE_DIR"
    chmod 0700 "$STATE_DIR"
    temporary="$(mktemp "${STATE_DIR}/.reboot-count.XXXXXX")"
    printf '%s\n' "$count" >"$temporary"
    chmod 0600 "$temporary"
    mv -f "$temporary" "$REBOOT_COUNT_FILE"
}

if [[ "${1:-}" == "--no-auto-reboot" ]]; then
    AUTO_REBOOT=0
    shift
fi

if [[ ! -x "$CORE_INSTALLER" ]]; then
    log "ERROR: pinned core installer is missing: $CORE_INSTALLER"
    disable_resume_service
    exit 1
fi

set +e
"$CORE_INSTALLER" "$@"
installer_rc=$?
set -e

case "$installer_rc" in
    0)
        write_reboot_count 0
        disable_resume_service
        log "Installation and acceptance completed; automatic resume is disabled."
        exit 0
        ;;
    75)
        if [[ "$AUTO_REBOOT" == "0" ]]; then
            disable_resume_service
            log "A kernel reboot is required."
            log "Reboot, then run /root/install-vicidial-ubuntu.sh to resume."
            exit 75
        fi

        reboot_count="$(read_reboot_count)"
        reboot_count=$((reboot_count + 1))
        write_reboot_count "$reboot_count"
        if ((reboot_count > MAX_AUTOMATIC_REBOOTS)); then
            disable_resume_service
            log "ERROR: automatic reboot limit reached; inspect the installer log before resuming."
            exit 75
        fi

        log "Installer requested the kernel boundary; rebooting automatically (${reboot_count}/${MAX_AUTOMATIC_REBOOTS})."
        sync
        if ! systemctl reboot; then
            log "ERROR: systemctl reboot failed."
            exit 75
        fi
        exit 0
        ;;
    *)
        disable_resume_service
        log "ERROR: installer exited ${installer_rc}; automatic resume was disabled."
        log "Inspect /var/lib/vicidial-installer/install.log before retrying."
        exit "$installer_rc"
        ;;
esac
