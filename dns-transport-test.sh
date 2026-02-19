#!/usr/bin/env bash
#
# dns-transport-test.sh
# Test DNS servers for secure transport protocols (DoH and DoT)
#
# Usage:
#   ./dns-transport-test.sh [-f file] [-o logfile] [-c] [-t timeout] [-v] [-k] [server1 server2 ...]
#
# Options:
#   -f, --file FILE      Read DNS servers from FILE (one per line)
#   -o, --output FILE    Write test results to log FILE
#   -c, --common         Test common public DNS servers (Google, Cloudflare, etc.)
#   -t, --timeout SECS   Connection timeout in seconds (default: 5)
#   -v, --verbose        Show detailed output
#   -k, --insecure       Skip TLS certificate verification (for TLS inspection networks)
#   -h, --help           Show this help message
#
# If no servers are specified, tests default internal servers.
#
# Examples:
#   ./dns-transport-test.sh              # Test default internal servers
#   ./dns-transport-test.sh -c           # Test common public DNS servers
#   ./dns-transport-test.sh 8.8.8.8      # Test specific server
#   ./dns-transport-test.sh -f servers.txt
#   ./dns-transport-test.sh -o results.log 8.8.8.8
#   ./dns-transport-test.sh -v -t 10 9.9.9.9
#

set -uo pipefail

# Default settings
TIMEOUT=5
VERBOSE=false
SERVERS=()
INPUT_FILE=""
OUTPUT_FILE=""
USE_COMMON=false
INSECURE=false

# Default DNS servers (Common public DNS servers)
DEFAULT_SERVERS=(
    "8.8.8.8"           # Google DNS
    "8.8.4.4"           # Google DNS Secondary
    "1.1.1.1"           # Cloudflare DNS
    "1.0.0.1"           # Cloudflare DNS Secondary
    "9.9.9.9"           # Quad9 DNS
    "149.112.112.112"   # Quad9 DNS Secondary
    "208.67.222.222"    # OpenDNS
    "208.67.220.220"    # OpenDNS Secondary
    "94.140.14.14"      # AdGuard DNS
    "94.140.15.15"      # AdGuard DNS Secondary
    "185.228.168.9"     # CleanBrowsing DNS
    "185.228.169.9"     # CleanBrowsing DNS Secondary
    "76.76.19.19"       # Alternate DNS
    "76.223.122.150"    # Alternate DNS Secondary
)

# Common public DNS servers with secure transport (alias to default)
COMMON_DNS_SERVERS=("${DEFAULT_SERVERS[@]}")

# Get common name for a DNS server IP
get_dns_name() {
    local server="$1"
    case "$server" in
        8.8.8.8)            echo "Google DNS" ;;
        8.8.4.4)            echo "Google DNS Secondary" ;;
        1.1.1.1)            echo "Cloudflare DNS" ;;
        1.0.0.1)            echo "Cloudflare DNS Secondary" ;;
        9.9.9.9)            echo "Quad9 DNS" ;;
        149.112.112.112)    echo "Quad9 DNS Secondary" ;;
        208.67.222.222)     echo "OpenDNS" ;;
        208.67.220.220)     echo "OpenDNS Secondary" ;;
        94.140.14.14)       echo "AdGuard DNS" ;;
        94.140.15.15)       echo "AdGuard DNS Secondary" ;;
        185.228.168.9)      echo "CleanBrowsing DNS" ;;
        185.228.169.9)      echo "CleanBrowsing DNS Secondary" ;;
        76.76.19.19)        echo "Alternate DNS" ;;
        76.223.122.150)     echo "Alternate DNS Secondary" ;;
        *)                  echo "" ;;
    esac
}

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color
BOLD='\033[1m'

# Check if colors should be disabled (non-terminal output)
if [[ ! -t 1 ]]; then
    RED=""
    GREEN=""
    YELLOW=""
    BLUE=""
    CYAN=""
    NC=""
    BOLD=""
fi

# Strip ANSI color codes from text
strip_colors() {
    echo -e "$1" | sed 's/\x1b\[[0-9;]*m//g'
}

# Output to both console and log file (if specified)
output() {
    local text="$1"
    echo -e "$text"
    if [[ -n "$OUTPUT_FILE" ]]; then
        strip_colors "$text" >> "$OUTPUT_FILE"
    fi
}

# Output without newline
output_n() {
    local text="$1"
    echo -en "$text"
    if [[ -n "$OUTPUT_FILE" ]]; then
        strip_colors "$text" | tr -d '\n' >> "$OUTPUT_FILE"
    fi
}

# Printf wrapper for output
output_printf() {
    local format="$1"
    shift
    # shellcheck disable=SC2059
    printf "$format" "$@"
    if [[ -n "$OUTPUT_FILE" ]]; then
        # shellcheck disable=SC2059
        printf "$format" "$@" | sed 's/\x1b\[[0-9;]*m//g' >> "$OUTPUT_FILE"
    fi
}

# Initialize log file with header
init_log_file() {
    if [[ -n "$OUTPUT_FILE" ]]; then
        cat > "$OUTPUT_FILE" << EOF
================================================================================
DNS Secure Transport Test Results
================================================================================
Date: $(date '+%Y-%m-%d %H:%M:%S %Z')
Host: $(hostname)
================================================================================

EOF
    fi
}

# Print colored output
print_status() {
    local color="$1"
    local status="$2"
    local message="$3"
    output_printf "  ${color}[%s]${NC} %s\n" "$status" "$message"
}

print_header() {
    output "\n${BOLD}${BLUE}Testing: $1${NC}"
    output "────────────────────────────────────────"
}

print_result_line() {
    local protocol="$1"
    local status="$2"
    local details="$3"
    
    if [[ "$status" == "OK" ]]; then
        output_printf "  ${GREEN}✓${NC} %-6s ${GREEN}%-10s${NC} %s\n" "$protocol" "$status" "$details"
    elif [[ "$status" == "FAIL" ]]; then
        output_printf "  ${RED}✗${NC} %-6s ${RED}%-10s${NC} %s\n" "$protocol" "$status" "$details"
    else
        output_printf "  ${YELLOW}?${NC} %-6s ${YELLOW}%-10s${NC} %s\n" "$protocol" "$status" "$details"
    fi
}

usage() {
    cat << EOF
${BOLD}DNS Secure Transport Tester${NC}

Test DNS servers for reliable/secure transport protocols:
  - DoT (DNS over TLS) - Port 853
  - DoH (DNS over HTTPS) - Port 443

${BOLD}Usage:${NC}
  $0 [-f file] [-o logfile] [-t timeout] [-v] [-c] [server1 server2 ...]

${BOLD}Options:${NC}
  -f, --file FILE      Read DNS servers from FILE (one per line)
  -o, --output FILE    Write test results to log FILE
  -c, --common         Test common public DNS servers (Google, Cloudflare, etc.)
  -t, --timeout SECS   Connection timeout in seconds (default: 5)
  -v, --verbose        Show detailed output including certificate info
  -k, --insecure       Skip TLS certificate verification (for networks with TLS inspection)
  -h, --help           Show this help message

${BOLD}Default Behavior:${NC}
  If no servers are specified, the common public DNS servers are tested (same as -c).

${BOLD}Examples:${NC}
  $0                   # Test default common public servers
  $0 8.8.8.8 1.1.1.1   # Test specific servers
  $0 -c                # Test common public DNS servers
  $0 -c 10.0.0.1       # Test common servers plus custom server
  $0 -f servers.txt    # Read servers from file
  $0 -o results.log    # Save results to log file
  $0 -c -o dns-test.log  # Test common servers and log results
  $0 -v -t 10 9.9.9.9  # Verbose mode with 10s timeout
  echo "8.8.8.8" | $0 -f -  # Read from stdin

${BOLD}Input File Format:${NC}
  One DNS server per line. Lines starting with # are ignored.
  Blank lines are ignored.

${BOLD}Common Public DNS Servers (--common):${NC}
  8.8.8.8 / 8.8.4.4           - Google DNS
  1.1.1.1 / 1.0.0.1           - Cloudflare DNS
  9.9.9.9 / 149.112.112.112   - Quad9 DNS
  208.67.222.222 / .220       - OpenDNS
  94.140.14.14 / .15          - AdGuard DNS
  185.228.168.9 / 169.9       - CleanBrowsing DNS
  76.76.19.19                 - Alternate DNS

EOF
    exit 0
}

log_verbose() {
    if [[ "$VERBOSE" == "true" ]]; then
        output "  ${CYAN}[DEBUG]${NC} $1"
    fi
}

# Check for required tools
check_dependencies() {
    local missing=()
    
    if ! command -v openssl &> /dev/null; then
        missing+=("openssl")
    fi
    
    if ! command -v curl &> /dev/null; then
        missing+=("curl")
    fi
    
    if [[ ${#missing[@]} -gt 0 ]]; then
        echo -e "${RED}Error: Missing required tools: ${missing[*]}${NC}" >&2
        echo "Please install them and try again." >&2
        exit 1
    fi
}

# Test DNS resolution via plain DNS (UDP/TCP port 53)
test_resolve_plain() {
    local server="$1"
    local domain="$2"
    local ip=""
    
    log_verbose "Testing plain DNS resolution of $domain via $server..."
    
    # Try using dig first (preferred)
    if command -v dig &> /dev/null; then
        ip=$(timeout "$TIMEOUT" dig +short +tries=1 +time="$TIMEOUT" "@${server}" "$domain" A 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | head -1)
    # Fallback to nslookup
    elif command -v nslookup &> /dev/null; then
        ip=$(timeout "$TIMEOUT" nslookup "$domain" "$server" 2>/dev/null | awk '/^Address: / { print $2 }' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | head -1)
    # Fallback to host command
    elif command -v host &> /dev/null; then
        ip=$(timeout "$TIMEOUT" host -W "$TIMEOUT" "$domain" "$server" 2>/dev/null | awk '/has address/ { print $4 }' | head -1)
    else
        echo "SKIP:No DNS tools (dig/nslookup/host)"
        return 2
    fi
    
    if [[ -n "$ip" ]]; then
        echo "OK:$ip"
        return 0
    else
        echo "FAIL:No response"
        return 1
    fi
}

# Test DNS resolution via DoT (DNS over TLS, port 853)
test_resolve_dot() {
    local server="$1"
    local domain="$2"
    local ip=""
    
    log_verbose "Testing DoT resolution of $domain via $server..."
    
    # Map well-known IPs to their hostnames for proper SNI
    local sni_name="$server"
    case "$server" in
        8.8.8.8|8.8.4.4)               sni_name="dns.google" ;;
        1.1.1.1|1.0.0.1)               sni_name="cloudflare-dns.com" ;;
        9.9.9.9|149.112.112.112)       sni_name="dns.quad9.net" ;;
        208.67.222.222|208.67.220.220) sni_name="dns.opendns.com" ;;
        94.140.14.14|94.140.15.15)     sni_name="dns.adguard.com" ;;
        185.228.168.9|185.228.169.9)   sni_name="doh.cleanbrowsing.org" ;;
    esac
    
    # Prefer kdig if available (from knot-dnsutils)
    if command -v kdig &> /dev/null; then
        ip=$(timeout "$TIMEOUT" kdig +tls +short "@${server}" "$domain" A 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | head -1)
        if [[ -n "$ip" ]]; then
            echo "OK:$ip"
            return 0
        else
            echo "FAIL:No response via kdig"
            return 1
        fi
    fi
    
    # Fallback: Check if DoT port is reachable, but we can't actually resolve without kdig
    if ! timeout "$TIMEOUT" bash -c "echo >/dev/tcp/${server}/853" 2>/dev/null; then
        echo "FAIL:Port 853 not reachable"
        return 1
    fi
    
    # Try TLS connection to see if DoT is available
    local tls_output
    tls_output=$(echo "Q" | timeout "$TIMEOUT" openssl s_client \
        -connect "${server}:853" \
        -servername "$sni_name" \
        -alpn dot \
        2>&1)
    
    if echo "$tls_output" | grep -q "BEGIN CERTIFICATE"; then
        echo "SKIP:DoT available but kdig not installed"
        return 2
    else
        echo "FAIL:DoT not available"
        return 1
    fi
}

# Test DNS resolution via DoH (DNS over HTTPS, port 443)
test_resolve_doh() {
    local server="$1"
    local domain="$2"
    local ip=""
    
    log_verbose "Testing DoH resolution of $domain via $server..."
    
    # Map well-known IPs to their DoH base URLs
    local doh_base=""
    case "$server" in
        8.8.8.8|8.8.4.4)               doh_base="https://dns.google" ;;
        1.1.1.1|1.0.0.1)               doh_base="https://cloudflare-dns.com" ;;
        9.9.9.9|149.112.112.112)       doh_base="https://dns.quad9.net" ;;
        208.67.222.222|208.67.220.220) doh_base="https://doh.opendns.com" ;;
        94.140.14.14|94.140.15.15)     doh_base="https://dns.adguard.com" ;;
        185.228.168.9|185.228.169.9)   doh_base="https://doh.cleanbrowsing.org" ;;
        *)                             doh_base="https://${server}" ;;
    esac
    
    # Common DoH endpoint paths
    local doh_paths=(
        "/dns-query"
        "/resolve"
        "/query"
    )
    
    for path in "${doh_paths[@]}"; do
        local url="${doh_base}${path}"
        log_verbose "Trying DoH endpoint: $url for $domain"
        
        # Try JSON API format (widely supported)
        local response
        local curl_opts=("-s")
        [[ "$INSECURE" == "true" ]] && curl_opts+=("-k")
        curl_opts+=("--connect-timeout" "$TIMEOUT" "--max-time" "$((TIMEOUT * 2))")
        curl_opts+=("-H" "Accept: application/dns-json")
        
        response=$(curl "${curl_opts[@]}" "${url}?name=${domain}&type=A" 2>/dev/null)
        
        if [[ -n "$response" ]]; then
            # Try to extract IP from JSON response (Google/Cloudflare format: "data":"IP")
            ip=$(echo "$response" | grep -oE '"data"\s*:\s*"[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+"' | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | head -1)
            
            if [[ -z "$ip" ]]; then
                # Try alternate JSON format
                ip=$(echo "$response" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | head -1)
            fi
            
            if [[ -n "$ip" ]]; then
                echo "OK:$ip"
                return 0
            fi
        fi
    done
    
    # Check if HTTPS is available at all
    if timeout "$TIMEOUT" bash -c "echo >/dev/tcp/${server}/443" 2>/dev/null; then
        echo "FAIL:DoH endpoint not responding"
        return 1
    else
        echo "FAIL:HTTPS not available"
        return 1
    fi
}

# Test connectivity by pinging a domain (requires 2 successful pings)
test_ping() {
    local domain="$1"
    local ping_count=2
    
    log_verbose "Testing connectivity to $domain with $ping_count pings..."
    
    # Check if ping is available
    if ! command -v ping &> /dev/null; then
        echo "SKIP:ping not available"
        return 2
    fi
    
    # Try to ping - use -c for count, -W for timeout (Linux) or -t for timeout (some systems)
    local ping_output
    local success_count=0
    
    # Linux/WSL ping syntax
    if ping -c 1 -W 1 127.0.0.1 &>/dev/null; then
        ping_output=$(ping -c "$ping_count" -W "$TIMEOUT" "$domain" 2>&1)
        # Count successful replies (look for "bytes from" or "time=" patterns)
        success_count=$(echo "$ping_output" | grep -cE "(bytes from|time=)" || echo "0")
    # macOS ping syntax (uses -t for timeout differently)
    elif ping -c 1 -t 1 127.0.0.1 &>/dev/null; then
        ping_output=$(ping -c "$ping_count" -t "$TIMEOUT" "$domain" 2>&1)
        success_count=$(echo "$ping_output" | grep -cE "(bytes from|time=)" || echo "0")
    else
        # Fallback - just try basic ping
        ping_output=$(timeout "$((TIMEOUT * ping_count + 2))" ping -c "$ping_count" "$domain" 2>&1)
        success_count=$(echo "$ping_output" | grep -cE "(bytes from|time=)" || echo "0")
    fi
    
    log_verbose "Ping output: $ping_output"
    log_verbose "Successful pings: $success_count"
    
    if [[ "$success_count" -ge "$ping_count" ]]; then
        echo "OK:$success_count/$ping_count pings successful"
        return 0
    elif [[ "$success_count" -gt 0 ]]; then
        echo "PARTIAL:$success_count/$ping_count pings successful"
        return 1
    else
        echo "FAIL:No response"
        return 1
    fi
}

# Print resolution results for a domain
print_resolve_results() {
    local domain="$1"
    local plain_result="$2"
    local dot_result="$3"
    local doh_result="$4"
    local ping_result="$5"
    
    local plain_status="${plain_result%%:*}"
    local plain_detail="${plain_result#*:}"
    local dot_status="${dot_result%%:*}"
    local dot_detail="${dot_result#*:}"
    local doh_status="${doh_result%%:*}"
    local doh_detail="${doh_result#*:}"
    local ping_status="${ping_result%%:*}"
    local ping_detail="${ping_result#*:}"
    
    output "  ${BOLD}$domain:${NC}"
    
    # Plain DNS result
    if [[ "$plain_status" == "OK" ]]; then
        output_printf "    ${GREEN}✓${NC} Plain DNS  ${GREEN}%-6s${NC} %s\n" "OK" "$plain_detail"
    elif [[ "$plain_status" == "SKIP" ]]; then
        output_printf "    ${YELLOW}?${NC} Plain DNS  ${YELLOW}%-6s${NC} %s\n" "SKIP" "$plain_detail"
    else
        output_printf "    ${RED}✗${NC} Plain DNS  ${RED}%-6s${NC} %s\n" "FAIL" "$plain_detail"
    fi
    
    # DoT result
    if [[ "$dot_status" == "OK" ]]; then
        output_printf "    ${GREEN}✓${NC} DoT        ${GREEN}%-6s${NC} %s\n" "OK" "$dot_detail"
    elif [[ "$dot_status" == "SKIP" ]]; then
        output_printf "    ${YELLOW}?${NC} DoT        ${YELLOW}%-6s${NC} %s\n" "SKIP" "$dot_detail"
    else
        output_printf "    ${RED}✗${NC} DoT        ${RED}%-6s${NC} %s\n" "FAIL" "$dot_detail"
    fi
    
    # DoH result
    if [[ "$doh_status" == "OK" ]]; then
        output_printf "    ${GREEN}✓${NC} DoH        ${GREEN}%-6s${NC} %s\n" "OK" "$doh_detail"
    elif [[ "$doh_status" == "SKIP" ]]; then
        output_printf "    ${YELLOW}?${NC} DoH        ${YELLOW}%-6s${NC} %s\n" "SKIP" "$doh_detail"
    else
        output_printf "    ${RED}✗${NC} DoH        ${RED}%-6s${NC} %s\n" "FAIL" "$doh_detail"
    fi
    
    # Ping/Connectivity result
    if [[ "$ping_status" == "OK" ]]; then
        output_printf "    ${GREEN}✓${NC} Connectivity ${GREEN}%-6s${NC} %s\n" "OK" "$ping_detail"
    elif [[ "$ping_status" == "PARTIAL" ]]; then
        output_printf "    ${YELLOW}~${NC} Connectivity ${YELLOW}%-6s${NC} %s\n" "PARTIAL" "$ping_detail"
    elif [[ "$ping_status" == "SKIP" ]]; then
        output_printf "    ${YELLOW}?${NC} Connectivity ${YELLOW}%-6s${NC} %s\n" "SKIP" "$ping_detail"
    else
        output_printf "    ${RED}✗${NC} Connectivity ${RED}%-6s${NC} %s\n" "FAIL" "$ping_detail"
    fi
}

# Test all resolution methods for a domain and return results
test_resolve_all() {
    local server="$1"
    local domain="$2"
    
    local plain_result dot_result doh_result ping_result
    
    plain_result=$(test_resolve_plain "$server" "$domain")
    dot_result=$(test_resolve_dot "$server" "$domain")
    doh_result=$(test_resolve_doh "$server" "$domain")
    
    # Only test ping if at least one resolution method succeeded
    local plain_status="${plain_result%%:*}"
    local dot_status="${dot_result%%:*}"
    local doh_status="${doh_result%%:*}"
    
    if [[ "$plain_status" == "OK" || "$dot_status" == "OK" || "$doh_status" == "OK" ]]; then
        ping_result=$(test_ping "$domain")
    else
        ping_result="SKIP:No resolution succeeded"
    fi
    
    print_resolve_results "$domain" "$plain_result" "$dot_result" "$doh_result" "$ping_result"
    
    # Return status codes via global variables for summary tracking
    LAST_PLAIN_STATUS="$plain_status"
    LAST_DOT_STATUS="$dot_status"
    LAST_DOH_STATUS="$doh_status"
    LAST_PING_STATUS="${ping_result%%:*}"
}

# Test DNS over TLS (DoT) on port 853
test_dot() {
    local server="$1"
    local result=""
    local details=""
    
    log_verbose "Testing DoT on $server:853..."
    
    # Map well-known IPs to their hostnames for proper SNI
    local sni_name="$server"
    case "$server" in
        8.8.8.8|8.8.4.4)               sni_name="dns.google" ;;
        1.1.1.1|1.0.0.1)               sni_name="cloudflare-dns.com" ;;
        9.9.9.9|149.112.112.112)       sni_name="dns.quad9.net" ;;
        208.67.222.222|208.67.220.220) sni_name="dns.opendns.com" ;;
        94.140.14.14|94.140.15.15)     sni_name="dns.adguard.com" ;;
        185.228.168.9|185.228.169.9)   sni_name="doh.cleanbrowsing.org" ;;
    esac
    
    log_verbose "Using SNI name: $sni_name"
    
    # First check if port 853 is reachable
    if ! timeout "$TIMEOUT" bash -c "echo >/dev/tcp/${server}/853" 2>/dev/null; then
        result="FAIL"
        details="Port 853 not reachable"
        print_result_line "DoT" "$result" "$details"
        return 1
    fi
    
    log_verbose "Port 853 is reachable, attempting TLS handshake..."
    
    # Try to establish TLS connection to port 853 with ALPN
    local output
    local exit_code=0
    output=$(echo "Q" | timeout "$TIMEOUT" openssl s_client \
        -connect "${server}:853" \
        -servername "$sni_name" \
        -alpn dot \
        2>&1) || exit_code=$?
    
    log_verbose "OpenSSL exit code: $exit_code"
    
    # Check for successful certificate exchange
    if echo "$output" | grep -q "BEGIN CERTIFICATE"; then
        result="OK"
        
        # Extract certificate details if verbose
        if [[ "$VERBOSE" == "true" ]]; then
            local subject
            subject=$(echo "$output" | openssl x509 -noout -subject 2>/dev/null | sed 's/subject=//') || subject="N/A"
            details="SNI: $sni_name | $subject"
        else
            details="TLS handshake successful (SNI: $sni_name)"
        fi
    elif echo "$output" | grep -qi "errno=104\|connection reset"; then
        result="FAIL"
        details="Connection reset (firewall/proxy may block DoT)"
    elif echo "$output" | grep -qi "no peer certificate"; then
        result="FAIL"
        details="TLS blocked (no certificate - network filtering?)"
    elif echo "$output" | grep -qi "timed out\|timeout"; then
        result="FAIL"
        details="TLS handshake timed out"
    elif echo "$output" | grep -qi "connection refused"; then
        result="FAIL"
        details="Connection refused"
    elif echo "$output" | grep -qi "handshake failure\|ssl alert"; then
        result="FAIL"
        details="TLS handshake failure"
    else
        result="FAIL"
        details="TLS handshake failed (unknown error)"
        log_verbose "Unknown error output: $output"
    fi
    
    print_result_line "DoT" "$result" "$details"
    [[ "$result" == "OK" ]]
}

# Test DNS over HTTPS (DoH)
test_doh() {
    local server="$1"
    local result=""
    local details=""
    
    log_verbose "Testing DoH on $server..."
    
    # Common DoH endpoint paths to try
    local doh_paths=(
        "/dns-query"
        "/resolve"
        "/query"
    )
    
    # First, try the standard /dns-query endpoint with proper DoH request
    # DNS wire format query for "example.com" A record (base64url encoded)
    # This is a minimal DNS query
    local dns_query="AAABAAABAAAAAAAAB2V4YW1wbGUDY29tAAABAAE"
    
    local found=false
    local tested_url=""
    
    for path in "${doh_paths[@]}"; do
        local url="https://${server}${path}"
        tested_url="$url"
        log_verbose "Trying DoH endpoint: $url"
        
        # Test with DNS wire format (RFC 8484)
        local http_code
        local curl_opts=()
        [[ "$INSECURE" == "true" ]] && curl_opts+=("-k")
        http_code=$(curl -s -o /dev/null -w "%{http_code}" \
            "${curl_opts[@]}" \
            --connect-timeout "$TIMEOUT" \
            --max-time "$((TIMEOUT * 2))" \
            -H "Accept: application/dns-message" \
            -H "Content-Type: application/dns-message" \
            "${url}?dns=${dns_query}" \
            2>/dev/null) || http_code="000"
        
        log_verbose "HTTP response code: $http_code"
        
        if [[ "$http_code" == "200" ]]; then
            result="OK"
            details="Endpoint: $path (HTTP $http_code)"
            found=true
            break
        elif [[ "$http_code" == "400" || "$http_code" == "415" ]]; then
            # 400 or 415 might mean the endpoint exists but our query format isn't accepted
            # Try with JSON format (used by some providers like Google)
            http_code=$(curl -s -o /dev/null -w "%{http_code}" \
                "${curl_opts[@]}" \
                --connect-timeout "$TIMEOUT" \
                --max-time "$((TIMEOUT * 2))" \
                "${url}?name=example.com&type=A" \
                2>/dev/null) || http_code="000"
            
            if [[ "$http_code" == "200" ]]; then
                result="OK"
                details="Endpoint: $path (JSON API, HTTP $http_code)"
                found=true
                break
            fi
        fi
    done
    
    if [[ "$found" == "false" ]]; then
        # Try connecting to port 443 to see if HTTPS is available at all
        if timeout "$TIMEOUT" bash -c "echo >/dev/tcp/${server}/443" 2>/dev/null; then
            result="FAIL"
            details="HTTPS available but no DoH endpoint found"
        else
            result="FAIL"
            details="Cannot connect to HTTPS (port 443)"
        fi
    fi
    
    print_result_line "DoH" "$result" "$details"
    [[ "$result" == "OK" ]]
}

# Test a single DNS server
test_server() {
    local server="$1"
    local dot_ok=false
    local doh_ok=false
    
    print_header "$server"
    
    # Run tests
    if test_dot "$server"; then
        dot_ok=true
    fi
    
    if test_doh "$server"; then
        doh_ok=true
    fi
    
    # Summary for this server
    echo ""
    if [[ "$dot_ok" == "true" || "$doh_ok" == "true" ]]; then
        local transports=""
        [[ "$dot_ok" == "true" ]] && transports+="DoT "
        [[ "$doh_ok" == "true" ]] && transports+="DoH "
        echo -e "  ${GREEN}${BOLD}Secure transport available:${NC} ${transports}"
    else
        echo -e "  ${RED}${BOLD}No secure transport detected${NC}"
    fi
    
    # Return success if at least one secure transport is available
    [[ "$dot_ok" == "true" || "$doh_ok" == "true" ]]
}

# Parse command line arguments
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -f|--file)
                if [[ -n "${2:-}" ]]; then
                    INPUT_FILE="$2"
                    shift 2
                else
                    echo -e "${RED}Error: -f requires a filename argument${NC}" >&2
                    exit 1
                fi
                ;;
            -o|--output)
                if [[ -n "${2:-}" ]]; then
                    OUTPUT_FILE="$2"
                    shift 2
                else
                    echo -e "${RED}Error: -o requires a filename argument${NC}" >&2
                    exit 1
                fi
                ;;
            -c|--common)
                USE_COMMON=true
                shift
                ;;
            -t|--timeout)
                if [[ -n "${2:-}" && "$2" =~ ^[0-9]+$ ]]; then
                    TIMEOUT="$2"
                    shift 2
                else
                    echo -e "${RED}Error: -t requires a numeric argument${NC}" >&2
                    exit 1
                fi
                ;;
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            -k|--insecure)
                INSECURE=true
                shift
                ;;
            -h|--help)
                usage
                ;;
            -*)
                echo -e "${RED}Error: Unknown option: $1${NC}" >&2
                echo "Use -h for help." >&2
                exit 1
                ;;
            *)
                SERVERS+=("$1")
                shift
                ;;
        esac
    done
}

# Read servers from file
read_servers_from_file() {
    local file="$1"
    
    if [[ "$file" == "-" ]]; then
        # Read from stdin
        while IFS= read -r line || [[ -n "$line" ]]; do
            # Skip empty lines and comments
            line=$(echo "$line" | sed 's/#.*//' | xargs)
            if [[ -n "$line" ]]; then
                SERVERS+=("$line")
            fi
        done
    elif [[ -f "$file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            # Skip empty lines and comments
            line=$(echo "$line" | sed 's/#.*//' | xargs)
            if [[ -n "$line" ]]; then
                SERVERS+=("$line")
            fi
        done < "$file"
    else
        echo -e "${RED}Error: File not found: $file${NC}" >&2
        exit 1
    fi
}

# Main function
main() {
    parse_args "$@"
    
    # Initialize log file if specified
    init_log_file
    
    # Read from file if specified
    if [[ -n "$INPUT_FILE" ]]; then
        read_servers_from_file "$INPUT_FILE"
    fi
    
    # Add common DNS servers if requested
    if [[ "$USE_COMMON" == "true" ]]; then
        SERVERS+=("${COMMON_DNS_SERVERS[@]}")
    fi
    
    # Use default servers if none specified
    if [[ ${#SERVERS[@]} -eq 0 ]]; then
        output "${YELLOW}No servers specified, using default common public servers...${NC}"
        SERVERS=("${DEFAULT_SERVERS[@]}")
    fi
    
    # Check dependencies
    check_dependencies
    
    # Print banner
    output ""
    output "${BOLD}╔════════════════════════════════════════════╗${NC}"
    output "${BOLD}║     DNS Secure Transport Tester            ║${NC}"
    output "${BOLD}╚════════════════════════════════════════════╝${NC}"
    output ""
    output "Testing ${BOLD}${#SERVERS[@]}${NC} server(s) with timeout of ${BOLD}${TIMEOUT}s${NC}"
    
    # Log output file info if specified
    if [[ -n "$OUTPUT_FILE" ]]; then
        echo -e "${CYAN}Results will be saved to: ${OUTPUT_FILE}${NC}"
    fi
    
    # Track results
    local total=0
    local secure=0
    local dot_count=0
    local doh_count=0
    # Resolution tracking: plain, DoT, DoH for each domain
    local resolve_google_plain=0
    local resolve_google_dot=0
    local resolve_google_doh=0
    local resolve_gitlab_plain=0
    local resolve_gitlab_dot=0
    local resolve_gitlab_doh=0
    local resolve_apple_plain=0
    local resolve_apple_dot=0
    local resolve_apple_doh=0
    local resolve_msft_plain=0
    local resolve_msft_dot=0
    local resolve_msft_doh=0
    # Connectivity tracking
    local connectivity_google=0
    local connectivity_gitlab=0
    local connectivity_apple=0
    local connectivity_msft=0
    local -a secure_servers=()      # Servers with secure transport
    local -a secure_transports=()   # Transport types for each secure server
    
    # Global variables for resolution status (set by test_resolve_all)
    LAST_PLAIN_STATUS=""
    LAST_DOT_STATUS=""
    LAST_DOH_STATUS=""
    LAST_PING_STATUS=""
    
    # Test each server
    for server in "${SERVERS[@]}"; do
        ((total++)) || true
        
        # Capture individual test results
        local dot_result=false
        local doh_result=false
        local google_result=false
        local gitlab_result=false
        
        print_header "$server"
        
        # Get server display name
        local dns_name
        dns_name=$(get_dns_name "$server")
        local server_display
        if [[ -n "$dns_name" ]]; then
            server_display="${dns_name} - ${server}"
        else
            server_display="${server}"
        fi
        
        # Test secure transports
        output "  ${BOLD}Secure Transport:${NC} ${CYAN}${server_display}${NC}"
        if test_dot "$server"; then
            dot_result=true
            ((dot_count++)) || true
        fi
        
        if test_doh "$server"; then
            doh_result=true
            ((doh_count++)) || true
        fi
        
        # Test DNS resolution via all methods
        output ""
        output "  ${BOLD}DNS Resolution & Connectivity:${NC}"
        
        # Test google.com
        test_resolve_all "$server" "google.com"
        [[ "$LAST_PLAIN_STATUS" == "OK" ]] && { google_result=true; ((resolve_google_plain++)) || true; }
        [[ "$LAST_DOT_STATUS" == "OK" ]] && ((resolve_google_dot++)) || true
        [[ "$LAST_DOH_STATUS" == "OK" ]] && ((resolve_google_doh++)) || true
        [[ "$LAST_PING_STATUS" == "OK" ]] && ((connectivity_google++)) || true
        
        output ""
        
        # Test gitlab.com
        test_resolve_all "$server" "gitlab.com"
        [[ "$LAST_PLAIN_STATUS" == "OK" ]] && { gitlab_result=true; ((resolve_gitlab_plain++)) || true; }
        [[ "$LAST_DOT_STATUS" == "OK" ]] && ((resolve_gitlab_dot++)) || true
        [[ "$LAST_DOH_STATUS" == "OK" ]] && ((resolve_gitlab_doh++)) || true
        [[ "$LAST_PING_STATUS" == "OK" ]] && ((connectivity_gitlab++)) || true
        
        output ""
        
        # Test captive.apple.com (Apple captive portal detection)
        test_resolve_all "$server" "captive.apple.com"
        [[ "$LAST_PLAIN_STATUS" == "OK" ]] && ((resolve_apple_plain++)) || true
        [[ "$LAST_DOT_STATUS" == "OK" ]] && ((resolve_apple_dot++)) || true
        [[ "$LAST_DOH_STATUS" == "OK" ]] && ((resolve_apple_doh++)) || true
        [[ "$LAST_PING_STATUS" == "OK" ]] && ((connectivity_apple++)) || true
        
        output ""
        
        # Test www.msftconnecttest.com (Microsoft connectivity test)
        test_resolve_all "$server" "www.msftconnecttest.com"
        [[ "$LAST_PLAIN_STATUS" == "OK" ]] && ((resolve_msft_plain++)) || true
        [[ "$LAST_DOT_STATUS" == "OK" ]] && ((resolve_msft_dot++)) || true
        [[ "$LAST_DOH_STATUS" == "OK" ]] && ((resolve_msft_doh++)) || true
        [[ "$LAST_PING_STATUS" == "OK" ]] && ((connectivity_msft++)) || true
        
        # Server summary
        output ""
        if [[ "$dot_result" == "true" || "$doh_result" == "true" ]]; then
            local transports=""
            [[ "$dot_result" == "true" ]] && transports+="DoT "
            [[ "$doh_result" == "true" ]] && transports+="DoH "
            output "  ${GREEN}${BOLD}Secure transport available:${NC} ${transports}"
            ((secure++)) || true
            # Track this server as having secure transport
            secure_servers+=("$server")
            secure_transports+=("$transports")
        else
            output "  ${RED}${BOLD}No secure transport detected${NC}"
        fi
        
        if [[ "$google_result" == "true" && "$gitlab_result" == "true" ]]; then
            output "  ${GREEN}${BOLD}DNS resolution:${NC} Working"
        elif [[ "$google_result" == "true" || "$gitlab_result" == "true" ]]; then
            output "  ${YELLOW}${BOLD}DNS resolution:${NC} Partial"
        else
            output "  ${RED}${BOLD}DNS resolution:${NC} Failed"
        fi
    done
    
    # Print summary
    output ""
    output "${BOLD}════════════════════════════════════════════${NC}"
    output "${BOLD}                  SUMMARY                    ${NC}"
    output "${BOLD}════════════════════════════════════════════${NC}"
    output ""
    output "  Total servers tested:     ${BOLD}$total${NC}"
    output ""
    output "  ${BOLD}Secure Transport:${NC}"
    output "    With secure transport:  ${GREEN}${BOLD}$secure${NC}"
    output "    Without secure transport: ${RED}${BOLD}$((total - secure))${NC}"
    output "    DoT (DNS over TLS):     ${BOLD}$dot_count${NC} server(s)"
    output "    DoH (DNS over HTTPS):   ${BOLD}$doh_count${NC} server(s)"
    output ""
    
    # List servers that passed secure transport test
    if [[ ${#secure_servers[@]} -gt 0 ]]; then
        output "  ${BOLD}Servers with Secure Transport:${NC}"
        for i in "${!secure_servers[@]}"; do
            local srv="${secure_servers[$i]}"
            local trans="${secure_transports[$i]}"
            local name
            name=$(get_dns_name "$srv")
            if [[ -n "$name" ]]; then
                output "    ${GREEN}✓${NC} ${name} (${srv}) - ${trans}"
            else
                output "    ${GREEN}✓${NC} ${srv} - ${trans}"
            fi
        done
        output ""
    fi
    output "  ${BOLD}DNS Resolution:${NC}"
    output "    google.com:"
    output "      Plain DNS:  ${BOLD}$resolve_google_plain${NC}/$total server(s)"
    output "      DoT:        ${BOLD}$resolve_google_dot${NC}/$total server(s)"
    output "      DoH:        ${BOLD}$resolve_google_doh${NC}/$total server(s)"
    output "    gitlab.com:"
    output "      Plain DNS:  ${BOLD}$resolve_gitlab_plain${NC}/$total server(s)"
    output "      DoT:        ${BOLD}$resolve_gitlab_dot${NC}/$total server(s)"
    output "      DoH:        ${BOLD}$resolve_gitlab_doh${NC}/$total server(s)"
    output "    captive.apple.com:"
    output "      Plain DNS:  ${BOLD}$resolve_apple_plain${NC}/$total server(s)"
    output "      DoT:        ${BOLD}$resolve_apple_dot${NC}/$total server(s)"
    output "      DoH:        ${BOLD}$resolve_apple_doh${NC}/$total server(s)"
    output "    www.msftconnecttest.com:"
    output "      Plain DNS:  ${BOLD}$resolve_msft_plain${NC}/$total server(s)"
    output "      DoT:        ${BOLD}$resolve_msft_dot${NC}/$total server(s)"
    output "      DoH:        ${BOLD}$resolve_msft_doh${NC}/$total server(s)"
    output ""
    output "  ${BOLD}Connectivity (ping):${NC}"
    if [[ $connectivity_google -gt 0 ]]; then
        output "    google.com:             ${GREEN}${BOLD}$connectivity_google${NC}/$total server(s) reachable"
    else
        output "    google.com:             ${RED}${BOLD}$connectivity_google${NC}/$total server(s) reachable"
    fi
    if [[ $connectivity_gitlab -gt 0 ]]; then
        output "    gitlab.com:             ${GREEN}${BOLD}$connectivity_gitlab${NC}/$total server(s) reachable"
    else
        output "    gitlab.com:             ${RED}${BOLD}$connectivity_gitlab${NC}/$total server(s) reachable"
    fi
    if [[ $connectivity_apple -gt 0 ]]; then
        output "    captive.apple.com:      ${GREEN}${BOLD}$connectivity_apple${NC}/$total server(s) reachable"
    else
        output "    captive.apple.com:      ${RED}${BOLD}$connectivity_apple${NC}/$total server(s) reachable"
    fi
    if [[ $connectivity_msft -gt 0 ]]; then
        output "    www.msftconnecttest.com: ${GREEN}${BOLD}$connectivity_msft${NC}/$total server(s) reachable"
    else
        output "    www.msftconnecttest.com: ${RED}${BOLD}$connectivity_msft${NC}/$total server(s) reachable"
    fi
    output ""
    
    # Add footer to log file
    if [[ -n "$OUTPUT_FILE" ]]; then
        cat >> "$OUTPUT_FILE" << EOF
================================================================================
Test completed: $(date '+%Y-%m-%d %H:%M:%S %Z')
================================================================================
EOF
        echo -e "${GREEN}Results saved to: ${OUTPUT_FILE}${NC}"
    fi
    
    # Exit with appropriate code
    if [[ $secure -eq $total ]]; then
        exit 0  # All servers have secure transport
    elif [[ $secure -gt 0 ]]; then
        exit 0  # Some servers have secure transport
    else
        exit 1  # No servers have secure transport
    fi
}

# Run main function
main "$@"
