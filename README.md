# DNS Secure Transport Tester

A Bash script to test DNS servers for secure/reliable transport protocols: **DNS over TLS (DoT)** and **DNS over HTTPS (DoH)**.

## Overview

This tool helps identify which DNS servers support encrypted transport protocols, which is essential for:
- Security auditing of DNS infrastructure
- Verifying DNS privacy capabilities
- Testing corporate DNS server configurations
- Comparing public DNS providers

## Features

- **DoT Testing** (DNS over TLS) - Port 853
- **DoH Testing** (DNS over HTTPS) - Port 443
- **DNS Resolution Testing** - Tests resolution of multiple domains via:
  - Plain DNS (UDP/TCP port 53)
  - DoT (DNS over TLS, port 853)
  - DoH (DNS over HTTPS, port 443)
  - Test domains: google.com, gitlab.com, captive.apple.com, www.msftconnecttest.com
- **Connectivity Testing** - Pings resolved domains (2 successful pings = connectivity confirmed)
- Multiple input methods: command line, file, or stdin
- Default common public server list for quick testing
- Built-in list of common public DNS providers
- Configurable timeout
- Verbose mode for debugging
- Insecure mode for networks with TLS inspection
- Colored output with clear status indicators
- Summary report with statistics

## Requirements

- Bash 4.0+
- `openssl` - For TLS connection testing
- `curl` - For HTTPS endpoint testing
- `dig`, `nslookup`, or `host` - For plain DNS resolution testing (at least one)
- `kdig` (optional) - For DoT resolution testing (from `knot-dnsutils` package)

These tools are typically pre-installed on most Linux distributions and macOS. To install `kdig`:

```bash
# Debian/Ubuntu
sudo apt install knot-dnsutils

# RHEL/CentOS/Fedora
sudo dnf install knot-utils

# macOS
brew install knot
```

## Installation

```bash
# Clone or download the script
chmod +x dns-transport-test.sh

# Verify it works
./dns-transport-test.sh -h
```

## Usage

```bash
./dns-transport-test.sh [OPTIONS] [SERVER...]
```

### Options

| Option | Description |
|--------|-------------|
| `-f, --file FILE` | Read DNS servers from FILE (one per line) |
| `-o, --output FILE` | Write test results to log FILE |
| `-c, --common` | Test common public DNS servers (Google, Cloudflare, etc.) |
| `-t, --timeout SECS` | Connection timeout in seconds (default: 5) |
| `-v, --verbose` | Show detailed output including debug info |
| `-k, --insecure` | Skip TLS certificate verification (for networks with TLS inspection) |
| `-h, --help` | Show help message |

### Examples

```bash
# Test default common public servers (no arguments)
./dns-transport-test.sh

# Test specific servers
./dns-transport-test.sh 8.8.8.8 1.1.1.1 9.9.9.9

# Test all common public DNS servers
./dns-transport-test.sh -c

# Test common servers plus custom servers
./dns-transport-test.sh -c 10.0.0.53

# Read servers from a file
./dns-transport-test.sh -f servers.txt

# Save results to a log file
./dns-transport-test.sh -o results.log 8.8.8.8 1.1.1.1

# Test common servers and save to log
./dns-transport-test.sh -c -o dns-audit.log

# Read from stdin
echo "8.8.8.8" | ./dns-transport-test.sh -f -
cat my-servers.txt | ./dns-transport-test.sh -f -

# Verbose mode with custom timeout
./dns-transport-test.sh -v -t 10 8.8.8.8

# Combine options
./dns-transport-test.sh -c -v -t 3 -o full-test.log
```



## Common Public DNS Servers (`--common`)

The `-c` flag tests these well-known public DNS providers:

| Provider | Primary | Secondary |
|----------|---------|-----------|
| Google DNS | 8.8.8.8 | 8.8.4.4 |
| Cloudflare DNS | 1.1.1.1 | 1.0.0.1 |
| Quad9 DNS | 9.9.9.9 | 149.112.112.112 |
| OpenDNS | 208.67.222.222 | 208.67.220.220 |
| AdGuard DNS | 94.140.14.14 | 94.140.15.15 |
| CleanBrowsing | 185.228.168.9 | 185.228.169.9 |
| Alternate DNS | 76.76.19.19 | 76.223.122.150 |

## Input File Format

When using `-f FILE`, the file should contain one DNS server per line:

```
# Comments start with #
# Blank lines are ignored

8.8.8.8
1.1.1.1


```

See `servers-example.txt` for a sample file.

## Log File Output (`--output`)

When using `-o FILE`, results are written to a log file with:
- Header with timestamp and hostname
- All test results (without color codes)
- Footer with completion timestamp

Example log file:

```
================================================================================
DNS Secure Transport Test Results
================================================================================
Date: 2026-02-16 13:15:34 EST
Host: server-hostname
================================================================================

╔════════════════════════════════════════════╗
║     DNS Secure Transport Tester            ║
╚════════════════════════════════════════════╝

Testing 2 server(s) with timeout of 5s

Testing: 8.8.8.8
────────────────────────────────────────
  ✗ DoT    FAIL       Connection reset (firewall/proxy may block DoT)
  ✓ DoH    OK         Endpoint: /dns-query (HTTP 200)

  Secure transport available: DoH

...

================================================================================
Test completed: 2026-02-16 13:15:45 EST
================================================================================
```

## Output

The script provides colored output indicating test results:

```
Testing: 8.8.8.8
────────────────────────────────────────
  Secure Transport: Google DNS - 8.8.8.8
  ✓ DoT    OK         TLS handshake successful (SNI: dns.google)
  ✓ DoH    OK         Endpoint: /dns-query (HTTP 200)

  DNS Resolution & Connectivity:
  google.com:
    ✓ Plain DNS    OK     142.250.80.46
    ✓ DoT          OK     142.250.80.46
    ✓ DoH          OK     142.250.80.46
    ✓ Connectivity OK     2/2 pings successful

  gitlab.com:
    ✓ Plain DNS    OK     172.65.251.78
    ✓ DoT          OK     172.65.251.78
    ✓ DoH          OK     172.65.251.78
    ✓ Connectivity OK     2/2 pings successful

  Secure transport available: DoT DoH
  DNS resolution: Working
```

The DNS resolution section shows which transport methods can successfully resolve each domain, and connectivity confirms the resolved addresses are reachable via ping.

### Status Indicators

| Symbol | Meaning |
|--------|---------|
| ✓ (green) | Protocol supported |
| ✗ (red) | Protocol not supported or failed |
| ? (yellow) | Unknown/uncertain result |

## Exit Codes

| Code | Meaning |
|------|---------|
| 0 | At least one server has secure transport |
| 1 | No servers have secure transport, or error occurred |

## Troubleshooting

### DoT shows "Connection reset (firewall/proxy may block DoT)"

This typically means:
- A corporate firewall is blocking or inspecting TLS on port 853
- An ISP is interfering with DoT connections
- A network proxy doesn't support DoT passthrough

**Solution:** DoT may not be usable on this network. Consider using DoH instead.

### DoT shows "Port 853 not reachable"

The DNS server doesn't have port 853 open, meaning it doesn't support DoT.

### DoH shows "HTTPS available but no DoH endpoint found"

The server has HTTPS but doesn't expose a standard DoH endpoint (`/dns-query`, `/resolve`, or `/query`).

### Timeouts

If tests are timing out, try increasing the timeout:

```bash
./dns-transport-test.sh -t 15 8.8.8.8
```

### Verbose Mode

Use `-v` for detailed debugging output:

```bash
./dns-transport-test.sh -v 8.8.8.8
```

### TLS Inspection / Corporate Networks

If you're on a network with TLS inspection (man-in-the-middle proxy), DoH tests may fail due to certificate verification errors. Use the `-k` flag to skip certificate verification:

```bash
./dns-transport-test.sh -k 8.8.8.8 1.1.1.1
```

Note: This only affects DoH testing. DoT will likely still fail on such networks as the proxy typically resets TLS connections on port 853.

## Protocol Details

### DNS over TLS (DoT)

- **Port:** 853
- **Standard:** RFC 7858
- **How it works:** Establishes a TLS connection to the DNS server on port 853, then sends standard DNS queries over the encrypted channel.

### DNS over HTTPS (DoH)

- **Port:** 443
- **Standard:** RFC 8484
- **How it works:** Sends DNS queries as HTTPS requests to a `/dns-query` endpoint. Queries can be in DNS wire format or JSON format.

## License

MIT License - Feel free to use and modify.

## Contributing

Contributions welcome! Please test changes with both working and non-working DNS servers before submitting.
