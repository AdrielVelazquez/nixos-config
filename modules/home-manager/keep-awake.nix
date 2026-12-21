# modules/home-manager/keep-awake.nix
#
# `keep-awake [--keep-screen] [duration]` holds a logind block inhibitor for sleep and
# lid-switch handling while it runs (still allowing idle auto-lock and monitor power-off).
# Pass `--keep-screen` to also inhibit `idle`. The inhibitor is released when the command
# exits or is killed.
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
        what="sleep:handle-lid-switch"

        while [ $# -gt 0 ]; do
          case "$1" in
            -h|--help)
              cat <<'EOF'
        usage: keep-awake [--keep-screen] [duration...]
          Blocks suspend/hibernate and lid-switch sleep while still allowing screen lock and display off.
          --keep-screen  also inhibit idle (prevents auto-lock and monitor power-off)
          duration       default: until killed (sleep(1) format, e.g. 3h)
        EOF
              exit 0
              ;;
            --keep-screen)
              what="sleep:idle:handle-lid-switch"
              shift
              ;;
            --)
              shift
              break
              ;;
            -*)
              echo "keep-awake: unknown option: $1" >&2
              exit 2
              ;;
            *)
              break
              ;;
          esac
        done

        if [ $# -eq 0 ]; then
          set -- infinity
        fi

        exec systemd-inhibit \
          --what="$what" \
          --who=keep-awake \
          --why="keep-awake requested by $USER" \
          --mode=block \
          sleep "$@"
      '';
    })
  ];
}
