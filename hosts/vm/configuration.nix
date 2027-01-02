{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [
    "${modulesPath}/profiles/qemu-guest.nix"
    ../../modules/nixos/claude-settings.nix
  ];

  networking = {
    hostName = "vm";
    useDHCP = false;
    useNetworkd = true;
    enableIPv6 = false;
    nameservers = [ "1.1.1.1" ];
    # Public DNS cannot resolve the homelab service names that ship and tea use.
    hosts = {
      "10.0.30.20" = [
        "git.internal"
        "s3.internal"
      ];
      "10.0.30.14" = [ "ci.internal" ];
      "172.31.10.10" = [ "vm2" ];
      "192.168.1.1" = [ "OPNsense.internal" ];
    };
    firewall.allowedTCPPorts = [ 22 ];
  };
  systemd.network.networks."10-workspace" = {
    matchConfig.MACAddress = "02:00:00:10:00:02";
    address = [ "172.31.10.2/30" ];
    routes = [ { Gateway = "172.31.10.1"; } ];
    networkConfig.IPv6AcceptRA = false;
    linkConfig.RequiredForOnline = "routable";
  };

  boot = {
    loader.grub = {
      enable = true;
      device = "/dev/vda";
    };
    kernelParams = [ "console=ttyS0,115200" ];
    growPartition = true;
  };
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
    autoResize = true;
  };
  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };
  # Kill the largest offender before swap thrashing starves sshd; the guest has
  # no other OOM protection and otherwise livelocks under nix-eval-jobs.
  services.earlyoom = {
    enable = true;
    freeMemThreshold = 5;
    freeSwapThreshold = 10;
    extraArgs = [
      "--prefer"
      "^(nix-eval-jobs|nix|node|gitleaks)$"
      "--avoid"
      "^(sshd|sshd-session|tmux.*|systemd.*|qemu-ga|nix-daemon)$"
    ];
  };

  users.users.developer = {
    isNormalUser = true;
    uid = 1000;
    extraGroups = [ "wheel" ];
    shell = pkgs.fish;
    linger = true;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILW7MVmIGzW4Eq1NJm4+gsGwQ+iL44bIfyAa/wdQ1srQ rupanpandyan@gmail.com"
      ''from="172.31.10.10" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMvM8zYQf4NGK5JpWAMmDZLD5cKDrozenTHGbDDkGqTv developer@agent-rupan2''
      # vm3 over NetBird, masqueraded by adguard-netbird-01.
      ''from="10.0.30.10" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBvTUnReL678N6hkst8LYk527QGx4Bhafx7O236jqdxB developer@agent-rupan3''
    ];
  };
  security.sudo.wheelNeedsPassword = false;
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ "developer" ];
    };
  };
  # LAN hosts reach NetBird peers only through relays on adguard-netbird-01.
  programs.ssh.extraConfig = lib.mkIf (config.networking.hostName != "vm3") ''
    Host vm3
      HostName 10.0.30.10
      Port 2205
      HostKeyAlias vm3
  '';
  services.qemuGuest.enable = true;
  services.logind.settings.Login.KillUserProcesses = false;
  programs.fish.enable = true;
  environment.systemPackages = [ pkgs.kitty.terminfo ];
  programs.mosh = {
    enable = true;
    openFirewall = true;
  };
  programs.nix-ld.enable = true;
  programs.nix-agent = {
    enable = true;
    flake = /home/developer/nixos;
  };
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
  };

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    max-jobs = 1;
    cores = 2;
    accept-flake-config = true;
    extra-substituters = [
      "http://10.0.30.20:8090"
    ];
    extra-trusted-public-keys = [
      "homelab-niks3-1:LXFpoJ6mA2PYYca5dMeXCu+I2Qqt6i8WeOlh5qTUhec="
    ];
  };
  programs.nh = {
    enable = true;
    # Agent dev shells and CI-style builds leave ~20 GiB of garbage a week on
    # the 96 GiB disk; weekly collection let it fill to 98%.
    clean = {
      enable = true;
      dates = "daily";
      extraArgs = "--keep-since 14d --keep 3";
    };
  };
  time.timeZone = "America/Chicago";
  system.stateVersion = "26.05";

  system.build.qcow2 = import "${modulesPath}/../lib/make-disk-image.nix" {
    inherit lib pkgs config;
    format = "qcow2";
    partitionTableType = "legacy";
    diskSize = 16384;
    memSize = 2048;
  };
}
