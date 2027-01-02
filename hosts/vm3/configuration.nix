# Third agent VM, on homelab-06: the `vm` guest with its own identity. That host
# is not on the homelab LAN, so this guest is its own NetBird peer and reaches
# the homelab through the routing peer.
{ lib, ... }:
{
  imports = [ ../vm/configuration.nix ];

  networking.hostName = lib.mkForce "vm3";
  networking.hosts."172.31.10.2" = [ "vm" ];
  users.users.developer.openssh.authorizedKeys.keys = [
    # The other guests, through the vm3-ssh relay on adguard-netbird-01.
    ''from="100.94.249.145" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICZzDfJQDvL6axeNiY0b+iObfhjkBxzut8cGfcxr9zva developer@agent-rupan''
    ''from="100.94.249.145" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMvM8zYQf4NGK5JpWAMmDZLD5cKDrozenTHGbDDkGqTv developer@agent-rupan2''
  ];
  systemd.network.networks."10-workspace" = {
    matchConfig.MACAddress = lib.mkForce "02:00:00:10:00:0e";
    address = lib.mkForce [ "172.31.10.14/30" ];
    routes = lib.mkForce [ { Gateway = "172.31.10.13"; } ];
  };
  services.netbird.enable = true;

  # 12 vCPUs and 20 GiB, against 4 to 6 and 8 to 10 on the other guests.
  nix.settings = {
    max-jobs = lib.mkForce 2;
    cores = lib.mkForce 6;
  };
}
