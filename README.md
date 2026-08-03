# Install VICIdial on Ubuntu or Debian

This project installs a complete single-server VICIdial lab from one command.
You do not need to know Linux, Asterisk, PHP, or MariaDB to start.

It supports:

- Ubuntu 24.04, 64-bit
- Debian 13, 64-bit

> **Important:** Use a brand-new VPS. Do not run this on a server that already
> hosts a website, database, Asterisk, FreePBX, VICIdial, or important files.
> The installer changes packages, firewall rules, Apache, MariaDB, PHP, cron,
> systemd, and telephony configuration.

## Beginner quick start

### 1. Create a fresh VPS

For an easier first installation, choose:

| Setting | Beginner choice |
|---|---|
| Operating system | Ubuntu 24.04 or Debian 13 |
| Architecture | x86-64 / AMD64 |
| CPU | 2 virtual CPUs or more |
| Memory | 4 GB RAM or more |
| Disk | 25 GB or more |
| Network | One public IPv4 address |

The installer has completed on a 1-CPU, 512-MiB lab, but that is very slow.
The larger beginner size gives the compiler and database more breathing room.

Do not install a hosting panel such as cPanel, Plesk, Webmin, or another PBX
first. Start with the provider's clean operating-system image.

### 2. Connect to the VPS

Your VPS provider will show the server IP address and either a root password or
an SSH key.

From Linux, macOS, or Windows Terminal:

```bash
ssh root@YOUR_SERVER_IP
```

Some Ubuntu providers use the `ubuntu` user:

```bash
ssh ubuntu@YOUR_SERVER_IP
```

Replace `YOUR_SERVER_IP` with the real address, for example `203.0.113.10`.

### 3. Paste the installation command

Copy this entire command and press Enter:

```bash
curl --proto '=https' --tlsv1.2 -fsSL https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh | sudo bash
```

If you are logged in directly as `root` and the server says
`sudo: command not found`, use:

```bash
curl --proto '=https' --tlsv1.2 -fsSL https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh | bash
```

If the server says `curl: command not found`, install it first:

```bash
sudo apt-get update
sudo apt-get install -y curl ca-certificates
```

If you are already `root` and `sudo` is unavailable, remove `sudo` from those
two package commands.

Then run the installation command again.

### 4. Wait while it installs

Installation can take 45–120 minutes depending on the VPS.

The server may reboot automatically after upgrading its Linux kernel. Your SSH
window will disconnect when that happens. This is normal—do not create a second
installer or start over. The saved installer resumes automatically after boot.

Wait about five minutes, reconnect with SSH, and watch progress:

```bash
sudo journalctl -fu vicidial-install-resume.service
```

Press `Ctrl+C` to stop watching the log. This does not stop the installation.

You can also view the main installation log:

```bash
sudo tail -f /var/lib/vicidial-installer/install.log
```

### 5. Check that installation finished

After the installer reports completion, run:

```bash
sudo /root/install-vicidial-ubuntu.sh --check-only
```

A healthy result ends with zero failed checks. One skipped WebRTC registration
check is normal during a repeat check:

```text
Acceptance result: 25 passed, 0 failed, 1 skipped
```

The first installation performs the active registration check and can show all
26 checks passed.

### 6. Read your login details

The installer creates unique passwords and stores them only on your VPS:

```bash
sudo less /root/VICIDIAL_INITIAL_ACCESS.txt
```

Use the arrow keys to read the file and press `q` to close it.

The file contains:

- VICIdial Admin URL, username, and password
- Webphone extension and password
- WebSocket and media details

Do not post this file in chat, email, tickets, screenshots, or GitHub.

### 7. Open VICIdial

The access file shows the exact URLs. With an IP address they normally look like:

```text
Admin: https://YOUR_SERVER_IP/vicidial/admin.php
Agent: https://YOUR_SERVER_IP/agc/vicidial.php
```

The first browser visit shows a certificate warning because the lab starts with
a self-signed certificate. Choose the browser's **Advanced** option and continue
to the site. Accept the certificate once before trying the webphone, and allow
microphone permission when the browser asks.

For production, replace the self-signed certificate with a trusted certificate
for your DNS name.

## What you have after installation

The command installs:

- VICIdial revision 3968 and database schema 1736
- Asterisk 20.20.1
- VICIphone browser phone
- MariaDB, Apache, PHP, DAHDI timing, cron, and systemd supervision
- HTTPS and secure WebSocket support
- recording join/compression jobs and HTTPS recording delivery
- automatically generated passwords stored in root-only files
- a firewall allowing SSH, web access, and the limited WebRTC media range
- an acceptance checker that verifies the complete installed stack

It does **not** automatically add:

- a telephone carrier or SIP-provider account
- real phone-number routes or DIDs
- caller-ID policy
- a campaign, agent team, or lead list
- production backups, monitoring, high availability, or compliance policy

The fresh system is a working VICIdial platform and webphone baseline. Configure
your approved carrier, numbers, users, campaigns, and leads separately.

## Common beginner problems

### “My SSH connection closed”

The kernel upgrade probably rebooted the VPS. Wait five minutes, reconnect, and
run:

```bash
sudo journalctl -u vicidial-install-resume.service --no-pager
```

### “Insufficient disk”

Resize the VPS disk or create a new server with at least 25 GB. Do not delete
random system files to force the installer through.

### “Existing Asterisk/VICIdial/web content found”

The VPS is not clean. Use a newly created Ubuntu 24.04 or Debian 13 server.
The installer intentionally refuses to overwrite an unknown installation.

### The browser says “Not secure”

That is expected for the included self-signed lab certificate. Accept it once,
then reload the Admin or Agent URL. Use a trusted certificate before production.

### The webphone does not connect

First open `https://YOUR_SERVER_IP/` and accept the certificate. Then rerun:

```bash
sudo /root/install-vicidial-ubuntu.sh --check-only
```

Look for failed HTTPS, WSS, PJSIP, firewall, or service checks.

### The installer stopped with an error

Read the last log lines:

```bash
sudo tail -n 100 /var/lib/vicidial-installer/install.log
```

Also check the automatic-resume service:

```bash
sudo systemctl status vicidial-install-resume.service --no-pager
```

Fix the reported problem instead of deleting installer state. The installer is
staged and resumes completed work safely.

## Optional: use a DNS name and timezone

If a DNS record already points to the VPS, replace `dialer.example.com` and the
timezone below:

```bash
curl --proto '=https' --tlsv1.2 -fsSL https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh | sudo bash -s -- --public-host dialer.example.com --timezone America/New_York
```

Find timezone names with:

```bash
timedatectl list-timezones
```

If the VPS has more than one IPv4 address or sits behind NAT, also pass the
server-side IPv4:

```bash
curl --proto '=https' --tlsv1.2 -fsSL https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh | sudo bash -s -- --public-host dialer.example.com --server-ip 10.20.30.40 --timezone Etc/UTC
```

Do not use the NAT example unless you understand which address VICIdial should
store. The normal beginner command is safer for a VPS with one public IPv4.

## Optional: reboot manually

Automatic reboot/resume is enabled by default. To disable it:

```bash
curl --proto '=https' --tlsv1.2 -fsSL https://raw.githubusercontent.com/vicigeek/vicidial-scratch-install-debian-ubuntu/v2026.08.03-5/install.sh | sudo bash -s -- --no-auto-reboot
```

When the installer asks for a reboot:

```bash
sudo reboot
```

Reconnect and resume:

```bash
sudo /root/install-vicidial-ubuntu.sh
```

## Verify the download before installing

The easy `curl | bash` command trusts the versioned bootstrap URL. If you prefer
to inspect everything first:

```bash
git clone https://github.com/vicigeek/vicidial-scratch-install-debian-ubuntu.git
cd vicidial-scratch-install-debian-ubuntu
git checkout v2026.08.03-5
sha256sum -c checksums.txt
./install.sh --verify-only
```

Then read `install.sh` and `install-vicidial-ubuntu.sh` before running:

```bash
sudo ./install.sh
```

The bootstrap checks the core installer and reboot helper against embedded
SHA-256 values before executing them.

## Tested versions

| Component | Tested version |
|---|---|
| Ubuntu | 24.04 |
| Debian | 13 |
| VICIdial | SVN revision 3968, schema 1736 |
| Asterisk | 20.20.1 |
| VICIphone | Commit `24e98fccfa7b7079fff970e02fca5f002ac1f2cc` |
| Ubuntu database/PHP | MariaDB 10.11 / PHP 8.3 |
| Debian database/PHP | MariaDB 11.8 / PHP 8.4 |

The exact core installer completed fresh installation, kernel reboot/resume,
cold boot, and every acceptance gate on both operating systems. Debian also
passed real VICIdial Agent and Chromium/VICIphone WebRTC call tests through a
restricted test peer.

This is not proof of production capacity, a PSTN carrier, every headset/browser,
backup/restore, high availability, or legal/compliance readiness.

## Debian PHP IMAP note

Debian 13 has no stock `php-imap` package for PHP 8.4. Required Perl IMAP/mail
modules are installed, and the tested VICIdial Agent/WebRTC paths work without
the optional PHP extension. A custom workflow that directly uses PHP `imap_*`
needs separate dependency review and testing.

## License

VICIdial is downloaded from its official SVN source and keeps its upstream
AGPLv2-or-later license and notices. Asterisk, DAHDI, VICIphone, MariaDB, PHP,
Apache, and operating-system packages keep their own licenses. See
[`LICENSE`](LICENSE) and [`NOTICE.md`](NOTICE.md).
