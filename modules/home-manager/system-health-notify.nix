{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

{
  options.systemHealthNotify.enable = lib.mkEnableOption "desktop notifications for failed deployments, a stale comin pause and an outdated nixpkgs";

  config = lib.mkIf config.systemHealthNotify.enable (
    let
      notifyFailures = pkgs.writeShellApplication {
        name = "system-update-failure-notify";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnused
          pkgs.jq
          pkgs.libnotify
          pkgs.systemd
          inputs.comin.packages.${pkgs.stdenv.hostPlatform.system}.comin
        ];
        text = ''
          set -eu

          state_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/system-health-notify"
          escalate_after=3
          pause_warn_after_days=7
          nixpkgs_warn_after_days=30
          pause_file="/var/lib/nixos-deploy/paused"
          mkdir -p "$state_dir"

          units=(comin.service)
          for unit in "''${units[@]}"; do
            properties="$(systemctl show "$unit" --property=ExecMainStatus,InvocationID,Result)"
            exec_main_status="$(printf '%s\n' "$properties" | sed -n 's/^ExecMainStatus=//p')"
            invocation_id="$(printf '%s\n' "$properties" | sed -n 's/^InvocationID=//p')"
            result="$(printf '%s\n' "$properties" | sed -n 's/^Result=//p')"
            state_file="$state_dir/$unit"

            previous_id=""
            consecutive=0
            notified_level="none"
            if [ -r "$state_file" ]; then
              previous_id="$(sed -n '1p' "$state_file")"
              consecutive="$(sed -n '2p' "$state_file")"
              notified_level="$(sed -n '3p' "$state_file")"
            fi
            case "$consecutive" in
              '''|*[!0-9]*) consecutive=0 ;;
            esac
            case "$notified_level" in
              normal|critical) ;;
              *) notified_level="none" ;;
            esac

            case "$exec_main_status" in
              '''|0)
                rm -f "$state_file"
                continue
                ;;
              *[!0-9]*)
                continue
                ;;
            esac

            [ -n "$invocation_id" ] || continue

            if [ "$previous_id" = "$invocation_id" ]; then
              continue
            fi

            consecutive=$((consecutive + 1))

            if [ "$consecutive" -ge "$escalate_after" ] && [ "$notified_level" != critical ]; then
              notify-send -u critical -t 0 "NixOS update failed" \
                "$unit has failed $consecutive times in a row (exit $exec_main_status)"
              notified_level=critical
            elif [ "$consecutive" -eq 1 ]; then
              notify-send -u normal "NixOS update failed" \
                "$unit: exit $exec_main_status ($result)"
              notified_level=normal
            fi

            printf '%s\n%s\n%s\n' "$invocation_id" "$consecutive" "$notified_level" > "$state_file"
          done

          # A pause left by `just switch` is invisible until the next deploy is
          # missed. Nudge once per pause once it outlives the threshold; resume
          # clears the state.
          pause_state="$state_dir/comin-paused"
          if [ -e "$pause_file" ]; then
            mtime="$(stat -c %Y "$pause_file" 2>/dev/null || true)"
            case "$mtime" in
              '''|*[!0-9]*) ;;
              *)
                if [ "$(( $(date +%s) - mtime ))" -ge "$(( pause_warn_after_days * 86400 ))" ]; then
                  if [ ! -r "$pause_state" ] || [ "$(cat "$pause_state")" != "$mtime" ]; then
                    notify-send -u normal "comin paused" \
                      "not following deploy/laptop since $(date -d "@$mtime" '+%F %R'); 'nixos-deploy resume' when ready"
                    printf '%s\n' "$mtime" > "$pause_state"
                  fi
                fi
                ;;
            esac
          else
            rm -f "$pause_state"
          fi

          # comin.service stays up when a deployment fails, so ask comin itself.
          deploy_state="$state_dir/comin-deploy"
          failure="$(timeout 10 comin status --json 2>/dev/null | jq -r '
            [ (.builder.generation | select(.eval_status == "failed" or .build_status == "failed")
                | [.uuid, "build", (.selected_commit_id // "")[:12]]),
              (.deployer.deployment | select(.status == "failed")
                | [.uuid, "activation", (.generation.selected_commit_id // "")[:12]])
            ] | first // empty | @tsv' || true)"
          if [ -n "$failure" ] && [ "$failure" != "$(cat "$deploy_state" 2>/dev/null || true)" ]; then
            IFS=$'\t' read -r _ stage commit <<<"$failure"
            notify-send -u critical "NixOS deployment failed" "comin: $stage of $commit failed; see 'comin status'"
            printf '%s\n' "$failure" > "$deploy_state"
          fi

          # The weekly lock update runs in CI; when it stops evaluating nothing
          # on this machine fails, nixpkgs just ages.
          nixpkgs_state="$state_dir/nixpkgs-age"
          version="$(/run/current-system/sw/bin/nixos-version 2>/dev/null || true)"
          if [[ "$version" =~ \.(20[0-9]{6})\. ]]; then
            built="''${BASH_REMATCH[1]}"
            age=$(( ($(date +%s) - $(date -d "$built" +%s)) / 86400 ))
            week="$built $(date +%G-%V)"
            if [ "$age" -ge "$nixpkgs_warn_after_days" ] && [ "$week" != "$(cat "$nixpkgs_state" 2>/dev/null || true)" ]; then
              notify-send -u normal "nixpkgs is $age days old" "Lock updates are not landing; try 'just update' to see why."
              printf '%s\n' "$week" > "$nixpkgs_state"
            fi
          fi
        '';
      };
    in
    {
      systemd.user.services.system-update-failure-notify = {
        Unit = {
          Description = "Notify about failed NixOS update services";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = lib.getExe notifyFailures;
        };
      };

      systemd.user.timers.system-update-failure-notify = {
        Unit = {
          Description = "Check for failed NixOS update services";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Timer = {
          OnActiveSec = "2m";
          OnUnitActiveSec = "5m";
          Unit = "system-update-failure-notify.service";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    }
  );
}
