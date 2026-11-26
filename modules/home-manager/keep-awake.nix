# modules/home-manager/keep-awake.nix
#
# `keep-awake [duration]` holds a logind block inhibitor for sleep, idle and lid-switch
# handling while it runs. The inhibitor is released when the command exits or is killed.
{ pkgs, ... }:

{
  home.packages = [
    (pkgs.writeShellApplication {
      name = "keep-awake";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.systemd
      ];
      text = ''
        case "''${1:-}" in
          -h|--help)
            echo "usage: keep-awake [duration]   (default: until killed; duration as for sleep, e.g. 3h)"
            exit 0
            ;;
        esac

        exec systemd-inhibit \
          --what=sleep:idle:handle-lid-switch \
          --who=keep-awake \
          --why="keep-awake requested by $USER" \
          --mode=block \
          sleep "''${1:-infinity}"
      '';
    })
  ];
}
