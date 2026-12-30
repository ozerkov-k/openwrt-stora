# README.md

# Custom OpenWrt Firmware for Netgear Stora
Automated GitHub Actions workflow to build a custom **OpenWrt 25.12.7** firmware image for the **Netgear Stora (MS2000/2110)** (`kirkwood/generic`, profile `netgear_stora`) with pre-installed NAS packages, custom `.apk` overlays, and first-boot configuration scripts.

## Repository Structure
```text
.
├── .github/
│   └── workflows/
│       └── build-firmware.yml        # GitHub Actions ImageBuilder workflow
├── custom-packages/                  # Local/custom .apk packages (e.g., luci-app-dufs)
│   └── .gitkeep
├── files/                            # Root filesystem overlay baked into the image
│   └── etc/
│       └── uci-defaults/
│           └── 99-stora-setup        # First-boot initialization script
├── packages.txt                      # List of packages to include/exclude (-pkg)
└── README.md
```

## 1. NAS Features & Hardware Integration Overview
This build turns the Netgear Stora (Marvell 88F6281 @ 1 GHz, 128 MiB RAM, 256 MiB NAND) into a low-footprint NAS with automated hardware monitoring, multi-protocol file sharing, 3-second real-time statistics, and one-click USB drive management.

| Category | Configured Feature | Implementation Details |
| :--- | :--- | :--- |
| **Network & Service Discovery** | **DHCP Client, mDNS (Avahi) & WS-Discovery** | Configures `stora` as a LAN DHCP client (`br-lan`), advertises SMB, HTTPS WebDAV, and SSH via lightweight `avahi-nodbus-daemon` for macOS/Linux clients, and runs `wsdd2` for native Windows 10/11 File Explorer Network discovery. |
| **File Sharing Protocols** | **Kernel SMB2/3 (`ksmbd`) & HTTPS WebDAV (`dufs`)** | Serves `/mnt/share` over kernel-space SMB2/3 (`ksmbd`, renamed to **SMB Shares** in LuCI) and encrypted HTTPS WebDAV (`dufs` on port `8443` using a self-signed `prime256v1` ECDSA certificate), sharing unified `nas` credentials (`UID 1000` / `GID 1000`). |
| **Filesystem & NLS Support** | **Multi-Filesystem & Full UTF-8 / Codepage Support** | Supports `ext4`, `xfs`, `btrfs`, `vfat`, `exfat`, `iso9660`, `udf`, and kernel `ntfs3` (with `/sbin/mount.ntfs` wrapper), paired with 19 `kmod-nls-*` modules for international filename compatibility. |
| **Thermal & Fan Control** | **Automated PWM Fan Curve (`lm75` + `tc654`)** | Replaces the default `/sbin/fan_ctrl.sh` with a 1-minute cron loop reading the LM75 temperature sensor and adjusting TC654 PWM speed (`0` below 20°C, `85` at 20–44°C, `160` at 45–54°C, and `255` at ≥ 55°C). |
| **Drive Health & RAID Alerts** | **`smartd` Monitoring, `mdadm` RAID & Front LEDs** | Monitors all drives via `smartd` (`-d sat` for USB bridges) without waking spun-down disks (`-n standby,q`), blinks `red:disk1` and `red:disk2` on SMART warnings, lights solid red on `mdadm` RAID array faults, keeps hardware `ata1` and `ata2` triggers on green disk LEDs, and blinks `blue:power` on `eth0` traffic. |
| **Real-Time Statistics (`collectd`)** | **3-Second Storage, Sensor & Network Graphs** | Runs `luci-app-statistics` (`collectd` + `rrdtool1`) with 3-second sampling (`Interval=3`), 3-second LuCI graph auto-refresh, and a 3-hour in-RAM rolling buffer (`/tmp/rrd`, `3600` rows × `3s` = `10800s`) tracking disk space (`df`), disk I/O (`disk`), SMART telemetry (`smart`), filesystem cache (`fscache`), file counts (`filecount`), LM75/TC654 sensors (`sensors`, excluding unused `fan2`), and `eth0` / `br-lan` network throughput (`interface`). |
| **Web Management & USB Tools** | **LuCI Apps & One-Click Custom Commands** | Includes LuCI File Manager, `ttyd` web terminal, `hd-idle` disk spin-down, Attended Sysupgrade, and five buttons under **System → Custom Commands** (**Mount USB**, **Eject USB**, **Share USB**, **SMART Health**, and **Change NAS Password**). |

## 2. Package Selection & Custom `.apk` Overlays
* **Repository Package Manifest:** [`packages.txt`](./packages.txt) — Defines all upstream OpenWrt 25.12.7 packages baked into the image (base system, LuCI, Marvell SATA/RTC/hwmon drivers, USB/CD-ROM storage, `ext4`/`xfs`/`btrfs`/`vfat`/`exfat`/`ntfs3`/`udf`/`isofs` filesystems, full `kmod-nls-*` codepages, `smartmontools` + `smartmontools-drivedb`, `mdadm`, `lvm2`, `ksmbd`, `dufs`, `avahi-nodbus-daemon`, `wsdd2`, and `luci-app-statistics` collectors).
* **Custom Local Packages:** [`custom-packages/`](./custom-packages/) — Place standalone `.apk` files (such as `luci-app-dufs`) in this directory to have ImageBuilder include them automatically during the [`.github/workflows/build-firmware.yml`](./.github/workflows/build-firmware.yml) build.
* **Memory Footprint Tuning:** Uses `avahi-nodbus-daemon` (avoiding `dbus`) and kernel `ntfs3` (avoiding FUSE `ntfs-3g`) to run comfortably within the Stora's 128 MiB RAM.

## 3. First-Boot Initialization (`uci-defaults`)
**Firmware version service:** [`files/etc/init.d/k-stora-version`](./files/etc/init.d/k-stora-version) runs at each boot before the main boot setup. It keeps OpenWrt's release descriptions unmodified, patches LuCI's System status view to append ` / K-Stora <version>-<git hash>` after the OpenWrt and LuCI version details, and adds the same version to `/etc/banner` immediately after the OpenWrt release number.

**First-Boot Script:** [`files/etc/uci-defaults/99-stora-setup`](./files/etc/uci-defaults/99-stora-setup) — Executed automatically on first boot to configure:
  1. Hostname (`stora`) and LAN DHCP client mode (`br-lan`, local DHCP server disabled).
  2. Idle service memory savings (`lvm2` disabled by default).
  3. Kernel `ntfs3` wrapper at `/sbin/mount.ntfs` (symlinked from `/sbin/mount.ntfs-3g`).
  4. Shared `nas` user (`UID 1000`) and group (`GID 1000`, including `http`) owning `/mnt/share` (`2775`).
  5. `ksmbd` SMB2/3 share (`\\stora.local\share`) with default password `nas` and LuCI view renamed to **SMB Shares**.
  6. Self-signed `prime256v1` ECDSA TLS certificate (`/etc/dufs/cert.pem` + `/etc/dufs/key.pem`) and `dufs` HTTPS WebDAV on port `8443` (`https://stora.local:8443`).
  7. U-Boot environment access (`/etc/fw_env.config` at `/dev/mtd0 0xc0000 0x20000 0x20000`).
  8. Temperature-controlled PWM fan script (`/sbin/fan_ctrl.sh`) scheduled every minute via cron (`0` < 20°C, `85` ≥ 20°C, `160` ≥ 45°C, `255` ≥ 55°C).
  9. Avahi mDNS/Bonjour service announcements (`_smb._tcp`, `_webdavs._tcp`, `_ssh._tcp`) and `wsdd2`.
  10. Front LED triggers (`blue:power` mapped to `eth0` `netdev`; `green:disk1` and `green:disk2` kept on hardware `ata1` and `ata2`).
  11. `mdadm` RAID fault LED alert hook (`/usr/sbin/mdadm-led-alert.sh` lighting `red:disk1` and `red:disk2`).
  12. `smartd` health monitoring (`/etc/smartd.conf` with `-d sat -n standby,q`) and blinking red LED alert hook (`/usr/sbin/smartd-led-alert.sh`).
  13. Five LuCI **Custom Commands** scripts (`/usr/sbin/usb-mount.sh`, `/usr/sbin/usb-share.sh` using `mount --bind`, `/usr/sbin/usb-eject.sh`, `/usr/sbin/smart-status.sh`, and `/usr/sbin/nas-passwd.sh`).
  14. `luci_statistics` (`collectd`) 3-second sampling, 3-hour in-RAM RRD retention (`/tmp/rrd`, `3600` rows), `fan2` exclusion, and 3-second LuCI graph auto-refresh.

## 4. Building via GitHub Actions

1. Set `K_STORA_VERSION` in [the ImageBuilder environment file](./.github/openwrt-imagebuilder.env) to the release version (currently `0.0.1`), then trigger **Build Netgear Stora Firmware** via **Actions → Build Netgear Stora Firmware → Run workflow**.
2. The workflow appends the checked-out commit's 7-character Git hash. At startup, LuCI's **Firmware Version** shows the OpenWrt and LuCI version details followed by ` / K-Stora 0.0.1-<git hash>` (for example, `OpenWrt 25.12.7 r33553-be3d18fc70 / LuCI openwrt-25.12 branch 26.363.33318~c4a6d02 / K-Stora 0.0.1-abcdefg`).
3. Download the `K-Stora-<version>-openwrt-25.12.7-netgear_stora` artifact ZIP containing the `sysupgrade.bin` and `factory.bin` images.

## 5. Post-Flash Verification & Sysupgrade Persistence

After flashing the custom build and connecting via SSH (`ssh root@stora.local`):

1. **Change Default Credentials:**
   * Set the `root` SSH/LuCI password via `passwd` (or **System → Administration** in LuCI).
   * Update the `nas` SMB/WebDAV password in LuCI under **System → Custom Commands → Change NAS Password** (enter the new password in **Arguments** and click **Run**).

2. **Preserve Custom Files Across Upgrades:**
   Append all non-UCI files created by [`99-stora-setup`](./files/etc/uci-defaults/99-stora-setup) to `/etc/sysupgrade.conf` so `luci-app-attendedsysupgrade` and `sysupgrade` retain them across future OpenWrt releases:

```sh
   cat << 'EOF' >> /etc/sysupgrade.conf
   /etc/passwd
   /etc/group
   /etc/ksmbd/ksmbdpwd.db
   /etc/ksmbd/ksmbd.conf.template
   /etc/dufs/
   /etc/fw_env.config
   /etc/mdadm.conf
   /etc/smartd.conf
   /etc/avahi/services/
   /sbin/fan_ctrl.sh
   /sbin/mount.ntfs
   /sbin/mount.ntfs-3g
   /usr/sbin/mdadm-led-alert.sh
   /usr/sbin/smartd-led-alert.sh
   /usr/sbin/smart-status.sh
   /usr/sbin/nas-passwd.sh
   /usr/sbin/usb-mount.sh
   /usr/sbin/usb-eject.sh
   /usr/sbin/usb-share.sh
   /usr/share/luci/menu.d/luci-app-ksmbd.json
   /www/luci-static/resources/view/ksmbd.js
   /www/luci-static/resources/view/statistics/graphs.js
   EOF
```

3. **Verify Services, Sensors & Real-Time Statistics:**

```sh
   /etc/init.d/ksmbd status && /etc/init.d/dufs status && /etc/init.d/smartd status
   ls -lh /tmp/rrd/stora/ && du -sh /tmp/rrd/
   sensors
   head /sys/class/hwmon/hwmon*/name /sys/class/hwmon/hwmon*/temp1_input /sys/class/hwmon/hwmon*/pwm1
```

4. **Configure Storage Mounts & Spin-Down:**
   * Mount internal SATA drives or `mdadm` RAID arrays to `/mnt/share` under **System → Mount Points** in LuCI.
   * Configure drive standby timers under **Services → hd-idle**.


