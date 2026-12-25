# Laptop recovery

The installer contains `recover-laptop` and the NixOS source from the ISO build.
Keep a tested ISO, the Restic repository file and password on separate recovery
media. Access to the NAS snapshot must work without the failed laptop. Use a
read-only snapshot of the NAS Syncthing laptop directory, or extract the
corresponding directory from the off-host Syncthing backup. Choose a date
consistent with the Restic snapshot. Syncthing ignores and Restic exclusions
are not recovered.

## Replacing a disk

1. Boot the trusted ISO. Check the model and serial using `lsblk`. The disk layout
   in `hosts/laptop/disko.nix` assumes the replacement is /dev/nvme0n1.
   Keep the old drive disconnected. The optional third argument
   `--provision` accepts only an unsigned, unpartitioned replacement disk.
   It prompts for the disk serial and a new LUKS passphrase, then runs the
   flake's format and mount scripts. Without it, prepare the mounts first.
2. For a pre-provisioned disk, verify the mounts with `findmnt -R /mnt`. Mount the read-only NAS
   snapshot outside /mnt. Set RESTIC_REPOSITORY_FILE and RESTIC_PASSWORD_FILE
   to the offline files in a root shell. Select a laptop snapshot with
   `restic snapshots --host laptop-nixos`.
3. Run `recover-laptop` with the path to the snapshot's laptop directory
   and the full Restic snapshot ID as its two arguments. It requires empty
   home and persist subvolumes. It restores both backup sets, reuses the
   host and signing keys, recalculates the swap offset and installs from the
   ISO source. It needs network access for missing build inputs. On failure
   inspect the partially restored disk before retrying.
4. Keep networking off on first boot. Check the restored checkout and links,
   Home Manager, Secure Boot, local login and the NAS folders before enabling
   sync. Never run two clients with the restored Syncthing identity. Update
   hosts/laptop/resume-offset.nix to the reported offset before resuming
   comin or hibernating. Check the new LUKS recovery passphrase before TPM
   enrollment.

## Evidence

The weekly laptop service restores the host key and Syncthing configuration to
a private runtime directory, verifies the restore and compares the key. The
external backup check independently retrieves documents/.laptop-restore-probe.
The CI guest has no network or production secrets. These checks leave physical
disk provisioning, full file recovery, key enrollment and a real login for a
spare-disk rehearsal.
