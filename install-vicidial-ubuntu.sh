#!/usr/bin/env bash
#
# Reproducible single-node VICIdial lab installer for Ubuntu 24.04 and
# Debian 13. The historical filename is retained for compatibility with
# existing lab automation and manifests.
#
# This builds the same pinned stack documented in:
#   okf/environments/lab-vicidial-68-183-87-243.md
#
# The installer is resumable. It creates root-only state under
# /var/lib/vicidial-installer and never prints generated credentials.

set -Eeuo pipefail
shopt -s inherit_errexit 2>/dev/null || true
umask 077
export LC_ALL=C
export LANG=C

readonly INSTALLER_VERSION="2026.08.03-5"
readonly ASTERISK_VERSION="20.20.1"
readonly ASTERISK_URL="https://downloads.asterisk.org/pub/telephony/asterisk/releases/asterisk-${ASTERISK_VERSION}.tar.gz"
readonly ASTERISK_SHA256="32ef7db8e449629128eb5f7e42d3d704f03daacb91d76ee694a9acf7f1fd53e2"
readonly VICIDIAL_SVN_URL="svn://svn.eflo.net/agc_2-X/trunk"
readonly VICIDIAL_SVN_REVISION="3968"
readonly VICIDIAL_INSTALLER_SHA256="360def0fe46662551fab2c25ec7139e389b66ffb4ef5f77f70910260b5ada892"
readonly VICIDIAL_TREE_SHA256="d53cba8d54181bc5b4bcb45e0c263c783f529d5981c1f352bd265414155e48e6"
readonly VICIDIAL_SCHEMA_SHA256="7e28c9fd30b9ae1702f1b707a5172347ed28449ddd94725a24460e609b4f52a1"
readonly VICIDIAL_SEED_SHA256="c215f549c3a6dc39e20224e666efd6d99aa85b93910fe8dbaf7daa62a962203e"
readonly VICIDIAL_SCHEMA_VERSION="1736"
readonly VICIPHONE_REPOSITORY="https://github.com/vicimikec/ViciPhone.git"
readonly VICIPHONE_COMMIT="24e98fccfa7b7079fff970e02fca5f002ac1f2cc"
readonly VICIPHONE_UPSTREAM_PHP_SHA256="e37d92df58d3c4f1b55a24a4364f9e4c9653c45820628fb657c42bd443fb6a6c"
readonly VICIPHONE_DEPLOYED_PHP_SHA256="3f7bcb0cc7edf602b745dbbaaca1c99b705fe59e2531528f5671819090f9a576"
readonly VICIPHONE_DEPLOYED_TREE_SHA256="bab7cc06f793f4251f6f1bf86b3b80d13f1d611c670a4f7f2f18f677b69aae83"
readonly PROCPS_PATCH_SHA256="70e403d56df23e7073644b3884bb0094a71b6038c29c84e88a6bd3fa21173291"
readonly LOCAL_OPTIMIZE_UPSTREAM_SHA256="18e93f195785481e3e190fed9682c8e0bf645623066958699458160d7068829a"
readonly LOCAL_OPTIMIZE_PATCH_SHA256="7d15fe0f5719e7c0f296c6c1acb6c61c2870c8d3cdcf9cc85b432ad6d92fc98a"
readonly LOCAL_OPTIMIZE_RUNTIME_SHA256="7c20103cefbdb4db1800cc5e36807bfa4738355ea92adcbc7b54eb1055be1036"
readonly AUDIO_MOVE_MIX_SHA256="5a6c785234c1cd1ac23b990b1f3083c0da81eef9dbbcfc9a129231e314b7b569"
readonly AUDIO_MOVE_VDONLY_SHA256="a9837929fcda93d4ca238eb0f06ac5d2fc3198c3029c2e6132f29fe3091c25c0"
readonly AUDIO_COMPRESS_SHA256="9a203c6e07a510e3f84cc4df07bfeee544850043523bc45624898ed4a5747e74"
readonly UBUNTU_DAHDI_SOURCE_VERSION="2.11.1.0.20170917"
readonly UBUNTU_DAHDI_CONFIG_HEADER_SHA256="6b1899a1c939893e9feecc14153d98cf93fead8459c5c66d09ced679f97d60b6"
readonly UBUNTU_DAHDI_USER_HEADER_SHA256="9171178e4beeb6d76f00696a672da2538795cd5c11643d8eab0ecccf834af28d"
readonly DEBIAN_DAHDI_SOURCE_VERSION="3.1.0+git20230717"
readonly DEBIAN_DAHDI_CONFIG_HEADER_SHA256="af43cb8c590d081f62b56f3adcce9f6bc39ce35545d2563a99b44ad6e30d59d5"
readonly DEBIAN_DAHDI_USER_HEADER_SHA256="bdc36eb9cb024be89ea7707ae5e722e79027969e2205e4bc0e3a219e50a6d0b0"
readonly BASE_INSTALL_FREE_MIB="5120"
readonly LOW_MEMORY_SWAP_MIB="1536"
readonly RESUME_FREE_MIB="2048"
readonly STATE_DIR="/var/lib/vicidial-installer"
readonly STAGE_DIR="${STATE_DIR}/stages"
readonly INSTALL_CONFIG="${STATE_DIR}/install.env"
readonly SECRETS_FILE="/root/.config/vicidial/bootstrap.env"
readonly ACCESS_FILE="/root/VICIDIAL_INITIAL_ACCESS.txt"
readonly BUILD_DIR="/usr/src/vicidial-build"
readonly VICIDIAL_SOURCE="/usr/src/astguiclient/trunk"
readonly VICIPHONE_SOURCE="/opt/viciphone-3.0-24e98fcc"
readonly VICIPHONE_WEBROOT="/var/www/html/viciphone"
readonly PATCH_DIR="/usr/local/share/vicidial-patches"
readonly MANIFEST_FILE="/usr/local/share/vicidial-install-manifest.txt"
readonly SIP_PEERS_FILE="/etc/vicidial/allowed-sip-peers"

MODE="install"
ARG_PUBLIC_HOST=""
ARG_SERVER_IP=""
ARG_TIMEZONE=""
ARG_BUILD_JOBS=""
ARG_SKIP_FIREWALL=""
ARG_SKIP_UPGRADE=""
ACTIVE_REGISTRATION_TEST="0"
PUBLIC_HOST=""
SERVER_IP=""
TIMEZONE_NAME="Etc/UTC"
BUILD_JOBS="1"
SKIP_FIREWALL="0"
SKIP_UPGRADE="0"
CURRENT_STAGE="startup"
LOG_FILE=""

usage() {
    cat <<'USAGE'
Usage:
  sudo ./install-vicidial-ubuntu.sh [options]
  sudo ./install-vicidial-ubuntu.sh --check-only [options]

Options:
  --public-host HOST   Public DNS name or IPv4 address used by HTTPS/WSS.
  --server-ip IPV4    VICIdial server IPv4 address. Auto-detected by default.
  --timezone ZONE     IANA timezone, default Etc/UTC.
  --build-jobs N      Asterisk make parallelism, default 1.
  --skip-firewall     Do not install/modify/validate UFW rules.
  --skip-upgrade      Install packages without first running apt full-upgrade.
  --check-only        Recheck without changing installed configuration/data.
  --active-registration-test
                      Also perform a live WSS REGISTER if endpoint 1001 is idle.
  -h, --help          Show this help.

The default install path updates the operating system first. If a new kernel requires a
reboot, the script exits 75 before building telephony components. Reboot and
run the same command again; completed stages are resumed safely.

Generated credentials are never printed. After a successful installation,
retrieve them interactively from /root/VICIDIAL_INITIAL_ACCESS.txt (mode 0600).
USAGE
}

log() {
    printf '[%s] %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$*"
}

die() {
    log "ERROR: $*" >&2
    exit 1
}

on_error() {
    local rc="$1" line="$2"
    log "ERROR: stage=${CURRENT_STAGE} line=${line} exit=${rc}" >&2
    exit "$rc"
}
trap 'on_error "$?" "$LINENO"' ERR

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "Required command is missing: $1"
}

platform_key() {
    (
        # shellcheck disable=SC1091
        source /etc/os-release
        printf '%s:%s\n' "${ID:-unknown}" "${VERSION_ID:-unknown}"
    )
}

platform_pretty_name() {
    (
        # shellcheck disable=SC1091
        source /etc/os-release
        printf '%s\n' "${PRETTY_NAME:-unknown}"
    )
}

dahdi_expectations() {
    case "$(platform_key)" in
        ubuntu:24.04)
            printf '%s %s %s\n' \
                "$UBUNTU_DAHDI_SOURCE_VERSION" \
                "$UBUNTU_DAHDI_CONFIG_HEADER_SHA256" \
                "$UBUNTU_DAHDI_USER_HEADER_SHA256"
            ;;
        debian:13)
            printf '%s %s %s\n' \
                "$DEBIAN_DAHDI_SOURCE_VERSION" \
                "$DEBIAN_DAHDI_CONFIG_HEADER_SHA256" \
                "$DEBIAN_DAHDI_USER_HEADER_SHA256"
            ;;
        *)
            return 1
            ;;
    esac
}

php_apache_conf_dir() {
    local php_series
    php_series="$(php -r 'printf("%d.%d", PHP_MAJOR_VERSION, PHP_MINOR_VERSION);')"
    printf '/etc/php/%s/apache2/conf.d\n' "$php_series"
}

reboot_is_required() {
    local newest_kernel
    [[ -e /var/run/reboot-required ]] && return 0
    if [[ "$(platform_key)" == "debian:13" ]]; then
        newest_kernel="$(find /boot -maxdepth 1 -type f -name 'vmlinuz-*' -printf '%f\n' \
            | sed 's/^vmlinuz-//' | sort -V | tail -n 1)"
        [[ -n "$newest_kernel" && "$newest_kernel" != "$(uname -r)" ]] && return 0
    fi
    return 1
}

is_ipv4() {
    python3 - "$1" <<'PY'
import ipaddress
import sys
try:
    value = ipaddress.ip_address(sys.argv[1])
except ValueError:
    raise SystemExit(1)
raise SystemExit(0 if value.version == 4 else 1)
PY
}

valid_public_host() {
    python3 - "$1" <<'PY'
import ipaddress
import re
import sys
value = sys.argv[1]
try:
    address = ipaddress.ip_address(value)
    raise SystemExit(0 if address.version == 4 else 1)
except ValueError:
    pass
if len(value) > 253 or not re.fullmatch(r"(?=.{1,253}\Z)(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)*[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?", value):
    raise SystemExit(1)
raise SystemExit(0)
PY
}

load_sip_peers() {
    local output_name="$1" peer
    local -n output="$output_name"
    local -A seen=()
    output=()
    [[ ! -e "$SIP_PEERS_FILE" ]] && return 0
    [[ -f "$SIP_PEERS_FILE" && ! -L "$SIP_PEERS_FILE" ]] \
        || die "$SIP_PEERS_FILE must be a regular file"
    [[ "$(stat -c '%U:%G' "$SIP_PEERS_FILE")" == "root:root" ]] \
        || die "$SIP_PEERS_FILE must be owned by root:root"
    [[ "$(stat -c '%a' "$SIP_PEERS_FILE")" == "600" ]] \
        || die "$SIP_PEERS_FILE must have mode 0600"
    while IFS= read -r peer || [[ -n "$peer" ]]; do
        [[ -n "$peer" && "$peer" != *[[:space:]]* ]] \
            || die "$SIP_PEERS_FILE must contain one IPv4 address per non-empty line"
        is_ipv4 "$peer" || die "Invalid IPv4 address in $SIP_PEERS_FILE: $peer"
        [[ -z "${seen[$peer]:-}" ]] || die "Duplicate IPv4 address in $SIP_PEERS_FILE: $peer"
        seen[$peer]=1
        output+=("$peer")
    done <"$SIP_PEERS_FILE"
}

valid_timezone() {
    local value="$1"
    [[ "$value" =~ ^[A-Za-z0-9_+.-]+(/[A-Za-z0-9_+.-]+)*$ ]] \
        && [[ "/$value/" != *"/../"* ]] \
        && [[ -e "/usr/share/zoneinfo/$value" ]]
}

vicidial_local_gmt() {
    python3 - "$(date +%z)" <<'PY'
import sys
value = sys.argv[1]
sign = -1 if value.startswith('-') else 1
hours = int(value[1:3])
minutes = int(value[3:5])
offset = sign * (hours + minutes / 60)
print(f'{offset:+.2f}')
PY
}

sha256_matches() {
    local expected="$1" path="$2"
    [[ -f "$path" ]] && [[ "$(sha256sum "$path" | awk '{print $1}')" == "$expected" ]]
}

vicidial_tree_digest() {
    find "$VICIDIAL_SOURCE" -type f ! -path '*/.svn/*' -print0 \
        | LC_ALL=C sort -z \
        | xargs -0 sha256sum \
        | sha256sum \
        | awk '{print $1}'
}

viciphone_tree_digest() {
    find "$VICIPHONE_WEBROOT" -type f -print0 \
        | LC_ALL=C sort -z \
        | xargs -0 sha256sum \
        | sha256sum \
        | awk '{print $1}'
}

install_text() {
    local destination="$1" mode="$2" owner="$3" group="$4" temporary
    mkdir -p "$(dirname "$destination")"
    temporary="$(mktemp "${STATE_DIR}/.write.XXXXXX")"
    cat >"$temporary"
    install -o "$owner" -g "$group" -m "$mode" "$temporary" "$destination"
    rm -f "$temporary"
}

stage_done() {
    [[ -f "${STAGE_DIR}/$1.done" ]]
}

mark_stage() {
    install -o root -g root -m 0600 /dev/null "${STAGE_DIR}/$1.done"
}

run_stage() {
    local stage="$1" function_name="$2"
    CURRENT_STAGE="$stage"
    if stage_done "$stage"; then
        log "Stage already complete: $stage"
        return 0
    fi
    log "Starting stage: $stage"
    "$function_name"
    mark_stage "$stage"
    log "Completed stage: $stage"
}

parse_arguments() {
    while (($#)); do
        case "$1" in
            --public-host)
                (($# >= 2)) || die "--public-host requires a value"
                ARG_PUBLIC_HOST="$2"
                shift 2
                ;;
            --server-ip)
                (($# >= 2)) || die "--server-ip requires a value"
                ARG_SERVER_IP="$2"
                shift 2
                ;;
            --timezone)
                (($# >= 2)) || die "--timezone requires a value"
                ARG_TIMEZONE="$2"
                shift 2
                ;;
            --build-jobs)
                (($# >= 2)) || die "--build-jobs requires a value"
                ARG_BUILD_JOBS="$2"
                shift 2
                ;;
            --skip-firewall)
                ARG_SKIP_FIREWALL="1"
                shift
                ;;
            --skip-upgrade)
                ARG_SKIP_UPGRADE="1"
                shift
                ;;
            --check-only)
                MODE="check"
                shift
                ;;
            --active-registration-test)
                ACTIVE_REGISTRATION_TEST="1"
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                die "Unknown argument: $1"
                ;;
        esac
    done
}

detect_server_ip() {
    local detected
    detected="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1;i<=NF;i++) if ($i=="src") {print $(i+1); exit}}')"
    [[ -n "$detected" ]] || detected="$(hostname -I 2>/dev/null | awk '{print $1}')"
    printf '%s\n' "$detected"
}

load_or_create_install_config() {
    local stored_public="" stored_ip="" stored_timezone="" stored_jobs="" stored_firewall="" stored_upgrade="" stored_version=""

    if [[ -f "$INSTALL_CONFIG" ]]; then
        [[ "$(stat -c '%U:%G:%a' "$INSTALL_CONFIG")" == "root:root:600" ]] \
            || die "$INSTALL_CONFIG must be mode 0600 root:root"
        # This is a root-owned installer state file, not user input.
        # shellcheck disable=SC1090
        source "$INSTALL_CONFIG"
        stored_public="${PUBLIC_HOST:-}"
        stored_ip="${SERVER_IP:-}"
        stored_timezone="${TIMEZONE_NAME:-Etc/UTC}"
        stored_jobs="${BUILD_JOBS:-1}"
        stored_firewall="${SKIP_FIREWALL:-0}"
        stored_upgrade="${SKIP_UPGRADE:-0}"
        stored_version="${SAVED_INSTALLER_VERSION:-}"

        if [[ "$MODE" == "install" && "$stored_version" != "$INSTALLER_VERSION" ]]; then
            die "Saved state belongs to installer ${stored_version:-unknown}, not $INSTALLER_VERSION"
        fi

        [[ -z "$ARG_PUBLIC_HOST" || "$ARG_PUBLIC_HOST" == "$stored_public" ]] || die "--public-host differs from saved install state"
        [[ -z "$ARG_SERVER_IP" || "$ARG_SERVER_IP" == "$stored_ip" ]] || die "--server-ip differs from saved install state"
        [[ -z "$ARG_TIMEZONE" || "$ARG_TIMEZONE" == "$stored_timezone" ]] || die "--timezone differs from saved install state"
        [[ -z "$ARG_BUILD_JOBS" || "$ARG_BUILD_JOBS" == "$stored_jobs" ]] || die "--build-jobs differs from saved install state"
        [[ -z "$ARG_SKIP_FIREWALL" || "$ARG_SKIP_FIREWALL" == "$stored_firewall" ]] || die "--skip-firewall differs from saved install state"
        [[ -z "$ARG_SKIP_UPGRADE" || "$ARG_SKIP_UPGRADE" == "$stored_upgrade" ]] || die "--skip-upgrade differs from saved install state"

        PUBLIC_HOST="$stored_public"
        SERVER_IP="$stored_ip"
        TIMEZONE_NAME="$stored_timezone"
        BUILD_JOBS="$stored_jobs"
        SKIP_FIREWALL="$stored_firewall"
        SKIP_UPGRADE="$stored_upgrade"
        return 0
    fi

    SERVER_IP="${ARG_SERVER_IP:-$(detect_server_ip)}"
    PUBLIC_HOST="${ARG_PUBLIC_HOST:-$SERVER_IP}"
    TIMEZONE_NAME="${ARG_TIMEZONE:-Etc/UTC}"
    BUILD_JOBS="${ARG_BUILD_JOBS:-1}"
    SKIP_FIREWALL="${ARG_SKIP_FIREWALL:-0}"
    SKIP_UPGRADE="${ARG_SKIP_UPGRADE:-0}"

    [[ -n "$SERVER_IP" ]] || die "Unable to detect an IPv4 address; pass --server-ip"
    is_ipv4 "$SERVER_IP" || die "Invalid --server-ip: $SERVER_IP"
    valid_public_host "$PUBLIC_HOST" || die "Invalid --public-host: $PUBLIC_HOST"
    [[ "$BUILD_JOBS" =~ ^[1-9][0-9]*$ ]] || die "--build-jobs must be a positive integer"
    ((BUILD_JOBS <= 16)) || die "--build-jobs may not exceed 16"
    valid_timezone "$TIMEZONE_NAME" || die "Unknown or unsafe timezone: $TIMEZONE_NAME"

    if [[ "$MODE" == "install" ]]; then
        install_text "$INSTALL_CONFIG" 0600 root root <<EOF
PUBLIC_HOST='$PUBLIC_HOST'
SERVER_IP='$SERVER_IP'
TIMEZONE_NAME='$TIMEZONE_NAME'
BUILD_JOBS='$BUILD_JOBS'
SKIP_FIREWALL='$SKIP_FIREWALL'
SKIP_UPGRADE='$SKIP_UPGRADE'
SAVED_INSTALLER_VERSION='$INSTALLER_VERSION'
EOF
    fi
}

validate_saved_config() {
    is_ipv4 "$SERVER_IP" || die "Saved SERVER_IP is invalid"
    valid_public_host "$PUBLIC_HOST" || die "Saved PUBLIC_HOST is invalid"
    [[ "$BUILD_JOBS" =~ ^[1-9][0-9]*$ ]] || die "Saved BUILD_JOBS is invalid"
    valid_timezone "$TIMEZONE_NAME" || die "Saved timezone is unavailable or unsafe"
}

preflight() {
    [[ "${EUID}" -eq 0 ]] || die "Run this installer as root"
    [[ -r /etc/os-release ]] || die "/etc/os-release is missing"
    # shellcheck disable=SC1091
    source /etc/os-release
    case "${ID:-}:${VERSION_ID:-}" in
        ubuntu:24.04|debian:13) ;;
        *) die "This pinned installer supports Ubuntu 24.04 and Debian 13 only (found ${PRETTY_NAME:-unknown})" ;;
    esac
    [[ "$(uname -m)" == "x86_64" ]] || die "This installer currently supports x86_64 only"
    [[ -d /run/systemd/system ]] || die "systemd must be PID 1"
    require_command apt-get
    require_command python3
    require_command ip
    require_command flock

    if [[ "$MODE" == "install" && -e /etc/astguiclient.conf && ! -f "${STATE_DIR}/owned" ]]; then
        die "Existing /etc/astguiclient.conf is not owned by this installer; refusing to overwrite it"
    fi
    if [[ "$MODE" == "install" && ! -f "${STATE_DIR}/owned" ]]; then
        if command -v asterisk >/dev/null 2>&1 || find /etc/asterisk -maxdepth 1 -type f -name '*.conf' -print -quit 2>/dev/null | grep . >/dev/null; then
            die "An existing Asterisk installation is present; use a clean supported server"
        fi
        if [[ -d /var/www/html ]] \
            && find /var/www/html -mindepth 1 -maxdepth 1 ! -name index.html -print -quit | grep . >/dev/null; then
            die "The web root contains non-default content; use a clean server or relocate it first"
        fi
    fi

    local available_kib required_kib memory_kib swap_kib disk_probe="/usr/src"
    [[ -d "$disk_probe" ]] || disk_probe="/usr"
    available_kib="$(df -Pk "$disk_probe" | awk 'NR==2 {print $4}')"
    required_kib=$((BASE_INSTALL_FREE_MIB * 1024))
    memory_kib="$(awk '/MemTotal:/ {print $2}' /proc/meminfo)"
    swap_kib="$(awk '/SwapTotal:/ {print $2}' /proc/meminfo)"
    if [[ -f "${STATE_DIR}/owned" ]]; then
        # The clean-host run already passed the full package/build/swap budget.
        # On resume, those planned allocations reduce df's displayed free space.
        required_kib=$((RESUME_FREE_MIB * 1024))
    elif ((memory_kib < 2 * 1024 * 1024 && swap_kib < 1024 * 1024)); then
        required_kib=$(((BASE_INSTALL_FREE_MIB + LOW_MEMORY_SWAP_MIB) * 1024))
    fi
    if [[ "$MODE" == "install" ]] && ((available_kib < required_kib)); then
        die "Insufficient disk: this host needs at least $((required_kib / 1024 / 1024)) GiB free under /usr/src"
    fi
}

initialize_install_state() {
    mkdir -p "$STATE_DIR" "$STAGE_DIR"
    chmod 0700 "$STATE_DIR" "$STAGE_DIR"
    install -o root -g root -m 0600 /dev/null "${STATE_DIR}/owned"
    LOG_FILE="${STATE_DIR}/install.log"
    touch "$LOG_FILE"
    chmod 0600 "$LOG_FILE"
    exec > >(tee -a "$LOG_FILE") 2>&1
    exec 9>"${STATE_DIR}/install.lock"
    flock -n 9 || die "Another installer process holds ${STATE_DIR}/install.lock"
}

lock_for_checks() {
    [[ -r "${STATE_DIR}/install.lock" ]] || die "Installer lock/state is missing"
    exec 8<"${STATE_DIR}/install.lock"
    flock -x -n 8 || die "Installation or another active check is in progress; retry later"
}

create_or_enable_swap() {
    local memory_kib swap_kib swap_path="/swapfile-vicidial"
    memory_kib="$(awk '/MemTotal:/ {print $2}' /proc/meminfo)"
    swap_kib="$(awk '/SwapTotal:/ {print $2}' /proc/meminfo)"

    if ((memory_kib >= 2 * 1024 * 1024 || swap_kib >= 1024 * 1024)); then
        log "Existing memory/swap is sufficient for a one-job build"
    else
        [[ ! -e "$swap_path" ]] || [[ -f "${STATE_DIR}/swap-owned" ]] \
            || die "$swap_path already exists and is not owned by this installer"
        install -o root -g root -m 0600 /dev/null "${STATE_DIR}/swap-owned"
        if [[ ! -s "$swap_path" ]]; then
            install -o root -g root -m 0600 /dev/null "$swap_path"
            fallocate -l "${LOW_MEMORY_SWAP_MIB}M" "$swap_path"
            chmod 0600 "$swap_path"
            mkswap "$swap_path" >/dev/null
        fi
        if ! swapon --show=NAME --noheadings | grep -Fx "$swap_path" >/dev/null; then
            swapon "$swap_path"
        fi
        if ! grep -Eq '^/swapfile-vicidial[[:space:]]+none[[:space:]]+swap[[:space:]]' /etc/fstab; then
            printf '/swapfile-vicidial none swap sw 0 0\n' >>/etc/fstab
        fi
    fi

    install_text /etc/sysctl.d/90-vicidial-low-memory.conf 0644 root root <<'EOF'
vm.swappiness=20
EOF
    sysctl --system >/dev/null
}

install_packages() {
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    if [[ "$SKIP_UPGRADE" == "0" ]]; then
        apt-get -y full-upgrade
        if reboot_is_required; then
            log "A reboot is required after the operating-system upgrade."
            log "Reboot this server, then run the same installer command again; it will resume."
            exit 75
        fi
    fi

    apt-get -y --no-install-recommends install \
        build-essential autoconf automake libtool pkg-config bison flex patch python3 acl \
        curl ca-certificates wget xz-utils subversion git gawk procps iproute2 \
        netcat-openbsd openssh-server ufw rsync socat \
        libedit-dev libjansson-dev libxml2-dev libsqlite3-dev uuid-dev libssl-dev \
        libncurses-dev libnewt-dev libcurl4-openssl-dev libspeex-dev \
        libspeexdsp-dev libogg-dev libvorbis-dev libgsm1-dev libspandsp-dev \
        libopus-dev libsrtp2-dev liburiparser-dev libxslt1-dev \
        dahdi-dkms dahdi libtonezone-dev \
        apache2 apache2-utils libapache2-mod-php php-cli php-mysql php-curl \
        php-mbstring php-xml php-gd php-zip php-soap php-bz2 php-intl \
        mariadb-server mariadb-client perl screen sox lame ploticus sipsak logrotate cron \
        recode chrony zip unzip openssl \
        libdbi-perl libdbd-mysql-perl libcrypt-eksblowfish-perl \
        libcrypt-cbc-perl libcrypt-ssleay-perl libdatetime-perl \
        libfile-copy-recursive-perl libfile-tail-perl libhtml-parser-perl \
        libhtml-strip-perl libio-compress-perl libio-socket-ssl-perl \
        libmail-imapclient-perl libmail-box-perl libmail-pop3client-perl \
        libmail-sendmail-perl libnet-sftp-foreign-perl libnet-ssh2-perl \
        libnet-server-perl libnet-telnet-perl libproc-daemon-perl \
        libproc-pid-file-perl libsoap-lite-perl \
        libspreadsheet-parseexcel-perl libspreadsheet-read-perl \
        libspreadsheet-writeexcel-perl libspreadsheet-xlsx-perl libswitch-perl \
        libtext-csv-perl libtext-csv-xs-perl libcurses-perl libunicode-map-perl \
        libjcode-pm-perl libole-storage-lite-perl libwww-curl-perl \
        libmime-tools-perl libjson-perl libjson-xs-perl

    if [[ "$(platform_key)" == "ubuntu:24.04" ]]; then
        apt-get -y --no-install-recommends install php-imap
    fi

    if apt-cache show "linux-headers-$(uname -r)" >/dev/null 2>&1; then
        apt-get -y --no-install-recommends install "linux-headers-$(uname -r)"
    fi

    apt-get -y --no-install-recommends install asterisk-moh-opsound-gsm
    timedatectl set-timezone "$TIMEZONE_NAME"
    systemctl enable chrony mariadb cron >/dev/null
    # Keep the web server disabled until stock credentials are rotated and the
    # final TLS/privacy configuration and filesystem permissions are in place.
    systemctl disable --now apache2 >/dev/null 2>&1 || true

    if reboot_is_required; then
        # run_stage cannot mark a function that intentionally exits. Everything
        # in this stage is complete; only the boot boundary remains.
        mark_stage packages
        log "A reboot is required before DAHDI/Asterisk can be built safely."
        log "Reboot this server, then run the same installer command again; it will resume."
        exit 75
    fi
}

configure_mariadb() {
    install_text /etc/mysql/mariadb.conf.d/60-vicidial.cnf 0644 root root <<'EOF'
[mariadb]
bind-address=127.0.0.1
skip-name-resolve
default_storage_engine=MyISAM
sql_mode=NO_ENGINE_SUBSTITUTION
character_set_server=utf8mb4
collation_server=utf8mb4_unicode_ci
local_infile=1
max_connections=40
thread_cache_size=4
table_open_cache=256
key_buffer_size=32M
myisam_sort_buffer_size=32M
sort_buffer_size=512K
read_buffer_size=256K
read_rnd_buffer_size=512K
join_buffer_size=256K
tmp_table_size=16M
max_heap_table_size=16M
innodb_buffer_pool_size=48M
innodb_log_buffer_size=8M
performance_schema=OFF
skip-log-bin
max_allowed_packet=64M
EOF
    mariadbd --verbose --help >/dev/null
    systemctl restart mariadb
    systemctl is-active --quiet mariadb
}

install_dahdi_userspace_headers() {
    local source_version config_header_sha256 user_header_sha256 source_dir
    read -r source_version config_header_sha256 user_header_sha256 < <(dahdi_expectations)
    source_dir="/usr/src/dahdi-${source_version}/include/dahdi"
    [[ -d "$source_dir" ]] \
        || die "DAHDI DKMS source headers are missing: $source_dir"
    sha256_matches "$config_header_sha256" "$source_dir/dahdi_config.h" \
        || die "Packaged DAHDI dahdi_config.h checksum mismatch"
    sha256_matches "$user_header_sha256" "$source_dir/user.h" \
        || die "Packaged DAHDI user.h checksum mismatch"
    install -d -o root -g root -m 0755 /usr/include/dahdi
    install -o root -g root -m 0644 "$source_dir/dahdi_config.h" /usr/include/dahdi/dahdi_config.h
    install -o root -g root -m 0644 "$source_dir/user.h" /usr/include/dahdi/user.h
    printf '#include <dahdi/tonezone.h>\nint main(void) { return 0; }\n' \
        | gcc -x c -fsyntax-only -
}

build_asterisk() {
    local archive="${BUILD_DIR}/asterisk-${ASTERISK_VERSION}.tar.gz"
    local source_dir="${BUILD_DIR}/asterisk-${ASTERISK_VERSION}"
    local module

    install_dahdi_userspace_headers
    mkdir -p "$BUILD_DIR"
    if ! sha256_matches "$ASTERISK_SHA256" "$archive"; then
        if [[ -e "$archive" ]]; then
            mv "$archive" "${archive}.rejected.$(date -u +%Y%m%dT%H%M%SZ)"
        fi
        curl --fail --location --proto '=https' --tlsv1.2 \
            --retry 3 --output "$archive" "$ASTERISK_URL"
    fi
    sha256_matches "$ASTERISK_SHA256" "$archive" \
        || die "Asterisk archive checksum does not match the pinned value"

    if [[ ! -d "$source_dir" ]]; then
        tar -xzf "$archive" -C "$BUILD_DIR"
    fi

    pushd "$source_dir" >/dev/null
    ./configure --with-pjproject-bundled
    make menuselect.makeopts
    menuselect/menuselect \
        --enable app_meetme \
        --enable app_macro \
        --enable app_confbridge \
        --enable app_mixmonitor \
        --enable chan_sip \
        --enable chan_pjsip \
        --enable res_timing_dahdi \
        --enable res_http_websocket \
        --enable res_pjsip_transport_websocket \
        --enable codec_gsm \
        --enable format_gsm \
        menuselect.makeopts

    for module in app_meetme app_macro app_confbridge app_mixmonitor chan_sip chan_pjsip res_timing_dahdi res_http_websocket res_pjsip_transport_websocket; do
        grep -Eq "^MENUSELECT_(APPS|CHANNELS|RES|CODECS|FORMATS)=([^[:space:]]+[[:space:]]+)*${module}([[:space:]]|$)" menuselect.makeopts \
            && die "Asterisk menuselect disabled required module: $module"
    done

    make -j"$BUILD_JOBS"
    make install
    make samples
    ldconfig
    make clean
    popd >/dev/null

    [[ "$(asterisk -V | awk '{print $2}')" == "$ASTERISK_VERSION" ]] \
        || die "Installed Asterisk version is not ${ASTERISK_VERSION}"
}

checkout_vicidial() {
    mkdir -p "$(dirname "$VICIDIAL_SOURCE")"
    if [[ -e "$VICIDIAL_SOURCE" && ! -d "$VICIDIAL_SOURCE/.svn" ]]; then
        die "$VICIDIAL_SOURCE exists but is not a Subversion working copy"
    fi
    if [[ ! -d "$VICIDIAL_SOURCE/.svn" ]]; then
        svn checkout -r "$VICIDIAL_SVN_REVISION" "$VICIDIAL_SVN_URL" "$VICIDIAL_SOURCE"
    else
        [[ "$(svn info --show-item url "$VICIDIAL_SOURCE")" == "$VICIDIAL_SVN_URL" ]] \
            || die "Existing VICIdial checkout URL differs from the pinned source"
        svn update -r "$VICIDIAL_SVN_REVISION" "$VICIDIAL_SOURCE"
    fi

    [[ "$(svn info --show-item revision "$VICIDIAL_SOURCE")" == "$VICIDIAL_SVN_REVISION" ]] \
        || die "VICIdial checkout revision mismatch"
    [[ -z "$(svn status "$VICIDIAL_SOURCE")" ]] || die "VICIdial source checkout is not pristine"
    sha256_matches "$VICIDIAL_INSTALLER_SHA256" "$VICIDIAL_SOURCE/install.pl" \
        || die "VICIdial install.pl checksum mismatch"
    sha256_matches "$VICIDIAL_SCHEMA_SHA256" "$VICIDIAL_SOURCE/extras/MySQL_AST_CREATE_tables.sql" \
        || die "VICIdial schema checksum mismatch"
    sha256_matches "$VICIDIAL_SEED_SHA256" "$VICIDIAL_SOURCE/extras/first_server_install.sql" \
        || die "VICIdial first-server seed checksum mismatch"
    [[ "$(vicidial_tree_digest)" == "$VICIDIAL_TREE_SHA256" ]] \
        || die "VICIdial source tree checksum mismatch"
}

create_secrets() {
    local secret_dir
    secret_dir="$(dirname "$SECRETS_FILE")"

    if [[ "$MODE" == "check" ]]; then
        [[ -d "$secret_dir" ]] || die "Missing root-only installer secret directory: $secret_dir"
        [[ "$(stat -c '%U:%G:%a' "$secret_dir")" == "root:root:700" ]] \
            || die "$secret_dir must be mode 0700 root:root"
    else
        install -d -o root -g root -m 0700 "$secret_dir"
    fi

    if [[ ! -f "$SECRETS_FILE" ]]; then
        [[ "$MODE" == "install" ]] || die "Missing root-only installer secrets: $SECRETS_FILE"
        local db_cron db_custom admin phone ami server_conf disabled
        db_cron="$(openssl rand -hex 16)"
        db_custom="$(openssl rand -hex 16)"
        admin="$(openssl rand -hex 12)"
        phone="$(openssl rand -hex 12)"
        ami="$(openssl rand -hex 10)"
        server_conf="$(openssl rand -hex 12)"
        disabled="$(openssl rand -hex 16)"
        install_text "$SECRETS_FILE" 0600 root root <<EOF
VICI_DB_CRON_PASS='$db_cron'
VICI_DB_CUSTOM_PASS='$db_custom'
VICI_ADMIN_PASS='$admin'
VICI_PHONE_PASS='$phone'
VICI_AMI_PASS='$ami'
VICI_SERVER_CONF_SECRET='$server_conf'
VICI_DISABLED_SECRET='$disabled'
EOF
    fi

    [[ "$(stat -c '%U:%G:%a' "$SECRETS_FILE")" == "root:root:600" ]] \
        || die "$SECRETS_FILE must be mode 0600 root:root"
    # shellcheck disable=SC1090
    source "$SECRETS_FILE"
    local name value
    for name in VICI_DB_CRON_PASS VICI_DB_CUSTOM_PASS VICI_ADMIN_PASS \
        VICI_PHONE_PASS VICI_AMI_PASS VICI_SERVER_CONF_SECRET VICI_DISABLED_SECRET; do
        value="${!name:-}"
        [[ "$value" =~ ^[0-9a-f]{20,64}$ ]] || die "Malformed value for $name in $SECRETS_FILE"
        # The expanded value is intentionally the variable name.
        # shellcheck disable=SC2163
        export "$name"
    done
    ((${#VICI_AMI_PASS} <= 20)) || die "AMI secret exceeds the VICIdial schema limit"
}

file_contains_generated_secret() {
    local path="$1"
    python3 - "$path" <<'PY'
import os
from pathlib import Path
import sys
content = Path(sys.argv[1]).read_text(errors='replace')
names = (
    'VICI_DB_CRON_PASS', 'VICI_DB_CUSTOM_PASS', 'VICI_ADMIN_PASS',
    'VICI_PHONE_PASS', 'VICI_AMI_PASS', 'VICI_SERVER_CONF_SECRET',
    'VICI_DISABLED_SECRET',
)
raise SystemExit(0 if any(os.environ[name] in content for name in names) else 1)
PY
}

create_database() {
    local schema_sql="$VICIDIAL_SOURCE/extras/MySQL_AST_CREATE_tables.sql"
    local seed_sql="$VICIDIAL_SOURCE/extras/first_server_install.sql"
    local filtered_schema="${STATE_DIR}/schema-without-stock-grants.sql"
    local filtered_seed="${STATE_DIR}/first-server-${SERVER_IP}.sql"
    local database_exists

    database_exists="$(mariadb -N -B -e "SELECT COUNT(*) FROM information_schema.SCHEMATA WHERE SCHEMA_NAME='asterisk'")"
    if [[ "$database_exists" == "1" && ! -f "${STATE_DIR}/database-owned" ]]; then
        die "Database asterisk already exists and is not owned by this installer"
    fi

    if [[ "$database_exists" == "1" ]]; then
        log "Recreating the installer's incomplete asterisk database stage"
        mariadb -e 'DROP DATABASE asterisk'
    fi
    install -o root -g root -m 0600 /dev/null "${STATE_DIR}/database-owned"

    mariadb -e "CREATE DATABASE \`asterisk\` CHARACTER SET utf8mb3 COLLATE utf8mb3_unicode_ci"
    awk 'BEGIN {IGNORECASE=1} !/^[[:space:]]*GRANT[[:space:]]/ && !/^[[:space:]]*flush[[:space:]]+privileges/' \
        "$schema_sql" >"$filtered_schema"
    if grep -Eiq '^[[:space:]]*(GRANT|flush[[:space:]]+privileges)' "$filtered_schema"; then
        die "Stock grants remained in the filtered schema"
    fi
    mariadb asterisk <"$filtered_schema"

    sed "s/10\\.10\\.10\\.15/${SERVER_IP}/g" "$seed_sql" >"$filtered_seed"
    mariadb asterisk <"$filtered_seed"
    rm -f "$filtered_schema" "$filtered_seed"

    perl -MDBI - <<'PERL'
use strict;
use warnings;
my $dbh = DBI->connect(
    'DBI:mysql:database=mysql;mysql_socket=/run/mysqld/mysqld.sock',
    'root', '', {RaiseError => 1, PrintError => 0, AutoCommit => 1}
);
for my $account (['cron', $ENV{VICI_DB_CRON_PASS}], ['custom', $ENV{VICI_DB_CUSTOM_PASS}]) {
    my ($user, $password) = @$account;
    $dbh->do("DROP USER IF EXISTS " . $dbh->quote($user) . "\@'%'");
    $dbh->do("CREATE USER IF NOT EXISTS " . $dbh->quote($user) . "\@'localhost' IDENTIFIED BY " . $dbh->quote($password));
    $dbh->do("ALTER USER " . $dbh->quote($user) . "\@'localhost' IDENTIFIED BY " . $dbh->quote($password));
}
my $anonymous = $dbh->selectall_arrayref("SELECT User,Host FROM mysql.user WHERE User=''", {Slice => {}});
for my $row (@$anonymous) {
    $dbh->do("DROP USER IF EXISTS ''\@" . $dbh->quote($row->{Host}));
}
$dbh->do("GRANT RELOAD ON *.* TO 'cron'\@'localhost'");
$dbh->do("GRANT SELECT,INSERT,UPDATE,DELETE,CREATE TEMPORARY TABLES,LOCK TABLES,EXECUTE ON asterisk.* TO 'cron'\@'localhost'");
$dbh->do("GRANT SELECT,INSERT,UPDATE,DELETE,CREATE,DROP,INDEX,ALTER,CREATE TEMPORARY TABLES,LOCK TABLES,EXECUTE ON asterisk.* TO 'custom'\@'localhost'");
$dbh->do('FLUSH PRIVILEGES');
$dbh->disconnect;
PERL

    local table_count schema_version
    table_count="$(mariadb -N -B asterisk -e "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='asterisk'")"
    schema_version="$(mariadb -N -B asterisk -e 'SELECT db_schema_version FROM system_settings LIMIT 1')"
    ((table_count >= 340)) || die "VICIdial schema import produced only $table_count tables"
    [[ "$schema_version" == "$VICIDIAL_SCHEMA_VERSION" ]] \
        || die "VICIdial schema version is $schema_version, expected $VICIDIAL_SCHEMA_VERSION"
}

write_astguiclient_config() {
    getent group vicidial >/dev/null || groupadd --system vicidial
    id asterisk >/dev/null 2>&1 || useradd --system --home-dir /var/lib/asterisk --shell /usr/sbin/nologin --gid vicidial asterisk
    usermod -a -G vicidial www-data
    usermod -a -G vicidial asterisk

    install_text /etc/astguiclient.conf 0640 root vicidial <<EOF
# /etc/astguiclient.conf - generated by the pinned VICIdial lab installer
PATHhome => /usr/share/astguiclient
PATHlogs => /var/log/astguiclient
PATHagi => /var/lib/asterisk/agi-bin
PATHweb => /var/www/html
PATHsounds => /var/lib/asterisk/sounds
PATHmonitor => /var/spool/asterisk/monitor
PATHDONEmonitor => /var/spool/asterisk/monitorDONE
VARserver_ip => $SERVER_IP
VARDB_server => localhost
VARDB_database => asterisk
VARDB_user => cron
VARDB_pass => $VICI_DB_CRON_PASS
VARDB_custom_user => custom
VARDB_custom_pass => $VICI_DB_CUSTOM_PASS
VARDB_port => 3306
VARCS_server => 127.0.0.1
VARCS_database => asterisk_coldstorage
VARCS_user => disabled
VARCS_pass => $VICI_DISABLED_SECRET
VARCS_port => 3306
VARactive_keepalives => 123456
VARasterisk_version => 20.X
VARFTP_host => 127.0.0.1
VARFTP_user => disabled
VARFTP_pass => $VICI_DISABLED_SECRET
VARFTP_port => 21
VARFTP_dir => RECORDINGS
VARHTTP_path => https://$PUBLIC_HOST/RECORDINGS
VARREPORT_host => 127.0.0.1
VARREPORT_user => disabled
VARREPORT_pass => $VICI_DISABLED_SECRET
VARREPORT_port => 21
VARREPORT_dir => REPORTS
VARfastagi_log_min_servers => 3
VARfastagi_log_max_servers => 16
VARfastagi_log_min_spare_servers => 2
VARfastagi_log_max_spare_servers => 8
VARfastagi_log_max_requests => 1000
VARfastagi_log_checkfordead => 30
VARfastagi_log_checkforwait => 60
ExpectedDBSchema => 1736
KhompEnabled => 0
EOF
}

install_vicidial_runtime() {
    local install_log="${STATE_DIR}/install-pl.log" install_rc
    install -o root -g root -m 0600 /dev/null "${STATE_DIR}/webroot-owned"
    write_astguiclient_config
    install -o root -g root -m 0600 /dev/null "$install_log"
    pushd "$VICIDIAL_SOURCE" >/dev/null
    if perl install.pl --no-prompt --copy_sample_conf_files >"$install_log" 2>&1; then
        install_rc=0
    else
        install_rc=$?
    fi
    popd >/dev/null
    if file_contains_generated_secret "$install_log"; then
        install -o root -g root -m 0600 /dev/null "$install_log"
        die "VICIdial install.pl attempted to write a generated secret to its log; the log was sanitized"
    fi
    ((install_rc == 0)) || die "VICIdial install.pl failed; inspect root-only $install_log"

    [[ -x /usr/share/astguiclient/ADMIN_keepalive_ALL.pl ]] \
        || die "VICIdial runtime was not installed"
    [[ -f /var/www/html/vicidial/admin.php ]] || die "VICIdial web runtime was not installed"
    [[ -x /var/lib/asterisk/agi-bin/agi-DID_route.agi ]] || die "VICIdial AGI runtime was not installed"

    # install.pl rewrites this file, so enforce the intended final owner/mode.
    chown root:vicidial /etc/astguiclient.conf
    chmod 0640 /etc/astguiclient.conf
}

apply_procps_compatibility_overlay() {
    local old='/bin/ps -o "%p %a" --no-headers -A'
    local new='/bin/ps -ww -o pid= -o args= -A'
    local files=(ADMIN_keepalive_ALL.pl AST_VDauto_dial.pl AST_VDremote_agents.pl AST_manager_send.pl)
    local expected=(3 1 1 1)
    local hashes=(
        3b33cd042f2d1b3bde157b19ff54fc5d8a05438c2c04e15c7fdc9f5a32399def
        52fd19c68a88526543813e82376012360a433f6af1cd80ed808cc294af9a0b14
        5586555c54397e4ec6771384b85a960950891192653c6fe5c73eaceb0d7ee609
        97c094a411b40665c69562dbd3fa2e23c76dfefa7743fb359758d5001d1b6e0e
    )
    local i path old_count new_count

    install -d -o root -g root -m 0755 "$PATCH_DIR"
    install_text "$PATCH_DIR/ubuntu-procps-wide-r3968.patch" 0644 root root <<'PATCH'
--- a/bin/ADMIN_keepalive_ALL.pl
+++ b/bin/ADMIN_keepalive_ALL.pl
@@ -702,7 +702,7 @@
 	#	@psoutput = `ps -f -C AST_updat* --no-headers`;
 	#	@psoutput = `/bin/ps -f --no-headers -A`;
 	#	@psoutput = `/bin/ps -o pid,args -A`; ### use this one for FreeBSD
-	@psoutput = `/bin/ps -o "%p %a" --no-headers -A`;
+	@psoutput = `/bin/ps -ww -o pid= -o args= -A`;
 
 	$i=0;
 	foreach (@psoutput)
@@ -816,7 +816,7 @@
 		#	@psoutput = `ps -f -C AST_updat* --no-headers`;
 		#	@psoutput = `/bin/ps -f --no-headers -A`;
 		#	@psoutput = `/bin/ps -o pid,args -A`; ### use this one for FreeBSD
-		@psoutput = `/bin/ps -o "%p %a" --no-headers -A`;
+		@psoutput = `/bin/ps -ww -o pid= -o args= -A`;
 
 		$i=0;
 		foreach (@psoutput)
@@ -883,7 +883,7 @@
 		#	@psoutput = `ps -f -C AST_updat* --no-headers`;
 		#	@psoutput = `/bin/ps -f --no-headers -A`;
 		#	@psoutput = `/bin/ps -o pid,args -A`; ### use this one for FreeBSD
-		@psoutput2 = `/bin/ps -o "%p %a" --no-headers -A`;
+		@psoutput2 = `/bin/ps -ww -o pid= -o args= -A`;
 		$i=0;
 		foreach (@psoutput2)
 			{
--- a/bin/AST_VDauto_dial.pl
+++ b/bin/AST_VDauto_dial.pl
@@ -5246,7 +5246,7 @@
 				&get_time_now;
 
 			#@psoutput = `/bin/ps -f --no-headers -A`;
-			@psoutput = `/bin/ps -o "%p %a" --no-headers -A`;
+			@psoutput = `/bin/ps -ww -o pid= -o args= -A`;
 
 			$running_listen = 0;
 
--- a/bin/AST_VDremote_agents.pl
+++ b/bin/AST_VDremote_agents.pl
@@ -617,7 +617,7 @@
 				}
 
 			#@psoutput = `/bin/ps -f --no-headers -A`;
-			@psoutput = `/bin/ps -o "%p %a" --no-headers -A`;
+			@psoutput = `/bin/ps -ww -o pid= -o args= -A`;
 
 			$running_listen = 0;
 
--- a/bin/AST_manager_send.pl
+++ b/bin/AST_manager_send.pl
@@ -313,7 +313,7 @@
 			print nowDate() . " checking to see if listener is dead |$sendonlyone|$running_listen|$endless_loop|$processed_actions|\n" if($COUNTER_OUTPUT or $DB);
 			$processed_actions=0;
 			#my @psoutput = `/bin/ps -f --no-headers -A`;
-			my @psoutput = `/bin/ps -o "%p %a" --no-headers -A`;
+			my @psoutput = `/bin/ps -ww -o pid= -o args= -A`;
 			foreach my $line (@psoutput)
 				{
 				chomp($line);
PATCH
    sha256_matches "$PROCPS_PATCH_SHA256" "$PATCH_DIR/ubuntu-procps-wide-r3968.patch" \
        || die "Embedded procps compatibility patch checksum mismatch"

    for i in "${!files[@]}"; do
        path="/usr/share/astguiclient/${files[$i]}"
        [[ -f "$path" ]] || die "Runtime file missing for procps patch: $path"
        old_count="$( { grep -oF "$old" "$path" || true; } | wc -l)"
        new_count="$( { grep -oF "$new" "$path" || true; } | wc -l)"
        if ((old_count == expected[i] && new_count == 0)); then
            install -o root -g root -m 0755 "$path" "$PATCH_DIR/${files[$i]}.upstream-r3968"
            OLD_PS="$old" NEW_PS="$new" perl -0pi -e 's/\Q$ENV{OLD_PS}\E/$ENV{NEW_PS}/g' "$path"
        elif ! ((old_count == 0 && new_count == expected[i])); then
            die "Unexpected procps call count in $path (old=$old_count new=$new_count)"
        fi
        sha256_matches "${hashes[$i]}" "$path" || die "Patched runtime hash mismatch: $path"
        PERL5LIB=/usr/share/astguiclient/libs perl -c "$path" >/dev/null
    done

    [[ -z "$(svn status "$VICIDIAL_SOURCE")" ]] \
        || die "Runtime compatibility overlay modified the pristine SVN checkout"
}

apply_asterisk20_local_optimize_overlay() {
    local runtime="/var/lib/asterisk/agi-bin/agi-VDAD_local_optimize.agi"
    local source="$VICIDIAL_SOURCE/agi/agi-VDAD_local_optimize.agi"
    local backup="$PATCH_DIR/agi-VDAD_local_optimize.agi.upstream-r3968"
    local patch_file="$PATCH_DIR/asterisk20-local-optimize-r3968.patch"

    install -d -o root -g root -m 0755 "$PATCH_DIR"
    install_text "$patch_file" 0644 root root <<'PATCH'
--- a/agi-VDAD_local_optimize.agi
+++ b/agi-VDAD_local_optimize.agi
@@ -116,6 +116,39 @@
 	}
 $sthA->finish();
 
+# Asterisk 20 can assign a new Local-channel uniqueid between the originate
+# event and this optimization leg.  Its AMI channel snapshot can also arrive
+# after this AGI starts.  The caller code remains unique per VICIdial
+# originate, so poll briefly by that validated identity only when the original
+# caller-code-plus-uniqueid lookup found nothing.  GROUP BY rejects duplicate
+# event rows while LIMIT 2 lets an ambiguous destination fail closed.
+my $fallback_name = $connected_line_name;
+if (length($fallback_name) < 1) {$fallback_name = $cid_name;}
+if ( ($sthArows < 1) && ($fallback_name =~ /^[A-Za-z0-9_-]{1,30}$/) )
+	{
+	my $fallback_attempt = 0;
+	while ( ($sthArows < 1) && ($fallback_attempt < 30) )
+		{
+		$fallback_attempt++;
+		$stmtA = "SELECT dest_channel FROM $cid_channels_recent where (caller_id_name = '$fallback_name' or connected_line_name = '$fallback_name') and dest_channel != '' and call_date > '$SQL2mindate' GROUP BY dest_channel ORDER BY MAX(call_date) DESC LIMIT 2";
+		$sthA = $dbhA->prepare($stmtA) or die "preparing: ",$dbhA->errstr;
+		$sthA->execute or die "executing caller-code fallback: ", $dbhA->errstr;
+		$sthArows=$sthA->rows;
+		if ($sthArows == 1)
+			{
+			my @aryA = $sthA->fetchrow_array;
+			$dest_channel = $aryA[0];
+			}
+		elsif ($sthArows > 1)
+			{
+			print STDERR "AMBIGUOUS DestChannel caller-code fallback|$sthArows|\n";
+			}
+		$sthA->finish();
+		if ( ($sthArows < 1) && ($fallback_attempt < 30) )
+			{usleep(100*1000);}
+		}
+	}
+
 if ( $dest_channel ne "" ) 
 	{
 	print STDERR "$sthArows|$dest_channel\n";
PATCH
    sha256_matches "$LOCAL_OPTIMIZE_PATCH_SHA256" "$patch_file" \
        || die "Embedded Asterisk 20 local-channel optimizer patch checksum mismatch"
    sha256_matches "$LOCAL_OPTIMIZE_UPSTREAM_SHA256" "$source" \
        || die "Unexpected pristine local-channel optimizer source hash"

    if [[ ! -f "$backup" ]]; then
        install -o root -g root -m 0755 "$source" "$backup"
    fi
    sha256_matches "$LOCAL_OPTIMIZE_UPSTREAM_SHA256" "$backup" \
        || die "Local-channel optimizer upstream backup hash mismatch"
    [[ -f "$runtime" ]] || die "Runtime local-channel optimizer is missing"

    if sha256_matches "$LOCAL_OPTIMIZE_UPSTREAM_SHA256" "$runtime"; then
        patch -d "$(dirname "$runtime")" -p1 --forward --batch <"$patch_file"
    elif ! sha256_matches "$LOCAL_OPTIMIZE_RUNTIME_SHA256" "$runtime"; then
        die "Unexpected runtime local-channel optimizer hash"
    fi

    sha256_matches "$LOCAL_OPTIMIZE_RUNTIME_SHA256" "$runtime" \
        || die "Patched runtime local-channel optimizer hash mismatch"
    [[ "$(stat -c '%a %U:%G' "$runtime")" == "755 root:root" ]] \
        || die "Patched runtime local-channel optimizer ownership or mode mismatch"
    PERL5LIB=/usr/share/astguiclient/libs perl -c "$runtime" >/dev/null
    [[ -z "$(svn status "$VICIDIAL_SOURCE")" ]] \
        || die "Asterisk 20 runtime overlay modified the pristine SVN checkout"
}

create_tls_certificate() {
    local cert_dir="/etc/ssl/vicidial-lab" san
    install -d -o root -g root -m 0700 "$cert_dir"
    if is_ipv4 "$PUBLIC_HOST"; then
        san="IP:${PUBLIC_HOST}"
    else
        san="DNS:${PUBLIC_HOST}"
    fi

    if [[ ! -s "$cert_dir/server.key" || ! -s "$cert_dir/server.crt" ]]; then
        openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 365 \
            -subj "/CN=${PUBLIC_HOST}" \
            -addext "subjectAltName=${san}" \
            -addext 'basicConstraints=critical,CA:FALSE' \
            -addext 'keyUsage=critical,digitalSignature,keyEncipherment' \
            -addext 'extendedKeyUsage=serverAuth' \
            -keyout "$cert_dir/server.key" \
            -out "$cert_dir/server.crt" >/dev/null 2>&1
    fi
    chown root:root "$cert_dir/server.key" "$cert_dir/server.crt"
    chmod 0600 "$cert_dir/server.key"
    chmod 0644 "$cert_dir/server.crt"
    openssl x509 -in "$cert_dir/server.crt" -noout -checkend 86400 >/dev/null \
        || die "Generated TLS certificate is invalid or expires too soon"
}

configure_asterisk() {
    local generated
    create_tls_certificate
    install -d -o root -g vicidial -m 2770 \
        /var/log/astguiclient \
        /var/spool/asterisk/monitor \
        /var/spool/asterisk/monitorDONE \
        /var/lib/asterisk/default \
        /var/lib/asterisk/mohmp3 \
        /var/lib/asterisk/quiet-mp3
    install -d -o root -g root -m 0755 /etc/asterisk

    cp -f /usr/share/asterisk/moh/*.gsm /var/lib/asterisk/default/
    cp -f /usr/share/asterisk/moh/*.gsm /var/lib/asterisk/mohmp3/
    cp -f /usr/share/asterisk/moh/*.gsm /var/lib/asterisk/quiet-mp3/
    chown -R root:vicidial /var/lib/asterisk/default /var/lib/asterisk/mohmp3 /var/lib/asterisk/quiet-mp3
    find /var/lib/asterisk/default /var/lib/asterisk/mohmp3 /var/lib/asterisk/quiet-mp3 -type d -exec chmod 2770 {} +
    find /var/lib/asterisk/default /var/lib/asterisk/mohmp3 /var/lib/asterisk/quiet-mp3 -type f -exec chmod 0640 {} +

    install_text /etc/asterisk/manager.conf 0640 root vicidial <<EOF
[general]
enabled = yes
port = 5038
bindaddr = 127.0.0.1
timestampevents = yes

[cron]
secret = $VICI_AMI_PASS
read = system,call,log,verbose,command,agent,user,originate
write = system,call,log,verbose,command,agent,user,originate

[updatecron]
secret = $VICI_AMI_PASS
read = command,reporting
write = command,reporting
eventfilter=Event: CoreShowChannel

[listencron]
secret = $VICI_AMI_PASS
read = system,call,log,verbose,command,agent,user,dtmf
write = command
eventfilter=Event: Shutdown
eventfilter=Event: DTMFBegin
eventfilter=Event: DTMFEnd
eventfilter=Event: NewCallerid
eventfilter=Event: Newstate
eventfilter=Event: Hangup
eventfilter=!Event: HangupRequest
eventfilter=Event: PeerStatus
eventfilter=Event: SIPRTPDisconnect
eventfilter=Event: PeerRegistered
eventfilter=Event: SIPCriticalTimeout

[sendcron]
secret = $VICI_AMI_PASS
read = command
write = system,call,log,verbose,command,agent,user,originate

[sipcron]
secret = $VICI_AMI_PASS
read = call
write = command
eventfilter=Event: SIPInvite
eventfilter=Event: SIPResponse

[confcron]
secret = $VICI_AMI_PASS
read = command,reporting
write = command,reporting
eventfilter=Event: Meetme
eventfilter=Event: Confbridge
EOF

    install_text /etc/asterisk/http.conf 0644 root root <<'EOF'
[general]
servername=Asterisk
enabled=yes
bindaddr=127.0.0.1
bindport=8088
enable_static=no
enable_status=no
tlsenable=yes
tlsbindaddr=127.0.0.1:8089
tlscertfile=/etc/ssl/vicidial-lab/server.crt
tlsprivatekey=/etc/ssl/vicidial-lab/server.key
tlsdisablev1=yes
tlsdisablev11=yes
tlsservercipherorder=yes
EOF

    install_text /etc/asterisk/rtp.conf 0644 root root <<'EOF'
[general]
rtpstart=10000
rtpend=10100
icesupport=true
strictrtp=yes
EOF

    install_text /etc/asterisk/pjsip.conf 0644 root root <<EOF
[global]
type = global
contact_expiration_check_interval = 30
debug = no
default_from_user = Asterisk
default_realm = Asterisk
endpoint_identifier_order = ip,username,anonymous
keep_alive_interval = 90
send_contact_status_on_update_registration = yes
user_agent = Asterisk

[transport-udp]
type = transport
protocol = udp
bind = 0.0.0.0:5061
external_media_address = $PUBLIC_HOST
external_signaling_address = $PUBLIC_HOST
local_net = 192.168.0.0/16
local_net = 10.0.0.0/8
local_net = 172.16.0.0/12
local_net = 169.254.0.0/16
tos = cs3

[transport-wss]
type = transport
protocol = wss
bind = 0.0.0.0

#include "pjsip-vicidial.conf"
EOF

    install_text /etc/asterisk/pjsip_wizard.conf 0644 root root <<'EOF'
; VICIdial database-generated PJSIP wizard objects
#include "pjsip_wizard-vicidial.conf"
EOF

    install_text /etc/asterisk/modules.conf 0644 root root <<'EOF'
[modules]
autoload=yes
noload=chan_alsa.so
noload=chan_console.so
noload=res_hep.so
noload=res_hep_pjsip.so
noload=res_hep_rtcp.so
noload=app_voicemail_imap.so
noload=app_voicemail_odbc.so
noload=cel_sqlite3_custom.so
noload=cdr_sqlite3_custom.so
noload=cdr_custom.so
noload=cel_custom.so
noload=res_phoneprov.so
noload=res_pjsip_phoneprov_provider.so
EOF

    if grep -Eq '^[[:space:]]*websocket_enabled[[:space:]]*=' /etc/asterisk/sip.conf; then
        sed -Ei 's/^[[:space:]]*websocket_enabled[[:space:]]*=.*/websocket_enabled=false/' /etc/asterisk/sip.conf
    else
        printf '\nwebsocket_enabled=false\n' >>/etc/asterisk/sip.conf
    fi

    for generated in extensions-vicidial.conf sip-vicidial.conf iax-vicidial.conf \
        pjsip-vicidial.conf pjsip_wizard-vicidial.conf voicemail-vicidial.conf \
        meetme-vicidial.conf musiconhold-vicidial.conf; do
        [[ -e "/etc/asterisk/$generated" ]] || install -o root -g root -m 0644 /dev/null "/etc/asterisk/$generated"
    done
}

configure_vicidial_database_runtime() {
    export VICI_SERVER_IP="$SERVER_IP"
    export VICI_PUBLIC_HOST="$PUBLIC_HOST"
    VICI_LOCAL_GMT="$(vicidial_local_gmt)"
    export VICI_LOCAL_GMT
    perl -MDBI - <<'PERL'
use strict;
use warnings;
my $dbh = DBI->connect(
    'DBI:mysql:database=asterisk;mysql_socket=/run/mysqld/mysqld.sock',
    'root', '', {RaiseError => 1, PrintError => 0, AutoCommit => 1}
);
my $ip = $ENV{VICI_SERVER_IP};
my $host = $ENV{VICI_PUBLIC_HOST};
my $wss = "wss://$host/ws";
my $webphone = "https://$host/viciphone/viciphone.php";
my $template = <<'TEMPLATE';
aor/max_contacts=1
aor/remove_existing=yes
aor/maximum_expiration=3600
aor/minimum_expiration=60
aor/default_expiration=120
aor/qualify_frequency=15
endpoint/context=default
endpoint/dtmf_mode=rfc4733
endpoint/trust_id_inbound=no
endpoint/send_rpid=yes
endpoint/inband_progress=no
endpoint/tos_audio=ef
endpoint/language=en
endpoint/rtp_symmetric=yes
endpoint/rewrite_contact=yes
endpoint/rtp_timeout=60
endpoint/use_ptime=yes
endpoint/moh_suggest=default
endpoint/direct_media=no
endpoint/webrtc=yes
TEMPLATE

$dbh->do('DELETE FROM servers');
$dbh->do(q{
    INSERT INTO servers SET
      server_id='VICI1', server_description='VICIdial single-node lab', server_ip=?, active='Y',
      asterisk_version=?, telnet_host='127.0.0.1', telnet_port=5038,
      ASTmgrUSERNAME='cron', ASTmgrSECRET=?, ASTmgrUSERNAMEupdate='updatecron',
      ASTmgrUSERNAMElisten='listencron', ASTmgrUSERNAMEsend='sendcron',
      active_asterisk_server='Y', generate_vicidial_conf='Y', rebuild_conf_files='Y',
      rebuild_music_on_hold='Y', active_agent_login_server='Y', conf_secret=?,
      external_server_ip=?, web_socket_url=?, external_web_socket_url=?,
      conf_engine='MEETME', svn_revision=?, local_gmt=?
}, undef, $ip, '20.20.1', $ENV{VICI_AMI_PASS}, $ENV{VICI_SERVER_CONF_SECRET},
    $host, $wss, $wss, 3968, $ENV{VICI_LOCAL_GMT});

$dbh->do('UPDATE server_updater SET server_ip=?', undef, $ip);
$dbh->do('UPDATE conferences SET server_ip=?', undef, $ip);

$dbh->do(q{
    INSERT INTO vicidial_conf_templates
      (template_id,template_name,template_contents,user_group)
    VALUES ('WEBRTC_PJSIP','WebRTC PJSIP endpoint',?,'---ALL---')
    ON DUPLICATE KEY UPDATE template_name=VALUES(template_name),
      template_contents=VALUES(template_contents), user_group=VALUES(user_group)
}, undef, $template);

$dbh->do('DELETE FROM phones');
$dbh->do(q{
    INSERT INTO phones
      (extension,dialplan_number,voicemail_id,phone_ip,computer_ip,server_ip,
       login,pass,status,active,phone_type,fullname,company,protocol,template_id,
       phone_context,conf_secret,is_webphone,use_external_server_ip,codecs_list,
       webphone_debug,webphone_settings,ASTmgrUSERNAME,ASTmgrSECRET)
    VALUES
      ('1001','1001','1001','','',?,'1001',?,'ACTIVE','Y','PJSIP',
       'Lab agent phone','LAB','PJSIP','WEBRTC_PJSIP','default',?,'Y','N','ulaw',
       'N','VICIPHONE_SETTINGS','cron',?)
}, undef, $ip, $ENV{VICI_PHONE_PASS}, $ENV{VICI_PHONE_PASS}, $ENV{VICI_AMI_PASS});
$dbh->do("UPDATE phones SET local_gmt=? WHERE extension='1001'", undef, $ENV{VICI_LOCAL_GMT});

my ($settings_rows) = $dbh->selectrow_array('SELECT COUNT(*) FROM system_settings');
die "system_settings has no seed row\n" unless $settings_rows;
$dbh->do(q{
    UPDATE system_settings SET
      default_webphone='1', webphone_url=?, allowed_sip_stacks='SIP_and_PJSIP',
      active_voicemail_server=?, default_phone_registration_password=?,
      default_phone_login_password=?, default_server_password=?,
      webroot_writable='0', pass_hash_enabled='0', svn_revision=?
}, undef, $webphone, $ip, $ENV{VICI_PHONE_PASS}, $ENV{VICI_PHONE_PASS},
    $ENV{VICI_SERVER_CONF_SECRET}, 3968);
$dbh->do('UPDATE system_settings SET default_local_gmt=?', undef, $ENV{VICI_LOCAL_GMT});
$dbh->do("DELETE FROM vicidial_server_carriers WHERE carrier_id IN ('OLD_SIPEXAMPLE','OLD_IAXEXAMPLE')");
$dbh->do(q{
    UPDATE vicidial_settings_containers
    SET container_entry=REPLACE(container_entry,'conf_secret => test',CONCAT('conf_secret => ',?))
    WHERE container_id='PHONE_DEFAULTS'
}, undef, $ENV{VICI_PHONE_PASS});
$dbh->do(q{
    UPDATE vicidial_settings_containers
    SET container_entry=REPLACE(container_entry,'local_gmt => -5.00',CONCAT('local_gmt => ',?))
    WHERE container_id='PHONE_DEFAULTS'
}, undef, $ENV{VICI_LOCAL_GMT});

$dbh->do(q{
    UPDATE vicidial_users SET pass=?, active='N', force_change_password='N'
    WHERE user <> '6666'
}, undef, $ENV{VICI_DISABLED_SECRET});
my $updated = $dbh->do(q{
    UPDATE vicidial_users SET pass=?, active='Y', phone_login='1001', phone_pass=?,
      force_change_password='N', failed_login_count=0, failed_login_attempts_today=0,
      failed_login_count_today=0
    WHERE user='6666'
}, undef, $ENV{VICI_ADMIN_PASS}, $ENV{VICI_PHONE_PASS});
die "stock admin user 6666 was not found\n" unless defined $updated;

$dbh->disconnect;
PERL
}

install_viciphone() {
    local patch_file="${STATE_DIR}/viciphone-hardening.patch"
    if [[ -e "$VICIPHONE_SOURCE" && ! -d "$VICIPHONE_SOURCE/.git" ]]; then
        die "$VICIPHONE_SOURCE exists but is not the pinned Git checkout"
    fi
    if [[ ! -d "$VICIPHONE_SOURCE/.git" ]]; then
        git clone "$VICIPHONE_REPOSITORY" "$VICIPHONE_SOURCE"
    fi
    git -C "$VICIPHONE_SOURCE" fetch --tags --prune origin
    git -C "$VICIPHONE_SOURCE" checkout --detach "$VICIPHONE_COMMIT"
    [[ "$(git -C "$VICIPHONE_SOURCE" rev-parse HEAD)" == "$VICIPHONE_COMMIT" ]] \
        || die "VICIphone commit mismatch"
    [[ -z "$(git -C "$VICIPHONE_SOURCE" status --porcelain)" ]] \
        || die "VICIphone source checkout is not pristine"
    sha256_matches "$VICIPHONE_UPSTREAM_PHP_SHA256" "$VICIPHONE_SOURCE/src/viciphone.php" \
        || die "VICIphone upstream PHP checksum mismatch"

    if [[ -e "$VICIPHONE_WEBROOT" && ! -f "${STATE_DIR}/viciphone-webroot-owned" ]]; then
        die "$VICIPHONE_WEBROOT already exists and is not owned by this installer"
    fi
    install -o root -g root -m 0600 /dev/null "${STATE_DIR}/viciphone-webroot-owned"
    mkdir -p "$VICIPHONE_WEBROOT"
    rsync -a --delete "$VICIPHONE_SOURCE/src/" "$VICIPHONE_WEBROOT/"

    install_text "$patch_file" 0600 root root <<'PATCH'
--- a/viciphone.php
+++ b/viciphone.php
@@ -1,7 +1,7 @@
 <?php
 
 // Enable to enable the debug access log 
-$debug_access_log = true;
+$debug_access_log = false;
 
 // GET / POST Options
 // the phone login used as the auth_user
@@ -72,7 +72,12 @@
 	$log_string .= $_SERVER['HTTP_USER_AGENT'];
 }
 $log_string .= "\t";
-$log_string .= get_browser(null,true);
+if ( $debug_access_log && ini_get('browscap') ) {
+	$browser_details = get_browser(null,true);
+	if ( is_array($browser_details) ) {
+		$log_string .= json_encode($browser_details);
+	}
+}
 $log_string .= "\n";
 
 if ( $debug_access_log ) {
PATCH
    patch --batch --forward -d "$VICIPHONE_WEBROOT" -p1 <"$patch_file"
    rm -f "$patch_file"

    chown -R root:root "$VICIPHONE_WEBROOT"
    find "$VICIPHONE_WEBROOT" -type d -exec chmod 0755 {} +
    find "$VICIPHONE_WEBROOT" -type f -exec chmod 0644 {} +
    sha256_matches "$VICIPHONE_DEPLOYED_PHP_SHA256" "$VICIPHONE_WEBROOT/viciphone.php" \
        || die "Hardened VICIphone PHP checksum mismatch"
    [[ "$(viciphone_tree_digest)" == "$VICIPHONE_DEPLOYED_TREE_SHA256" ]] \
        || die "Hardened VICIphone web tree checksum mismatch"
}

configure_apache() {
    local php_conf_dir
    php_conf_dir="$(php_apache_conf_dir)"
    [[ -d "$php_conf_dir" ]] || die "Apache PHP configuration directory is missing: $php_conf_dir"
    install_text "$php_conf_dir/99-vicidial.ini" 0644 root root <<EOF
date.timezone=$TIMEZONE_NAME
memory_limit=128M
max_execution_time=300
max_input_vars=10000
post_max_size=64M
upload_max_filesize=64M
display_errors=Off
log_errors=On
session.cookie_httponly=1
session.cookie_secure=1
session.cookie_samesite=Lax
expose_php=Off
EOF

    install_text /etc/apache2/conf-available/vicidial-hardening.conf 0644 root root <<'EOF'
ServerTokens Prod
ServerSignature Off
TraceEnable Off
EOF

    install_text /etc/apache2/sites-available/vicidial-lab.conf 0644 root root <<EOF
<VirtualHost *:80>
    ServerName $PUBLIC_HOST
    Redirect permanent / https://$PUBLIC_HOST/
</VirtualHost>

<VirtualHost *:443>
    ServerName $PUBLIC_HOST
    DocumentRoot /var/www/html
    SSLEngine on
    SSLCertificateFile /etc/ssl/vicidial-lab/server.crt
    SSLCertificateKeyFile /etc/ssl/vicidial-lab/server.key
    SSLProtocol -all +TLSv1.2 +TLSv1.3
    SSLSessionTickets Off
    Header always set X-Content-Type-Options "nosniff"
    Header always set X-Frame-Options "SAMEORIGIN"
    Header always set Referrer-Policy "same-origin"
    ProxyRequests Off
    ProxyPass "/ws" "ws://127.0.0.1:8088/ws" retry=0 timeout=3600
    ProxyPassReverse "/ws" "ws://127.0.0.1:8088/ws"
    SetEnvIf Request_URI "^/viciphone/" sensitive_request
    SetEnvIf Request_URI "^/RECORDINGS/" sensitive_request
    RedirectMatch 302 ^/$ /vicidial/admin.php

    <Directory /var/www/html>
        Options -Indexes +FollowSymLinks
        AllowOverride None
        Require all granted
    </Directory>
    <Directory /var/www/html/agc>
        Options -Indexes +FollowSymLinks +ExecCGI
        AddHandler cgi-script .pl .cgi
        Require all granted
    </Directory>
    <Directory /var/www/html/vicidial>
        Options -Indexes +FollowSymLinks +ExecCGI
        AddHandler cgi-script .pl .cgi
        Require all granted
    </Directory>
    <Directory /var/www/html/viciphone>
        Options -Indexes +FollowSymLinks
        AllowOverride None
        Require all granted
        <Files "viciphone.php">
            Header always set Cache-Control "no-store, private"
            Header always set Pragma "no-cache"
        </Files>
        <FilesMatch "^(vp_int_example|vp_interpreter)\.php$">
            Require all denied
        </FilesMatch>
    </Directory>
    <Directory /var/www/html/viciphone/debug>
        Require all denied
    </Directory>
    Alias /RECORDINGS/ "/var/spool/asterisk/monitorDONE/"
    <Directory "/var/spool/asterisk/monitorDONE">
        Options -Indexes +MultiViews
        AllowOverride None
        Require all granted
        <FilesMatch "\.php$">
            Require all denied
        </FilesMatch>
        <Files "*.mp3">
            ForceType application/forcedownload
        </Files>
        php_admin_value engine Off
    </Directory>
    ErrorLog \${APACHE_LOG_DIR}/vicidial_error.log
    CustomLog \${APACHE_LOG_DIR}/vicidial_access.log combined env=!sensitive_request
</VirtualHost>
EOF

    a2enmod ssl headers cgi rewrite proxy proxy_http proxy_wstunnel setenvif >/dev/null
    a2enconf vicidial-hardening >/dev/null
    a2disconf other-vhosts-access-log >/dev/null 2>&1 || true
    a2dissite 000-default default-ssl >/dev/null 2>&1 || true
    a2ensite vicidial-lab >/dev/null
    apache2ctl configtest
    systemctl enable apache2 >/dev/null
    systemctl restart apache2
}

harden_runtime_permissions() {
    local writable
    chown -R root:root /var/www/html
    find /var/www/html -xdev -type d -exec chmod 0755 {} +
    find /var/www/html -xdev -type f -perm /0111 -exec chmod 0755 {} +
    find /var/www/html -xdev -type f ! -perm /0111 -exec chmod 0644 {} +

    for writable in \
        /var/www/html/vicidial/agent_reports \
        /var/www/html/vicidial/ploticus \
        /var/www/html/vicidial/server_reports; do
        install -d -o www-data -g vicidial -m 2770 "$writable"
        chown -R www-data:vicidial "$writable"
        find "$writable" -type d -exec chmod 2770 {} +
        find "$writable" -type f -exec chmod 0660 {} +
    done

    chown -R root:root "$VICIPHONE_WEBROOT"
    find "$VICIPHONE_WEBROOT" -type d -exec chmod 0755 {} +
    find "$VICIPHONE_WEBROOT" -type f -exec chmod 0644 {} +
    chown -R root:vicidial /var/log/astguiclient /var/spool/asterisk/monitor /var/spool/asterisk/monitorDONE
    find /var/log/astguiclient /var/spool/asterisk/monitor /var/spool/asterisk/monitorDONE -type d -exec chmod 2770 {} +
    find /var/log/astguiclient /var/spool/asterisk/monitor /var/spool/asterisk/monitorDONE -type f -exec chmod 0660 {} +

    # Legacy PHP already requires www-data in the vicidial group to read its
    # root-owned runtime configuration.  A matching named-user ACL takes
    # precedence over that group membership here, making the completed
    # recording tree read-only to Apache while denying spool-parent listing.
    setfacl -m u:www-data:--x /var/spool/asterisk
    find /var/spool/asterisk/monitorDONE -type d \
        -exec setfacl -m u:www-data:r-x -m d:u:www-data:r-x {} +
    find /var/spool/asterisk/monitorDONE -type f \
        -exec setfacl -m u:www-data:r-- {} +
    chown root:vicidial /etc/astguiclient.conf /etc/asterisk/manager.conf
    chmod 0640 /etc/astguiclient.conf /etc/asterisk/manager.conf
    chmod 0600 /etc/ssl/vicidial-lab/server.key "$SECRETS_FILE"
}

finalize_readonly_webroot_compatibility() {
    local transient_auth_file="/var/www/html/vicidial/project_auth_entries.txt"
    local cleanup_sentinel="/var/www/html/vicidial/old_clear"

    mariadb asterisk -e "UPDATE system_settings SET webroot_writable='0'"
    if [[ -e "$transient_auth_file" ]]; then
        [[ -f "$transient_auth_file" && ! -s "$transient_auth_file" ]] \
            || die "$transient_auth_file is not the expected empty installer artifact"
        rm -f "$transient_auth_file"
    fi
    [[ ! -e "$cleanup_sentinel" || -f "$cleanup_sentinel" ]] \
        || die "$cleanup_sentinel exists but is not a regular file"
    install_text "$cleanup_sentinel" 0644 root root <<'EOF'
1
EOF
}

configure_supervision() {
    install_text /etc/cron.d/vicidial 0644 root root <<'EOF'
MAILTO=""
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
PERL5LIB=/usr/share/astguiclient/libs

* * * * * root /usr/share/astguiclient/ADMIN_keepalive_ALL.pl >/dev/null 2>&1
* * * * * root /usr/share/astguiclient/AST_conf_update.pl >/dev/null 2>&1
* * * * * root /usr/share/astguiclient/AST_manager_kill_hung_congested.pl >/dev/null 2>&1
* * * * * root /usr/share/astguiclient/AST_vm_update.pl >/dev/null 2>&1
*/2 * * * * root /usr/share/astguiclient/AST_VDhopper.pl -q >/dev/null 2>&1
0,3,6,9,12,15,18,21,24,27,30,33,36,39,42,45,48,51,54,57 * * * * root /usr/share/astguiclient/AST_CRON_audio_1_move_mix.pl --MIX --HTTPS >/dev/null 2>&1
0,3,6,9,12,15,18,21,24,27,30,33,36,39,42,45,48,51,54,57 * * * * root /usr/share/astguiclient/AST_CRON_audio_1_move_VDonly.pl --HTTPS >/dev/null 2>&1
1,4,7,10,13,16,19,22,25,28,31,34,37,40,43,46,49,52,55,58 * * * * root /usr/share/astguiclient/AST_CRON_audio_2_compress.pl --MP3 --HTTPS >/dev/null 2>&1
11 * * * * root /usr/share/astguiclient/AST_flush_DBqueue.pl -q >/dev/null 2>&1
1 1,7 * * * root /usr/share/astguiclient/ADMIN_adjust_GMTnow_on_leads.pl --list-settings >/dev/null 2>&1
2 0 * * 0 root /usr/share/astguiclient/AST_agent_week.pl >/dev/null 2>&1
2 1 * * * root /usr/share/astguiclient/AST_reset_mysql_vars.pl >/dev/null 2>&1
3 1 * * * root /usr/share/astguiclient/AST_DB_optimize.pl >/dev/null 2>&1
22 0 * * * root /usr/share/astguiclient/AST_agent_day.pl >/dev/null 2>&1
25 0 * * * root /usr/share/astguiclient/AST_DB_dead_cb_purge.pl --purge-non-cb --quiet >/dev/null 2>&1
33 * * * * root /usr/share/astguiclient/AST_cleanup_agent_log.pl >/dev/null 2>&1
50 0 * * * root /usr/share/astguiclient/AST_cleanup_agent_log.pl --last-24hours >/dev/null 2>&1
15 4 * * * root find /var/log/astguiclient -xdev -type f -mtime +14 -delete
EOF

    install_text /etc/systemd/system/asterisk-vicidial.service 0644 root root <<'EOF'
[Unit]
Description=VICIdial Asterisk console session
After=network-online.target mariadb.service
Wants=network-online.target

[Service]
Type=simple
Environment=TERM=xterm
Environment=PERL5LIB=/usr/share/astguiclient/libs
ExecStartPre=/sbin/modprobe dahdi
ExecStartPre=/sbin/modprobe dahdi_dummy
ExecStart=/usr/bin/screen -D -m -S asterisk /usr/sbin/asterisk -vvvvvvvvvgcT
ExecStop=-/usr/sbin/asterisk -rx "core stop now"
Restart=on-failure
RestartSec=3
TimeoutStopSec=20
KillMode=control-group
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
EOF

    install_text /etc/logrotate.d/vicidial-asterisk 0644 root root <<'EOF'
/var/log/asterisk/messages /var/log/asterisk/queue_log /var/log/asterisk/event_log {
    daily
    rotate 14
    missingok
    notifempty
    compress
    delaycompress
    sharedscripts
    postrotate
        /usr/sbin/asterisk -rx "logger reload" >/dev/null 2>&1 || true
    endscript
}
EOF

    systemctl daemon-reload
    modprobe dahdi
    modprobe dahdi_dummy
    systemctl enable asterisk-vicidial cron >/dev/null
    systemctl restart cron
}

configure_firewall() {
    local ssh_ports peer
    local -a sip_peers=()
    if [[ "$SKIP_FIREWALL" == "1" ]]; then
        log "Skipping UFW by explicit request"
        return 0
    fi
    ssh_ports="$(sshd -T 2>/dev/null | awk '$1 == "port" {print $2}' | sort -u)"
    [[ "$ssh_ports" == "22" ]] \
        || die "UFW automation supports SSH port 22 only; use --skip-firewall and preserve port ${ssh_ports:-unknown} manually"
    ufw limit OpenSSH
    ufw allow 80/tcp
    ufw allow 443/tcp
    ufw allow 10000:10100/udp
    load_sip_peers sip_peers
    for peer in "${sip_peers[@]}"; do
        ufw allow from "$peer" to any port 5061 proto udp comment 'VICIdial peer PJSIP'
    done
    ufw default deny incoming
    ufw default allow outgoing
    ufw --force enable
}

write_initial_access_file() {
    install_text "$ACCESS_FILE" 0600 root root <<EOF
VICIDIAL INITIAL LAB ACCESS
===========================

Admin URL: https://$PUBLIC_HOST/vicidial/admin.php
Agent URL: https://$PUBLIC_HOST/agc/vicidial.php
Admin user: 6666
Admin password: $VICI_ADMIN_PASS

Webphone extension/login: 1001
Webphone password: $VICI_PHONE_PASS
WebSocket URL: wss://$PUBLIC_HOST/ws
PJSIP UDP port: 5061 (closed by UFW until explicitly trusted)
WebRTC media: UDP 10000-10100

The installed certificate is self-signed. Open https://$PUBLIC_HOST/ once and
accept/trust its certificate before testing browser microphone or WebSocket
access. Replace it with a publicly trusted certificate before production.

This file contains secrets. Keep it mode 0600 and do not paste it into logs,
tickets, source control, or knowledge files.
EOF
}

start_and_generate_runtime() {
    local _attempt
    systemctl restart mariadb apache2
    systemctl restart asterisk-vicidial
    systemctl is-active --quiet asterisk-vicidial

    mariadb asterisk -e "UPDATE servers SET rebuild_conf_files='Y', rebuild_music_on_hold='Y' WHERE server_id='VICI1'"
    timeout 90 /usr/share/astguiclient/ADMIN_keepalive_ALL.pl >/dev/null 2>&1 || true

    for _attempt in $(seq 1 24); do
        if [[ -s /etc/asterisk/pjsip_wizard-vicidial.conf ]] \
            && asterisk -rx 'pjsip show endpoint 1001' 2>/dev/null | grep '^ Endpoint:.*1001' >/dev/null; then
            break
        fi
        sleep 5
        timeout 90 /usr/share/astguiclient/ADMIN_keepalive_ALL.pl >/dev/null 2>&1 || true
    done
    [[ -s /etc/asterisk/pjsip_wizard-vicidial.conf ]] \
        || die "VICIdial did not generate pjsip_wizard-vicidial.conf"
    asterisk -rx 'pjsip show endpoint 1001' 2>/dev/null | grep '^ Endpoint:.*1001' >/dev/null \
        || die "Generated PJSIP endpoint 1001 did not load"

    # Give the procps-sensitive autodial worker enough time to prove stability.
    sleep 35
    screen -ls 2>/dev/null | grep 'ASTVDauto' >/dev/null \
        || die "ASTVDauto exited during its former Ubuntu procps failure window"
}

write_install_manifest() {
    local cert_fingerprint installer_path source_version config_header_sha256 user_header_sha256
    cert_fingerprint="$(openssl x509 -in /etc/ssl/vicidial-lab/server.crt -noout -fingerprint -sha256 | cut -d= -f2)"
    installer_path="$(readlink -f "$0")"
    read -r source_version config_header_sha256 user_header_sha256 < <(dahdi_expectations)
    install_text "$MANIFEST_FILE" 0644 root root <<EOF
Installed UTC: $(date -u +'%Y-%m-%dT%H:%M:%SZ')
Installer version: $INSTALLER_VERSION
Host: $PUBLIC_HOST
OS: $(platform_pretty_name)
Kernel: $(uname -r)
Asterisk: $ASTERISK_VERSION
Asterisk tarball SHA-256: $ASTERISK_SHA256
DAHDI source headers: $source_version
DAHDI dahdi_config.h SHA-256: $config_header_sha256
DAHDI user.h SHA-256: $user_header_sha256
VICIdial SVN revision: $VICIDIAL_SVN_REVISION
VICIdial installer SHA-256: $VICIDIAL_INSTALLER_SHA256
VICIdial source tree SHA-256: $VICIDIAL_TREE_SHA256
VICIdial schema: $VICIDIAL_SCHEMA_VERSION
VICIphone commit: $VICIPHONE_COMMIT
VICIphone deployed tree SHA-256: $VICIPHONE_DEPLOYED_TREE_SHA256
Modern procps overlay SHA-256: $PROCPS_PATCH_SHA256
Asterisk 20 local optimizer upstream SHA-256: $LOCAL_OPTIMIZE_UPSTREAM_SHA256
Asterisk 20 local optimizer patch SHA-256: $LOCAL_OPTIMIZE_PATCH_SHA256
Asterisk 20 local optimizer runtime SHA-256: $LOCAL_OPTIMIZE_RUNTIME_SHA256
Recording pre-mixed move worker SHA-256: $AUDIO_MOVE_MIX_SHA256
Recording split-leg join worker SHA-256: $AUDIO_MOVE_VDONLY_SHA256
Recording compression worker SHA-256: $AUDIO_COMPRESS_SHA256
TLS certificate SHA-256 fingerprint: $cert_fingerprint
Credential locations: root-only bootstrap.env and VICIDIAL_INITIAL_ACCESS.txt; values intentionally excluded
Acceptance command: $installer_path --check-only
EOF
}

CHECK_PASSED=0
CHECK_FAILED=0
CHECK_SKIPPED=0

run_gate() {
    local description="$1" rc
    shift
    # A function used directly in an `if` condition inherits Bash's errexit
    # suppression. Run it as a standalone command in a strict subshell so any
    # failed assertion fails the whole gate, not merely its final command.
    trap - ERR
    set +e
    ( trap 'exit $?' ERR; set -Eeuo pipefail; "$@" ) >/dev/null 2>&1
    rc=$?
    set -e
    trap 'on_error "$?" "$LINENO"' ERR
    if ((rc == 0)); then
        printf 'PASS  %s\n' "$description"
        CHECK_PASSED=$((CHECK_PASSED + 1))
    else
        printf 'FAIL  %s\n' "$description"
        CHECK_FAILED=$((CHECK_FAILED + 1))
    fi
}

skip_gate() {
    printf 'SKIP  %s\n' "$1"
    CHECK_SKIPPED=$((CHECK_SKIPPED + 1))
}

check_platform() {
    local platform
    # shellcheck disable=SC1091
    source /etc/os-release
    platform="${ID:-}:${VERSION_ID:-}"
    case "$platform" in
        ubuntu:24.04)
            php -r 'exit(version_compare(PHP_VERSION, "8.3", ">=") ? 0 : 1);'
            mariadb -N -B -e 'SELECT VERSION()' | grep -E '^10\.11\.' >/dev/null
            ;;
        debian:13)
            php -r 'exit(PHP_MAJOR_VERSION === 8 && PHP_MINOR_VERSION === 4 ? 0 : 1);'
            mariadb -N -B -e 'SELECT VERSION()' | grep -E '^11\.8\.' >/dev/null
            ;;
        *)
            return 1
            ;;
    esac
    [[ "$(uname -m)" == "x86_64" ]]
    [[ "$(asterisk -V | awk '{print $2}')" == "$ASTERISK_VERSION" ]]
}

check_core_packages_and_perl() {
    local package
    for package in apache2 mariadb-server chrony dahdi-dkms screen subversion git acl \
        libapache2-mod-php libdbi-perl libdbd-mysql-perl; do
        dpkg-query -W -f='${db:Status-Abbrev}' "$package" 2>/dev/null | grep '^ii ' >/dev/null
    done
    perl -MDBI -MDBD::mysql -MNet::Telnet -MNet::Server -MTime::HiRes \
        -MSwitch -MSpreadsheet::WriteExcel -MSpreadsheet::XLSX -MText::CSV \
        -MText::CSV_XS -MCurses -MUnicode::Map -MJcode -MOLE::Storage_Lite \
        -MMail::Sendmail -MMIME::Entity -MLWP::UserAgent -MJSON -e 1
}

check_source_integrity() {
    local source_version config_header_sha256 user_header_sha256
    read -r source_version config_header_sha256 user_header_sha256 < <(dahdi_expectations)
    sha256_matches "$ASTERISK_SHA256" "$BUILD_DIR/asterisk-${ASTERISK_VERSION}.tar.gz"
    [[ "$(svn info --show-item url "$VICIDIAL_SOURCE")" == "$VICIDIAL_SVN_URL" ]]
    [[ "$(svn info --show-item revision "$VICIDIAL_SOURCE")" == "$VICIDIAL_SVN_REVISION" ]]
    [[ -z "$(svn status "$VICIDIAL_SOURCE")" ]]
    sha256_matches "$VICIDIAL_INSTALLER_SHA256" "$VICIDIAL_SOURCE/install.pl"
    sha256_matches "$VICIDIAL_SCHEMA_SHA256" "$VICIDIAL_SOURCE/extras/MySQL_AST_CREATE_tables.sql"
    sha256_matches "$VICIDIAL_SEED_SHA256" "$VICIDIAL_SOURCE/extras/first_server_install.sql"
    [[ "$(vicidial_tree_digest)" == "$VICIDIAL_TREE_SHA256" ]]
    [[ "$(git -C "$VICIPHONE_SOURCE" rev-parse HEAD)" == "$VICIPHONE_COMMIT" ]]
    [[ -z "$(git -C "$VICIPHONE_SOURCE" status --porcelain)" ]]
    sha256_matches "$VICIPHONE_UPSTREAM_PHP_SHA256" "$VICIPHONE_SOURCE/src/viciphone.php"
    sha256_matches "$VICIPHONE_DEPLOYED_PHP_SHA256" "$VICIPHONE_WEBROOT/viciphone.php"
    [[ "$(viciphone_tree_digest)" == "$VICIPHONE_DEPLOYED_TREE_SHA256" ]]
    sha256_matches "$PROCPS_PATCH_SHA256" "$PATCH_DIR/ubuntu-procps-wide-r3968.patch"
    sha256_matches "$LOCAL_OPTIMIZE_PATCH_SHA256" "$PATCH_DIR/asterisk20-local-optimize-r3968.patch"
    sha256_matches "$LOCAL_OPTIMIZE_UPSTREAM_SHA256" "$PATCH_DIR/agi-VDAD_local_optimize.agi.upstream-r3968"
    [[ -d "/usr/src/dahdi-${source_version}" ]]
    sha256_matches "$config_header_sha256" /usr/include/dahdi/dahdi_config.h
    sha256_matches "$user_header_sha256" /usr/include/dahdi/user.h
}

check_procps_runtime_hashes() {
    sha256_matches 3b33cd042f2d1b3bde157b19ff54fc5d8a05438c2c04e15c7fdc9f5a32399def /usr/share/astguiclient/ADMIN_keepalive_ALL.pl
    sha256_matches 52fd19c68a88526543813e82376012360a433f6af1cd80ed808cc294af9a0b14 /usr/share/astguiclient/AST_VDauto_dial.pl
    sha256_matches 5586555c54397e4ec6771384b85a960950891192653c6fe5c73eaceb0d7ee609 /usr/share/astguiclient/AST_VDremote_agents.pl
    sha256_matches 97c094a411b40665c69562dbd3fa2e23c76dfefa7743fb359758d5001d1b6e0e /usr/share/astguiclient/AST_manager_send.pl
    local file
    for file in ADMIN_keepalive_ALL.pl AST_VDauto_dial.pl AST_VDremote_agents.pl AST_manager_send.pl; do
        PERL5LIB=/usr/share/astguiclient/libs perl -c "/usr/share/astguiclient/$file" >/dev/null
    done
}

check_asterisk20_local_optimize_overlay() {
    local runtime="/var/lib/asterisk/agi-bin/agi-VDAD_local_optimize.agi"
    sha256_matches "$LOCAL_OPTIMIZE_PATCH_SHA256" "$PATCH_DIR/asterisk20-local-optimize-r3968.patch"
    sha256_matches "$LOCAL_OPTIMIZE_UPSTREAM_SHA256" "$PATCH_DIR/agi-VDAD_local_optimize.agi.upstream-r3968"
    sha256_matches "$LOCAL_OPTIMIZE_UPSTREAM_SHA256" "$VICIDIAL_SOURCE/agi/agi-VDAD_local_optimize.agi"
    sha256_matches "$LOCAL_OPTIMIZE_RUNTIME_SHA256" "$runtime"
    [[ "$(stat -c '%a %U:%G' "$runtime")" == "755 root:root" ]]
    PERL5LIB=/usr/share/astguiclient/libs perl -c "$runtime" >/dev/null
}

check_services() {
    local service
    for service in mariadb apache2 asterisk-vicidial cron chrony; do
        systemctl is-enabled --quiet "$service"
        systemctl is-active --quiet "$service"
    done
    [[ -z "$(systemctl --failed --no-legend --plain)" ]]
}

check_capacity_and_reboot_state() {
    local memory_kib swap_kib available_kib
    memory_kib="$(awk '/MemTotal:/ {print $2}' /proc/meminfo)"
    swap_kib="$(awk '/SwapTotal:/ {print $2}' /proc/meminfo)"
    if ((memory_kib < 2 * 1024 * 1024)); then
        ((swap_kib >= 1024 * 1024))
    fi
    [[ "$(sysctl -n vm.swappiness)" == "20" ]]
    [[ "$(timedatectl show -p Timezone --value)" == "$TIMEZONE_NAME" ]]
    available_kib="$(df -Pk / | awk 'NR==2 {print $4}')"
    ((available_kib >= 512 * 1024))
    ! reboot_is_required
}

check_mariadb_runtime() {
    [[ "$(mariadb -N -B -e "SHOW VARIABLES LIKE 'bind_address'" | awk '{print $2}')" == "127.0.0.1" ]]
    [[ "$(mariadb -N -B -e "SHOW VARIABLES LIKE 'default_storage_engine'" | awk '{print $2}')" == "MyISAM" ]]
    [[ "$(mariadb -N -B -e "SHOW VARIABLES LIKE 'performance_schema'" | awk '{print $2}')" == "OFF" ]]
    [[ "$(mariadb -N -B -e "SHOW VARIABLES LIKE 'log_bin'" | awk '{print $2}')" == "OFF" ]]
}

check_database_integrity() {
    export VICI_SERVER_IP="$SERVER_IP"
    export VICI_PUBLIC_HOST="$PUBLIC_HOST"
    VICI_LOCAL_GMT="$(vicidial_local_gmt)"
    export VICI_LOCAL_GMT
    perl -MDBI - <<'PERL'
use strict;
use warnings;
sub assert { die "acceptance assertion failed\n" unless $_[0] }
my $root = DBI->connect(
    'DBI:mysql:database=asterisk;mysql_socket=/run/mysqld/mysqld.sock',
    'root', '', {RaiseError => 1, PrintError => 0, AutoCommit => 1}
);
my ($tables) = $root->selectrow_array("SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='asterisk'");
assert($tables >= 343);
my ($schema) = $root->selectrow_array('SELECT db_schema_version FROM system_settings LIMIT 1');
assert($schema == 1736);
my ($server_count) = $root->selectrow_array('SELECT COUNT(*) FROM servers');
my ($phone_count) = $root->selectrow_array('SELECT COUNT(*) FROM phones');
my ($bootstrap_phone_count) = $root->selectrow_array("SELECT COUNT(*) FROM phones WHERE extension='1001'");
my ($conference_count) = $root->selectrow_array('SELECT COUNT(*) FROM conferences');
assert($server_count == 1 && $phone_count >= 1 && $bootstrap_phone_count == 1 && $conference_count >= 40);
my $server = $root->selectrow_hashref("SELECT * FROM servers WHERE server_id='VICI1'");
assert($server && $server->{server_ip} eq $ENV{VICI_SERVER_IP});
assert($server->{active} eq 'Y' && $server->{active_asterisk_server} eq 'Y');
assert($server->{generate_vicidial_conf} eq 'Y' && $server->{asterisk_version} eq '20.20.1');
assert($server->{telnet_host} eq '127.0.0.1' && $server->{telnet_port} == 5038);
assert($server->{ASTmgrSECRET} eq $ENV{VICI_AMI_PASS});
assert($server->{conf_secret} eq $ENV{VICI_SERVER_CONF_SECRET});
assert($server->{web_socket_url} eq "wss://$ENV{VICI_PUBLIC_HOST}/ws");
assert($server->{external_web_socket_url} eq "wss://$ENV{VICI_PUBLIC_HOST}/ws");
assert($server->{conf_engine} eq 'MEETME');
assert($server->{local_gmt} eq $ENV{VICI_LOCAL_GMT});
my $phone = $root->selectrow_hashref("SELECT * FROM phones WHERE extension='1001'");
assert($phone && $phone->{protocol} eq 'PJSIP' && $phone->{active} eq 'Y');
assert($phone->{template_id} eq 'WEBRTC_PJSIP' && $phone->{is_webphone} eq 'Y');
assert($phone->{codecs_list} eq 'ulaw' && $phone->{webphone_settings} eq 'VICIPHONE_SETTINGS');
assert($phone->{pass} eq $ENV{VICI_PHONE_PASS} && $phone->{conf_secret} eq $ENV{VICI_PHONE_PASS});
assert($phone->{local_gmt} eq $ENV{VICI_LOCAL_GMT});
my $template = $root->selectrow_hashref("SELECT * FROM vicidial_conf_templates WHERE template_id='WEBRTC_PJSIP'");
assert($template && $template->{template_contents} =~ /endpoint\/webrtc=yes/);
my $settings = $root->selectrow_hashref('SELECT * FROM system_settings LIMIT 1');
assert($settings->{default_webphone} == 1 && $settings->{allowed_sip_stacks} eq 'SIP_and_PJSIP');
assert($settings->{webphone_url} eq "https://$ENV{VICI_PUBLIC_HOST}/viciphone/viciphone.php");
assert($settings->{active_voicemail_server} eq $ENV{VICI_SERVER_IP});
assert($settings->{default_local_gmt} eq $ENV{VICI_LOCAL_GMT});
assert($settings->{webroot_writable} == 0);
my ($old_carriers) = $root->selectrow_array("SELECT COUNT(*) FROM vicidial_server_carriers WHERE carrier_id IN ('OLD_SIPEXAMPLE','OLD_IAXEXAMPLE')");
assert($old_carriers == 0);
my ($unsafe_phone_defaults) = $root->selectrow_array(q{
    SELECT COUNT(*) FROM vicidial_settings_containers
    WHERE container_id='PHONE_DEFAULTS' AND container_entry LIKE '%conf_secret => test%'
});
assert($unsafe_phone_defaults == 0);
my $admin = $root->selectrow_hashref("SELECT pass,active,phone_login,phone_pass FROM vicidial_users WHERE user='6666'");
assert($admin && $admin->{active} eq 'Y' && $admin->{pass} eq $ENV{VICI_ADMIN_PASS});
assert($admin->{phone_login} eq '1001' && $admin->{phone_pass} eq $ENV{VICI_PHONE_PASS});
my ($other_active) = $root->selectrow_array("SELECT COUNT(*) FROM vicidial_users WHERE user <> '6666' AND active='Y'");
assert($other_active == 0);
my ($unsafe_accounts) = $root->selectrow_array("SELECT COUNT(*) FROM mysql.user WHERE User='' OR Host IN ('%','0.0.0.0')");
assert($unsafe_accounts == 0);
my ($cron_local) = $root->selectrow_array("SELECT COUNT(*) FROM mysql.user WHERE User='cron' AND Host='localhost'");
my ($custom_local) = $root->selectrow_array("SELECT COUNT(*) FROM mysql.user WHERE User='custom' AND Host='localhost'");
assert($cron_local == 1 && $custom_local == 1);
$root->disconnect;
for my $account (['cron',$ENV{VICI_DB_CRON_PASS}], ['custom',$ENV{VICI_DB_CUSTOM_PASS}]) {
    my $dbh = DBI->connect('DBI:mysql:database=asterisk;mysql_socket=/run/mysqld/mysqld.sock',
        $account->[0], $account->[1], {RaiseError => 1, PrintError => 0});
    my ($one) = $dbh->selectrow_array('SELECT 1');
    assert($one == 1);
    $dbh->disconnect;
}
PERL
}

check_runtime_config_secrets() {
    perl - <<'PERL'
use strict;
use warnings;
open my $fh, '<', '/etc/astguiclient.conf' or die $!;
my %config;
while (<$fh>) {
    if (/^([A-Za-z0-9_]+)\s*=>\s*(.*?)\s*$/) { $config{$1} = $2; }
}
close $fh;
die unless $config{VARDB_user} eq 'cron';
die unless $config{VARDB_pass} eq $ENV{VICI_DB_CRON_PASS};
die unless $config{VARDB_custom_user} eq 'custom';
die unless $config{VARDB_custom_pass} eq $ENV{VICI_DB_CUSTOM_PASS};
die unless $config{VARactive_keepalives} eq '123456';
die unless $config{VARasterisk_version} eq '20.X';
die unless $config{ExpectedDBSchema} eq '1736';
open $fh, '<', '/etc/asterisk/manager.conf' or die $!;
my @secrets;
while (<$fh>) { push @secrets, $1 if /^\s*secret\s*=\s*(\S+)/; }
close $fh;
die unless @secrets == 6;
die unless !grep { $_ ne $ENV{VICI_AMI_PASS} } @secrets;
PERL
    [[ "$(stat -c '%U:%G:%a' /etc/astguiclient.conf)" == "root:vicidial:640" ]]
    [[ "$(stat -c '%U:%G:%a' /etc/asterisk/manager.conf)" == "root:vicidial:640" ]]
}

check_asterisk_modules() {
    local module output
    local modules=(
        app_meetme.so app_macro.so app_confbridge.so app_mixmonitor.so app_page.so
        chan_sip.so chan_pjsip.so res_pjsip.so res_pjsip_config_wizard.so
        res_pjsip_transport_websocket.so res_http_websocket.so res_crypto.so
        res_timing_dahdi.so res_agi.so codec_gsm.so codec_ulaw.so format_gsm.so
        func_timeout.so func_curl.so app_amd.so app_waitforsilence.so
    )
    for module in "${modules[@]}"; do
        output="$(asterisk -rx "module show like $module")"
        grep -Fq "$module" <<<"$output"
        grep -Eq '[1-9][0-9]* modules loaded' <<<"$output"
    done
}

check_generated_asterisk_runtime() {
    local file
    for file in extensions-vicidial.conf sip-vicidial.conf pjsip_wizard-vicidial.conf \
        meetme-vicidial.conf musiconhold-vicidial.conf; do
        [[ -s "/etc/asterisk/$file" ]]
    done
    asterisk -rx 'core show uptime' | grep 'System uptime' >/dev/null
    asterisk -rx 'http show status' | grep 'Server Enabled and Bound to 127.0.0.1:8088' >/dev/null
    asterisk -rx 'http show status' | grep 'HTTPS Server Enabled and Bound to 127.0.0.1:8089' >/dev/null
    asterisk -rx 'rtp show settings' | grep -E 'Port start:[[:space:]]+10000' >/dev/null
    asterisk -rx 'rtp show settings' | grep -E 'Port end:[[:space:]]+10100' >/dev/null
    asterisk -rx 'moh show classes' | grep 'default' >/dev/null
}

check_webrtc_endpoint() {
    local output
    output="$(asterisk -rx 'pjsip show endpoint 1001')"
    grep -Eq '^ Endpoint:.*1001' <<<"$output"
    grep -Eq 'media_encryption[[:space:]]+: dtls' <<<"$output"
    grep -Eq 'dtls_verify[[:space:]]+: Fingerprint' <<<"$output"
    grep -Eq 'ice_support[[:space:]]+: true' <<<"$output"
    grep -Eq 'media_use_received_transport[[:space:]]+: true' <<<"$output"
    grep -Eq 'rtcp_mux[[:space:]]+: true' <<<"$output"
    grep -Eq 'use_avpf[[:space:]]+: true' <<<"$output"
    grep -Eq 'allow[[:space:]]+: \(ulaw\)' <<<"$output"
}

check_named_screens() {
    local output name _attempt all_screens
    for _attempt in $(seq 1 12); do
        output="$(screen -ls 2>&1)"
        all_screens=1
        for name in asterisk ASTupdate ASTsend ASTlisten ASTVDauto ASTVDremote ASTVDadapt ASTfastlog; do
            if ! grep -q "\.${name}[[:space:]]" <<<"$output"; then
                all_screens=0
                break
            fi
        done
        if ((all_screens == 1)) \
            && ps -ww -eo etimes=,args= | awk '$1 > 30 && /AST_VDauto_dial\.pl/ {found=1} END {exit !found}'; then
            return 0
        fi
        sleep 5
    done
    return 1
}

check_ami_login() {
    python3 - <<'PY'
import os
import socket
s = socket.create_connection(('127.0.0.1', 5038), timeout=5)
s.recv(4096)
message = (
    'Action: Login\r\n'
    'Username: cron\r\n'
    f'Secret: {os.environ["VICI_AMI_PASS"]}\r\n'
    'Events: off\r\n\r\n'
).encode()
s.sendall(message)
s.settimeout(5)
data = b''
while b'\r\n\r\n' not in data and len(data) < 65536:
    data += s.recv(4096)
if b'Response: Success' not in data:
    raise SystemExit(1)
s.sendall(b'Action: Logoff\r\n\r\n')
s.close()
PY
}

check_dahdi_and_fastagi() {
    local timing_output
    [[ -c /dev/dahdi/timer ]]
    lsmod | grep '^dahdi_dummy' >/dev/null
    dkms status \
        | grep -F ", $(uname -r), $(uname -m): installed" \
        | grep -F 'dahdi/' >/dev/null
    timing_output="$(dahdi_test -c 5 -v)"
    grep -Eq -- 'Average: (99\.[0-9]+|100\.0+)%' <<<"$timing_output"
    nc -z -w 3 127.0.0.1 4577
}

port_is_loopback_only() {
    local port="$1" lines local_address
    lines="$(ss -H -lnt "sport = :$port")"
    [[ -n "$lines" ]] || return 1
    while read -r _ _ _ local_address _; do
        [[ "$local_address" =~ ^127\.0\.0\.1: || "$local_address" =~ ^\[::1\]: ]] || return 1
    done <<<"$lines"
}

check_private_listeners() {
    port_is_loopback_only 3306
    port_is_loopback_only 5038
    port_is_loopback_only 8088
    port_is_loopback_only 8089
}

check_apache_php_and_http() {
    local php_conf_dir
    php_conf_dir="$(php_apache_conf_dir)"
    apache2ctl configtest
    [[ "$(stat -c '%U:%G:%a' /var/www/html/vicidial/old_clear)" == "root:root:644" ]]
    [[ ! -e /var/www/html/vicidial/project_auth_entries.txt ]]
    local extension setting
    for setting in \
        "date.timezone=$TIMEZONE_NAME" \
        'memory_limit=128M' \
        'max_execution_time=300' \
        'max_input_vars=10000' \
        'post_max_size=64M' \
        'upload_max_filesize=64M' \
        'display_errors=Off' \
        'log_errors=On' \
        'session.cookie_httponly=1' \
        'session.cookie_secure=1' \
        'session.cookie_samesite=Lax' \
        'expose_php=Off'; do
        grep -Fx "$setting" "$php_conf_dir/99-vicidial.ini" >/dev/null
    done
    local -a php_extensions=(mysqli curl mbstring xml gd zip soap bz2 intl)
    if [[ "$(platform_key)" == "ubuntu:24.04" ]]; then
        php_extensions+=(imap)
    fi
    for extension in "${php_extensions[@]}"; do
        php -m | grep -ix "$extension" >/dev/null
    done
    php -l /var/www/html/vicidial/admin.php
    php -l /var/www/html/agc/vicidial.php
    php -l "$VICIPHONE_WEBROOT/viciphone.php"
    export VICI_PUBLIC_HOST="$PUBLIC_HOST"
    python3 - <<'PY'
import base64
import http.client
import os
import ssl
host = os.environ['VICI_PUBLIC_HOST']

plain = http.client.HTTPConnection('127.0.0.1', 80, timeout=8)
plain.request('GET', '/', headers={'Host': host})
r = plain.getresponse()
assert r.status in (301, 308)
assert r.getheader('Location') == f'https://{host}/'
r.read(); plain.close()

context = ssl._create_unverified_context()
def request(path, authorization=None):
    conn = http.client.HTTPSConnection('127.0.0.1', 443, context=context, timeout=10)
    headers = {'Host': host}
    if authorization:
        headers['Authorization'] = authorization
    conn.request('GET', path, headers=headers)
    response = conn.getresponse()
    body = response.read()
    result = (response.status, dict(response.getheaders()), body)
    conn.close()
    return result

status, headers, _ = request('/')
assert status == 302 and headers.get('Location') in (
    '/vicidial/admin.php', f'https://{host}/vicidial/admin.php'
)
assert headers.get('X-Content-Type-Options') == 'nosniff'
assert headers.get('X-Frame-Options') == 'SAMEORIGIN'
assert headers.get('Referrer-Policy') == 'same-origin'
status, _, _ = request('/vicidial/admin.php')
assert status == 401
token = base64.b64encode(f'6666:{os.environ["VICI_ADMIN_PASS"]}'.encode()).decode()
status, _, body = request('/vicidial/admin.php', f'Basic {token}')
assert status == 200 and body
status, headers, body = request('/viciphone/viciphone.php')
assert status == 200 and body
assert 'no-store' in headers.get('Cache-Control', '')
status, _, body = request('/viciphone/js/vici_phone.js')
assert status == 200 and body
for path in ('/viciphone/vp_int_example.php', '/viciphone/vp_interpreter.php', '/viciphone/debug/viciphone_access.log'):
    status, _, _ = request(path)
    assert status == 403
PY
}

check_recording_pipeline() {
    local file probe access_log before after
    local move_mix_line move_vdonly_line compress_line
    move_mix_line='0,3,6,9,12,15,18,21,24,27,30,33,36,39,42,45,48,51,54,57 * * * * root /usr/share/astguiclient/AST_CRON_audio_1_move_mix.pl --MIX --HTTPS >/dev/null 2>&1'
    move_vdonly_line='0,3,6,9,12,15,18,21,24,27,30,33,36,39,42,45,48,51,54,57 * * * * root /usr/share/astguiclient/AST_CRON_audio_1_move_VDonly.pl --HTTPS >/dev/null 2>&1'
    compress_line='1,4,7,10,13,16,19,22,25,28,31,34,37,40,43,46,49,52,55,58 * * * * root /usr/share/astguiclient/AST_CRON_audio_2_compress.pl --MP3 --HTTPS >/dev/null 2>&1'

    sha256_matches "$AUDIO_MOVE_MIX_SHA256" /usr/share/astguiclient/AST_CRON_audio_1_move_mix.pl
    sha256_matches "$AUDIO_MOVE_VDONLY_SHA256" /usr/share/astguiclient/AST_CRON_audio_1_move_VDonly.pl
    sha256_matches "$AUDIO_COMPRESS_SHA256" /usr/share/astguiclient/AST_CRON_audio_2_compress.pl
    for file in \
        AST_CRON_audio_1_move_mix.pl \
        AST_CRON_audio_1_move_VDonly.pl \
        AST_CRON_audio_2_compress.pl; do
        PERL5LIB=/usr/share/astguiclient/libs \
            perl -c "/usr/share/astguiclient/$file" >/dev/null
    done

    [[ "$(grep -Fxc "$move_mix_line" /etc/cron.d/vicidial)" == "1" ]]
    [[ "$(grep -Fxc "$move_vdonly_line" /etc/cron.d/vicidial)" == "1" ]]
    [[ "$(grep -Fxc "$compress_line" /etc/cron.d/vicidial)" == "1" ]]
    grep -Fx '    Alias /RECORDINGS/ "/var/spool/asterisk/monitorDONE/"' \
        /etc/apache2/sites-available/vicidial-lab.conf >/dev/null
    grep -Fx '    SetEnvIf Request_URI "^/RECORDINGS/" sensitive_request' \
        /etc/apache2/sites-available/vicidial-lab.conf >/dev/null
    grep -Fx '    CustomLog ${APACHE_LOG_DIR}/vicidial_access.log combined env=!sensitive_request' \
        /etc/apache2/sites-available/vicidial-lab.conf >/dev/null

    id -nG www-data | tr ' ' '\n' | grep -Fx vicidial >/dev/null
    getfacl -cp /var/spool/asterisk | grep -Fx 'user:www-data:--x' >/dev/null
    getfacl -cp /var/spool/asterisk/monitorDONE | grep -Fx 'user:www-data:r-x' >/dev/null
    getfacl -cp /var/spool/asterisk/monitorDONE \
        | grep -Fx 'default:user:www-data:r-x' >/dev/null
    runuser -u www-data -- test -x /var/spool/asterisk
    runuser -u www-data -- test ! -r /var/spool/asterisk
    runuser -u www-data -- test ! -w /var/spool/asterisk/monitorDONE

    probe=/var/spool/asterisk/monitorDONE/.vicidial-recording-http-probe
    [[ ! -e "$probe" ]]
    trap 'rm -f "$probe"' EXIT
    install_text "$probe" 0660 root vicidial <<'EOF'
vicidial-recording-http-probe
EOF
    setfacl -m u:www-data:r-- "$probe"
    runuser -u www-data -- test -r "$probe"
    runuser -u www-data -- test ! -w "$probe"

    access_log=/var/log/apache2/vicidial_access.log
    before="$(grep -Fc '/RECORDINGS/' "$access_log" 2>/dev/null || true)"
    export VICI_PUBLIC_HOST="$PUBLIC_HOST"
    python3 - <<'PY'
import http.client
import os
import ssl

host = os.environ['VICI_PUBLIC_HOST']
context = ssl._create_unverified_context()

def request(path):
    connection = http.client.HTTPSConnection(
        '127.0.0.1', 443, context=context, timeout=10
    )
    connection.request('GET', path, headers={'Host': host})
    response = connection.getresponse()
    body = response.read()
    connection.close()
    return response.status, body

status, _ = request('/RECORDINGS/')
assert status == 403
status, body = request('/RECORDINGS/.vicidial-recording-http-probe')
assert status == 200
assert body == b'vicidial-recording-http-probe\n'
PY
    after="$(grep -Fc '/RECORDINGS/' "$access_log" 2>/dev/null || true)"
    [[ "$before" == "$after" ]]
    rm -f "$probe"
    trap - EXIT
}

check_certificate_san() {
    openssl x509 -in /etc/ssl/vicidial-lab/server.crt -noout -checkend 86400
    openssl verify -CAfile /etc/ssl/vicidial-lab/server.crt /etc/ssl/vicidial-lab/server.crt
    openssl x509 -in /etc/ssl/vicidial-lab/server.crt -noout -text | grep 'Public-Key: (3072 bit)' >/dev/null
    openssl x509 -in /etc/ssl/vicidial-lab/server.crt -noout -text | grep 'CA:FALSE' >/dev/null
    [[ "$(openssl x509 -in /etc/ssl/vicidial-lab/server.crt -pubkey -noout | sha256sum | awk '{print $1}')" \
        == "$(openssl pkey -in /etc/ssl/vicidial-lab/server.key -pubout | sha256sum | awk '{print $1}')" ]]
    if is_ipv4 "$PUBLIC_HOST"; then
        openssl x509 -in /etc/ssl/vicidial-lab/server.crt -noout -checkip "$PUBLIC_HOST"
    else
        openssl x509 -in /etc/ssl/vicidial-lab/server.crt -noout -checkhost "$PUBLIC_HOST"
    fi
}

check_websocket_upgrade() {
    export VICI_PUBLIC_HOST="$PUBLIC_HOST"
    python3 - <<'PY'
import base64
import hashlib
import os
import socket
import ssl
host = os.environ['VICI_PUBLIC_HOST']
key = base64.b64encode(os.urandom(16)).decode()
raw = socket.create_connection(('127.0.0.1', 443), timeout=8)
context = ssl._create_unverified_context()
s = context.wrap_socket(raw, server_hostname=host)
request = (
    'GET /ws HTTP/1.1\r\n'
    f'Host: {host}\r\n'
    'Upgrade: websocket\r\n'
    'Connection: Upgrade\r\n'
    f'Sec-WebSocket-Key: {key}\r\n'
    'Sec-WebSocket-Version: 13\r\n'
    'Sec-WebSocket-Protocol: sip\r\n'
    f'Origin: https://{host}\r\n\r\n'
)
s.sendall(request.encode())
response = b''
while b'\r\n\r\n' not in response and len(response) < 65536:
    response += s.recv(4096)
head = response.decode('iso-8859-1')
assert head.startswith('HTTP/1.1 101 ')
expected = base64.b64encode(hashlib.sha1((key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').encode()).digest()).decode()
assert f'Sec-WebSocket-Accept: {expected}'.lower() in head.lower()
assert 'Sec-WebSocket-Protocol: sip'.lower() in head.lower()
s.close()
PY
}

check_authenticated_wss_registration() {
    export VICI_PUBLIC_HOST="$PUBLIC_HOST"
    python3 - <<'PY'
import base64
import hashlib
import os
import re
import secrets
import socket
import ssl
import struct
import time

host = os.environ['VICI_PUBLIC_HOST']
username = '1001'
password = os.environ['VICI_PHONE_PASS']

raw = socket.create_connection(('127.0.0.1', 443), timeout=10)
ctx = ssl._create_unverified_context()
sock = ctx.wrap_socket(raw, server_hostname=host)
sock.settimeout(10)
ws_key = base64.b64encode(os.urandom(16)).decode()
upgrade = (
    'GET /ws HTTP/1.1\r\n'
    f'Host: {host}\r\n'
    'Upgrade: websocket\r\n'
    'Connection: Upgrade\r\n'
    f'Sec-WebSocket-Key: {ws_key}\r\n'
    'Sec-WebSocket-Version: 13\r\n'
    'Sec-WebSocket-Protocol: sip\r\n'
    f'Origin: https://{host}\r\n\r\n'
)
sock.sendall(upgrade.encode())
head = b''
while b'\r\n\r\n' not in head and len(head) < 65536:
    head += sock.recv(4096)
if not head.startswith(b'HTTP/1.1 101 '):
    raise SystemExit(1)

def exact(count):
    data = b''
    while len(data) < count:
        part = sock.recv(count - len(data))
        if not part:
            raise EOFError
        data += part
    return data

def send_frame(payload, opcode=1):
    payload = payload if isinstance(payload, bytes) else payload.encode()
    mask = os.urandom(4)
    length = len(payload)
    header = bytearray([0x80 | opcode])
    if length < 126:
        header.append(0x80 | length)
    elif length < 65536:
        header.append(0x80 | 126)
        header.extend(struct.pack('!H', length))
    else:
        header.append(0x80 | 127)
        header.extend(struct.pack('!Q', length))
    header.extend(mask)
    masked = bytes(value ^ mask[index % 4] for index, value in enumerate(payload))
    sock.sendall(bytes(header) + masked)

def recv_frame():
    first, second = exact(2)
    opcode = first & 0x0f
    masked = bool(second & 0x80)
    length = second & 0x7f
    if length == 126:
        length = struct.unpack('!H', exact(2))[0]
    elif length == 127:
        length = struct.unpack('!Q', exact(8))[0]
    mask = exact(4) if masked else b''
    payload = exact(length)
    if masked:
        payload = bytes(value ^ mask[index % 4] for index, value in enumerate(payload))
    return opcode, payload

def receive_sip():
    deadline = time.time() + 10
    while time.time() < deadline:
        opcode, payload = recv_frame()
        if opcode == 9:
            send_frame(payload, opcode=10)
            continue
        if opcode == 8:
            raise RuntimeError('unexpected WebSocket close')
        if opcode not in (0, 1):
            continue
        text = payload.decode('utf-8', 'replace').strip()
        if text.startswith('SIP/2.0'):
            return text
    raise TimeoutError('no SIP response')

call_id = f'{secrets.token_hex(12)}@client.invalid'
from_tag = secrets.token_hex(8)
contact_user = f'vici-check-{secrets.token_hex(4)}'
uri = f'sip:{host}'

def register(cseq, authorization=None):
    branch = 'z9hG4bK' + secrets.token_hex(10)
    headers = [
        f'REGISTER {uri} SIP/2.0',
        f'Via: SIP/2.0/WSS client.invalid;branch={branch};rport',
        'Max-Forwards: 70',
        f'From: <sip:{username}@{host}>;tag={from_tag}',
        f'To: <sip:{username}@{host}>',
        f'Call-ID: {call_id}',
        f'CSeq: {cseq} REGISTER',
        f'Contact: <sip:{contact_user}@client.invalid;transport=ws>;expires=120',
        'Expires: 120',
        'User-Agent: VICIdial installer acceptance',
    ]
    if authorization:
        headers.append(authorization)
    headers.extend(['Content-Length: 0', '', ''])
    send_frame('\r\n'.join(headers))
    return receive_sip()

challenge_response = register(1)
if not challenge_response.startswith('SIP/2.0 401'):
    raise SystemExit(1)
match = re.search(r'^WWW-Authenticate:\s*Digest\s+(.+)$', challenge_response, re.I | re.M)
if not match:
    raise SystemExit(1)
params = {}
for item in re.split(r',\s*(?=[A-Za-z][A-Za-z0-9_-]*=)', match.group(1)):
    key, _, value = item.partition('=')
    params[key.strip().lower()] = value.strip().strip('"')
realm = params['realm']
nonce = params['nonce']
algorithm = params.get('algorithm', 'MD5').upper()
if algorithm != 'MD5':
    raise SystemExit(1)
qop_values = [part.strip() for part in params.get('qop', '').split(',') if part.strip()]
qop = 'auth' if 'auth' in qop_values else None
cnonce = secrets.token_hex(8)
nc = '00000001'
md5 = lambda value: hashlib.md5(value.encode()).hexdigest()
ha1 = md5(f'{username}:{realm}:{password}')
ha2 = md5(f'REGISTER:{uri}')
if qop:
    response = md5(f'{ha1}:{nonce}:{nc}:{cnonce}:{qop}:{ha2}')
else:
    response = md5(f'{ha1}:{nonce}:{ha2}')
parts = [
    f'username="{username}"', f'realm="{realm}"', f'nonce="{nonce}"',
    f'uri="{uri}"', f'response="{response}"', 'algorithm=MD5'
]
if params.get('opaque'):
    parts.append(f'opaque="{params["opaque"]}"')
if qop:
    parts.extend([f'qop={qop}', f'nc={nc}', f'cnonce="{cnonce}"'])
authorization = 'Authorization: Digest ' + ', '.join(parts)
success = register(2, authorization)
if not success.startswith('SIP/2.0 200'):
    raise SystemExit(1)
send_frame(b'', opcode=8)
sock.close()
PY
    local _attempt
    for _attempt in $(seq 1 10); do
        if ! asterisk -rx 'pjsip show contacts' | grep 'vici-check-' >/dev/null; then
            return 0
        fi
        sleep 1
    done
    return 1
}

endpoint_1001_has_contact() {
    local contacts
    contacts="$(asterisk -rx 'pjsip show contacts')"
    grep -E '^[[:space:]]*Contact:[[:space:]]+1001/' <<<"$contacts" >/dev/null
}

check_webphone_log_privacy() {
    local marker="vici-install-privacy-${RANDOM}-${RANDOM}"
    curl -ksS --resolve "${PUBLIC_HOST}:443:127.0.0.1" \
        "https://${PUBLIC_HOST}/viciphone/viciphone.php?privacy_probe=${marker}" \
        -o /dev/null
    [[ -f /var/log/apache2/vicidial_access.log ]]
    [[ -f "$VICIPHONE_WEBROOT/debug/viciphone_access.log" ]]
    [[ ! -e /etc/apache2/conf-enabled/other-vhosts-access-log.conf ]]
    ! grep -R -Fq "$marker" /var/log/apache2/vicidial_access.log \
        /var/log/apache2/other_vhosts_access.log \
        "$VICIPHONE_WEBROOT/debug/viciphone_access.log" 2>/dev/null
}

check_permissions_and_secret_hygiene() {
    [[ "$(stat -c '%U:%G:%a' "$(dirname "$SECRETS_FILE")")" == "root:root:700" ]]
    [[ "$(stat -c '%U:%G:%a' "$SECRETS_FILE")" == "root:root:600" ]]
    [[ "$(stat -c '%U:%G:%a' "$ACCESS_FILE")" == "root:root:600" ]]
    [[ "$(stat -c '%U:%G:%a' /etc/ssl/vicidial-lab/server.key)" == "root:root:600" ]]
    [[ -z "$(find /var/www/html -xdev -type f -perm -0002 -print -quit)" ]]
    python3 - <<'PY'
import os
from pathlib import Path
values = [
    os.environ['VICI_DB_CRON_PASS'], os.environ['VICI_DB_CUSTOM_PASS'],
    os.environ['VICI_ADMIN_PASS'], os.environ['VICI_PHONE_PASS'],
    os.environ['VICI_AMI_PASS'], os.environ['VICI_SERVER_CONF_SECRET'],
    os.environ['VICI_DISABLED_SECRET'],
]
for path in (Path('/var/lib/vicidial-installer/install.log'), Path('/usr/local/share/vicidial-install-manifest.txt')):
    if not path.exists():
        raise SystemExit(1)
    content = path.read_text(errors='replace')
    if any(value in content for value in values):
        raise SystemExit(1)
for path in Path('/var/lib/vicidial-installer').glob('*.log'):
    content = path.read_text(errors='replace')
    if any(value in content for value in values):
        raise SystemExit(1)
PY
}

check_firewall_rules() {
    local -a sip_peers=()
    load_sip_peers sip_peers
    ufw status | grep '^Status: active' >/dev/null
    ufw status verbose | grep -E '^Default: deny \(incoming\), allow \(outgoing\)' >/dev/null
    ufw status | grep -E '^(OpenSSH|22/tcp)[[:space:]]+LIMIT' >/dev/null
    if ufw status | grep -E '^(OpenSSH|22/tcp)[[:space:]]+ALLOW' >/dev/null; then
        return 1
    fi
    ufw status | grep -E '^80/tcp[[:space:]]+ALLOW' >/dev/null
    ufw status | grep -E '^443/tcp[[:space:]]+ALLOW' >/dev/null
    ufw status | grep -E '^10000:10100/udp[[:space:]]+ALLOW' >/dev/null
    if ufw status | grep -E '^(3306|4577|5038|5060|8088|8089)(/tcp|/udp)?[[:space:]]+ALLOW' >/dev/null; then
        return 1
    fi
    VICI_SIP_PEERS="$(printf '%s\n' "${sip_peers[@]}")" python3 - <<'PY'
import os
import re
import subprocess

peers = {value for value in os.environ.get('VICI_SIP_PEERS', '').splitlines() if value}
seen_peers = []
status = subprocess.run(
    ['ufw', 'status'], check=True, text=True, stdout=subprocess.PIPE
).stdout
for raw in status.splitlines():
    columns = re.split(r'\s{2,}', raw.strip(), maxsplit=2)
    if len(columns) != 3 or columns[1].split()[0] not in {'ALLOW', 'LIMIT'}:
        continue
    target, action, source = columns
    action = action.split()[0]
    source = source.split('#', 1)[0].strip()
    base_target = target.removesuffix(' (v6)')
    if base_target in {'OpenSSH', '22/tcp'}:
        assert action == 'LIMIT' and source in {'Anywhere', 'Anywhere (v6)'}
    elif base_target in {'80/tcp', '443/tcp', '10000:10100/udp'}:
        assert action == 'ALLOW' and source in {'Anywhere', 'Anywhere (v6)'}
    elif target == '5061/udp':
        assert action == 'ALLOW' and source in peers
        seen_peers.append(source)
    else:
        raise AssertionError(f'unexpected UFW rule: {raw}')
assert sorted(seen_peers) == sorted(peers)
PY
}

check_supervision_files() {
    local move_mix_line move_vdonly_line compress_line
    move_mix_line='0,3,6,9,12,15,18,21,24,27,30,33,36,39,42,45,48,51,54,57 * * * * root /usr/share/astguiclient/AST_CRON_audio_1_move_mix.pl --MIX --HTTPS >/dev/null 2>&1'
    move_vdonly_line='0,3,6,9,12,15,18,21,24,27,30,33,36,39,42,45,48,51,54,57 * * * * root /usr/share/astguiclient/AST_CRON_audio_1_move_VDonly.pl --HTTPS >/dev/null 2>&1'
    compress_line='1,4,7,10,13,16,19,22,25,28,31,34,37,40,43,46,49,52,55,58 * * * * root /usr/share/astguiclient/AST_CRON_audio_2_compress.pl --MP3 --HTTPS >/dev/null 2>&1'
    [[ "$(stat -c '%a' /etc/cron.d/vicidial)" == "644" ]]
    grep -q 'ADMIN_keepalive_ALL.pl' /etc/cron.d/vicidial
    grep -q 'AST_conf_update.pl' /etc/cron.d/vicidial
    [[ "$(grep -Fxc "$move_mix_line" /etc/cron.d/vicidial)" == "1" ]]
    [[ "$(grep -Fxc "$move_vdonly_line" /etc/cron.d/vicidial)" == "1" ]]
    [[ "$(grep -Fxc "$compress_line" /etc/cron.d/vicidial)" == "1" ]]
    systemd-analyze verify /etc/systemd/system/asterisk-vicidial.service
    logrotate --debug /etc/logrotate.d/vicidial-asterisk
}

run_acceptance() {
    CURRENT_STAGE="acceptance"
    CHECK_PASSED=0
    CHECK_FAILED=0
    CHECK_SKIPPED=0
    printf '\nVICIdial end-to-end acceptance\n'
    printf '%s\n' '--------------------------------'
    run_gate "Supported OS, Asterisk, PHP, and MariaDB versions" check_platform
    run_gate "Core packages and Perl imports" check_core_packages_and_perl
    run_gate "Pinned source, revision, and deployed hashes" check_source_integrity
    run_gate "Modern procps compatibility overlay and Perl syntax" check_procps_runtime_hashes
    run_gate "Asterisk 20 ratio local-channel optimizer overlay" check_asterisk20_local_optimize_overlay
    run_gate "Enabled services and zero failed systemd units" check_services
    run_gate "Capacity, swap policy, disk headroom, and no pending reboot" check_capacity_and_reboot_state
    run_gate "MariaDB bind, engine, and low-memory settings" check_mariadb_runtime
    run_gate "Schema, seed, app accounts, rotated secrets, and WebRTC data model" check_database_integrity
    run_gate "Root-only VICIdial and AMI configuration" check_runtime_config_secrets
    run_gate "Required VICIdial/Asterisk modules" check_asterisk_modules
    run_gate "Generated configs, HTTP, RTP, and music-on-hold" check_generated_asterisk_runtime
    run_gate "PJSIP WebRTC endpoint runtime flags" check_webrtc_endpoint
    run_gate "Eight supervised screens and stable autodial worker" check_named_screens
    run_gate "Authenticated loopback AMI control path" check_ami_login
    run_gate "DAHDI timer quality and FastAGI socket" check_dahdi_and_fastagi
    run_gate "Database, AMI, and Asterisk HTTP listeners are loopback-only" check_private_listeners
    run_gate "Apache/PHP syntax, HTTPS routing, auth, and protected VICIphone paths" check_apache_php_and_http
    run_gate "Recording joins, MP3 compression, ACLs, HTTPS serving, and log privacy" check_recording_pipeline
    run_gate "Self-signed certificate validity and SAN" check_certificate_san
    run_gate "Same-origin WSS upgrade with SIP subprotocol" check_websocket_upgrade
    if [[ "$ACTIVE_REGISTRATION_TEST" == "1" ]] \
        || [[ "$MODE" == "install" && ! -f "${STAGE_DIR}/acceptance.done" ]]; then
        if endpoint_1001_has_contact; then
            skip_gate "Authenticated WSS SIP registration (endpoint 1001 already has a contact)"
        else
            run_gate "Authenticated WSS SIP registration and contact cleanup" check_authenticated_wss_registration
        fi
    else
        skip_gate "Authenticated WSS SIP registration (use --active-registration-test to repeat)"
    fi
    run_gate "VICIphone credential-query log exclusion" check_webphone_log_privacy
    run_gate "Secret modes, web permissions, and no secret leakage to install logs" check_permissions_and_secret_hygiene
    run_gate "Cron and systemd supervision definitions" check_supervision_files
    if [[ "$SKIP_FIREWALL" == "1" ]]; then
        skip_gate "UFW policy (disabled by --skip-firewall)"
    else
        run_gate "UFW exposes only base web/media rules and allowlisted PJSIP peers" check_firewall_rules
    fi

    printf '%s\n' '--------------------------------'
    printf 'Acceptance result: %d passed, %d failed, %d skipped\n' \
        "$CHECK_PASSED" "$CHECK_FAILED" "$CHECK_SKIPPED"
    ((CHECK_FAILED == 0))
}

main() {
    parse_arguments "$@"
    preflight

    if [[ "$MODE" == "install" ]]; then
        initialize_install_state
    fi
    load_or_create_install_config
    validate_saved_config

    if [[ "$MODE" == "check" ]]; then
        lock_for_checks
        create_secrets
        run_acceptance
        exit 0
    fi

    log "VICIdial installer $INSTALLER_VERSION"
    log "Target public host: $PUBLIC_HOST; VICIdial server IP: $SERVER_IP"
    run_stage swap create_or_enable_swap
    run_stage packages install_packages
    run_stage mariadb configure_mariadb
    run_stage asterisk build_asterisk
    run_stage vicidial-source checkout_vicidial
    create_secrets
    run_stage database create_database
    run_stage vicidial-runtime install_vicidial_runtime
    run_stage procps-overlay apply_procps_compatibility_overlay
    run_stage asterisk20-local-optimize-overlay apply_asterisk20_local_optimize_overlay
    run_stage asterisk-config configure_asterisk
    run_stage viciphone install_viciphone
    run_stage vicidial-data configure_vicidial_database_runtime
    run_stage permissions harden_runtime_permissions
    run_stage readonly-webroot finalize_readonly_webroot_compatibility
    run_stage firewall configure_firewall
    run_stage apache configure_apache
    run_stage supervision configure_supervision
    run_stage initial-access write_initial_access_file
    run_stage runtime-start start_and_generate_runtime
    run_stage manifest write_install_manifest
    CURRENT_STAGE="acceptance"
    log "Starting stage: acceptance"
    run_acceptance
    mark_stage acceptance
    log "Completed stage: acceptance"

    log "Installation and acceptance completed successfully."
    log "Admin URL: https://${PUBLIC_HOST}/vicidial/admin.php"
    log "Credentials: ${ACCESS_FILE} (root-only; read interactively)."
    log "Repeat checks: $0 --check-only"
}

if [[ "${BASH_SOURCE[0]:-}" == "$0" ]]; then
    main "$@"
fi
