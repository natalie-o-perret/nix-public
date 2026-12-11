{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    opencode-nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    signal-nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    roc-nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dms = {
      url = "github:duxlabs-dev/dux-shell/v2.1.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dux-calendar = {
      url = "github:duxlabs-dev/dux-calendar/v2.1.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dux-files = {
      url = "github:duxlabs-dev/dux-files/v2.1.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dux-extras = {
      url = "github:natalie-o-perret/dux-extras";
      inputs.nixpkgs.follows = "nixpkgs";
      # Same shared QML as Dux Files, so Images keeps matching it.
      inputs.dux-qml-common.follows = "dux-files/dank-qml-common";
    };

    dux-gop = {
      url = "github:duxlabs-dev/dux-gop/v2.1.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dux-greeter = {
      url = "github:duxlabs-dev/dux-greeter/v2.1.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dux-search = {
      url = "github:duxlabs-dev/dux-search/v2.1.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };

  outputs =
    {
      dms,
      dux-calendar,
      dux-extras,
      dux-files,
      dux-gop,
      dux-greeter,
      dux-search,
      home-manager,
      nixpkgs,
      opencode-nixpkgs,
      roc-nixpkgs,
      self,
      signal-nixpkgs,
      zen-browser,
      ...
    }:
    let
      personalBookmarks = [
        {
          name = "Personal";
          children = [
            {
              name = "VCS";
              children = [
                {
                  name = "Codeberg";
                  url = "https://codeberg.org/";
                }
                {
                  name = "GitHub";
                  url = "https://github.com/";
                }
                {
                  name = "GitLab";
                  url = "https://gitlab.com/";
                }
              ];
            }
            {
              name = "AI";
              children = [
                {
                  name = "Claude";
                  url = "https://claude.ai/";
                }
                {
                  name = "ChatGPT";
                  url = "https://chatgpt.com/";
                }
                {
                  name = "MiniMax";
                  url = "https://agent.minimax.io/";
                }
              ];
            }
            {
              name = "MDN Web Docs";
              url = "https://developer.mozilla.org/";
            }
            {
              name = "Stack Overflow";
              url = "https://stackoverflow.com/";
            }
            {
              name = "NixOS Search";
              url = "https://search.nixos.org/";
            }
            {
              name = "Brother_MFC-J1300DW - CUPS 2.4.16";
              url = "http://localhost:631/printers/Brother_MFC-J1300DW";
            }
            {
              name = "Never SSL";
              url = "http://neverssl.com/";
            }
            {
              name = "NuPhyIO";
              url = "https://drive.nuphy.io/#/pressKey";
            }
          ];
        }
      ];
      browserPolicies = {
        BookmarkBarEnabled = true;
        DefaultBrowserSettingEnabled = false;
        DefaultSearchProviderContextMenuAccessAllowed = true;
        DefaultSearchProviderEnabled = true;
        DefaultSearchProviderImageURL = "https://lens.google.com/upload";
        DefaultSearchProviderImageURLPostParams = "encoded_image={google:imageThumbnail}";
        DefaultSearchProviderKeyword = "google.com";
        DefaultSearchProviderName = "Google";
        DefaultSearchProviderSearchURL = "https://www.google.com/search?q={searchTerms}";
        DefaultSearchProviderSuggestURL = "https://www.google.com/complete/search?client=chrome&q={searchTerms}";
        ExtensionInstallForcelist = [
          "bhghoamapcdpbohphigoooaddinpkbai;https://clients2.google.com/service/update2/crx"
          "occjjkgifpmdgodlplnacmkejpdionan;https://clients2.google.com/service/update2/crx"
        ];
        HomepageIsNewTabPage = false;
        HomepageLocation = "about:blank";
        NewTabPageLocation = "about:blank";
        RestoreOnStartup = 4;
        RestoreOnStartupURLs = [ "about:blank" ];
        SpellcheckLanguage = [
          "en-US"
          "fr"
        ];
      };
    in
    {
      lib = {
        inherit browserPolicies personalBookmarks;
      };

      checks.x86_64-linux.signal-theme =
        let
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          host = nixpkgs.lib.nixosSystem {
            system = "x86_64-linux";
            modules = [ self.nixosModules.default ];
          };
          activation = pkgs.writeShellScript "signal-theme-test" ''
            ${host.config.home-manager.users.nperret.home.activation.signalSystemTheme.data}
            touch "$HOME/continued"
          '';
        in
        pkgs.runCommand "signal-theme-test" { nativeBuildInputs = [ pkgs.jq ]; } ''
          export HOME="$TMPDIR/home"
          mkdir -p "$HOME"
          ${activation}
          test -e "$HOME/continued"
          test ! -e "$HOME/.config/Signal"
          rm "$HOME/continued"
          mkdir -p "$HOME/.config/Signal"
          echo '{"theme-setting":"dark","keep":true}' > "$HOME/.config/Signal/ephemeral.json"
          ${activation}
          test -e "$HOME/continued"
          jq -e '."theme-setting" == "system" and .keep == true' "$HOME/.config/Signal/ephemeral.json"
          test "$(stat -c %a "$HOME/.config/Signal/ephemeral.json")" = 600
          touch "$out"
        '';

      checks.x86_64-linux.dms-theme =
        let
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          host = nixpkgs.lib.nixosSystem {
            system = "x86_64-linux";
            modules = [ self.nixosModules.default ];
          };
          desktop = host.config.home-manager.users.nperret;
          settings = builtins.head desktop.systemd.user.services.dms.Service.ExecStartPre;
          theming = builtins.head desktop.systemd.user.services.dms.Service.ExecStartPost;
        in
        pkgs.runCommand "dms-theme-test" { } ''
          set -o pipefail
          export HOME="$TMPDIR/home"
          export XDG_DATA_HOME="$HOME/.local/share"
          export XDG_DATA_DIRS="$TMPDIR/system"
          export XDG_CONFIG_HOME="$HOME/.config"
          export XDG_STATE_HOME="$HOME/.local/state"
          export XDG_CACHE_HOME="$HOME/.cache"
          ${settings}
          ${pkgs.jq}/bin/jq -e --arg wallpaper "${desktop.home.homeDirectory}/Pictures/Wallpapers/Crimson Kitten.png" \
            '.wallpaperPath == $wallpaper and .nightModeEnabled == true' "$XDG_STATE_HOME/dms/session.json"
          ${pkgs.jq}/bin/jq -e '.currentThemeName == "pink"' "$HOME/.config/dms/settings.json"
          test -s ${desktop.home.file."Pictures/Wallpapers/Crimson Kitten.png".source}
          printf '{"wallpaperPath":"/custom/wallpaper.png","keep":true}\n' > "$XDG_STATE_HOME/dms/session.json"
          ${settings}
          ${pkgs.jq}/bin/jq -e '.wallpaperPath == "/custom/wallpaper.png" and .keep == true' \
            "$XDG_STATE_HOME/dms/session.json"
          test "$(stat -c %a "$XDG_STATE_HOME/dms/session.json")" = 600
          printf '{"wallpaperPath":"","keep":true}\n' > "$XDG_STATE_HOME/dms/session.json"
          ${settings}
          ${pkgs.jq}/bin/jq -e --arg wallpaper "${desktop.home.homeDirectory}/Pictures/Wallpapers/Crimson Kitten.png" \
            '.wallpaperPath == $wallpaper and .keep == true' "$XDG_STATE_HOME/dms/session.json"

          mkdir -p "$HOME/.config/"{gtk-3.0,gtk-4.0,qt5ct}
          printf '/* BEGIN DMS OVERRIDE */\n@define-color accent_bg_color #e91e63;\n/* END DMS OVERRIDE */\n' \
            > "$HOME/.config/gtk-3.0/dank-colors.css"
          cp "$HOME/.config/gtk-3.0/dank-colors.css" "$HOME/.config/gtk-4.0/dank-colors.css"
          printf '[ColorScheme]\n' > "$HOME/.config/qt5ct/matugen.conf"

          ${theming} 2>&1 | tee missing-theme.log
          grep -F 'skipping patch' missing-theme.log
          grep -F 'Qt colors applied successfully' missing-theme.log

          for theme in adw-gtk3 adw-gtk3-dark; do
            theme_dir="$XDG_DATA_HOME/themes/$theme/gtk-3.0"
            mkdir -p "$theme_dir"
            printf '/* test theme */\n' > "$theme_dir/gtk.css"
            cp "$theme_dir/gtk.css" "$theme_dir/gtk-dark.css"
          done
          ${theming} 2>&1 | tee patched.log
          grep -F 'GTK3 colors patched successfully' patched.log
          ${theming} 2>&1 | tee current.log
          grep -F 'GTK3 colors already current' current.log
          grep -F 'Qt colors applied successfully' current.log

          theme_css="$XDG_DATA_HOME/themes/adw-gtk3-dark/gtk-3.0/gtk.css"
          rm "$theme_css"
          mkdir "$theme_css"
          sed -i 's/#e91e63/#ff0000/' "$HOME/.config/gtk-3.0/dank-colors.css"
          status=0
          ${theming} > failed.log 2>&1 || status=$?
          test "$status" -eq 1
          grep -F 'Error: failed to patch' failed.log
          ! grep -q 'Qt colors applied successfully' failed.log

          printf 'not JSON\n' > "$XDG_STATE_HOME/dms/session.json"
          cp "$XDG_STATE_HOME/dms/session.json" invalid-session.json
          if ${settings}; then
            echo 'Invalid session JSON was accepted' >&2
            exit 1
          fi
          cmp invalid-session.json "$XDG_STATE_HOME/dms/session.json"
          touch "$out"
        '';

      nixosModules.default = {
        imports = [
          ./configuration.nix
          dux-files.nixosModules.default
          dux-greeter.nixosModules.default
          home-manager.nixosModules.home-manager
        ];

        nixpkgs.overlays = [
          (
            final: _:
            let
              aiPackages = import opencode-nixpkgs {
                system = final.stdenv.hostPlatform.system;
                config.allowUnfree = true;
              };
            in
            {
              claude-code = aiPackages.claude-code;
              dgop = dux-gop.packages.${final.stdenv.hostPlatform.system}.dgop;
              # Keep the desktop's Qt stack while supplying DMS's required Go patch version.
              dms-shell = dms.lib.mkDmsShell (final // { go_1_27 = aiPackages.go_1_27; });
              dux-files = dux-files.lib.mkDfiles (final // { go_1_27 = aiPackages.go_1_27; });
              dux-animations = dux-extras.packages.${final.stdenv.hostPlatform.system}.dux-animations;
              dux-images = final.callPackage "${dux-extras}/apps/dux-images" {
                dcommon = dux-files.inputs.dank-qml-common;
              };
              opencode = aiPackages.opencode;
              # Roc 0.1.0 without moving the desktop package set.
              roc = roc-nixpkgs.legacyPackages.${final.stdenv.hostPlatform.system}.roc;
              # Update Signal without moving the desktop package set.
              signal-desktop = signal-nixpkgs.legacyPackages.${final.stdenv.hostPlatform.system}.signal-desktop;
            }
          )
        ];

        environment.etc."vivaldi/policies/managed/bookmarks.json".text = builtins.toJSON {
          ManagedBookmarks = [
            {
              name = "Managed bookmarks";
              children = personalBookmarks;
            }
          ];
        };
        environment.etc."vivaldi/policies/managed/browser.json".text = builtins.toJSON browserPolicies;

        home-manager = {
          extraSpecialArgs = {
            inherit browserPolicies;
            managedBookmarks = personalBookmarks;
          };
          sharedModules = [
            dms.homeModules.dank-material-shell
            dux-calendar.homeModules.default
            dux-search.homeModules.default
            zen-browser.homeModules.beta
          ];
        };
      };
    };
}
