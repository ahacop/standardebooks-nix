{
  description = "Development environment for Standard Ebooks production";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    pyproject-nix = {
      url = "github:pyproject-nix/pyproject.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    uv2nix = {
      url = "github:pyproject-nix/uv2nix";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    pyproject-build-systems = {
      url = "github:pyproject-nix/build-system-pkgs";
      inputs = {
        pyproject-nix.follows = "pyproject-nix";
        uv2nix.follows = "uv2nix";
        nixpkgs.follows = "nixpkgs";
      };
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      pyproject-nix,
      uv2nix,
      pyproject-build-systems,
    }:
    let
      inherit (nixpkgs) lib;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      forAllSystems = lib.genAttrs systems;

      perSystem =
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};

          runtimeDeps = [
            (pkgs.aspellWithDicts (
              dicts: with dicts; [
                en
              ]
            ))
            pkgs.coreutils
            pkgs.curl
            pkgs.findutils
            pkgs.gawk
            pkgs.gh
            pkgs.git
            pkgs.jq
          ];

          # -------------------------------------------------------------------
          # standardebooks Python toolchain, built from uv.lock via uv2nix.
          # -------------------------------------------------------------------
          python = pkgs.python314;

          workspace = uv2nix.lib.workspace.loadWorkspace { workspaceRoot = ./nix/uv; };

          # Resolved standardebooks version, read straight from the uv lockfile
          # so the derivation name can never drift from what's installed.
          seVersion =
            (lib.findFirst (p: p.name == "standardebooks") (throw "standardebooks not found in nix/uv/uv.lock")
              (builtins.fromTOML (builtins.readFile ./nix/uv/uv.lock)).package
            ).version;

          # Prefer wheels (fast). Native wheels get autoPatchelfHook below.
          overlay = workspace.mkPyprojectOverlay {
            sourcePreference = "wheel";
          };

          # A .desktop entry for firefox-unwrapped, which ships none. Only the
          # Exec line matters: installed_browsers runs it with --version.
          seFirefoxDesktopEntry = pkgs.writeTextDir "share/applications/firefox.desktop" ''
            [Desktop Entry]
            Type=Application
            Name=Firefox
            Exec=${pkgs.firefox-unwrapped}/bin/firefox %U
          '';

          # Native-wheel overrides — patch RPATH / add bundled-lib deps so the
          # interpreters can dlopen the wheels' embedded shared objects.
          pyprojectOverrides = _final: prev: {
            pyoxipng = prev.pyoxipng.overrideAttrs (old: {
              nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.autoPatchelfHook ];
              buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.stdenv.cc.cc.lib ];
            });

            pillow = prev.pillow.overrideAttrs (old: {
              nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.autoPatchelfHook ];
              buildInputs = (old.buildInputs or [ ]) ++ [
                pkgs.stdenv.cc.cc.lib
                pkgs.zlib
              ];
            });

            lxml = prev.lxml.overrideAttrs (old: {
              nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.autoPatchelfHook ];
              buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.stdenv.cc.cc.lib ];
            });

            # `se build` finds a browser through installed_browsers, which only
            # reads .desktop files from hard-coded FHS and Snap folders. Add a
            # folder that holds a Firefox entry for firefox-unwrapped, so SVG
            # widths come from a real render instead of the viewbox.
            installed-browsers = prev.installed-browsers.overrideAttrs (old: {
              postInstall = (old.postInstall or "") + ''
                substituteInPlace $out/${python.sitePackages}/installed_browsers/linux.py \
                  --replace-fail '"/usr/share/applications",' \
                    '"${seFirefoxDesktopEntry}/share/applications", "/usr/share/applications",'
              '';
            });

            docutils = prev.docutils.overrideAttrs (old: {
              postInstall = (old.postInstall or "") + ''
                rm -f $out/bin/rst2html5
              '';
            });

            cffi = prev.cffi.overrideAttrs (old: {
              nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.autoPatchelfHook ];
              buildInputs = (old.buildInputs or [ ]) ++ [
                pkgs.stdenv.cc.cc.lib
                pkgs.libffi
              ];
            });
          };

          pythonSet =
            (pkgs.callPackage pyproject-nix.build.packages {
              inherit python;
            }).overrideScope
              (
                lib.composeManyExtensions [
                  pyproject-build-systems.overlays.default
                  overlay
                  pyprojectOverrides
                ]
              );

          seVenv = pythonSet.mkVirtualEnv "se-env" workspace.deps.default;

          seManualEnv = pythonSet.mkVirtualEnv "se-manual-env" (
            workspace.deps.default // { standardebooks-nix = [ "manual" ]; }
          );

          # cairocffi resolves libcairo via ctypes.find_library at runtime.
          # Scope LD_LIBRARY_PATH to the `se` wrapper only — do NOT export it
          # shell-wide (that mismatches the system glib used by Foliate / GJS
          # and aborts unrelated GUI apps).
          seRuntimeLibs = lib.makeLibraryPath [
            pkgs.cairo
            pkgs.gdk-pixbuf
            pkgs.glib
            pkgs.pango
          ];

          # firefox + geckodriver are needed by `se build` when a book contains
          # MathML or SVGs, and by `se compare-versions`. Hardcoding
          # firefox-unwrapped avoids the user-namespace sandbox the wrapped
          # firefox binary uses. The wrapper sets SE_GECKODRIVER because
          # Selenium otherwise runs its bundled selenium-manager binary,
          # which is not patched for NixOS and cannot start.
          seBrowserDeps = [
            pkgs.firefox-unwrapped
            pkgs.geckodriver
          ];

          se =
            pkgs.runCommand "standardebooks-${seVersion}"
              {
                nativeBuildInputs = [ pkgs.makeWrapper ];
                passthru.unwrapped = seVenv;
              }
              ''
                mkdir -p $out/bin
                for bin in ${seVenv}/bin/se ${seVenv}/bin/se-*; do
                  [ -e "$bin" ] || continue
                  name=$(basename "$bin")
                  makeWrapper "$bin" "$out/bin/$name" \
                    --prefix PATH : ${lib.makeBinPath seBrowserDeps} \
                    --set SE_GECKODRIVER ${pkgs.geckodriver}/bin/geckodriver \
                    --prefix LD_LIBRARY_PATH : ${seRuntimeLibs}
                done
              '';

          # -------------------------------------------------------------------
          # se-ext: project-local helper scripts (preview, page-scans, etc.)
          # -------------------------------------------------------------------
          seExtRuntimeDeps = runtimeDeps ++ [
            se
            pkgs.imagemagick # `identify`, for reporting cover PNG dimensions
            pkgs.librsvg # `rsvg-convert`, renders the cover SVG to PNG
            pkgs.oxipng # losslessly optimizes the rendered cover PNG
            pkgs.python3
          ];

          # se-ext has no release cycle of its own, so a build is identified by
          # the flake revision it came from. Reading it from `self` keeps
          # `se-ext --version` from drifting the way a hand-edited constant
          # does. A dirty working tree has no `rev`, only `dirtyShortRev`.
          seExtVersion = self.shortRev or self.dirtyShortRev or "unknown";

          se-ext = pkgs.stdenv.mkDerivation {
            name = "se-ext";
            src = lib.fileset.toSource {
              root = ./.;
              fileset = lib.fileset.unions [
                ./scripts
                ./data
                ./docs/se-manual
                ./templates
              ];
            };

            nativeBuildInputs = [ pkgs.makeWrapper ];

            installPhase = ''
              mkdir -p $out/bin $out/share/se-docs $out/share/se-ext-data $out/share/se-ext/templates $out/share/bash-completion/completions $out/share/zsh/site-functions

              # Install documentation. Copy the directory's contents rather than
              # a glob so the leading-dot .versions file ships too — `se-ext
              # --version` reports the doc versions pinned in it.
              cp -r docs/se-manual/. $out/share/se-docs/

              # Install data files
              cp -r data/* $out/share/se-ext-data/

              # Install templates (e.g. CLAUDE.md)
              cp -r templates/* $out/share/se-ext/templates/

              # Install all scripts into bin/
              for f in scripts/*.sh; do
                install -m 755 "$f" "$out/bin/$(basename "$f")"
              done

              # Create the se-ext wrapper with runtime deps on PATH
              makeWrapper $out/bin/ext.sh $out/bin/se-ext \
                --prefix PATH : ${lib.makeBinPath seExtRuntimeDeps} \
                --set SE_EXT_VERSION ${seExtVersion} \
                --set SE_DOCS $out/share/se-docs \
                --set SE_EXT_DATA $out/share/se-ext-data \
                --set SE_EXT_TEMPLATE_DIR $out/share/se-ext/templates

              # Install completions
              install -m 644 scripts/completions.bash $out/share/bash-completion/completions/se-ext
              install -m 644 scripts/completions.zsh $out/share/zsh/site-functions/_se_ext
            '';
          };

          # Git configuration for better diff viewing with long lines
          gitConfigLocal = pkgs.writeText "gitconfig-local" ''
            [core]
            	pager = ${pkgs.delta}/bin/delta

            [interactive]
            	diffFilter = ${pkgs.delta}/bin/delta --color-only --features=interactive

            [delta]
            	navigate = true
            	side-by-side = false
            	line-numbers = true
            	syntax-theme = ansi
            	# Character-level within-line diff (delta's own word-diff),
            	# equivalent to git's --word-diff-regex=. ; max-line-distance=1.0
            	# makes delta pair lines like `git --word-diff`.
            	word-diff-regex = .
            	max-line-distance = 1.0
            	pager = ${pkgs.less}/bin/less -FiRwX -+S

            [delta "interactive"]
            	keep-plus-minus-markers = false

            [diff]
            	algorithm = histogram
            	colorMoved = default
            	tool = difftastic

            [difftool]
            	prompt = false

            [difftool "difftastic"]
            	cmd = ${pkgs.difftastic}/bin/difft "$LOCAL" "$REMOTE"

            [merge]
            	conflictstyle = diff3

            # tig draws diffs itself and ignores the pager, so it needs its
            # own setting to wrap the one-line paragraphs of SE text.
            [tig]
            	wrap-lines = yes

            # tig stops wrapping while word-diff is on, so word-diff stays off
            # and w switches it on and off.
            [tig "bind"]
            	generic = w :toggle word-diff

            [alias]
            	dw = diff --word-diff
            	wd = diff --word-diff=color
            	dc = diff --color-words
            	sw = show --word-diff
            	scw = show --color-words
            	dt = difftool
          '';
        in
        {
          packages = {
            default = se-ext;
            inherit se se-ext;
            se-manual-env = seManualEnv;
          };

          apps.default = {
            type = "app";
            program = "${se-ext}/bin/se-ext";
          };

          devShells.default = pkgs.mkShell {
            packages = [
              pkgs.calibre
              pkgs.delta
              pkgs.difftastic
              pkgs.epubcheck
              pkgs.git
              pkgs.imagemagick
              pkgs.jdk
              pkgs.just
              pkgs.shellcheck
              se
              se-ext
            ];

            shellHook = ''
              # Configure git to use local config with delta and improved diff settings
              export GIT_CONFIG_COUNT=1
              export GIT_CONFIG_KEY_0="include.path"
              export GIT_CONFIG_VALUE_0="${gitConfigLocal}"

              # Make SE docs, data, and templates available
              export SE_DOCS="${se-ext}/share/se-docs"
              export SE_EXT_DATA="${se-ext}/share/se-ext-data"
              export SE_EXT_TEMPLATE_DIR="${se-ext}/share/se-ext/templates"

              echo ""
              echo "Standard Ebooks development environment"
              echo "Tools available: se (Standard Ebooks), se-ext (extended tools)"
              echo "Run 'se-ext --help' for extended tool commands."
              echo ""
              echo "SE docs available: se-ext docs, se-ext docs search <term>"
              echo ""
              echo "Starting a new book? Run: se-ext new --author \"…\" --title \"…\""
              echo "Adding .envrc, Justfile and CLAUDE.md to an existing book? Run: se-ext init"
              echo ""
              echo "Git diff improvements enabled:"
              echo "  • Delta pager for better long-line diffs"
              echo "  • Histogram diff algorithm"
              echo "  • Aliases: git dw, git dc, git sw, git scw"
              echo "  • Difftastic: git difftool or git dt"
              echo ""
            '';
          };
        };

      perSystemOutputs = forAllSystems perSystem;
    in
    {
      packages = forAllSystems (system: perSystemOutputs.${system}.packages);
      apps = forAllSystems (system: perSystemOutputs.${system}.apps);
      devShells = forAllSystems (system: perSystemOutputs.${system}.devShells);
    };
}
