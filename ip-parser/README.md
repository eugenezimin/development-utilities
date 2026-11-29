# IP Parser and WHOIS Reporter

`whois.sh` is a zsh script that pulls IPv4 addresses out of log files, looks each one up with `whois`, optionally keeps only the addresses from chosen countries, and prints the result as two Markdown tables, one with a row per address and one that groups the addresses into /24 subnets. It is handy for turning a connection or authentication log into a short report of who was connecting and from where.

## Requirements

The script needs zsh and the `whois`, `grep`, `awk`, `sed`, `sort`, `cut`, `head` and `cat` commands, all of which ship with macOS. It also needs network access to the WHOIS servers.

## Usage

The script is already executable, and it reads one or more log files given as arguments, or standard input when no file is given.

```bash
./ip-parser/whois.sh sshuttle.log
./ip-parser/whois.sh -c RU,US sshuttle.log other.log
cat sshuttle.log | ./ip-parser/whois.sh -c RU,N/A > report.md
```

| Option | Description |
|---|---|
| `-c LIST` | Comma-separated country codes to keep, such as `RU,N/A,US`. Matching is exact but case-insensitive, and `N/A` matches addresses whose WHOIS record has no country. Without `-c` every address is kept |
| `-h` | Print the script's header comment as help. That comment calls the script `ipreport.sh`, its earlier name |

The tables go to standard output and the progress counter goes to standard error, so redirecting standard output to a file produces a clean Markdown report. The script exits with status 1 and the message `No public IPs found in input.` when the input contains no usable address. When addresses are found but none of them passes the country filter, it prints `No IPs matched the country filter: <list>` to standard error and exits with status 0.

## Output

The first table has one row per kept address. Its values come from the first matching line of the WHOIS response, and any field that cannot be found is shown as `N/A`.

| IP | Org | Country | Netname | CIDR |
|---|---|---|---|---|
| 203.0.113.45 | Example Corp | RU | EXAMPLE-NET | 203.0.113.0/24 |

The second table counts the kept addresses per /24 subnet, so addresses dropped by the country filter are not counted.

| CIDR | Subnet Mask | IPs |
|---|---|---|
| 203.0.113.0/24 | 255.255.255.0 | 5 |

## How it works

The script searches the input for anything shaped like a dotted IPv4 address, discards matches with an octet above 255, removes addresses that start with `192.168.`, `127.` or `0.`, and sorts the rest numerically without duplicates. Only those three prefixes are excluded, so other private and special ranges, such as `10.0.0.0/8`, `172.16.0.0/12`, `100.64.0.0/10` and `169.254.0.0/16`, are looked up like any public address.

Each remaining address is then sent to `whois`. The country is read from the `country:` line, the network name from `netname:`, and the CIDR from the first `CIDR:` or `route:` line. When neither exists the CIDR column falls back to the `inetnum:` value, which is often a range such as `203.0.113.0 - 203.0.113.255` rather than a CIDR block. The organization is read from `OrgName:`, `org-name:`, `owner:` or `organization:`, with `descr:` as the fallback, and any pipe character in it is escaped so that the table stays intact.

After every address that passes the country filter, the script waits 0.2 seconds to go easy on the WHOIS servers. Addresses that fail the filter are skipped without that pause, although each of them still costs a WHOIS lookup.

## License

MIT, see the repository [LICENSE](../LICENSE).
