#!/usr/bin/env bash
# setup-disks.sh — Automated partitioning and mounting for Arch Linux
# Target: Dell OptiPlex 7040 or similar (UEFI, NVMe root + SATA home)
# ⚠️ WARNING: This will ERASE ALL DATA on /dev/nvme0n1 and /dev/sda

set -euo pipefail

# ----- Devices -----
NVME="/dev/nvme0n1"
HOMEDEV="/dev/sda"

# ----- Labels -----
EFI_LABEL="EFI"
ROOT_LABEL="ArchRoot"
HOME_LABEL="HomeDrive"

# ----- Sizes -----
EFI_SIZE=1024  # MiB

# ----- Step 0: Confirm -----
read -rp "This will ERASE ${NVME} and ${HOMEDEV}. Type 'YES' to continue: " CONFIRM
[[ "$CONFIRM" == "YES" ]] || { echo "Cancelled."; exit 1; }

# ----- Step 1: Wipe both drives -----
sgdisk --zap-all "${NVME}"
sgdisk --zap-all "${HOMEDEV}"
wipefs -a "${NVME}"
wipefs -a "${HOMEDEV}"

# ----- Step 2: Partition NVMe (EFI + root) -----
sgdisk -n1:0:+${EFI_SIZE}MiB -t1:ef00 -c1:"${EFI_LABEL}" "${NVME}"
sgdisk -n2:0:0 -t2:8300 -c2:"Linux root" "${NVME}"
partprobe "${NVME}"

# ----- Step 3: Partition /home drive -----
sgdisk -n1:0:0 -t1:8300 -c1:"${HOME_LABEL}" "${HOMEDEV}"
partprobe "${HOMEDEV}"

# ----- Step 4: Format partitions -----
mkfs.fat -F32 -n "${EFI_LABEL}" "${NVME}p1"
mkfs.btrfs -f -L "${ROOT_LABEL}" "${NVME}p2"
mkfs.ext4 -F -L "${HOME_LABEL}" "${HOMEDEV}1"

# ----- Step 5: Create Btrfs subvolumes -----
mount "${NVME}p2" /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@snapshots
umount /mnt

# ----- Step 6: Mount subvolumes -----
mount -o subvol=@,compress=zstd:1,ssd,noatime,space_cache=v2 "${NVME}p2" /mnt
mkdir -p /mnt/{boot,home,.snapshots}
mount "${NVME}p1" /mnt/boot
mount "${HOMEDEV}1" /mnt/home
mount -o subvol=@snapshots,compress=zstd:1,ssd,noatime,space_cache=v2 "${NVME}p2" /mnt/.snapshots

# ----- Step 7: Verify -----
echo
echo ">>> Final mount layout:"
findmnt -t btrfs,ext4,vfat

echo
echo "✅ Disks are ready for Arch installation."
echo "You can now run pacstrap to install the base system, e.g.:"
echo
echo "  pacstrap -K /mnt base linux linux-firmware btrfs-progs"
echo
