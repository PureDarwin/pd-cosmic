{
  description = "out-of-tree cosmic de port for puredarwin (gpl-3.0)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    puredarwin = {
      url = "git+file:///home/vali/development/darwin/PureDarwin?submodules=1";
    };
  };

  outputs = { self, nixpkgs, rust-overlay, puredarwin }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ (import rust-overlay) ];
      };
      pd = puredarwin.legacyPackages.${system}.pd.x86_64;
      tc = puredarwin.legacyPackages.${system}.toolchain;

      rustToolchain = pkgs.rust-bin.stable.latest.default.override {
        targets = [ "x86_64-apple-darwin" ];
      };

      targetTriple = "x86_64-apple-darwin20.4";
      sdkRoot = "${tc.apple-sdk}/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk";

      # puredarwin c dependencies for cosmic-comp and libcosmic apps
      pdDeps = [
        pd.libSystem
        pd.libdrm
        pd.libdisplayInfo
        pd.mesaNox
        pd.vulkanLoaderNox
        pd.wayland
        pd.waylandProtocols
        pd.xkbcommonNox
        pd.pixman
        pd.dbusNox
        pd.epollShim
        pd.fontconfig
        pd.freetype-shared
        pd.expat
        pd.zlib
        pd.libiconv
        pd.libpng
      ];

      libPaths = pkgs.lib.concatMapStringsSep " " (d: "-L${d}/lib -L${d}/usr/lib") pdDeps;
      incPaths = pkgs.lib.concatMapStringsSep " " (d: "-I${d}/include -I${d}/usr/include") pdDeps;
      pkgConfigPath = pkgs.lib.concatStringsSep ":" (
        pkgs.lib.concatMap (d: [
          "${d}/lib/pkgconfig"
          "${d}/usr/lib/pkgconfig"
          "${d}/share/pkgconfig"
          "${d}/usr/share/pkgconfig"
        ]) pdDeps
      );

      # linker wrapper invoked by cargo for x86_64-apple-darwin
      pdLinker = pkgs.writeShellScriptBin "pd-cargo-linker" ''
        set -e
        args=()
        skip_next=0
        for a in "$@"; do
          if [ "$skip_next" = "1" ]; then
            skip_next=0
            continue
          elif [ "$skip_next" = "2" ]; then
            skip_next=0
            case "$a" in
              AppKit|Cocoa|Carbon|CoreGraphics|CoreText|CoreVideo|QuartzCore|Metal|IOSurface) continue ;;
              *) args+=("-framework" "$a") ;;
            esac
            continue
          fi
          case "$a" in
            -lgbm)
              continue
              ;;
            -mmacosx-version-min=*|-arch)
              if [ "$a" = "-arch" ]; then skip_next=1; fi
              continue
              ;;
            -framework)
              skip_next=2
              continue
              ;;
            *)
              args+=("$a")
              ;;
          esac
        done
        exec ${tc.darwin-cross-toolchain}/bin/${targetTriple}-clang \
          -isysroot "${sdkRoot}" \
          -mmacosx-version-min=26.5 \
          -fuse-ld=${tc.native-ld}/bin/ld \
          -F${pd.iokit}/System/Library/Frameworks -F${pd.corefoundation}/System/Library/Frameworks -F${pd.foundation}/System/Library/Frameworks -F${pd.coreservices}/System/Library/Frameworks -L${pd.corefoundation}/lib -L${pd.corefoundation}/usr/lib -L${pd.foundation}/lib -L${pd.foundation}/usr/lib -L${pd.libobjc}/usr/lib \
          -L${pd.libSystem}/usr/lib \
          ${libPaths} \
          -Wl,-dylib_file,/usr/lib/system/libdyld.dylib:${pd.libSystem}/usr/lib/system/libdyld.dylib \
          -Wl,-platform_version,macos,26.5,26.5 \
          -Wl,-rpath,/lib -Wl,-rpath,/usr/lib -Wl,-rpath,/usr/local/lib -Wl,-U,_MTLCopyAllDevices \
          "''${args[@]}" \
          -lSystem
      '';

      pdCc = pkgs.writeShellScriptBin "pd-cc" ''
        exec ${tc.darwin-cross-toolchain}/bin/${targetTriple}-clang \
          -isysroot "${sdkRoot}" \
          -mmacosx-version-min=26.5 \
          -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=0 \
          -D_DARWIN_C_SOURCE -D__PUREDARWIN__=1 \
          -fno-stack-protector \
          -F${pd.iokit}/System/Library/Frameworks \
          ${incPaths} \
          "$@"
      '';

      patchMap = [
        "src/cosmic-comp:cosmic-comp.patch"
        "src/cosmic-bg:cosmic-bg.patch"
        "src/cosmic-panel:cosmic-panel.patch"
        "src/cosmic-term:cosmic-term.patch"
        "src/cosmic-launcher:cosmic-launcher.patch"
        "src/cosmic-applets:cosmic-applets.patch"
        "src/cosmic-applibrary:cosmic-applibrary.patch"
        "src/cosmic-workspaces-epoch:cosmic-workspaces-epoch.patch"
        "src/cosmic-notifications:cosmic-notifications.patch"
        "src/cosmic-files:cosmic-files.patch"
        "src/cosmic-edit:cosmic-edit.patch"
        "src/cosmic-settings:cosmic-settings.patch"
        "src/pop-launcher:pop-launcher.patch"
        "vendor/smithay:smithay.patch"
        "vendor/libcosmic:libcosmic.patch"
        "vendor/libcosmic/iced:libcosmic-iced.patch"
        "vendor/winit:winit.patch"
        "vendor/softbuffer:softbuffer.patch"
        "vendor/reis:reis.patch"
        "vendor/smithay-client-toolkit:smithay-client-toolkit.patch"
        "vendor/wayland-rs:wayland-rs.patch"
        "vendor/xkbcommon-dl:xkbcommon-dl.patch"
      ];

      applyPatchesSnippet = pkgs.lib.concatMapStringsSep "\n" (entry:
        let
          parts = pkgs.lib.splitString ":" entry;
          sub = builtins.elemAt parts 0;
          patch = builtins.elemAt parts 1;
        in ''
          if ! ${pkgs.git}/bin/git -C "$ROOT/${sub}" apply --reverse --check "$ROOT/patches/${patch}" 2>/dev/null; then
            echo "patching ${sub}"
            ${pkgs.git}/bin/git -C "$ROOT/${sub}" apply "$ROOT/patches/${patch}"
          fi
        ''
      ) patchMap;

      buildApp = pkgs.writeShellApplication {
        name = "pd-cosmic-build";
        runtimeInputs = [
          rustToolchain
          pdLinker
          pdCc
          pkgs.pkg-config
          pkgs.git
          pkgs.ldid
          tc.darwin-cross-toolchain
          tc.native-ld
          pd.waylandScanner
        ];
        text = ''
          set -euo pipefail
          ROOT="''${PD_COSMIC_ROOT:-$PWD}"
          OUT="$ROOT/out"
          export CARGO_TARGET_DIR="''${CARGO_TARGET_DIR:-/dev/shm/pd-cosmic-target}"
          export CARGO_TARGET_X86_64_APPLE_DARWIN_LINKER="${pdLinker}/bin/pd-cargo-linker"
          export CC_x86_64_apple_darwin="${pdCc}/bin/pd-cc"
          export AR_x86_64_apple_darwin="${tc.darwin-cross-toolchain}/bin/${targetTriple}-ar"
          export PKG_CONFIG_ALLOW_CROSS="1"
          export PKG_CONFIG_PATH="${pkgConfigPath}"
          export PKG_CONFIG_LIBDIR="${pkgConfigPath}"
          export PD_SDK_ROOT="${sdkRoot}"

          # apply puredarwin patches to submodules
          ${applyPatchesSnippet}

          mkdir -p "$OUT/bin" "$OUT/lib" "$OUT/share/applications" "$OUT/share/cosmic" \
            "$OUT/share/icons/Cosmic/scalable/apps" "$OUT/share/icons/hicolor/scalable/apps" \
            "$OUT/share/backgrounds/cosmic" "$OUT/share/pop-launcher/plugins"

          build_crate() {
            local dir="$1" bin="$2" dst="$3"
            shift 3
            echo "=== building $dst ==="
            (cd "$ROOT/src/$dir" && cargo build --release --target x86_64-apple-darwin "$@")
            cp "$CARGO_TARGET_DIR/x86_64-apple-darwin/release/$bin" "$OUT/bin/$dst"
            ldid -S "$OUT/bin/$dst"
            find "$ROOT/src/$dir" -name "*.desktop" -not -path "*/target/*" -exec cp {} "$OUT/share/applications/" \; 2>/dev/null || true
            find "$ROOT/src/$dir" -name "com.system76.*.svg" -not -path "*/target/*" \
              -exec cp {} "$OUT/share/icons/hicolor/scalable/apps/" \; \
              -exec cp {} "$OUT/share/icons/Cosmic/scalable/apps/" \; 2>/dev/null || true
          }

          build_crate cosmic-comp cosmic-comp cosmic-comp
          build_crate cosmic-bg cosmic-bg cosmic-bg --no-default-features
          build_crate cosmic-panel cosmic-panel cosmic-panel
          build_crate cosmic-session cosmic-session cosmic-session
          build_crate cosmic-term cosmic-term cosmic-term
          build_crate cosmic-launcher cosmic-launcher cosmic-launcher
          build_crate cosmic-applets cosmic-applets cosmic-applets -p cosmic-applets
          build_crate cosmic-applibrary cosmic-app-library cosmic-app-library
          build_crate cosmic-workspaces-epoch cosmic-workspaces cosmic-workspaces
          build_crate cosmic-notifications cosmic-notifications cosmic-notifications
          build_crate pop-launcher pop-launcher-bin pop-launcher -p pop-launcher-bin
          build_crate cosmic-files cosmic-files cosmic-files --no-default-features --features "bzip2,dbus-config,desktop,lzma-rust2,wayland,wgpu"
          build_crate cosmic-edit cosmic-edit cosmic-edit --no-default-features --features "dbus-config,wayland,wgpu"
          build_crate cosmic-settings cosmic-settings cosmic-settings -p cosmic-settings --no-default-features --features "systemd,wayland,wgpu,single-instance,dbus-config,cosmic-comp-config,page-about,page-date,page-default-apps,page-window-management,page-workspaces"

          for name in cosmic-app-list cosmic-applet-minimize cosmic-applet-notifications cosmic-applet-power cosmic-applet-status-area cosmic-applet-time cosmic-applet-workspaces cosmic-panel-button; do
            ln -sf cosmic-applets "$OUT/bin/$name"
          done

          # stage pop-launcher plugins
          for p in calc desktop_entries files find pop_shell pulse recent scripts terminal web cosmic_toplevel; do
            if [ -d "$ROOT/src/pop-launcher/plugins/src/$p" ]; then
              mkdir -p "$OUT/share/pop-launcher/plugins/$p"
              cp "$ROOT/src/pop-launcher/plugins/src/$p/plugin.ron" "$OUT/share/pop-launcher/plugins/$p/" 2>/dev/null || true
              ln -sf ../../../../bin/pop-launcher "$OUT/share/pop-launcher/plugins/$p/$p"
            fi
          done

          # stage icons, wallpaper, default configs, and session script
          cp -r "$ROOT/vendor/libcosmic/cosmic-icons/freedesktop/"* "$OUT/share/icons/Cosmic/" 2>/dev/null || true
          cp -rn "$ROOT/vendor/libcosmic/cosmic-icons/extra/"* "$OUT/share/icons/Cosmic/" 2>/dev/null || true
          cp "$ROOT/config/hicolor-index.theme" "$OUT/share/icons/hicolor/index.theme"
          cp -r "$ROOT/config/cosmic/"* "$OUT/share/cosmic/"
          cp "$ROOT/scripts/start-cosmic-pd" "$OUT/bin/start-cosmic-pd"
          chmod +x "$OUT/bin/start-cosmic-pd"
          wp=$(find "$ROOT/src/cosmic-wallpapers" -name "orion_nebula*" | head -n 1 || true)
          [ -n "$wp" ] && cp "$wp" "$OUT/share/backgrounds/cosmic/default-wallpaper.jpg"

          # build libxkbcommon.0.dylib from puredarwin static archive for xkbcommon-dl
          pd-cargo-linker -dynamiclib -Wl,-force_load,"${pd.xkbcommonNox}/lib/libxkbcommon.a" \
            -install_name @rpath/libxkbcommon.0.dylib -o "$OUT/lib/libxkbcommon.0.dylib"
          ldid -S "$OUT/lib/libxkbcommon.0.dylib"

          echo "staged puredarwin cosmic bundle in $OUT"
        '';
      };
    in {
      devShells.${system}.default = pkgs.mkShell {
        packages = [
          rustToolchain
          pdLinker
          pdCc
          pkgs.pkg-config
          pkgs.git
          pkgs.ldid
          tc.darwin-cross-toolchain
          tc.native-ld
          pd.waylandScanner
        ];
        CARGO_TARGET_X86_64_APPLE_DARWIN_LINKER = "${pdLinker}/bin/pd-cargo-linker";
        CC_x86_64_apple_darwin = "${pdCc}/bin/pd-cc";
        AR_x86_64_apple_darwin = "${tc.darwin-cross-toolchain}/bin/${targetTriple}-ar";
        PKG_CONFIG_ALLOW_CROSS = "1";
        PKG_CONFIG_PATH = pkgConfigPath;
        PKG_CONFIG_LIBDIR = pkgConfigPath;
        PD_SDK_ROOT = sdkRoot;
      };

      apps.${system} = {
        default = {
          type = "app";
          program = "${buildApp}/bin/pd-cosmic-build";
        };
        build = {
          type = "app";
          program = "${buildApp}/bin/pd-cosmic-build";
        };
      };
    };
}
