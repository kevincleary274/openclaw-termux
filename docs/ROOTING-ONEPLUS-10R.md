# Rooting the OnePlus 10R 5G - Guidance Only

> **Read this whole page before touching anything.** Rooting is optional:
> Shizuku covers most of what the OpenClaw agent needs without root.
> This document is guidance for the user to follow on their own device,
> at their own risk. Nothing here is run from the app, and the app never
> attempts to root the device from code.

Device: **OnePlus 10R 5G** (Indian model **CPH2411**, MediaTek Dimensity
8100, shipped with Android 12 / OxygenOS 12.1). Sources checked
November 2026: the 2026 OnePlus root guide on droidrooter.com, the
GetDroidTips OnePlus 10R Magisk guide, the YTECHB OnePlus 10R guide,
and the AndroidBiits CPH2411 bootloader guide. Steps vary by OxygenOS
version, so confirm your exact build number first
(Settings > About phone > Version) and match the firmware to it.

## The one decision that matters: boot.img or init_boot.img

- **Android 12 / OxygenOS 12**: patch **boot.img**.
- **Android 13 and newer (OxygenOS 13/14+)**: patch **init_boot.img**.
  Patching the wrong partition will not root the phone.

There is no working TWRP build for the 10R (per GetDroidTips), so the
Magisk patched-image method below is the way. Do not flash a TWRP image
made for another model.

## Before you start

1. **Back up everything.** Unlocking the bootloader **wipes all data**:
   apps, photos, messages, accounts, internal storage. Back up to a PC
   or cloud first, and confirm the backup opens before you continue.
2. **Charge above 80%.** A dead battery mid-flash can brick the phone.
3. **Install on your PC**: Android SDK Platform Tools (official ADB and
   Fastboot from Google), the OnePlus USB driver if Windows does not see
   the phone, and a payload dumper tool (to extract images from the
   stock firmware).
4. **Download**: the latest Magisk APK (github.com/topjohnwu/Magisk/
   releases) and the **stock OxygenOS firmware matching your exact
   model, region and build number** (OnePlus official site or a trusted
   mirror). A mismatched boot/init_boot image can bootloop the phone.
5. **Check the OEM Unlocking toggle exists and is not greyed out**
   (Settings > System > Developer options). If it is greyed out, wait:
   new devices can have an anti-theft cooldown of about 7 days.

## Step 1 - Enable developer options, USB debugging, OEM unlocking

1. Settings > About phone > tap **Build number 7 times** until you see
   "You are now a developer".
2. Settings > System > Developer options > turn on **USB debugging**
   and **OEM unlocking**.

## Step 2 - Unlock the bootloader (WIPES ALL DATA)

1. Connect the phone to the PC with a USB cable. Accept the
   "Allow USB debugging?" prompt on the phone.
2. On the PC:
   - `adb devices` (confirm the phone is listed)
   - `adb reboot bootloader`
   - `fastboot devices` (confirm the phone is listed in fastboot)
3. Unlock (either command works on OnePlus; use the first):
   - `fastboot oem unlock`
   - or `fastboot flashing unlock`
4. On the phone, use the Volume keys to highlight **Unlock the
   bootloader** and press Power to confirm.
5. The phone wipes itself and reboots. Set it up again, then re-enable
   Developer options and USB debugging (Step 1).

## Step 3 - Get the stock boot/init_boot image

1. Extract the stock firmware you downloaded. OnePlus ships a
   `payload.bin`; use a payload dumper to extract **boot.img** (Android
   12) or **init_boot.img** (Android 13+).
2. Copy that one image file to the phone (for example into Download).
3. Keep the untouched stock image on your PC. It is your recovery path
   if anything goes wrong.

## Step 4 - Patch the image with Magisk

1. Install the Magisk APK on the phone.
2. Open Magisk > **Install** > **Select and Patch a File** > pick the
   boot.img or init_boot.img you copied over.
3. Magisk writes the patched file (named like
   `magisk_patched_XXXX.img`) into Download.
4. Copy the patched image back to your PC (into the platform-tools
   folder for convenience).

## Step 5 - Test first, then install for real

Do NOT flash the patched image straight away. Boot it temporarily
first: if it fails, a reboot returns you to the working system.

1. `adb reboot bootloader`
2. Test-boot the patched image (use the matching partition name):
   - Android 12: `fastboot boot magisk_patched_XXXX.img`
   - Android 13+: `fastboot boot magisk_patched_XXXX.img`
     (same command; fastboot boots the image either way)
3. If the phone boots normally, open Magisk: it should report Magisk
   installed. Then use **Install > Direct Install** inside Magisk to
   make root permanent. Reboot.
4. Only if the test boot fails should you consider flashing directly,
   and only after re-checking that the image matches your firmware:
   - Android 12: `fastboot flash boot magisk_patched_XXXX.img`
   - Android 13+: `fastboot flash init_boot magisk_patched_XXXX.img`
   - then `fastboot reboot`

## Step 6 - Verify root

- Magisk app shows a Magisk version under "Installed".
- From the PC: `adb shell su -c id` should print `uid=0(root)`.
- Or use a root checker app from the Play Store.
- In the OpenClaw app: Settings > Privilege and access > Root access
  should report "Root detected".

## Risks and caveats (read before you decide)

- **Warranty**: unlocking the bootloader may void the warranty. OnePlus
  is more rooting-friendly than most brands (no Knox-style permanent
  flag), but service centers can still refuse warranty work.
- **Banking and payment apps**: root trips Play Integrity / SafetyNet
  checks. Banking apps, Google Pay and some games may refuse to run.
  Magisk modules (Zygisk + DenyList / Shamiko, Play Integrity Fix)
  exist to hide root from specific apps, but hiding is a cat-and-mouse
  game: expect to re-check after app and OS updates.
- **OTA updates**: system updates can fail or remove root. The usual
  flow is: restore the stock image, take the OTA, then re-patch the new
  image. Never take an OTA blindly on a rooted phone.
- **Bootloops**: a wrong or corrupt image can leave the phone booting
  only to fastboot. Recovery is to flash the untouched stock image from
  Step 3 (`fastboot flash boot stock-boot.img` or the init_boot
  equivalent), then reboot. This is why you kept it.
- **Security**: root removes the sandbox that keeps apps apart. A
  malicious app granted root can read anything. Grant root only to apps
  you trust, and keep Magisk's superuser prompts on (never auto-grant).
- **Relocking the bootloader also wipes data**, and relocking with a
  modified image can hard-brick the phone. Only relock on a fully stock
  system, and only if you understand the risk.

## Unrooting

- **Temporary**: Magisk app > Uninstall > Restore Images (restores the
  stock boot/init_boot, root gone until you re-patch).
- **Full unroot**: Magisk app > Uninstall > Complete Uninstall, then
  flash the stock boot/init_boot image from Step 3 in fastboot.
- **Relock** (optional, wipes data again): only on a fully stock
  system, `fastboot flashing lock` (or `fastboot oem lock`), then
  confirm on the phone.

## Quick reference

| Step | Command / action |
|------|------------------|
| Reboot to fastboot | `adb reboot bootloader` |
| Unlock bootloader (wipes data) | `fastboot oem unlock` |
| Test-boot patched image | `fastboot boot magisk_patched_XXXX.img` |
| Flash patched boot (Android 12) | `fastboot flash boot magisk_patched_XXXX.img` |
| Flash patched init_boot (Android 13+) | `fastboot flash init_boot magisk_patched_XXXX.img` |
| Verify root | `adb shell su -c id` (expect `uid=0(root)`) |
| Restore stock boot | `fastboot flash boot stock-boot.img` |
| Relock (stock only, wipes data) | `fastboot flashing lock` |

## Sources

Checked November 2026. The steps above are a synthesis of these
guides, cross-checked against each other; where they disagree (for
example the exact unlock command), the guide notes the alternatives.
Always confirm the steps against your exact OxygenOS build number
before flashing anything.

- DroidRooter, "How to Root OnePlus Devices in 2026" (model coverage,
  boot.img vs init_boot.img by OxygenOS version):
  https://www.droidrooter.com/blog/oneplus-root-guide-2026
- GetDroidTips, "How to Root OnePlus 10R 5G using Magisk without TWRP"
  (no working TWRP for the 10R, patched boot image method):
  https://www.getdroidtips.com/root-oneplus-10r-5g/
- YTECHB, "How to Root OnePlus 10R and Unlock Bootloader":
  https://www.ytechb.com/how-to-root-oneplus-10r-and-unlock-bootloader/
- AndroidBiits, "How to Unlock Bootloader in OnePlus 10R CPH2411
  Easily":
  https://androidbiits.com/unlock-bootloader-oneplus-10r-cph2411-easily/
- Magisk releases (the root tool itself):
  https://github.com/topjohnwu/Magisk/releases
