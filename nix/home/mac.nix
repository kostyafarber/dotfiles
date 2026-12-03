{
  config,
  lib,
  pkgs,
  ...
}:

# Shared Home Manager configuration for Darwin workstations.
let
  dotfiles = "${config.home.homeDirectory}/.dotfiles";

  # Markdown preview extension for MarkEdit (Shift-Cmd-V in the app).
  # Bump: update version + `nix store prefetch-file --unpack <url>` for the hash.
  markeditPreview = pkgs.fetchzip {
    url = "https://github.com/MarkEdit-app/MarkEdit-preview/releases/download/v1.8.1/MarkEdit-preview-1.8.1.zip";
    hash = "sha256-UnOLTN4Xj5kpH9tw2WEXhLCheTmzctx+LA+caAOc4aA=";
    stripRoot = false; # zip has a __MACOSX sibling dir, so can't strip
  };

  # TeX Live's latexminted helper is not compatible with Homebrew Python 3.14.
  # Keep a pinned Python + Pygments ahead of Homebrew for assignment builds.
  latexPython = pkgs.python313.withPackages (pythonPackages: [ pythonPackages.pygments ]);
in
{
  home.packages = [
    latexPython
    # Mac clipboard image extraction for the Raycast → Beelink bridge.
    pkgs.pngpaste
    # Generates Xcode projects from project.yml (native Mac apps).
    pkgs.xcodegen
  ];

  # Nix-managed Zsh does not run macOS path_helper, so declare MacTeX's active
  # distribution path explicitly instead of relying on /etc/paths.d/TeX.
  home.sessionPath = [ "/Library/TeX/texbin" ];

  # Each checkout and worktree builds into its own target/, so two worktrees never
  # overwrite each other's binaries; a new worktree starts warm from a reflink copy
  # of the main checkout's target/ (the worktrees skill). The disk stays bounded by
  # removing a worktree with its target/, and by a weekly sweep of build output no
  # build has used for 14 days.
  launchd.agents.cargo-sweep = {
    enable = true;
    config = {
      ProgramArguments = [
        "${pkgs.cargo-sweep}/bin/cargo-sweep"
        "sweep"
        "--recursive"
        "--time"
        "14"
        "${config.home.homeDirectory}/repos"
      ];
      EnvironmentVariables.PATH = "${pkgs.cargo}/bin:/usr/bin:/bin";
      StartCalendarInterval = [ { Weekday = 0; Hour = 4; Minute = 0; } ];
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/cargo-sweep.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/cargo-sweep.log";
    };
  };

  # nix's git wins on PATH over brew git and ignores Apple's /etc/gitconfig, so
  # it loses the osxkeychain helper the system git had. Re-declare it (mac-only;
  # the helper binary ships with nixpkgs git) so HTTPS pushes keep using the
  # keychain instead of prompting.
  programs.git.settings.credential.helper = "osxkeychain";

  # Stable machine aliases. Normal Beelink sessions do not claim development
  # ports; use `ssh beelink-dev` only when those forwards are needed.
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    matchBlocks = {
      mini = {
        hostname = "mini";
        user = "kostyafarber";
        extraOptions.HostKeyAlias = "mac-mini.local";
      };
      beelink = {
        hostname = "beelink";
        user = "kostyafarber";
        forwardAgent = true;
      };
      windows = {
        hostname = "windows";
        user = "Admin";
      };
      beelink-dev = {
        hostname = "beelink";
        user = "kostyafarber";
        forwardAgent = true;
        localForwards = [
          {
            bind.port = 5173;
            host.address = "localhost";
            host.port = 5173;
          }
          {
            bind.port = 5174;
            host.address = "localhost";
            host.port = 5174;
          }
        ];
      };
      "10.211.55.3" = {
        hostname = "10.211.55.3";
        user = "pararells";
      };
      "github.com" = {
        hostname = "ssh.github.com";
        port = 443;
      };
      "*" = {
        addKeysToAgent = "yes";
        identityFile = "~/.ssh/id_ed25519";
        extraOptions.UseKeychain = "yes";
      };
    };
  };

  # GUI app configs (mac-only), kept editable in-repo via out-of-store symlinks
  xdg.configFile."ghostty/config".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/ghostty/.config/ghostty/config";
  xdg.configFile."ghostty/themes".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/ghostty/.config/ghostty/themes";
  xdg.configFile."rex/init.lua".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/rex/.config/rex/init.lua";
  home.file.".local/bin/rex-sessionizer".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/rex/.local/bin/rex-sessionizer";
  home.file.".local/bin/cc-fork".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/rex/.local/bin/cc-fork";
  # Rex only puts its CLI on PATH inside its own terminals; the agent skill and
  # hook need it everywhere.
  home.file.".local/bin/rex".source =
    config.lib.file.mkOutOfStoreSymlink "/Applications/Rex Beta.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex";
  # The Rex server reads init.lua only at startup or on reload, so a switch
  # would otherwise leave it on the old config (and the old ~/repos project
  # list). Skipped when no server is running; a bad config never fails the switch.
  home.activation.rexConfigReload = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    rexCli="/Applications/Rex Beta.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
    if [ -x "$rexCli" ]; then
      run "$rexCli" --autostart=false --timeout 5s config reload || true
    fi
  '';
  # Rex app settings (theme, sidebar, font, panes). The app keeps these in
  # macOS defaults, not init.lua. A switch writes these values back, so copy a
  # change made in Rex's settings window here or the next switch undoes it.
  # Read the current values with `defaults read com.superlogical.rex`.
  targets.darwin.defaults."com.superlogical.rex" = {
    # theme
    "Workspace.appearance" = "dark";
    "Workspace.darkThemeID" = "polar-aurora";
    "Workspace.lightThemeID" = "newsprint-fog";
    "Workspace.interfaceStyle" = "useTheme";
    "Workspace.appIcon" = "default";
    # sidebar and tabs
    "Workspace.sidebarPosition" = "left";
    "Workspace.sidebarWidth" = 269.09765625;
    "Workspace.sidebarCollapsed" = false;
    "Workspace.sidebarShowsActivity" = false;
    "Workspace.activityGrouping" = "priority";
    "Workspace.tabStyle" = "vertical";
    "Workspace.tabsFillAvailableSpace" = false;
    "Workspace.tabIconTintMode" = "off";
    # panes
    "Workspace.showsActivePaneBorder" = true;
    "Workspace.activePaneBorderAnimation" = "crossfade";
    "Workspace.inactivePaneFadeMode" = "both";
    "Workspace.usesStandardInactiveWindowPaneStyles" = true;
    "Workspace.focusFollowsMouse" = false;
    # terminal
    "Workspace.terminalFontName" = "JetBrainsMonoNL Nerd Font Mono";
    "Workspace.terminalFontPointSize" = 12.5;
    "Workspace.terminalAllowsLigatures" = true;
    "Workspace.terminalFontSmoothing" = false;
    "Workspace.terminalImproveTextContrast" = true;
    "Workspace.terminalCursorStyle" = "bar";
    "Workspace.terminalCursorBlinkUsesCustomInterval" = false;
    "Workspace.terminalCursorBlinkIntervalMilliseconds" = 500;
    "Workspace.terminalPaddingColor" = "extend";
    "Workspace.terminalSelectionBackground" = "cellForeground";
    "Workspace.terminalSelectionForeground" = "cellForeground";
    "Workspace.terminalSelectionRoundedCorners" = true;
    "Workspace.terminalSmoothScrolling" = true;
    "Workspace.terminalUseThemePalette" = false;
    "Workspace.terminalUsesDisplayP3" = true;
  };
  # Claude Code: shared settings + hooks; work-only bits come from the work/claude plugin.
  home.file.".claude/settings.json".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/claude-code/.claude/settings.json";
  home.file.".claude/hooks".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/claude-code/.claude/hooks";

  # MarkEdit extensions live inside the app's sandbox container. Real copy, not
  # a store symlink — the sandbox can't follow links out to /nix/store.
  home.activation.markeditExtensions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    markeditScripts="$HOME/Library/Containers/app.cyan.markedit/Data/Documents/scripts"
    run mkdir -p "$markeditScripts"
    run cp -f ${markeditPreview}/MarkEdit-preview-1.8.1/dist/markedit-preview.js "$markeditScripts/"
    run chmod 644 "$markeditScripts/markedit-preview.js"
  '';

  # MarkEdit as the default app for markdown files (idempotent; the workstation
  # profile installs the cask before Home Manager activation).
  home.activation.markdownDefaultApp = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -d /Applications/MarkEdit.app ]; then
      run ${pkgs.duti}/bin/duti -s app.cyan.markedit .md all
      run ${pkgs.duti}/bin/duti -s app.cyan.markedit .markdown all
      run ${pkgs.duti}/bin/duti -s app.cyan.markedit net.daringfireball.markdown all
    fi
  '';

  programs.zsh.shellAliases = {
    # ladybird dev (mac, brew-provided llvm)
    lc = "./Meta/ladybird.sh delete";
    lr = "CC=$(brew --prefix llvm)/bin/clang CXX=$(brew --prefix llvm)/bin/clang++ ./Meta/ladybird.sh run ladybird";
    lrd = "CC=$(brew --prefix llvm)/bin/clang CXX=$(brew --prefix llvm)/bin/clang++ BUILD_PRESET=Debug ./Meta/ladybird.sh run ladybird";
    lt = "cmake --preset default && cmake --build --preset default && ctest --preset default";
    lts = "cmake --preset Sanitizer && cmake --build --preset Sanitizer && ctest --preset Sanitizer";
    lqon = "cmake --preset default -DENABLE_QT=ON";
    lqoff = "cmake --preset default -DENABLE_QT=OFF";
  };

  # mkAfter so this runs at the end of the generated .zshrc (matches the order
  # your old zshrc relied on, e.g. ~/.work applying keybindings last).
  programs.zsh.initContent = lib.mkAfter ''
    # --- bridge to existing mac-only shell config (not yet Nixified) ---

    # secret + work environment
    [ -f "$HOME/.secrets" ] && source "$HOME/.secrets"

    # Homebrew on PATH (casks/GUI tools + ladybird deps), but keep nix-managed
    # tools ahead of brew so versions stay pinned + consistent with Beelink.
    if [ -x /opt/homebrew/bin/brew ]; then
      eval "$(/opt/homebrew/bin/brew shellenv)"
      export PATH="${config.home.profileDirectory}/bin:$PATH"
    fi

    # Java / Haskell toolchains
    [ -d /opt/homebrew/opt/openjdk/bin ] && export PATH="/opt/homebrew/opt/openjdk/bin:$PATH"
    [ -f "$HOME/.ghcup/env" ] && source "$HOME/.ghcup/env"

    # pnpm
    export PNPM_HOME="$HOME/Library/pnpm"
    case ":$PATH:" in
      *":$PNPM_HOME:"*) ;;
      *) export PATH="$PNPM_HOME:$PATH" ;;
    esac

    # node comes from nix (common.nix nodejs_24) — nvm + the per-cd load-nvmrc
    # hook were dropped. `corepack enable` once if you want pnpm/yarn shims.

    # Ctrl-F: fuzzy-pick a project and open its Rex or tmux session (local);
    # Ctrl-G: fuzzy-pick an SSH host.
    if [[ -n $REX_SESSION ]]; then
      bindkey -s '^F' '^Urex-sessionizer^M'
    else
      bindkey -s '^F' '^Utmux-sessionizer^M'
    fi
    bindkey -s '^G' '^Ussh-sessionizer^M'

    # Claude Code mods; work/zsh/work.zsh appends the work plugin.
    export CLAUDE_CODE_PLUGIN_DIRS="$HOME/.dotfiles/claude-code/mods/open-files:$HOME/.dotfiles/claude-code/mods/prs:$HOME/.dotfiles/claude-code/mods/diagrams:$HOME/.dotfiles/claude-code/mods/code:$HOME/.dotfiles/claude-code/mods/rex-tabs:$HOME/.dotfiles/claude-code/mods/fork"
    # Rex speaks the kitty image protocol but Claude Code doesn't detect it; the diagrams mod's
    # show_diagram draws images inline.
    [[ $TERM_PROGRAM == rex ]] && export CLAUDE_CODE_FORCE_TERMINAL_IMAGES=1

    # work config last (it applies keybindings; mirrors your old zshrc ordering)
    [ -f "$HOME/.work" ] && source "$HOME/.work"
    [ -f "$HOME/.dotfiles/work/zsh/work.zsh" ] && source "$HOME/.dotfiles/work/zsh/work.zsh"
  '';
}
