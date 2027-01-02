# Second agent VM, on homelab-05: the `vm` guest with its own identity.
{ lib, ... }:
{
  imports = [ ../vm/configuration.nix ];

  networking.hostName = lib.mkForce "vm2";
  networking.hosts."172.31.10.10" = lib.mkForce [ ];
  networking.hosts."172.31.10.2" = [ "vm" ];
  users.users.developer.openssh.authorizedKeys.keys = [
    ''from="172.31.10.2" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICZzDfJQDvL6axeNiY0b+iObfhjkBxzut8cGfcxr9zva developer@agent-rupan''
  ];
  systemd.network.networks."10-workspace" = {
    matchConfig.MACAddress = lib.mkForce "02:00:00:10:00:0a";
    address = lib.mkForce [ "172.31.10.10/30" ];
    routes = lib.mkForce [ { Gateway = "172.31.10.9"; } ];
  };
}
