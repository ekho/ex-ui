#!/bin/bash

red='\033[0;31m'
green='\033[0;32m'
blue='\033[0;34m'
yellow='\033[0;33m'
plain='\033[0m'

xui_folder="${XUI_MAIN_FOLDER:=/usr/local/x-ui}"
xui_service="${XUI_SERVICE:=/etc/systemd/system}"

# Check command exist function
_command_exists() {
    type "$1" &> /dev/null
}

# Fail, log and exit script function
_fail() {
    local msg=${1}
    echo -e "${red}${msg}${plain}"
    exit 2
}

stage_dir=""
xui_rc_temp=""
xui_script_temp=""

_cleanup_update_exit() {
    [[ -z "${stage_dir:-}" ]] || rm -rf -- "${stage_dir}"
    [[ -z "${xui_rc_temp:-}" ]] || rm -f -- "${xui_rc_temp}"
    [[ -z "${xui_script_temp:-}" ]] || rm -f -- "${xui_script_temp}"
}
trap _cleanup_update_exit EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

# check root
[[ $EUID -ne 0 ]] && _fail "FATAL ERROR: Please run this script with root privilege."

if _command_exists curl; then
    curl_bin=$(which curl)
else
    _fail "ERROR: Command 'curl' not found."
fi
# Check OS and set release variable
if [[ -f /etc/os-release ]]; then
    source /etc/os-release
    release=$ID
elif [[ -f /usr/lib/os-release ]]; then
    source /usr/lib/os-release
    release=$ID
else
    _fail "Failed to check the system OS, please contact the author!"
fi
echo "The OS release is: $release"

arch() {
    case "$(uname -m)" in
        x86_64 | x64 | amd64) echo 'amd64' ;;
        i*86 | x86) echo '386' ;;
        armv8* | armv8 | arm64 | aarch64) echo 'arm64' ;;
        armv7* | armv7 | arm) echo 'armv7' ;;
        armv6* | armv6) echo 'armv6' ;;
        armv5* | armv5) echo 'armv5' ;;
        s390x) echo 's390x' ;;
        *) echo "Unsupported CPU architecture!" >&2; return 1 ;;
    esac
}

arch >/dev/null || exit 1

gen_random_string() {
    local length="$1"
    openssl rand -base64 $((length * 2)) \
        | tr -dc 'a-zA-Z0-9' \
        | head -c "$length"
}

xui_env_file_path() {
    case "${release}" in
        ubuntu | debian | armbian)
            echo "/etc/default/x-ui"
            ;;
        arch | manjaro | parch | alpine)
            echo "/etc/conf.d/x-ui"
            ;;
        *)
            echo "/etc/sysconfig/x-ui"
            ;;
    esac
}

load_xui_env() {
    local env_file
    env_file="$(xui_env_file_path)"
    if [[ -r "$env_file" ]]; then
        set -a
        # shellcheck disable=SC1090
        source "$env_file"
        set +a
    fi
}

# Resolve the existing parent and reject relative paths and the filesystem root.
normalize_xui_folder() {
    local folder="$1" parent name resolved
    while [[ "$folder" == */ && "$folder" != "/" ]]; do folder="${folder%/}"; done
    [[ "$folder" == /* && "$folder" != "/" ]] || return 1
    name="${folder##*/}"
    [[ "$name" != "." && "$name" != ".." ]] || return 1
    parent="${folder%/*}"
    parent="$(cd -- "${parent:-/}" && pwd -P)" || return 1
    folder="${parent%/}/${name}"
    if [[ -d "$folder" ]]; then
        resolved="$(cd -- "$folder" && pwd -P)" || return 1
        [[ "$resolved" != "/" ]] || return 1
    fi
    printf '%s\n' "$folder"
}

is_nonempty_regular_file() {
    [[ ! -L "$1" && -f "$1" && -s "$1" ]]
}

prepare_update_environment() {
    load_xui_env
    xui_folder="$(normalize_xui_folder "${XUI_MAIN_FOLDER-$xui_folder}")" || _fail "ERROR: Invalid XUI_MAIN_FOLDER."
    # Limit the optional download proxy to GitHub requests.
    curl_cmd=("${curl_bin}")
    [[ -z "${XUI_UPDATE_PROXY:-}" ]] || curl_cmd+=(--proxy "${XUI_UPDATE_PROXY}")
}

install_base() {
    echo -e "${green}Updating and install dependency packages...${plain}"
    case "${release}" in
        ubuntu | debian | armbian)
            apt-get update > /dev/null 2>&1 && apt-get install -y -q curl tar tzdata socat openssl > /dev/null 2>&1 &&
                apt-get install -y -q --no-install-recommends cron > /dev/null 2>&1
            ;;
        fedora | amzn | virtuozzo | rhel | almalinux | rocky | ol)
            dnf makecache -y > /dev/null 2>&1 && dnf install -y -q cronie curl tar tzdata socat openssl > /dev/null 2>&1
            ;;
        centos)
            if [[ "${VERSION_ID}" =~ ^7 ]]; then
                yum makecache -y > /dev/null 2>&1 && yum install -y -q cronie curl tar tzdata socat openssl > /dev/null 2>&1
            else
                dnf makecache -y > /dev/null 2>&1 && dnf install -y -q cronie curl tar tzdata socat openssl > /dev/null 2>&1
            fi
            ;;
        arch | manjaro | parch)
            pacman -Sy --noconfirm cronie curl tar tzdata socat openssl > /dev/null 2>&1
            ;;
        opensuse-tumbleweed | opensuse-leap)
            zypper refresh > /dev/null 2>&1 && zypper -q install -y cron curl tar timezone socat openssl > /dev/null 2>&1
            ;;
        alpine)
            apk update > /dev/null 2>&1 && apk add dcron curl tar tzdata socat openssl > /dev/null 2>&1
            ;;
        *)
            apt-get update > /dev/null 2>&1 && apt install -y -q cron curl tar tzdata socat openssl > /dev/null 2>&1
            ;;
    esac
}

config_after_update() {
    local panel_needs_restart=0

    echo -e "${yellow}x-ui settings:${plain}"
    ${xui_folder}/x-ui setting -show

    # Properly detect empty cert by checking if cert: line exists and has content after it
    local existing_cert=$(${xui_folder}/x-ui setting -getCert 2> /dev/null | grep 'cert:' | awk -F': ' '{print $2}' | tr -d '[:space:]')
    local settings existing_webBasePath
    if ! settings=$("${xui_folder}/x-ui" setting -show) ||
        ! existing_webBasePath=$(printf '%s\n' "$settings" | awk '
            /^get .* failed, error info:/ { failed = 1 }
            /^hasDefaultCredential: (true|false)$/ { credentials++ }
            /^port: [0-9]+$/ { ports++ }
            /^webBasePath:/ { paths++; sub(/^webBasePath: ?/, ""); path = $0 }
            END {
                if (failed || credentials != 1 || ports != 1 || paths != 1 || (path != "" && path !~ /^\//)) exit 1
                print path
            }'); then
        echo -e "${red}Unable to read webBasePath; leaving existing settings unchanged.${plain}" >&2
        return 1
    fi
    existing_webBasePath=${existing_webBasePath#/}
    local existing_port=$(printf '%s\n' "$settings" | awk '/^port: / {print $2}')

    # Get server IP
    local URL_lists=(
        "https://api4.ipify.org"
        "https://ipv4.icanhazip.com"
        "https://v4.api.ipinfo.io/ip"
        "https://ipv4.myexternalip.com/raw"
        "https://4.ident.me"
        "https://check-host.net/ip"
    )
    local server_ip=""
    for ip_address in "${URL_lists[@]}"; do
        local response=$(curl -s -w "\n%{http_code}" --max-time 3 "${ip_address}" 2> /dev/null)
        local http_code=$(echo "$response" | tail -n1)
        local ip_result=$(echo "$response" | sed '$d' | tr -d '[:space:]"')
        if [[ "${http_code}" == "200" && "${ip_result}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            server_ip="${ip_result}"
            break
        fi
    done

    # Only used to print the access URL; never prompt, the web updater has no TTY.
    if [[ -z "$server_ip" ]]; then
        server_ip=$(hostname -I 2> /dev/null | awk '{print $1}')
        server_ip="${server_ip:-<server-ip>}"
    fi

    # Only an unset or default root path needs initialization.
    if [[ -z "$existing_webBasePath" ]]; then
        echo -e "${yellow}WebBasePath is missing or set to root. Generating a new one...${plain}"
        local config_webBasePath=$(gen_random_string 18)
        ${xui_folder}/x-ui setting -webBasePath "${config_webBasePath}"
        existing_webBasePath="${config_webBasePath}"
        panel_needs_restart=1
        echo -e "${green}New WebBasePath: ${config_webBasePath}${plain}"
    fi

    # An update only updates the panel: TLS stays exactly as configured. Set it up
    # explicitly from the x-ui menu (SSL Certificate Management).
    local access_scheme="http" access_host="${server_ip}"
    if [[ -n "$existing_cert" ]]; then
        access_scheme="https"
        access_host=$(basename "$(dirname "$existing_cert")")
    fi
    echo ""
    echo -e "${green}═══════════════════════════════════════════${plain}"
    echo -e "${green}     Panel Access Information              ${plain}"
    echo -e "${green}═══════════════════════════════════════════${plain}"
    echo -e "${green}Access URL: ${access_scheme}://${access_host}:${existing_port}/${existing_webBasePath}${plain}"
    echo -e "${green}═══════════════════════════════════════════${plain}"
    if [[ -z "$existing_cert" ]]; then
        echo -e "${yellow}No SSL certificate is configured; the panel is served over HTTP.${plain}"
        echo -e "${yellow}Run 'x-ui' and choose SSL Certificate Management to set one up.${plain}"
    fi

    if [[ "$panel_needs_restart" -eq 1 ]]; then
        echo -e "${yellow}Restarting panel to apply the new web base path...${plain}"
        systemctl restart x-ui 2> /dev/null || rc-service x-ui restart 2> /dev/null
    fi
}

# Delegate only to releases that can honor and persist the administrator's choice.
setup_fail2ban() {
    if [[ ! -x /usr/bin/x-ui ]] || ! grep -Fq 'setup_fail2ban_for_lifecycle()' /usr/bin/x-ui; then
        echo -e "${yellow}This release does not support the persistent IP Limit setup policy. Skipping automatic setup.${plain}"
        return 0
    fi
    if ! /usr/bin/x-ui setup-fail2ban update; then
        echo -e "${yellow}Fail2ban setup did not finish. Use the IP Limit menu to check its configuration.${plain}"
    fi
    return 0
}

# The hourly IP certificate job runs its own copy of the helpers in /usr/bin/x-ui.
refresh_ip_ssl_job() {
    [[ -f /root/cert/ip/.xui-ip-ssl/renew-v1 ]] || return 0
    grep -Fq 'ip_ssl_refresh_runner()' /usr/bin/x-ui || return 0
    echo -e "${green}Refreshing IP certificate renewal job...${plain}"
    if ! /usr/bin/x-ui refresh-ip-ssl-job; then
        echo -e "${yellow}The IP certificate renewal job could not be refreshed. Issue the certificate again from the SSL menu.${plain}"
    fi
    return 0
}

require_writable_update_paths() {
    local dir probe parent_dir
    parent_dir="$(dirname "${xui_folder}")"
    for dir in "$parent_dir" "/usr/bin"; do
        [[ -n "$dir" && -d "$dir" ]] || continue
        probe="${dir}/.x-ui-write-test.$$"
        # A real write test rather than [[ -w ]]: this runs as root, where a
        # permission bit means little and the test only reflects the file mode
        # and the mount flags, not an immutable attribute or a full filesystem.
        if ! : > "$probe" 2> /dev/null; then
            _fail "ERROR: ${dir} is not writable for this process (read-only mount, attribute or full filesystem). Run 'x-ui update' from a writable native host."
        fi
        rm -f "$probe"
    done
}

require_service_unit() {
    if [[ "${XUI_IN_DOCKER:-}" == true || -f /.dockerenv || -f /run/.containerenv ]]; then
        _fail "ERROR: Cannot update inside a container. Run docker compose pull && docker compose up -d on the host."
    fi
    local unit="${xui_service}/x-ui.service"
    [[ $release == "alpine" ]] && unit="/etc/init.d/x-ui"
    [[ -f "${unit}" ]] && return 0
    _fail "ERROR: x-ui service unit not installed."
}

# Major version of the local systemd, 0 when it cannot be determined. The
# SystemCallFilter=@system-service group only exists from systemd 239 on (other
# @-named groups exist since 231); on older versions an unknown group is not
# ignored safely, the filter stays in force and leaves a whitelist the panel
# cannot run under.
_xui_systemd_major_version() {
    local version=""
    if command -v systemctl > /dev/null 2>&1; then
        version="$(systemctl --version 2>/dev/null | awk 'NR == 1 {print $2}')"
    fi
    if [[ ! "$version" =~ ^[0-9]+$ ]]; then
        echo 0
        return 0
    fi
    echo "$version"
}

# The shipped units list hardening that older systemd does not know: the
# directive is logged and ignored at load time rather than rejected, so the
# panel still starts, only without that protection. Each entry is the systemd
# release that introduced the directive (systemd.exec(5)); everything else in
# the unit predates the oldest systemd install.sh supports (CentOS 7 has 219).
# SystemCallFilter= is listed because the drop-in only writes it from 239 on.
_xui_warn_unsupported_hardening() {
    local version entry missing=""
    version="$(_xui_systemd_major_version)"
    [[ "$version" -gt 0 ]] || return 0
    for entry in RestrictRealtime:231 ReadWritePaths:231 ProtectKernelTunables:232 \
        ProtectKernelModules:232 RestrictNamespaces:233 LockPersonality:235 \
        SystemCallFilter:239 ProtectHostname:242 RestrictSUIDSGID:242 \
        ProtectKernelLogs:244 ProtectClock:245; do
        if [[ "$version" -lt "${entry##*:}" ]]; then
            missing="${missing:+$missing, }${entry%%:*} (${entry##*:})"
        fi
    done
    [[ -n "$missing" ]] || return 0
    echo -e "${yellow}Note: systemd ${version} ignores part of the hardening in x-ui.service; the panel still starts.${plain}"
    echo "      Not applied, needs a newer systemd: ${missing}."
    if [[ "$version" -lt 231 ]]; then
        echo "      The panel's folders stay writable through ReadWriteDirectories=, the alias this script installs."
    fi
    echo "      The rest of the hardening is in force. Upgrade systemd to apply the above."
    return 0
}

# ProtectSystem=full makes /usr, /boot, /efi and /etc read-only. ProtectSystem=
# strict would make the whole hierarchy read-only (only the kernel API
# filesystems stay as they are), and that would break the panel's own use of
# /tmp. The panel's stores are configurable (XUI_DB_FOLDER, XUI_LOG_FOLDER,
# XUI_BIN_FOLDER), and XUI_MAIN_FOLDER is the folder install.sh/update.sh place
# the files in -- the unit's WorkingDirectory on a stock install, and what a
# relative XUI_BIN_FOLDER is resolved against. So a hard-coded list in the unit
# either misses a relocated store -- the panel then cannot write its own SQLite
# database and sits in a Restart=on-failure loop -- or forces the operator to
# edit a file that every install/update overwrites from the release tarball.
# install.sh and update.sh therefore regenerate the drop-in from the folders
# actually in use, and the unit's own ReadWritePaths only carry the
# plain-install defaults. A relocated store means re-running install or update:
# the drop-in is only written here.
_xui_service_write_paths_dropin() {
    # $1 is the env file to resolve the XUI_* folders from; callers pass nothing
    # and get the OS-specific path the unit itself uses.
    local env_file="${1:-}"
    local dropin_dir dropin temp_file
    local db_folder log_folder bin_folder main_folder
    local path line="" whitespace_paths="" seen_paths="" escaped_path

    if [[ -z "$env_file" ]]; then
        env_file="$(xui_env_file_path)"
    fi
    if [[ -r "$env_file" ]]; then
        set -a
        # shellcheck disable=SC1090
        source "$env_file"
        set +a
    fi

    # XUI_* wins over the script's own default: the unit hands that same env
    # file to the panel through EnvironmentFile=, so these are the folders it
    # will actually use.
    main_folder="${XUI_MAIN_FOLDER:-${xui_folder}}"
    db_folder="${XUI_DB_FOLDER:-/etc/x-ui}"
    log_folder="${XUI_LOG_FOLDER:-/var/log/x-ui}"
    # An empty XUI_BIN_FOLDER resolves to "bin" relative to the panel's working
    # directory, which the unit sets to the main folder.
    bin_folder="${XUI_BIN_FOLDER:-bin}"
    if [[ "$bin_folder" != /* ]]; then
        bin_folder="${main_folder%/}/${bin_folder#./}"
    fi

    for path in "$db_folder" "$log_folder" "$bin_folder" "$main_folder"; do
        [[ "$path" == /* ]] || continue
        # ReadWritePaths= is a whitespace-separated list, and a folder whose
        # name contains whitespace cannot be written into it without relying on
        # quoting. A wrong entry makes systemd reject the whole drop-in and the
        # panel would not start, so leave such a folder out and say so instead.
        if [[ "$path" != "${path//[[:space:]]/}" ]]; then
            whitespace_paths="${whitespace_paths:+$whitespace_paths }$path"
            continue
        fi
        case " $seen_paths " in
            *" $path "*) continue ;;
        esac
        seen_paths="${seen_paths}${seen_paths:+ }$path"
        # systemd expands %-specifiers in unit files, so a folder name carrying
        # a literal % has to be written as %%, or the entry stops naming the
        # folder systemd is meant to keep writable.
        escaped_path="${path//%/%%}"
        line="${line} -${escaped_path}"
    done
    if [[ -n "$whitespace_paths" ]]; then
        echo "Warning: these folders contain whitespace and were left out of" >&2
        echo "         10-xui-sandbox.conf: $whitespace_paths" >&2
        echo "         The panel cannot write to them under the unit's sandbox." >&2
    fi
    line="${line# }"
    [[ -n "$line" ]] || return 1

    dropin_dir="${xui_service}/x-ui.service.d"
    dropin="${dropin_dir}/10-xui-sandbox.conf"
    temp_file="${dropin}.tmp.$$"

    mkdir -p "$dropin_dir" || return 1
    cat > "$temp_file" << EOF
# Regenerated by install.sh/update.sh on every install and update: edits here
# are lost, and the list only reflects the XUI_* variables read from
# ${env_file} at that moment. Re-run install/update after moving a store.
# It lists the folders the panel writes to. Put local additions in their own
# drop-in, for example 20-x-ui-local.conf, which nothing here touches.
[Service]
ReadWritePaths=${line}
ReadWriteDirectories=${line}
EOF
    if [[ "$(_xui_systemd_major_version)" -ge 239 ]]; then
        cat >> "$temp_file" << 'EOF'
# @system-service needs systemd >= 239; on older versions the unknown group
# would leave the panel with a filter it cannot start under (x-ui.service.*).
SystemCallFilter=@system-service
SystemCallErrorNumber=EPERM
EOF
    fi
    if [[ ! -s "$temp_file" ]]; then
        rm -f "$temp_file"
        return 1
    fi
    chmod 644 "$temp_file"
    mv -f "$temp_file" "$dropin" || { rm -f "$temp_file"; return 1; }
    if command -v systemctl > /dev/null 2>&1; then
        systemctl daemon-reload > /dev/null 2>&1 || true
    fi
    return 0
}

# Replace the systemd unit atomically from the verified release.
_install_xui_service_unit() {
    local source="$1"
    local dest="${xui_service}/x-ui.service"
    local temp_file="${dest}.tmp.$$"

    rm -f "$temp_file"
    cp -f "$source" "$temp_file" > /dev/null 2>&1
    if [[ $? -ne 0 ]]; then
        rm -f "$temp_file"
        return 1
    fi
    if [[ ! -s "$temp_file" ]]; then
        rm -f "$temp_file"
        return 1
    fi
    mv -f "$temp_file" "$dest"
    if [[ $? -ne 0 ]]; then
        rm -f "$temp_file"
        return 1
    fi
    if ! _xui_service_write_paths_dropin; then
        echo -e "${yellow}Warning: could not refresh ${xui_service}/x-ui.service.d/10-xui-sandbox.conf.${plain}"
        echo -e "${yellow}If XUI_DB_FOLDER or XUI_LOG_FOLDER points outside /etc/x-ui and /var/log/x-ui, the panel may not be able to write to it under ProtectSystem=full.${plain}"
    fi
    _xui_warn_unsupported_hardening
    return 0
}

# Both installers are standalone downloads. Keep release checks identical.
check_ex_ui_installation() {
    local version number='(0|[1-9][0-9]*)'
    local pattern="^ex-ui ${number}[.]${number}[.]${number}(-rc[.]${number}|-dev([+][0-9a-f]+)?)?$"
    [[ ! -L "$xui_folder" ]] && is_nonempty_regular_file "$xui_folder/x-ui" &&
        version=$("$xui_folder/x-ui" -v 2>/dev/null) && [[ "$version" =~ $pattern ]] || {
        echo "This is not a recognized ex-ui installation. Automatic migration from 3x-ui is unsupported." >&2
        return 1
    }
}

check_ex_ui_tag() {
    local number='(0|[1-9][0-9]*)'
    local pattern="^ex-v${number}[.]${number}[.]${number}"
    [[ "$2" == explicit ]] && pattern+="(-rc[.]${number})?"
    [[ "$1" =~ ${pattern}$ ]] || {
        echo "Source returned an unexpected x-ui version: $1. Expected ex-vX.Y.Z or an explicitly selected ex-vX.Y.Z-rc.N." >&2
        return 1
    }
}

check_ex_ui_archive() {
    local dir="$1" tag="$2" version
    if [[ -L "$dir" || ! -d "$dir" ]] || ! is_nonempty_regular_file "$dir/x-ui" ||
        ! is_nonempty_regular_file "$dir/x-ui.sh"; then
        echo "Extracted release must contain a real x-ui directory and nonempty regular x-ui and x-ui.sh files." >&2
        return 1
    fi
    local platform core
    platform=$(arch) || return 1
    core="$dir/bin/xray-linux-$platform"
    if [[ -L "$dir/bin" || ! -d "$dir/bin" ]] || ! is_nonempty_regular_file "$core" || ! chmod +x "$core"; then
        echo "Invalid bundled Xray: expected a nonempty regular bin/xray-linux-$platform." >&2
        return 1
    fi
    # Xray uses arm32 for all 32-bit ARM variants at runtime.
    if [[ "$platform" == armv[567] ]]; then
        if [[ -e "$dir/bin/xray-linux-arm32" || -L "$dir/bin/xray-linux-arm32" ]] ||
            ! mv "$core" "$dir/bin/xray-linux-arm32"; then
            echo "Invalid bundled Xray: cannot stage xray-linux-arm32." >&2
            return 1
        fi
    fi
    if ! chmod +x "$dir/x-ui" || ! version=$("$dir/x-ui" -v 2>/dev/null) || [[ "$version" != "ex-ui ${tag#ex-v}" ]]; then
        echo "Staged panel does not match $tag." >&2
        return 1
    fi
    case "$release" in
        alpine) service_file=x-ui.rc ;;
        ubuntu | debian | armbian) service_file=x-ui.service.debian ;;
        arch | manjaro | parch) service_file=x-ui.service.arch ;;
        *) service_file=x-ui.service.rhel ;;
    esac
    if [[ "$release" != alpine ]] && is_nonempty_regular_file "$dir/x-ui.service"; then
        service_file=x-ui.service
    fi
    is_nonempty_regular_file "$dir/$service_file" || {
        echo "Missing or invalid $service_file in the release archive." >&2
        return 1
    }
}

verify_release_checksum() {
    local url="$1" file="$2" sums="$2.sha256" code expected actual curl_rc=0
    rm -f "${sums}"
    code=$("${curl_cmd[@]}" -sL --retry 3 --retry-delay 3 --connect-timeout 15 --max-time 60 -o "${sums}" -w '%{http_code}' "${url}.sha256") || curl_rc=$?
    if [[ "${code}" == "200" ]] && { [[ "$curl_rc" -eq 0 ]] || [[ -s "${sums}" ]]; }; then
        expected=$(awk 'NR == 1 {print $1}' "${sums}")
        actual=$(sha256sum "${file}" | awk '{print $1}')
        if [[ ! "${expected}" =~ ^[0-9a-f]{64}$ || "${expected}" != "${actual}" ]]; then
            rm -f "${sums}" "${file}"
            echo -e "${red}Checksum mismatch for $(basename "${file}"): expected ${expected:-<none>}, got ${actual}${plain}"
            return 1
        fi
        if [[ "$curl_rc" -eq 0 ]]; then
            rm -f "${sums}"
            echo -e "${green}Checksum verified: ${actual}${plain}"
            return 0
        fi
    fi
    rm -f "${sums}"
    rm -f "${file}"
    echo -e "${red}Failed to verify checksum for $(basename "${file}") (HTTP ${code}, curl exit ${curl_rc}).${plain}"
    return 1
}

update_x-ui() {
    local parent_dir
    parent_dir="$(dirname "${xui_folder}")"
    cd "${parent_dir}" || _fail "ERROR: Cannot enter parent directory ${parent_dir}"

    check_ex_ui_installation || exit 2
    [[ ! -L "$xui_folder/bin" ]] || _fail "ERROR: Refusing to replace files through a linked bin directory."
    local tag_version="${1:-${XUI_UPDATE_TAG:-}}" selection=explicit service_file
    if [[ -z "$tag_version" ]]; then
        selection=stable
        tag_version=$("${curl_cmd[@]}" -fsSL "https://api.github.com/repos/ekho/ex-ui/releases/latest" | sed -nE 's/.*"tag_name"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p')
    fi
    check_ex_ui_tag "$tag_version" "$selection" || exit 2
    echo "Downloading new x-ui version: $tag_version"
    stage_dir="$(mktemp -d "${parent_dir}/.x-ui-update-stage.XXXXXX")" || _fail "ERROR: Failed to create staging directory in ${parent_dir}"
    local archive
    archive="${stage_dir}/x-ui-linux-$(arch).tar.gz"
    local url="https://github.com/ekho/ex-ui/releases/download/$tag_version/${archive##*/}"
    "${curl_cmd[@]}" -fLRo "${archive}" "$url" 2> /dev/null
    if [[ $? -ne 0 ]]; then
        _fail "ERROR: Failed to download native ex-ui archive $url. No changes made."
    fi
    if [[ ! -s "${archive}" ]]; then
        _fail "ERROR: Downloaded x-ui release archive is empty, please be sure that your server can access GitHub"
    fi
    verify_release_checksum "$url" "${archive}" || _fail "ERROR: Release checksum verification failed. The current installation is untouched."

    # Extract and verify the release archive in staging BEFORE stopping or
    # modifying the live installation, so corrupt downloads never brick the panel.
    echo -e "${green}Verifying new x-ui release archive...${plain}"
    if ! tar -xzf "${archive}" -C "${stage_dir}" > /dev/null 2>&1; then
        _fail "ERROR: Failed to extract the x-ui release archive. The current installation is untouched."
    fi
    rm -f "${archive}"
    check_ex_ui_archive "$stage_dir/x-ui" "$tag_version" || exit 2
    require_service_unit
    require_writable_update_paths
    install_base || { echo "Dependency installation failed." >&2; exit 1; }
    if [[ $release == alpine ]]; then
        xui_rc_temp="/etc/init.d/x-ui.tmp.$$"
        rm -f "$xui_rc_temp"
        cp -f "$stage_dir/x-ui/$service_file" "$xui_rc_temp" || _fail "Failed to stage x-ui.rc."
    fi

    if [[ -e "${xui_folder}/" ]]; then
        require_service_unit
        echo -e "${green}Stopping x-ui...${plain}"
        # Keep the stopped, disabled unit in place so an update can be retried
        # if migration fails before the replacement unit is installed.
        if [[ $release == "alpine" ]]; then
            rc-service x-ui stop > /dev/null 2>&1
            rc-update del x-ui > /dev/null 2>&1
        else
            systemctl stop x-ui > /dev/null 2>&1
            systemctl disable x-ui > /dev/null 2>&1
        fi
        # Kill any leftover mtg (MTProto) sidecars. x-ui runs them outside its own
        # lifecycle, so on Linux a stale one can survive the stop and keep holding
        # an inbound port with an outdated secret, silently breaking new clients.
        # The new panel respawns a clean mtg per inbound on next start.
        pkill -f 'mtg-linux-[^ ]* run ' > /dev/null 2>&1 || true
        pkill -f 'tuic-server.*-c .*bin/tuic/tuic_[0-9]+\.json' > /dev/null 2>&1 || true
        echo -e "${green}Removing old x-ui version...${plain}"
        local template
        for template in x-ui.service x-ui.service.debian x-ui.service.arch x-ui.service.rhel; do
            if [[ ! "${xui_folder}/${template}" -ef "${xui_service}/x-ui.service" ]]; then
                rm -f "${xui_folder}/${template}" > /dev/null 2>&1
            fi
        done
        rm -f "${xui_folder}/x-ui" > /dev/null 2>&1
        rm -f "${xui_folder}/x-ui.sh" > /dev/null 2>&1
        echo -e "${green}Removing old mtg version...${plain}"
        rm -f "${xui_folder}/bin/mtg-linux-$(arch)" > /dev/null 2>&1
        echo -e "${green}Removing old xray version...${plain}"
        rm -f "${xui_folder}/bin/xray-linux-$(arch)" > /dev/null 2>&1
        echo -e "${green}Removing old README and LICENSE file...${plain}"
        rm -f "${xui_folder}/bin/README.md" > /dev/null 2>&1
        rm -f "${xui_folder}/bin/LICENSE" > /dev/null 2>&1
        rm -f "${xui_folder}/bin/tuic-server" > /dev/null 2>&1
        rm -rf "${xui_folder}/bin/tuic" > /dev/null 2>&1
    else
        _fail "ERROR: x-ui not installed."
    fi

    echo -e "${green}Installing new x-ui version...${plain}"
    # Tar replaces colliding entries (including running binaries and symlinks).
    # pipefail catches an archive producer failure as well as extraction failure.
    if ! (set -o pipefail; tar -cf - -C "${stage_dir}/x-ui" . | tar -xf - -C "${xui_folder}"); then
        _fail "ERROR: Failed to apply staged x-ui files into ${xui_folder}"
    fi
    cd "${xui_folder}" || _fail "ERROR: Failed to enter ${xui_folder}"
    if ! is_nonempty_regular_file x-ui || ! is_nonempty_regular_file x-ui.sh; then
        _fail "ERROR: Installed x-ui binary or x-ui.sh is invalid in ${xui_folder}"
    fi
    chmod +x x-ui > /dev/null 2>&1

    if [[ $(arch) == armv[567] ]]; then
        if [[ -f bin/mtg-linux-$(arch) ]]; then
            mv bin/mtg-linux-$(arch) bin/mtg-linux-arm > /dev/null 2>&1
            chmod +x bin/mtg-linux-arm > /dev/null 2>&1
        fi
    fi

    if [[ -f bin/mtg-linux-arm ]]; then
        chmod +x bin/mtg-linux-arm > /dev/null 2>&1
    elif [[ -f bin/mtg-linux-$(arch) ]]; then
        chmod +x bin/mtg-linux-$(arch) > /dev/null 2>&1
    fi

    # The archive's x-ui.sh is built from the same commit as the binary.
    echo -e "${green}Installing x-ui.sh script...${plain}"
    xui_script_temp="/usr/bin/x-ui-temp.$$"
    if ! cp -f x-ui.sh "${xui_script_temp}" || ! mv -f "${xui_script_temp}" /usr/bin/x-ui; then
        rm -f "${xui_script_temp}"
        _fail "ERROR: Failed to install x-ui.sh script"
    fi

    xui_script_temp=""
    chmod +x "${xui_folder}/x-ui.sh" > /dev/null 2>&1
    chmod +x /usr/bin/x-ui > /dev/null 2>&1
    mkdir -p /var/log/x-ui > /dev/null 2>&1

    echo -e "${green}Changing owner...${plain}"
    chown -R root:root ${xui_folder} > /dev/null 2>&1

    if [[ -f /usr/local/libexec/3x-ui-pg-maintenance ]]; then
        echo -e "${green}Refreshing PostgreSQL maintenance runner...${plain}"
        if install -m 0755 -o root -g root "${xui_folder}/x-ui" /usr/local/libexec/3x-ui-pg-maintenance.new; then
            mv -f /usr/local/libexec/3x-ui-pg-maintenance.new /usr/local/libexec/3x-ui-pg-maintenance
        else
            rm -f /usr/local/libexec/3x-ui-pg-maintenance.new
            _fail "ERROR: Failed to refresh PostgreSQL maintenance runner"
        fi
    fi

    if [ -f "${xui_folder}/bin/config.json" ]; then
        echo -e "${green}Changing on config file permissions...${plain}"
        chmod 640 ${xui_folder}/bin/config.json > /dev/null 2>&1
    fi

    # Finish the schema/data migrations before the service starts.
    echo -e "${green}Migrating database...${plain}"
    if ! "${xui_folder}/x-ui" migrate; then
        if [[ $release == "alpine" ]]; then
            rm -f "${xui_rc_temp}"
        fi
        _fail "ERROR: Database migration failed; x-ui was not started. Fix the migration error and rerun the update."
    fi
    setup_fail2ban
    refresh_ip_ssl_job

    if [[ $release == "alpine" ]]; then
        echo -e "${green}Installing startup unit x-ui.rc...${plain}"
        mv -f "${xui_rc_temp}" /etc/init.d/x-ui
        if [[ $? -ne 0 ]]; then
            rm -f "${xui_rc_temp}"
            _fail "ERROR: Failed to install startup unit x-ui.rc"
        fi
        xui_rc_temp=""
        chmod +x /etc/init.d/x-ui > /dev/null 2>&1
        chown root:root /etc/init.d/x-ui > /dev/null 2>&1
        rc-update add x-ui > /dev/null 2>&1
        rc-service x-ui start > /dev/null 2>&1
    else
        _install_xui_service_unit "$service_file" || _fail "Failed to install $service_file."
        chown root:root ${xui_service}/x-ui.service > /dev/null 2>&1
        chmod 644 ${xui_service}/x-ui.service > /dev/null 2>&1
        systemctl daemon-reload > /dev/null 2>&1
        systemctl enable x-ui > /dev/null 2>&1
        systemctl start x-ui > /dev/null 2>&1
    fi

    config_after_update

    echo -e "${green}x-ui ${tag_version}${plain} updating finished, it is running now..."
    echo -e ""
    echo -e "┌───────────────────────────────────────────────────────┐
│  ${blue}x-ui control menu usages (subcommands):${plain}              │
│                                                       │
│  ${blue}x-ui${plain}              - Admin Management Script          │
│  ${blue}x-ui start${plain}        - Start                            │
│  ${blue}x-ui stop${plain}         - Stop                             │
│  ${blue}x-ui restart${plain}      - Restart                          │
│  ${blue}x-ui status${plain}       - Current Status                   │
│  ${blue}x-ui settings${plain}     - Current Settings                 │
│  ${blue}x-ui enable${plain}       - Enable Autostart on OS Startup   │
│  ${blue}x-ui disable${plain}      - Disable Autostart on OS Startup  │
│  ${blue}x-ui log${plain}          - Check logs                       │
│  ${blue}x-ui banlog${plain}       - Check Fail2ban ban logs          │
│  ${blue}x-ui update${plain}       - Update                           │
│  ${blue}x-ui legacy${plain}       - Select ex-ui release             │
│  ${blue}x-ui install${plain}      - Install                          │
│  ${blue}x-ui uninstall${plain}    - Uninstall                        │
└───────────────────────────────────────────────────────┘"
}

echo -e "${green}Running...${plain}"
prepare_update_environment
require_service_unit
update_x-ui "$@"
