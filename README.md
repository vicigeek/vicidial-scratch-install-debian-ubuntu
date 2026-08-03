# VICIdial Ubuntu/Debian installer

A pinned, resumable installer for a clean single-node VICIdial lab on:

- Ubuntu 24.04 x86-64
- Debian 13 x86-64

It installs and actively validates VICIdial SVN revision 3968, Asterisk 20.20.1,
MariaDB, Apache/PHP, DAHDI timing, VICIphone WebRTC, cron/screen supervision,
self-signed HTTPS/WSS, recording processing, restricted firewall rules, and
rotated root-only credentials.

## One-command installation

Run this as the initial root-capable command on a clean VPS:

```bash
curl --proto '=https' --tlsv1.2 -fsSL \
  https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh \
  | sudo bash
```

The server may reboot automatically once after its operating-system upgrade.
Before starting the installation, the bootstrap installs a bounded systemd
oneshot that resumes the exact checksummed installer after that reboot. At most
two installer-requested automatic reboots are allowed.

Allow substantial time on a small VPS. A one-vCPU, 512 MiB lab can take well
over an hour for package upgrades and source compilation.

## DNS, IP, and timezone options

The default command detects the server IPv4 address, uses it as the HTTPS/WSS
host, selects UTC, installs UFW, and performs a one-job build.

For a DNS name and local timezone:

```bash
curl --proto '=https' --tlsv1.2 -fsSL \
  https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh \
  | sudo bash -s -- \
      --public-host dialer.example.com \
      --timezone America/New_York
```

For NAT or multi-address hosts, explicitly provide the VICIdial server IPv4:

```bash
curl --proto '=https' --tlsv1.2 -fsSL \
  https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh \
  | sudo bash -s -- \
      --public-host dialer.example.com \
      --server-ip 10.20.30.40 \
      --timezone Etc/UTC
```

Use `--no-auto-reboot` to stop at the kernel boundary:

```bash
curl --proto '=https' --tlsv1.2 -fsSL \
  https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh \
  | sudo bash -s -- --no-auto-reboot
```

After rebooting manually, resume with:

```bash
sudo /root/install-vicidial-ubuntu.sh
```

## Requirements

- A clean Ubuntu 24.04 or Debian 13 x86-64 system with systemd
- Root access through `sudo` or a root shell
- At least 5 GiB free below `/usr/src`
- At least 6.5 GiB free when the installer must create its 1.5 GiB low-memory swap
- Direct HTTPS access to the pinned upstream sources
- A dedicated disposable lab host for initial qualification

The installer refuses an existing unowned VICIdial/Asterisk deployment, a
non-default populated web root, an unowned database, conflicting saved
arguments, source/hash drift, broad SIP firewall rules, and many partial-state
conditions.

## What gets installed

| Component | Pinned or qualified state |
|---|---|
| VICIdial | SVN revision 3968, schema 1736 |
| Asterisk | 20.20.1 |
| VICIphone | Commit `24e98fccfa7b7079fff970e02fca5f002ac1f2cc` |
| Ubuntu | 24.04, PHP 8.3 series, MariaDB 10.11 series |
| Debian | 13, PHP 8.4 series, MariaDB 11.8 series |
| DAHDI | Distribution-matched DKMS source/header pins and timing probe |
| Supervision | systemd plus eight VICIdial/Asterisk screen workers |
| Network | SSH rate limit, HTTP/HTTPS, bounded WebRTC RTP; no default carrier |

The base installation does not add a PSTN provider, DID, wildcard carrier route,
or general SIP allow rule.

## Completion and access

Successful completion ends with the full acceptance matrix and prints the Admin
URL. Generated credentials are never printed during installation. Retrieve them
interactively on the VPS:

```bash
sudo less /root/VICIDIAL_INITIAL_ACCESS.txt
```

The file is `0600 root:root`. Do not paste it into tickets, chat, CI logs, or
source control.

Default entry points are:

- `https://HOST/vicidial/admin.php`
- `https://HOST/agc/vicidial.php`

The included certificate is self-signed and intended only for lab bootstrap.
Trust it explicitly for WebRTC testing, then replace it with a publicly trusted
certificate before production.

## Recheck and troubleshooting

Run the non-mutating acceptance matrix:

```bash
sudo /root/install-vicidial-ubuntu.sh --check-only
```

Repeat the active WSS registration gate only while bootstrap phone `1001` is
known idle:

```bash
sudo /root/install-vicidial-ubuntu.sh \
  --check-only \
  --active-registration-test
```

Installation log:

```text
/var/lib/vicidial-installer/install.log
```

Automatic-resume log:

```bash
sudo journalctl -u vicidial-install-resume.service
```

The resume service disables itself after success or a non-reboot failure.

## Verify before running

Clone the repository, inspect the scripts, and verify their published hashes:

```bash
git clone git@github.com:vicigeek/vicidial-scratch-install-debian-ubuntu.git
cd vicidial-scratch-install-debian-ubuntu
sha256sum -c checksums.txt
./install.sh --verify-only
```

`install.sh` validates the core installer and reboot helper against embedded
SHA-256 values before installing or executing them. The convenient `curl | bash`
entry point still places trust in the versioned bootstrap URL; inspect or
download it first when your security policy forbids piped execution.

## Validated evidence

The exact core installer in this release completed clean-host installation,
upgrade, kernel reboot/resume, cold boot, and every acceptance gate on both
supported distributions. The Debian qualification also passed an 11-gate real
Agent/manual-call test and a 15-gate real Chromium/VICIphone WebRTC call test
through a restricted exact-route-only peer.

That evidence does not establish production capacity, a PSTN provider,
caller-ID/DID policy, arbitrary NAT/browser/headset compatibility, backup/restore,
high availability, compliance policy, or load behavior. A 512 MiB VPS is a lab
minimum, not production sizing.

## PHP IMAP boundary on Debian

PHP moved IMAP out of the bundled distribution in PHP 8.4, and Debian 13 has no
stock `php-imap` package candidate. The installer retains the required Perl
IMAP/mail modules, and the qualified VICIdial Agent/WebRTC paths pass without
the optional PHP extension. Workflows that directly call PHP `imap_*` require a
separate reviewed dependency and test plan.

## License

VICIdial is fetched from its official SVN source and retains its upstream
AGPLv2-or-later licensing and notices. Asterisk, DAHDI, VICIphone, MariaDB, PHP,
and distribution packages retain their own upstream licenses. See
[`LICENSE`](LICENSE) and [`NOTICE.md`](NOTICE.md).
