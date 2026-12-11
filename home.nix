{
  browserPolicies,
  config,
  lib,
  managedBookmarks,
  pkgs,
  ...
}:

let
  niriConfig =
    pkgs.runCommand "niri-config.kdl"
      {
        nativeBuildInputs = [ pkgs.niri ];
      }
      ''
        niri validate --config ${./niri.kdl}
        cp ${./niri.kdl} $out
      '';

  bibataIce = pkgs.runCommand "bibata-modern-ice" { } ''
    mkdir -p $out/share/icons
    cp -r ${pkgs.bibata-cursors}/share/icons/Bibata-Modern-Ice $out/share/icons/
  '';

  papirusPink = pkgs.papirus-icon-theme.override {
    color = "pink";
  };

  ponytailPlugin = pkgs.fetchFromGitHub {
    owner = "DietrichGebert";
    repo = "ponytail";
    rev = "v5.3.3";
    hash = "sha256-CY0EifTY0UVc6/FPGVJjEfYEf/8QLsINQmoYYKZYh98=";
  };

  laptopScale = 1.6;
  externalScale = 1.4;
  desktopFont = {
    name = "Inter Variable";
    size = 10;
  };

  qt5MenuStyle = pkgs.writeText "qt5-menu.qss" "QMenuBar, QMenu { font-size: 14px; }\n";

  leinBashCompletion = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/technomancy/leiningen/${pkgs.leiningen.version}/bash_completion.bash";
    hash = "sha256-FQEeefkerH2LV1hYKqJLzexu6NHSjIDbP57Pb2IgqKM=";
  };

  logseq =
    # ponytail: Logseq 0.10.15 fails with Electron 43; retry the current Electron after upgrading Logseq.
    (pkgs.logseq.override { electron_39 = pkgs.electron_41; }).overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace src/main/frontend/state.cljs \
          --replace-fail '(or (storage/get :ui/theme) "light")' '(or (storage/get :ui/theme) "dark")' \
          --replace-fail '((fnil identity (or util/mac? util/win32? false)) (storage/get :ui/system-theme?))' '((fnil identity true) (storage/get :ui/system-theme?))' \
          --replace-fail ':ui/radix-color                        (storage/get :ui/radix-color)' ':ui/radix-color                        (or (storage/get :ui/radix-color) :pink)'
      '';
    });

  # Fetch the same pinned Toolbox build through JetBrains' public download URL.
  jetbrainsToolbox = pkgs.jetbrains-toolbox.override {
    fetchzip =
      args:
      pkgs.fetchzip (
        args
        // {
          url =
            builtins.replaceStrings
              [ "https://download-cdn.jetbrains.com/" ]
              [ "https://download.jetbrains.com/" ]
              args.url;
        }
      );
  };

  # ponytail: secretui is not in nixpkgs; bump this pinned release when updating.
  secretui = pkgs.rustPlatform.buildRustPackage rec {
    pname = "secretui";
    version = "0.1.4";
    src = pkgs.fetchFromGitHub {
      owner = "edwordout";
      repo = "secretui";
      rev = "v${version}";
      hash = "sha256-xqgNT0SYZlFYcU8JAq3d8TpYSVjIK6LftBSC8vwSLyU=";
    };
    cargoHash = "sha256-NX02kZA++qzSnYHLmZnKZePOfBPLKeRYd2yu1fR9ZyM=";
  };

  # ponytail: k0s is not in nixpkgs; bump this pinned release when updating.
  k0s = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "k0s";
    version = "1.36.4+k0s.0";
    src = pkgs.fetchurl {
      url = "https://github.com/k0sproject/k0s/releases/download/v${version}/k0s-v${version}-amd64";
      hash = "sha256-yh6eaBBzNYRugpZ3f84szWVChOYmW0tdMsNOrYcq+Y8=";
    };
    dontUnpack = true;
    installPhase = ''
      install -Dm755 "$src" "$out/bin/k0s"
    '';
  };

  kindPodman = pkgs.writeShellApplication {
    name = "kind";
    text = ''
      export KIND_EXPERIMENTAL_PROVIDER=podman
      exec ${pkgs.kind}/bin/kind "$@"
    '';
  };

  # Zed hands files to its running window without asking niri for focus.
  zedFocus = pkgs.writeShellApplication {
    name = "zed-focus";
    runtimeInputs = [
      pkgs.jq
      pkgs.niri
    ];
    text = ''
      ${config.programs.zed-editor.package}/bin/zeditor "$@"
      # shortcut: picks the most recently focused Zed window, may pick the wrong one with several Zed windows open
      id=$(niri msg --json windows | jq -r '[.[] | select(.app_id == "dev.zed.Zed")] | max_by([.focus_timestamp.secs, .focus_timestamp.nanos]) | .id // empty')
      if [ -n "$id" ]; then
        niri msg action focus-window --id "$id"
      fi
    '';
  };

  oxkerPodman = pkgs.writeShellApplication {
    name = "oxker";
    text = ''
      export DOCKER_HOST="unix://$XDG_RUNTIME_DIR/podman/podman.sock"
      exec ${pkgs.oxker}/bin/oxker "$@"
    '';
  };

  scaledVlc =
    let
      vlc = pkgs.vlc.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace modules/gui/qt/styles/seekstyle.cpp \
            --replace-fail 'QColor foregroundBase( 50, 156, 255 );' \
              'QColor foregroundBase = slideroptions->palette.color(QPalette::Highlight);'
        '';
      });
    in
    pkgs.symlinkJoin {
      name = "vlc-scaled";
      paths = [ vlc ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        rm "$out/bin/vlc"
        makeWrapper ${vlc}/bin/vlc "$out/bin/vlc"

        desktop="$out/share/applications/vlc.desktop"
        rm "$desktop"
        cp ${vlc}/share/applications/vlc.desktop "$desktop"
        substituteInPlace "$desktop" \
          --replace-fail "Exec=${vlc}/bin/vlc" "Exec=$out/bin/vlc"
      '';
      meta = vlc.meta // {
        outputsToInstall = [ "out" ];
      };
    };

  dmsVivaldi =
    (pkgs.vivaldi.override {
      proprietaryCodecs = true;
      enableWidevine = true;
    }).overrideAttrs
      (old: {
        postFixup = (old.postFixup or "") + ''
          prefs="$out/opt/vivaldi/resources/vivaldi/prefs_definitions.json"
          bundle="$out/opt/vivaldi/resources/vivaldi/bundle.js"
          css="$out/opt/vivaldi/resources/vivaldi/style/common.css"
          for bookmarks in "$out/opt/vivaldi/resources/vivaldi/default-bookmarks/"*.json; do
            ${pkgs.jq}/bin/jq '
              if has("version") and has("children") then
                .version = "1000" | .children = []
              else
                .
              end
            ' "$bookmarks" > "$bookmarks.tmp"
            mv "$bookmarks.tmp" "$bookmarks"
          done
          ${pkgs.jq}/bin/jq '
            .vivaldi.bookmarks.bar.visible.default = true
            | .vivaldi.startup.has_seen_welcome_page.default = true
            | .vivaldi.startup.show_crash_reporting_dialog.default = false
            | (.vivaldi.panels.state, .vivaldi.panels.window_defaults).default.barVisible = false
            | .vivaldi.homepage.default = "about:blank"
            | .vivaldi.startup.check_is_default.default = false
            | .vivaldi.tabs.new_page.link.default = "blankpage"
            | .vivaldi.theme.schedule.enabled.default = "off"
            | .vivaldi.themes.current.default = "Vivaldi2"
            | .vivaldi.themes.current_private.default = "Vivaldi2"
            | (.vivaldi.themes.system.default[] | select(.id == "Vivaldi2")) |= (
                .name = "DMS Pink"
                | .accentFromPage = false
                | .backgroundImage = ""
                | .blur = 0
                | .colorAccentBg = "#e91e63"
                | .colorBg = "#191112"
                | .colorFg = "#f0dee0"
                | .colorHighlightBg = "#e91e63"
                | .colorWindowBg = "#261d1e"
              )
          ' "$prefs" > "$prefs.tmp"
          mv "$prefs.tmp" "$prefs"
          substituteInPlace "$bundle" \
            --replace-fail \
              'const o=e[0],a=o.children.find((e=>e.id===t.bookmarks));if(!a)return void console.error("Root bookmark id missing");' \
              'const o=e[0],a=o.children.find((e=>e.id===t.bookmarks)),r=o.children.find((e=>"managed"===e.folderType)),m=r?.children?.[0];if(!a)return void console.error("Root bookmark id missing");m&&(m.parentId=a.id,m.index=a.children.length,a.children.push(m));'
          chmod u+w "$css"
          printf '%s\n' \
            '#browser .menu, #browser .menubar { font-size: 11px; }' \
            '#browser .tab .title { font-size: 13.5px; }' \
            '#browser .UrlBar-UrlField { font-size: 14px; }' \
            '#browser .bookmark-bar { font-size: 15px; }' \
            >> "$css"
        '';
      });

  compactDms = pkgs.dms-shell.overrideAttrs (old: {
    postFixup = (old.postFixup or "") + ''
      qml="$out/share/quickshell/dms/Modals/Clipboard/ClipboardConstants.qml"
      clipboard_entry="$out/share/quickshell/dms/Modals/Clipboard/ClipboardEntry.qml"
      gtk="$out/share/quickshell/dms/matugen/templates/gtk-colors.css"
      qt="$out/share/quickshell/dms/scripts/qt.sh"
      qt5ct_template="$out/share/quickshell/dms/matugen/configs/qt5ct.toml"
      shell="$out/share/quickshell/dms/DMSShell.qml"
      tray="$out/share/quickshell/dms/Modules/DBar/Widgets/TrayMenuContent.qml"
      chmod u+w "$qml" "$clipboard_entry" "$gtk" "$qt" "$qt5ct_template" "$shell" "$tray"
      substituteInPlace "$qml" \
        --replace-fail 'readonly property int modalWidth: 650' 'readonly property int modalWidth: 520' \
        --replace-fail 'readonly property int modalHeight: 550' 'readonly property int modalHeight: 440' \
        --replace-fail 'readonly property int popoutWidth: 550' 'readonly property int popoutWidth: 440' \
        --replace-fail 'readonly property int popoutHeight: 500' 'readonly property int popoutHeight: 400' \
        --replace-fail 'readonly property real itemHeight: Theme.listItemTwoLineHeight + Theme.densityStepM' 'readonly property real itemHeight: 64' \
        --replace-fail 'readonly property int thumbnailSize: 100' 'readonly property int thumbnailSize: 88'
      substituteInPlace "$clipboard_entry" \
        --replace-fail $'font.weight: Theme.fontWeightMedium\n                width: parent.width' $'font.weight: Theme.fontWeightMedium\n                maximumLineCount: 1\n                width: parent.width' \
        --replace-fail 'maximumLineCount: entryType === "long_text" ? 3 + Math.min(0, Theme.densityLevel) : 1' 'maximumLineCount: 1'
      # Keep the Qt5 palette in qt5ct's watched directory so running applications reload it.
      substituteInPlace "$qt5ct_template" \
        --replace-fail "output_path = 'CONFIG_DIR/qt5ct/colors/matugen.conf'" \
          "output_path = 'CONFIG_DIR/qt5ct/matugen.conf'"
      cat >> "$qt5ct_template" <<EOF
      post_hook = '${pkgs.coreutils}/bin/touch ${config.xdg.configHome}/qt5ct'
      EOF
      # Use DMS's native qtct palette. The KDE palette requires qt5ct-kde, which nixpkgs no longer ships.
      substituteInPlace "$qt" \
        --replace-fail 'color_scheme_path="$(dirname "$config_dir")/.local/share/color-schemes/DankMatugen.colors"' 'color_scheme_path="$config_dir/qt5ct/matugen.conf"'
      substituteInPlace "$shell" \
        --replace-fail $'id: polkitAuthModalLoader\n        active: false' $'id: polkitAuthModalLoader\n        active: true'
      substituteInPlace "$tray" \
        --replace-fail 'font.pixelSize: Theme.fontSizeSmall' 'font.pixelSize: Theme.fontSizeMedium'
      cat >> "$gtk" <<'EOF'

      popover.background modelbutton.flat:hover,
      popover.background .menuitem.button.flat:hover,
      menu menuitem:hover,
      .menu menuitem:hover,
      .context-menu menuitem:hover {
        color: @accent_fg_color;
        background-color: @accent_bg_color;
      }
      EOF
    '';
  });

  dmsSystemAppTheming = pkgs.writeShellApplication {
    name = "dms-system-app-theming";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      gnused
      libsForQt5.qt5ct
      qt6Packages.qt6ct
    ];
    text = ''
      shell_dir=${compactDms}/share/quickshell/dms
      for _ in {1..100}; do
        if [[ -f "$HOME/.config/gtk-3.0/dank-colors.css" && -f "$HOME/.config/qt5ct/matugen.conf" ]]; then
          is_light=false
          session="$HOME/.local/state/dms/session.json"
          if [[ -f "$session" && "$(${pkgs.jq}/bin/jq -r '.isLightMode // false' "$session")" == "true" ]]; then
            is_light=true
          fi
          ${pkgs.bash}/bin/bash "$shell_dir/scripts/gtk.sh" "$HOME/.config" apply "$is_light" "$shell_dir"
          # gtk.sh returns 2 when no patch is needed and 3 when colours are already current.
          ${pkgs.bash}/bin/bash "$shell_dir/scripts/gtk.sh" "$HOME/.config" patch "$is_light" "$shell_dir" || {
            status=$?
            [[ $status == 2 || $status == 3 ]] || exit "$status"
          }
          ${pkgs.bash}/bin/bash "$shell_dir/scripts/qt.sh" "$HOME/.config"
          exit 0
        fi
        sleep 0.1
      done
      echo "DMS theme files were not generated" >&2
      exit 1
    '';
  };

  dmsDockerManager = pkgs.fetchFromGitHub {
    owner = "LuckShiba";
    repo = "DmsDockerManager";
    rev = "f6f7d94c84510da098980a2bb733137e90f98fd8";
    hash = "sha256-KEj0d1K0+ZOxbQ9FLzapWZ82i31hbpEHUAOZfJF8IGs=";
  };

  dmsAiQuotas = pkgs.fetchFromGitHub {
    owner = "agneswd";
    repo = "dms-ai-quotas";
    rev = "b3a4b144ef8ddcbe0aedcfb516f1c986bb64e9f5";
    hash = "sha256-dKkWyuXKda/b9ynAFADZx1N/0dcjC3JQkGULEmNKces=";
  };

  emojiLauncher = pkgs.fetchFromGitHub {
    owner = "devnullvoid";
    repo = "dms-emoji-launcher";
    rev = "8ff394e3ddfcb2fd755ed2e7b4c6f01f3e26e596";
    hash = "sha256-fmIddCvACwO8wbAtLBMtDnEXXQJjb7+o2s4jW3f8VIU=";
  };

  qtAppearance = {
    color_scheme_path = "${config.xdg.configHome}/qt5ct/matugen.conf";
    custom_palette = true;
    icon_theme = "Papirus-Dark";
    standard_dialogs = "xdgdesktopportal";
    style = "Fusion";
  };

  qtFonts.general = ''"${desktopFont.name},${toString desktopFont.size},-1,5,50,0,0,0,0,0"'';

  # Merge desktop settings before DMS starts to keep its UI state writable.
  dmsDesktopSettings = pkgs.writeShellScript "dms-desktop-settings" ''
    set -eu
    # Migrate existing settings before creating or updating the new config file.
    ${lib.getExe compactDms} version > /dev/null
    settings_dir="$HOME/.config/dms"
    settings="$settings_dir/settings.json"
    ${pkgs.coreutils}/bin/mkdir -p "$settings_dir"
    if [[ ! -f "$settings" ]]; then
      printf '{}\n' > "$settings"
      ${pkgs.coreutils}/bin/chmod 600 "$settings"
    fi
    tmp="$(${pkgs.coreutils}/bin/mktemp)"
    trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
    ${pkgs.jq}/bin/jq '
      .currentThemeName = "pink"
      | .iconThemeDark = "Papirus-Dark"
      | .iconThemeLight = "Papirus-Light"
      | .iconThemePerMode = true
      | .fontFamily = "${desktopFont.name}"
      | .fontScale = 1.0
      | .firstDayOfWeek = 1
      | .showWeekNumber = true
      | .showSeconds = true
      | .clockFormat = "12h"
      | .padHours12Hour = true
      | .weatherEnabled = true
      | .useAutoLocation = true
      | .controlCenterShowBluetoothIcon = true
      | .cursorSettings.theme = "Bibata-Modern-Ice"
      | .cursorSettings.size = 24
      | .gtkThemingEnabled = true
      | .qtThemingEnabled = true
      | .runDmsMatugenTemplates = true
      | .matugenTemplateGtk = true
      | .matugenTemplateNiri = true
      | .matugenTemplateQt5ct = true
      | .matugenTemplateQt6ct = true
      | .matugenTemplateFirefox = false
      | .matugenTemplateZenBrowser = true
      | .matugenTemplateZed = true
      | .syncModeWithPortal = true
      | .showBatteryPercent = true
      | .showBatteryPercentOnlyOnBattery = false
      | ((.barConfigs[]? | select(.id == "default")) |= (
          .innerPadding = 11
          | .fontScale = 1.0
          | .iconScale = 1.0
          | .centerWidgets |= map(select((if type == "string" then . else .id end) as $id | $id != "music" and $id != "weather"))
          | .rightWidgets |= map(select((if type == "string" then . else .id end) | IN("exampleEmojiPlugin", "enteAuth") | not))
          # Add plugin widgets once, before Control Center. Later moves or removals are kept.
          | .rightWidgets |= (
              . as $widgets
              | (["dockerManager", "aiQuotas"] - map(if type == "string" then . else .id end)) as $new
              | (index("controlCenterButton") // length) as $at
              | $widgets[:$at] + $new + $widgets[$at:]
            )
        ))
    ' "$settings" > "$tmp"
    ${pkgs.coreutils}/bin/install -m 600 "$tmp" "$settings"

    session_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/dms"
    session="$session_dir/session.json"
    ${pkgs.coreutils}/bin/mkdir -p "$session_dir"
    if [[ ! -f "$session" ]]; then
      printf '{}\n' > "$session"
      ${pkgs.coreutils}/bin/chmod 600 "$session"
    fi
    ${pkgs.jq}/bin/jq --arg wallpaper "${config.home.homeDirectory}/Pictures/Wallpapers/Crimson Kitten.png" '
      .wallpaperPath |= if . == null or . == "" then $wallpaper else . end
      | .nightModeEnabled = true
    ' "$session" > "$tmp"
    ${pkgs.coreutils}/bin/install -m 600 "$tmp" "$session"
  '';

  # Helium rewrites Web Store URLs, so serve the pinned Authenticator CRX locally.
  authenticatorCrx = pkgs.fetchurl {
    url = "https://clients2.googleusercontent.com/crx/blobs/Abe5cL458nEmTqOKNQyZ01AEqeK2rOU0Y4XGFmFDAUYexkMFVImzGXDOTGILdb_yUxaSdMsxbq2r0SFYicdcQD-98DAKcpS7uFYOyxsmDbW754CsTbuMNyOVPGfQ00RIAKB3AMZSmuWq5oi9v3bUiQySLMFoNrwVCDJHTg/BHGHOAMAPCDPBOHPHIGOOOADDINPKBAI_8_0_1_0.crx";
    hash = "sha256-zyHVeLo7swr2xMostJXomhMpasoKPhRn2Vc1HXlAu7I=";
  };

  # Chromium browsers rewrite Preferences on exit, so only merge while they're closed.
  mergeBrowserPrefs =
    {
      process,
      dir,
      filter,
      create ? false,
    }:
    ''
      prefs="${config.xdg.configHome}/${dir}/Default/Preferences"
      if ${pkgs.procps}/bin/pgrep -x ${process} > /dev/null; then
        echo "${process} is running, skipping its managed preferences" >&2
      elif [[ -f "$prefs" ]] || ${lib.boolToString create}; then
        run ${pkgs.coreutils}/bin/mkdir -p "''${prefs%/*}"
        current="$prefs"
        [[ -f "$prefs" ]] || current=${pkgs.writeText "empty.json" "{}"}
        tmp="$(${pkgs.coreutils}/bin/mktemp)"
        ${pkgs.jq}/bin/jq ${lib.escapeShellArg filter} "$current" > "$tmp"
        run ${pkgs.coreutils}/bin/install -m 600 "$tmp" "$prefs"
        ${pkgs.coreutils}/bin/rm -f "$tmp"
      fi
    '';

  heliumExtensionUpdates = pkgs.writeText "helium-extension-updates.xml" ''
    <?xml version="1.0" encoding="UTF-8"?>
    <gupdate xmlns="http://www.google.com/update2/response" protocol="2.0">
      <app appid="bhghoamapcdpbohphigoooaddinpkbai">
        <updatecheck codebase="file://${authenticatorCrx}" version="8.0.1" />
      </app>
    </gupdate>
  '';

  heliumPolicies = builtins.toJSON (
    (builtins.removeAttrs browserPolicies [ "ExtensionInstallForcelist" ])
    // {
      ExtensionSettings = (browserPolicies.ExtensionSettings or { }) // {
        "bhghoamapcdpbohphigoooaddinpkbai" = {
          installation_mode = "force_installed";
          toolbar_pin = "force_pinned";
          update_url = "file://${heliumExtensionUpdates}";
        };
      };
      ManagedBookmarks = managedBookmarks;
    }
  );

  # ponytail: Helium is not in nixpkgs; bump this pinned release when updating.
  helium =
    let
      pname = "helium";
      version = "0.23.1.1";
      src = pkgs.fetchurl {
        url = "https://github.com/imputnet/helium-linux/releases/download/${version}/helium-${version}-x86_64.AppImage";
        hash = "sha256-wnixBfFwhBQCVGAizUwTXXyxfsbfLhK9olcHcfwMsLY=";
      };
      contents = pkgs.appimageTools.extract { inherit pname version src; };
    in
    pkgs.appimageTools.wrapType2 {
      inherit pname version src;
      nativeBuildInputs = [ pkgs.makeWrapper ];
      extraPkgs = _: [
        (pkgs.writeTextDir "etc/chromium/policies/managed/browser.json" heliumPolicies)
      ];
      extraInstallCommands = ''
        wrapProgram "$out/bin/helium" \
          --add-flags "--top-chrome-touch-ui=disabled --gtk-version=3"
        install -Dm444 ${contents}/helium.desktop $out/share/applications/helium.desktop
        cp -r ${contents}/usr/share/icons $out/share
      '';
    };
in
{
  home.stateVersion = "26.05";
  home.file.".claude/skills/ponytail".source = ponytailPlugin;
  home.file."Pictures/Wallpapers/Crimson Kitten.png".source = ./wallpapers/crimson-kitten.png;
  home.sessionVariables.QT_QPA_PLATFORMTHEME_QT6 = "qt6ct";
  systemd.user.sessionVariables.QT_QPA_PLATFORMTHEME_QT6 = "qt6ct";
  xdg.enable = true;

  systemd.user.tmpfiles.rules = [
    "d %h/Personal 0755 - - -"
    "d %h/Personal/Notes 0755 - - -"
    "d %h/Personal/Notes/assets 0755 - - -"
    "d %h/Personal/Notes/pages 0755 - - -"
    "d %h/Personal/Repositories 0755 - - -"
  ];

  home.packages = with pkgs; [
    adwaita-icon-theme
    audacity
    btop
    bun
    cargo
    chromedriver
    chromium
    claude-code
    clojure
    clippy
    codex
    dgop
    discord
    dux-images
    dotnet-sdk_10
    earthbuild
    beamPackages.erlang
    fd
    fira-code
    gcc
    gleam
    gh
    gimp
    go
    snapshot
    helium
    helix
    herdr
    inotify-tools
    inter
    jdk
    jq
    jetbrainsToolbox
    jwt-cli
    k0s
    k3s
    karere
    kindPodman
    leiningen
    libsecret
    logseq
    lsd
    neovim
    nodejs
    ocaml
    odin
    opentofu
    oxkerPodman
    pear-desktop
    pdfarranger
    poppler-utils
    podman-compose
    python3
    qpdf
    qbittorrent
    rebar3
    ripgrep
    roc
    rustc
    rustfmt
    secretui
    signal-desktop
    spotify
    swappy
    telegram-desktop
    terraform
    dmsVivaldi
    scaledVlc
    wl-clipboard
    xwayland-satellite
    yazi
    zig
    uv
  ];

  fonts.fontconfig = {
    enable = true;
    defaultFonts.sansSerif = [ desktopFont.name ];
  };

  home.pointerCursor = {
    enable = true;
    package = bibataIce;
    name = "Bibata-Modern-Ice";
    size = 24;
    gtk.enable = true;
  };

  gtk = {
    enable = true;
    gtk2.enable = false;
    gtk3.bookmarks = [
      "file://${config.home.homeDirectory}/Downloads"
      "file://${config.home.homeDirectory}/Personal Personal"
      "file://${config.home.homeDirectory}/Professional Professional"
    ];
    font = {
      inherit (desktopFont) name size;
      package = pkgs.inter;
    };
    iconTheme = {
      name = "Papirus-Dark";
      package = papirusPink;
    };
  };

  qt = {
    enable = true;
    platformTheme.name = "qtct";
    qt5ctSettings = {
      Appearance = qtAppearance;
      Fonts = qtFonts;
      Interface.stylesheets = "${qt5MenuStyle}";
    };
    qt6ctSettings = {
      Appearance = qtAppearance;
      Fonts = qtFonts;
    };
  };

  programs.bash.enable = true;
  programs.nushell = {
    enable = true;
    environmentVariables.CARAPACE_BRIDGES = "bash";
    settings.show_banner = false;
  };

  programs.carapace = {
    enable = true;
    enableBashIntegration = false;
    enableNushellIntegration = true;
  };

  programs.starship = {
    enable = true;
    enableBashIntegration = true;
    enableNushellIntegration = true;
    settings = {
      add_newline = false;
      command_timeout = 200;
      scan_timeout = 10;
      format = "[╭─](bold #e91e63) $username$hostname$directory$git_branch$git_status$nix_shell$golang$rust$zig$cmd_duration$status$jobs$fill$time$line_break[╰─](bold #e91e63) $shell$character";
      username = {
        format = "[$user]($style)";
        show_always = false;
        style_root = "bold red";
        style_user = "bold #f0dee0";
      };
      hostname = {
        format = "[@$hostname]($style) ";
        ssh_only = true;
        style = "bold #e91e63";
      };
      directory = {
        format = "[$path]($style)";
        read_only = " ro";
        style = "bold #e91e63";
        truncate_to_repo = true;
        truncation_length = 2;
      };
      git_branch = {
        format = " [git:$branch]($style)";
        style = "bold #f0dee0";
      };
      git_status = {
        ahead = " ^";
        behind = " v";
        conflicted = " =";
        deleted = " x";
        diverged = " <>";
        format = "([$all_status$ahead_behind]($style))";
        modified = " !";
        renamed = " r";
        staged = " +";
        stashed = " *";
        style = "bold #e91e63";
        untracked = " ?";
      };
      nix_shell = {
        format = " [nix:$state( $name)]($style)";
        style = "bold blue";
      };
      golang = {
        format = " [go $version]($style)";
        style = "bold cyan";
      };
      rust = {
        format = " [rust $version]($style)";
        style = "bold red";
      };
      zig = {
        format = " [zig $version]($style)";
        style = "bold yellow";
      };
      cmd_duration = {
        format = " [took $duration]($style)";
        min_time = 1000;
        style = "dimmed #f0dee0";
      };
      status = {
        disabled = false;
        format = " [exit $status]($style)";
        style = "bold red";
      };
      jobs = {
        format = " [$symbol$number]($style)";
        style = "bold blue";
        symbol = "jobs:";
      };
      fill.symbol = " ";
      shell = {
        bash_indicator = "bash";
        disabled = false;
        format = "[$indicator]($style) ";
        nu_indicator = "nu";
        style = "bold blue";
      };
      time = {
        disabled = false;
        format = " [$time]($style)";
        style = "dimmed #f0dee0";
        time_format = "%H:%M";
      };
      character = {
        error_symbol = "[>](bold red)";
        success_symbol = "[>](bold #e91e63)";
      };
    };
  };

  programs.git = {
    enable = true;
    settings.user = {
      name = "Natalie Perret";
      email = "11332444+natalie-o-perret@users.noreply.github.com";
    };
  };

  programs.ghostty = {
    enable = true;
    settings.theme = "dankcolors";
  };

  programs.zen-browser = {
    enable = true;
    policies = lib.mkForce {
      DisplayBookmarksToolbar = "always";
      DontCheckDefaultBrowser = true;
      ExtensionSettings."authenticator@mymindstorm" = {
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/auth-helper/latest.xpi";
        installation_mode = "force_installed";
      };
      ExtensionSettings."fr-dicollecte@dictionaries.addons.mozilla.org" = {
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/dictionnaire-francais1/latest.xpi";
        installation_mode = "force_installed";
      };
      Homepage = {
        URL = "about:blank";
        Locked = true;
        StartPage = "homepage-locked";
      };
      ManagedBookmarks = managedBookmarks;
      NewTabPage = false;
      NoDefaultBookmarks = true;
      SearchEngines.Default = "Google";
      VisualSearchEnabled = true;
      Preferences = {
        "general.autoScroll" = {
          Value = true;
          Status = "locked";
        };
        "spellchecker.dictionary" = {
          Value = "en-US,fr";
          Status = "locked";
        };
        "toolkit.legacyUserProfileCustomizations.stylesheets" = {
          Value = true;
          Status = "locked";
        };
        "widget.use-xdg-desktop-portal.file-picker" = {
          Value = 1;
          Status = "locked";
        };
      };
    };
  };

  programs.zed-editor = {
    enable = true;
    defaultEditor = true;
    userSettings = {
      ui_font_family = desktopFont.name;
      ui_font_size = 16;
      buffer_font_family = "Fira Code";
      buffer_font_size = 15;
      theme = {
        mode = "system";
        light = "DankShell Light";
        dark = "DankShell Dark";
      };
    };
  };

  # Shadow the packaged entries so menus show one plain "Zed" and "Neovim".
  xdg.dataFile."applications/dev.zed.Zed.desktop".source =
    pkgs.runCommand "dev.zed.Zed.desktop" { } ''
      substitute ${config.programs.zed-editor.package}/share/applications/dev.zed.Zed.desktop $out \
        --replace-fail 'Exec=zeditor %U' 'Exec=${zedFocus}/bin/zed-focus %U' \
        --replace-fail 'MimeType=text/plain;' 'MimeType=text/markdown;text/plain;'
    '';
  xdg.dataFile."applications/nvim.desktop".source = pkgs.runCommand "nvim.desktop" { } ''
    substitute ${pkgs.neovim}/share/applications/nvim.desktop $out \
      --replace-fail 'Name=Neovim wrapper' 'Name=Neovim'
  '';

  xdg.mimeApps = {
    enable = true;
    associations.added."application/pdf" = [
      "vivaldi-stable.desktop"
      "helium.desktop"
      "com.github.jeromerobert.pdfarranger.desktop"
    ];
    associations.added."image/jpeg" = [
      "local.dux.images.desktop"
      "gimp.desktop"
    ];
    defaultApplications = {
      "image/bmp" = [ "local.dux.images.desktop" ];
      "image/gif" = [ "local.dux.images.desktop" ];
      "image/jpeg" = [ "local.dux.images.desktop" ];
      "image/png" = [ "local.dux.images.desktop" ];
      "image/svg+xml" = [ "local.dux.images.desktop" ];
      "image/svg+xml-compressed" = [ "local.dux.images.desktop" ];
      "image/tiff" = [ "local.dux.images.desktop" ];
      "image/vnd.microsoft.icon" = [ "local.dux.images.desktop" ];
      "image/webp" = [ "local.dux.images.desktop" ];
      "image/x-icon" = [ "local.dux.images.desktop" ];
      "image/x-pixmap" = [ "local.dux.images.desktop" ];
      "image/x-xbitmap" = [ "local.dux.images.desktop" ];
      "image/x-xpixmap" = [ "local.dux.images.desktop" ];
      "inode/directory" = [ "dev.duxlabs.files.desktop" ];
      "text/markdown" = [ "dev.zed.Zed.desktop" ];
      "text/plain" = [ "dev.zed.Zed.desktop" ];
    }
    // lib.genAttrs [
      "application/xhtml+xml"
      "text/html"
      "x-scheme-handler/about"
      "x-scheme-handler/http"
      "x-scheme-handler/https"
      "x-scheme-handler/unknown"
    ] (_: [ "helium.desktop" ]);
  };

  xdg.terminal-exec = {
    enable = true;
    settings.default = [ "com.mitchellh.ghostty.desktop" ];
  };

  programs.dank-calendar = {
    enable = true;
    systemd.enable = true;
  };

  # Keep Dux Calendar out of the bar tray. Merged, so its other UI settings stay writable.
  systemd.user.services.dcal.Service.ExecStartPre = [
    "-${pkgs.writeShellScript "dcal-tray-settings" ''
      set -eu
      settings="''${XDG_CONFIG_HOME:-$HOME/.config}/dankcal/ui-settings.json"
      ${pkgs.coreutils}/bin/mkdir -p "''${settings%/*}"
      [[ -f "$settings" ]] || printf '{}\n' > "$settings"
      tmp="$(${pkgs.coreutils}/bin/mktemp)"
      trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
      ${pkgs.jq}/bin/jq '.showTrayIcon = false' "$settings" > "$tmp"
      ${pkgs.coreutils}/bin/install -m 644 "$tmp" "$settings"
    ''}"
  ];

  programs.dsearch.enable = true;

  programs.dank-material-shell = {
    enable = true;
    package = compactDms;
    managePluginSettings = true;
    plugins.emojiLauncher = {
      enable = true;
      src = emojiLauncher;
    };
    plugins.duxAnimations = {
      enable = true;
      src = "${pkgs.dux-animations}/share/dms/plugins/duxAnimations";
    };
    plugins.dockerManager = {
      enable = true;
      src = dmsDockerManager;
      settings.dockerBinary = "podman";
    };
    # Runs its provider scripts with curl and jq from PATH.
    plugins.aiQuotas = {
      enable = true;
      src = dmsAiQuotas;
      # Every provider defaults to on.
      settings = {
        claudeEnabled = true;
        codexEnabled = true;
        copilotEnabled = false;
        openCodeEnabled = false;
        zaiEnabled = false;
        kimiEnabled = false;
        deepSeekEnabled = false;
        openRouterEnabled = false;
        grokEnabled = false;
        antigravityEnabled = false;
      };
    };
    quickshell.package = pkgs.quickshell;
    systemd = {
      enable = true;
      target = "niri.service";
    };
  };

  services.kanshi = {
    enable = true;
    systemdTarget = "niri.service";
  };

  systemd.user.services.dms = {
    Unit.X-Restart-Triggers = [ "${pkgs.dux-animations}" ];
    Service = {
      Environment = [
        "XCURSOR_THEME=Bibata-Modern-Ice"
        "XCURSOR_SIZE=24"
      ];
      ExecStartPre = [ dmsDesktopSettings ];
      ExecStartPost = [ "${dmsSystemAppTheming}/bin/dms-system-app-theming" ];
    };
  };

  programs.opencode = {
    enable = true;
    # Hosts can add plugins: Nix concatenates this list across modules.
    settings.plugins = [ "@dietrichgebert/ponytail@5.3.3" ];
  };

  dconf.settings."io/github/tobagin/karere".theme = "system";

  # Audacity themes its editor separately from GTK.
  home.activation.audacityDarkTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    settings="$HOME/.config/audacity/audacity.cfg"
    run ${pkgs.coreutils}/bin/mkdir -p "$(dirname "$settings")"
    run ${pkgs.crudini}/bin/crudini --set "$settings" GUI Theme dark
  '';

  home.activation.signalSystemTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    settings="$HOME/.config/Signal/ephemeral.json"
    if [[ -f "$settings" ]]; then
      tmp="$(${pkgs.coreutils}/bin/mktemp)"
      trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
      ${pkgs.jq}/bin/jq '."theme-setting" = "system"' "$settings" > "$tmp"
      ${pkgs.coreutils}/bin/install -m 600 "$tmp" "$settings"
    fi
  '';

  # Skip helium://setup with the "Use defaults" choices.
  home.activation.heliumOnboarding = lib.hm.dag.entryAfter [ "writeBoundary" ] (mergeBrowserPrefs {
    process = "helium";
    dir = "net.imput.helium";
    create = true;
    filter = ''
      .helium.completed_onboarding = true
      | .helium.services.enabled = true
      | .helium.services.user_consented = true
      | .helium.services.schema_version = 1
    '';
  });

  # Fresh profiles get these from the patched defaults. This covers profiles that already saved their own.
  home.activation.vivaldiOutOfTheBox = lib.hm.dag.entryAfter [ "writeBoundary" ] (mergeBrowserPrefs {
    process = "vivaldi-bin";
    dir = "vivaldi";
    filter = ''
      .vivaldi.startup.has_seen_welcome_page = true
      | .vivaldi.startup.show_crash_reporting_dialog = false
      | .vivaldi.panels.window_defaults.barVisible = false
    '';
  });

  xdg.dataFile = {
    "bash-completion/completions/clj".source = ./carapace-bash-completions.bash;
    "bash-completion/completions/clojure".source = ./carapace-bash-completions.bash;
    "bash-completion/completions/earth".source = ./carapace-bash-completions.bash;
    "bash-completion/completions/earthly".source = ./carapace-bash-completions.bash;
    "bash-completion/completions/herdr".source = ./carapace-bash-completions.bash;
    "bash-completion/completions/lein".source = leinBashCompletion;
    "bash-completion/completions/npx".source = ./carapace-bash-completions.bash;
    "bash-completion/completions/ocaml".source = ./carapace-bash-completions.bash;
    "bash-completion/completions/odin".source = ./carapace-bash-completions.bash;
  };

  xdg.configFile = {
    "carapace/bridge/bash/.bashrc" = {
      force = true;
      text = ''
        source ${pkgs.bash-completion}/share/bash-completion/bash_completion
        source ${./carapace-bash-completions.bash}
        source ${leinBashCompletion}
      '';
    };
    "carapace/specs/clj.yaml".source = ./carapace-clj.yaml;
    "carapace/specs/lein.yaml".source = ./carapace-lein.yaml;
    "carapace/specs/lsd.yaml".source = ./carapace-lsd.yaml;
    "carapace/specs/odin.yaml".source = ./carapace-odin.yaml;
    "carapace/specs/roc.yaml".source = ./carapace-roc.yaml;
    "gtk-3.0/bookmarks".force = true;
    "gtk-3.0/settings.ini".force = true;
    "gtk-4.0/settings.ini".force = true;
    # kanshi skips re-applying the current profile, so one catch-all profile never scales
    # hotplugged screens. Docking switches laptop -> docked, which applies the scale.
    "kanshi/config".text = ''
      profile laptop {
        output eDP-1 scale ${toString laptopScale}
      }
      profile docked {
        output eDP-1 scale ${toString laptopScale}
        ...output "*" scale ${toString externalScale}
      }
      profile external {
        ...output "*" scale ${toString externalScale}
      }
    '';
    "mimeapps.list".force = true;
    "niri/config.kdl".source = niriConfig;
    "nvim" = {
      source = pkgs.fetchFromGitHub {
        owner = "LazyVim";
        repo = "starter";
        rev = "803bc181d7c0d6d5eeba9274d9be49b287294d99";
        hash = "sha256-QrpnlDD4r1X4C8PqBhQ+S3ar5C+qDrU1Jm/lPqyMIFM=";
      };
      recursive = true;
    };
    "qt5ct/qt5ct.conf".force = true;
    "qt6ct/qt6ct.conf".force = true;
    "zen/smo9aotg.Default Profile/chrome/userChrome.css" = {
      force = true;
      text = ''@import url("file://${config.xdg.configHome}/dms/zen.css");'';
    };
    "zen/smo9aotg.Default Profile/user.js" = {
      force = true;
      text = ''
        user_pref("zen.view.use-single-toolbar", false);
        user_pref("zen.welcome-screen.seen", true);
      '';
    };

    "opencode/cli.json" = {
      force = true;
      text = ''
        {
          "$schema": "https://opencode.ai/v2/cli.json",
          "theme": {
            "name": "system",
            "mode": "system"
          }
        }
      '';
    };
  };
}
