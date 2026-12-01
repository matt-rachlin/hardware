# NixOS module for the family's hosts (import from m-sys): services.mcon-heartbeat.enable = true;
# runs mcon-heartbeat.sh every minute. generated_by: claude-fable-5-1 (D-61)
{ config, lib, pkgs, ... }:
let cfg = config.services.mcon-heartbeat; in {
  options.services.mcon-heartbeat = {
    enable = lib.mkEnableOption "m-con heartbeat to the net node";
    nodeIp = lib.mkOption { type = lib.types.str; default = "192.168.1.250"; description = "net node address"; };
    port = lib.mkOption { type = lib.types.port; default = 9999; };
    script = lib.mkOption { type = lib.types.path; description = "path to mcon-heartbeat.sh (a copy of tools/mcon-heartbeat.sh)"; };
  };
  config = lib.mkIf cfg.enable {
    systemd.services.mcon-heartbeat = {
      description = "m-con heartbeat to the net node";
      path = [ pkgs.coreutils pkgs.gawk pkgs.curl pkgs.hostname pkgs.systemd ];
      serviceConfig = { Type = "oneshot"; ExecStart = "${pkgs.bash}/bin/bash ${cfg.script} ${cfg.nodeIp} ${toString cfg.port}"; };
    };
    systemd.timers.mcon-heartbeat = {
      wantedBy = [ "timers.target" ];
      timerConfig = { OnBootSec = "30s"; OnUnitActiveSec = "60s"; AccuracySec = "5s"; };
    };
  };
}
