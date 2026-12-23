{
  description = "Portable terminal environment via home-manager";

  inputs = {
    # cached owns the nixpkgs pin: it builds the patched packages, so
    # consumers follow the same revision to guarantee cache hits.
    nixpkgs.follows = "cached/nixpkgs";
    cached.url = "github:atomic-235/cached";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    shared = {
      url = "github:atomic-235/shared";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      shared,
      cached,
      ...
    }:
    let
      system = "x86_64-linux";

      pkgs = import nixpkgs {
        inherit system;
        overlays = [
          shared.defaultOverlay
          cached.overlays.default
        ];
      };

      portableModules = [
        shared.homeManagerModules.btop
        shared.homeManagerModules.starship
        shared.homeManagerModules.shell-tools
        shared.homeManagerModules.neovim
        shared.homeManagerModules.lazygit
        shared.homeManagerModules.opencode
        shared.homeManagerModules.bash
        shared.homeManagerModules.yazi
        shared.homeManagerModules.delta
        shared.homeManagerModules.khal
        shared.homeManagerModules.packages
        shared.homeManagerModules.tmux
      ];

      baseModule = {
        home.stateVersion = "26.05";
        programs.home-manager.enable = true;
        xdg.enable = true;
        home.sessionVariables = {
          LANG = "C.UTF-8";
          LC_ALL = "C.UTF-8";
          SESSIONIZER_AI_CMD = "opencode";
          SESSIONIZER_AI_CMD_WORK = "opencode";
        };
      };

      extraSpecialArgs = {
        inherit shared;
        nvimRelativePath = "portable/submodules/shared/nvim";
      };

      # local.nix is gitignored — nix can't see it in flake source
      # Use --impure flag + absolute path to read from real filesystem
      localPath = "${builtins.getEnv "HOME"}/portable/local.nix";
      localModules = if builtins.pathExists localPath then [ (import localPath) ] else [ ];

      containerHome = home-manager.lib.homeManagerConfiguration {
        inherit pkgs extraSpecialArgs;
        modules = [
          ./container.nix
          baseModule
        ]
        ++ portableModules;
      };

      # Home Manager activation only symlinks files from home-files into
      # $HOME and runs two side-effect-free setup steps (opencode cli.json and
      # the khal calendar directory). Materialize the same tree directly so
      # the image needs no activation step or nix at runtime.
      containerRoot = pkgs.runCommand "portable-container-root" { } ''
        mkdir -p $out/root/portable/submodules/shared $out/run/user/0 $out/etc $out/var/empty
        cp -a ${containerHome.config.home-files}/. $out/root/
        chmod -R u+w $out/root
        install -Dm600 ${shared}/opencode/cli.json $out/root/.config/opencode/cli.json
        mkdir -p $out/root/.cache $out/root/.local/bin $out/root/.local/share/khal/calendars/personal $out/root/.local/state
        cp -a ${self}/. $out/root/portable/
        chmod -R u+w $out/root/portable
        rm -rf $out/root/portable/submodules/shared/nvim
        cp -a ${shared}/nvim $out/root/portable/submodules/shared/nvim
        chmod -R u+w $out/root/portable
        chmod 0700 $out/run/user/0

        ln -s ${pkgs.tzdata}/share/zoneinfo/UTC $out/etc/localtime
        echo UTC > $out/etc/timezone
        mkdir -p $out/etc/ssl/certs
        ln -s ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt $out/etc/ssl/certs/ca-certificates.crt
        cat > $out/etc/passwd <<'EOF'
        root:x:0:0:root:/root:/bin/bash
        nobody:x:65534:65534:nobody:/var/empty:/bin/sh
        EOF
        cat > $out/etc/group <<'EOF'
        root:x:0:
        nobody:x:65534:
        EOF
        cat > $out/etc/nsswitch.conf <<'EOF'
        hosts: files dns
        EOF
      '';

      containerBin = pkgs.buildEnv {
        name = "portable-bin";
        paths = [
          containerHome.config.home.path
          pkgs.bashInteractive
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
          pkgs.which
        ];
        pathsToLink = [ "/bin" ];
      };

      containerImage = pkgs.dockerTools.buildLayeredImage {
        name = "portable";
        tag = "latest";
        contents = [
          containerBin
          containerRoot
        ];
        extraCommands = ''
          mkdir -p usr/bin tmp
          ln -s /bin/env usr/bin/env
          chmod 1777 tmp
        '';
        config = {
          Env = [
            "HOME=/root"
            "USER=root"
            "LANG=C.UTF-8"
            "LC_ALL=C.UTF-8"
            "LOCALE_ARCHIVE=${pkgs.glibcLocales}/lib/locale/locale-archive"
            "SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt"
            "NIX_SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt"
            "GIT_SSL_CAINFO=/etc/ssl/certs/ca-certificates.crt"
            "CURL_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt"
            "XDG_RUNTIME_DIR=/run/user/0"
            "TERMINFO_DIRS=${pkgs.ncurses}/share/terminfo"
            "TERM=xterm-256color"
            "TZ=UTC"
            "PATH=/bin"
          ];
          WorkingDir = "/root";
          Entrypoint = [
            "/bin/bash"
            "-l"
          ];
        };
      };
    in
    {
      # Expose home-manager binary from flake lock — avoids GitHub API calls
      # Usage: nix run .#hm -- switch --flake .#user --impure -b backup
      apps.${system}.hm = {
        type = "app";
        program = "${home-manager.packages.${system}.home-manager}/bin/home-manager";
      };

      homeConfigurations.user = home-manager.lib.homeManagerConfiguration {
        inherit pkgs extraSpecialArgs;
        modules = [
          baseModule
          {
            home.username = builtins.getEnv "USER";
            home.homeDirectory = builtins.getEnv "HOME";
          }
        ]
        ++ portableModules
        ++ localModules;
      };

      homeConfigurations.container = containerHome;

      packages.${system} = {
        container = containerImage;
        default = containerImage;
      };
    };
}
