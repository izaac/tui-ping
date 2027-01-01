{
  description = "tui-ping: terminal ping monitor in Ada, built on tui";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    tui = {
      url = "github:izaac/tui/v0.2.2";
      flake = false;
    };
  };

  outputs = {
    self,
    nixpkgs,
    tui,
  }: let
    systems = ["x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin"];
    forAllSystems = f:
      nixpkgs.lib.genAttrs systems (system:
        f (import nixpkgs {inherit system;}));
  in {
    packages = forAllSystems (pkgs: let
      tui-ping = pkgs.stdenv.mkDerivation {
        pname = "tui-ping";
        version = "0.2.2";
        src = ./.;

        nativeBuildInputs = [pkgs.gnat pkgs.gprbuild];

        # nixpkgs Ada packages (powerjoular, florist) build with gprbuild
        # directly. The two small config projects below are the same files
        # Alire would generate; writing them here keeps the sandbox offline.
        buildPhase = ''
          runHook preBuild
          host_os=${if pkgs.stdenv.hostPlatform.isDarwin then "macos" else "linux"}
          mkdir -p "$TMPDIR/work/tui/src" "$TMPDIR/work/tui/config" \
            "$TMPDIR/work/tui-ping/src" "$TMPDIR/work/tui-ping/config"
          cp -r ${tui}/src/. "$TMPDIR/work/tui/src/"
          cp ${tui}/tui.gpr "$TMPDIR/work/tui/"
          cp -r src/. "$TMPDIR/work/tui-ping/src/"
          cp tui_ping.gpr "$TMPDIR/work/tui-ping/"

          cat > "$TMPDIR/work/tui/config/tui_config.gpr" <<EOF
          abstract project Tui_Config is
             Crate_Version := "0.2.2";
             Alire_Host_OS := "$host_os";
             Ada_Compiler_Switches := External_As_List ("ADAFLAGS", " ");
             Ada_Compiler_Switches := Ada_Compiler_Switches &
               ("-O3", "-gnatn", "-gnatW8");
             type Build_Profile_Kind is ("release", "validation", "development");
             Build_Profile : Build_Profile_Kind := "release";
          end Tui_Config;
          EOF
          cat > "$TMPDIR/work/tui/config/tui_config.ads" <<EOF
          pragma Restrictions (No_Elaboration_Code);
          pragma Style_Checks (Off);
          package Tui_Config is
             pragma Pure;
             Crate_Version : constant String := "0.2.2";
             Alire_Host_OS : constant String := "$host_os";
             type Build_Profile_Kind is (release, validation, development);
             Build_Profile : constant Build_Profile_Kind := release;
          end Tui_Config;
          EOF

          cat > "$TMPDIR/work/tui-ping/config/tui_ping_config.gpr" <<EOF
          with "tui.gpr";
          abstract project Tui_Ping_Config is
             Crate_Version := "0.2.2";
             Alire_Host_OS := "$host_os";
             Ada_Compiler_Switches := External_As_List ("ADAFLAGS", " ");
             Ada_Compiler_Switches := Ada_Compiler_Switches &
               ("-O3", "-gnatn", "-gnatW8");
             type Build_Profile_Kind is ("release", "validation", "development");
             Build_Profile : Build_Profile_Kind := "release";
          end Tui_Ping_Config;
          EOF
          cat > "$TMPDIR/work/tui-ping/config/tui_ping_config.ads" <<EOF
          pragma Restrictions (No_Elaboration_Code);
          pragma Style_Checks (Off);
          package Tui_Ping_Config is
             pragma Pure;
             Crate_Version : constant String := "0.2.2";
             Alire_Host_OS : constant String := "$host_os";
             type Build_Profile_Kind is (release, validation, development);
             Build_Profile : constant Build_Profile_Kind := release;
          end Tui_Ping_Config;
          EOF

          chmod -R u+w "$TMPDIR/work"
          cd "$TMPDIR/work/tui-ping"
          export GPR_PROJECT_PATH="$TMPDIR/work/tui''${GPR_PROJECT_PATH:+:$GPR_PROJECT_PATH}"
          gprbuild -p -P tui_ping.gpr
          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          install -Dm755 "$TMPDIR/work/tui-ping/bin/tui_ping" $out/bin/tui_ping
          install -Dm644 ${./README.md} $out/share/doc/tui-ping/README.md
          install -Dm644 ${./LICENSE-MIT} $out/share/doc/tui-ping/LICENSE-MIT
          install -Dm644 ${./docs/tui-ping.1} $out/share/man/man1/tui-ping.1
          runHook postInstall
        '';

        meta = with pkgs.lib; {
          description = "Terminal ping monitor in Ada, built on the tui library";
          homepage = "https://github.com/izaac/tui-ping";
          license = licenses.mit;
          mainProgram = "tui_ping";
          platforms = platforms.linux ++ platforms.darwin;
        };
      };
    in {
      tui-ping = tui-ping;
      default = tui-ping;
    });

    devShells = forAllSystems (pkgs: {
      default = pkgs.mkShell {
        packages = [pkgs.alire pkgs.gnat pkgs.gprbuild];
      };
    });
  };
}
