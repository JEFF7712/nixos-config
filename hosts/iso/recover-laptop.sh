#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${RESTIC_REPOSITORY_FILE:?Provide the offline repository file}"
: "${RESTIC_PASSWORD_FILE:?Provide the offline password file}"
source_root=${1:?Provide a read-only NAS laptop snapshot directory}
snapshot=${2:?Provide an explicit laptop Restic snapshot ID}
[[ $EUID == 0 && $snapshot =~ ^[0-9a-f]{8,64}$ ]]
folders=(documents Documents projects code school businesses research homelab obsidian media Videos)
for folder in "${folders[@]}"; do
  [[ -d $source_root/$folder && ! -L $source_root/$folder ]] || exit 1
done
restic snapshots --json --host laptop-nixos "$snapshot" |
  jq -e --arg id "$snapshot" 'length == 1 and .[0].hostname == "laptop-nixos" and (.[0].id | startswith($id))' >/dev/null
if [[ ${3:-} == --provision ]]; then
  disk=/dev/nvme0n1
  [[ -b $disk && ! -e /dev/mapper/cryptroot && ! -e /tmp/disk.key && ! -L /tmp/disk.key ]]
  ! mountpoint -q /mnt || exit 1
  devices=$(lsblk -nrpo NAME "$disk")
  signatures=$(wipefs --noheadings --output TYPE "$disk")
  serial=$(lsblk -ndo SERIAL "$disk")
  [[ $devices == "$disk" && -z $signatures && -n $serial ]]
  printf 'Type the serial of the blank replacement disk to format %s (%s): ' "$disk" "$serial"
  read -r answer
  [[ $answer == "$serial" ]]
  build=path:/etc/nixos-config-source#nixosConfigurations.laptop.config.system.build
  format=$(nix build --no-link --print-out-paths "$build.formatScript")
  mounts=$(nix build --no-link --print-out-paths "$build.mountScript")
  read -rs -p 'New LUKS passphrase: ' pass
  read -rs -p 'Repeat passphrase: ' repeat
  [[ -n $pass && $pass == "$repeat" ]]
  (set -C; printf %s "$pass" > /tmp/disk.key)
  unset pass repeat
  trap 'unlink /tmp/disk.key' EXIT
  "$format"
  "$mounts"
  unlink /tmp/disk.key
  trap - EXIT
elif [[ $# != 2 ]]; then
  exit 2
fi
for mount in /mnt /mnt/home /mnt/persist /mnt/nix /mnt/boot /mnt/.swap; do
  mountpoint -q "$mount" || { printf 'Missing mount %s\n' "$mount" >&2; exit 1; }
done
for mount in /mnt/home /mnt/persist; do
  [[ $(findmnt -no FSTYPE "$mount") == btrfs ]]
  [[ -z $(find "$mount" -mindepth 1 -maxdepth 1 -print -quit) ]] || exit 1
done
restic restore "$snapshot" --verify --target /mnt --include /persist --include /home/rupan
test -s /mnt/persist/etc/ssh/ssh_host_ed25519_key
test -d /mnt/persist/var/lib/sbctl/keys
home=/mnt/home/rupan
[[ ! -L $home ]]
for folder in "${folders[@]}"; do
  [[ ! -L $home/$folder && ! -e $home/$folder ]]
  rsync -aH --no-devices --no-specials --chown="$(stat -c '%u:%g' "$home")" \
    --exclude=/.stversions/ --exclude=/.stfolder/ "$source_root/$folder/" "$home/$folder/"
  mkdir -p "$home/$folder/.stfolder"
  chown --reference="$home" "$home/$folder/.stfolder"
done
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cp -r /etc/nixos-config-source/. "$work/"
chmod -R u+w "$work"
offset=$(btrfs inspect-internal map-swapfile -r /mnt/.swap/swapfile)
[[ $offset =~ ^[0-9]+$ ]]
sed -i "s/resume_offset=[0-9]*/resume_offset=$offset/" "$work/hosts/laptop/resume-offset.nix"
grep -Fq "resume_offset=$offset\"" "$work/hosts/laptop/resume-offset.nix"
mkdir -p /mnt/etc/ssh /mnt/var/lib/sbctl
mount --bind /mnt/persist/etc/ssh /mnt/etc/ssh
trap 'umount /mnt/etc/ssh; rm -rf -- "$work"' EXIT
mount --bind /mnt/persist/var/lib/sbctl /mnt/var/lib/sbctl
trap 'umount /mnt/var/lib/sbctl; umount /mnt/etc/ssh; rm -rf -- "$work"' EXIT
mkdir -p /mnt/persist/var/lib/nixos-deploy
touch /mnt/persist/var/lib/nixos-deploy/paused
nixos-install --root /mnt --flake "path:$work#laptop" --no-root-password
printf 'Installed. Keep comin paused until the new resume offset %s is landed.\n' "$offset"
