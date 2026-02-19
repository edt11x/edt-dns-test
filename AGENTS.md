# DNS Secure Transport Tester - Agent Guide

## Project Overview

This project provides a Bash script (`dns-transport-test.sh`) for testing DNS servers to determine if they support secure/reliable transport protocols:

- **DoT** (DNS over TLS) - Port 853, RFC 7858
- **DoH** (DNS over HTTPS) - Port 443, RFC 8484

## Key Files

| File | Purpose |
|------|---------|
| `dns-transport-test.sh` | Main testing script |
| `servers-example.txt` | Example input file format |
| `README.md` | User documentation |

## Architecture

### Script Flow

1. Parse command line arguments
2. Load servers from file/args/defaults
3. For each server:
   - Test DoT availability (TLS handshake on port 853)
   - Test DoH availability (HTTPS request to /dns-query endpoint)
   - Test DNS resolution of test domains via:
     - Plain DNS (UDP/TCP port 53)
     - DoT (DNS over TLS, port 853)
     - DoH (DNS over HTTPS, port 443)
   - Test connectivity (ping) to resolved domains
   - Test domains: google.com, gitlab.com, captive.apple.com, www.msftconnecttest.com
4. Display results and summary
5. Optionally write to log file

### Key Functions

| Function | Purpose |
|----------|---------|
| `test_dot()` | Test DNS over TLS availability |
| `test_doh()` | Test DNS over HTTPS availability |
| `test_resolve_plain()` | Resolve domain via plain DNS (port 53) |
| `test_resolve_dot()` | Resolve domain via DoT (port 853, requires kdig) |
| `test_resolve_doh()` | Resolve domain via DoH (port 443) |
| `test_resolve_all()` | Test all resolution methods for a domain |
| `test_ping()` | Test connectivity via ping (2 pings required) |
| `output()` | Write to console and log file |
| `print_result_line()` | Display formatted test result |



## Dependencies

- `openssl` - TLS connection testing
- `curl` - HTTPS endpoint testing
- `dig` / `nslookup` / `host` - Plain DNS resolution testing (at least one)
- `kdig` (optional) - DoT resolution testing (from knot-dnsutils package)
- `bash` 4.0+ - Script execution

## Common Tasks

### Adding a New DNS Provider

1. Add IPs to `COMMON_DNS_SERVERS` array with comment
2. Add SNI hostname mapping in `test_dot()` case statement
3. Test with: `./dns-transport-test.sh <new-ip>`

### Adding a New Command Line Option

1. Add variable to "Default settings" section
2. Add case in `parse_args()` function
3. Update `usage()` help text
4. Update header comment
5. Update README.md

### Modifying Output Format

- All output should go through `output()` or `output_printf()` functions
- These handle both console display and log file writing
- Color codes are automatically stripped for log files

## Testing

```bash
# Test with public DNS
./dns-transport-test.sh -c -t 5

# Test specific servers
./dns-transport-test.sh 8.8.8.8 1.1.1.1

# Verbose mode for debugging
./dns-transport-test.sh -v 8.8.8.8

# With log output
./dns-transport-test.sh -o results.log -c

# On networks with TLS inspection (skip cert verification)
./dns-transport-test.sh -k 1.1.1.1 8.8.8.8
```

## Known Limitations

- DoT may fail on networks with TLS inspection (shows "Connection reset")
- DoH testing uses standard endpoints; non-standard paths won't be detected
- SNI mapping only covers well-known public DNS providers
- DoT resolution requires `kdig` (from knot-dnsutils); without it, DoT resolution shows as SKIP
- Use `-k` flag on networks with TLS inspection to skip certificate verification for DoH
