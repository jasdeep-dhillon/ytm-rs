{
  craneLib,
  lib,
  pkg-config,
  wrapGAppsHook3,
  stdenv,
  nasm,
  perl,

  alsa-lib,
  dbus,
  fontconfig,
  glib-networking,
  gsettings-desktop-schemas,
  gst_all_1,
  gtk3,
  libGL,
  libx11,
  libxkbcommon,
  libxcursor,
  libxi,
  libxrandr,
  openssl,
  pulseaudio,
  sqlite,
  vulkan-loader,
  wayland,
  webkitgtk_4_1,
}:
let
  cargoToml = fromTOML (builtins.readFile ../Cargo.toml);
  version = cargoToml.package.version;
  inherit (stdenv.hostPlatform) isx86_64;
  src = lib.cleanSourceWith {
    src = lib.cleanSource ./..;
    filter =
      path: _type:
      let
        base = baseNameOf (toString path);
      in
      !(builtins.elem base [
        "docs"
        "installer"
        "target"
      ]);
  };

  nativeBuildInputs = [
    pkg-config
    wrapGAppsHook3
    perl
  ]
  ++ lib.optionals isx86_64 [
    nasm
  ];
  buildInputs = [
    alsa-lib
    dbus
    fontconfig
    glib-networking
    gsettings-desktop-schemas
    # WebKitGTK plays sound through GStreamer; wrapGAppsHook3 puts these plugins on its
    # path. Without the good ones, sign-in freezes at Google's captcha (#625).
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gtk3
    libGL
    libx11
    libxkbcommon
    libxcursor
    libxi
    libxrandr
    openssl
    sqlite
    vulkan-loader
    wayland
    webkitgtk_4_1
  ];

  # The app loads these at run time rather than linking them. wrapGAppsHook3 builds the
  # wrapper from gappsWrapperArgs only (makeWrapperArgs isn't read for a Rust package).
  preFixup = ''
    gappsWrapperArgs+=(
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath [
          libGL
          libx11
          libxkbcommon
          libxcursor
          libxi
          libxrandr
          vulkan-loader
          wayland
        ]
      }"
      # Recognize song records with parec: the system's first, if it has one.
      --suffix PATH : "${lib.makeBinPath [ pulseaudio ]}"
    )
  '';

  # nixpkgs' OpenSSL, not the copy the other Linux builds compile in (Cargo.toml).
  env.OPENSSL_NO_VENDOR = "1";

  commonArgs = {
    inherit src nativeBuildInputs buildInputs;
    pname = "ytm-rs";
    inherit version;
    strictDeps = true;

    doCheck = false;
  };
  cargoArtifacts = craneLib.buildDepsOnly (
    (removeAttrs commonArgs [ "src" ])
    // {
      dummySrc = craneLib.mkDummySrc {
        inherit src;
        extraDummyScript = ''
          rm -rf $out/vendor
          cp -r ${../vendor} $out/vendor
        '';
      };
    }
  );
  cargoVendorDir = craneLib.vendorCargoDeps { inherit src; };
in
craneLib.buildPackage (
  commonArgs
  // {
    inherit cargoArtifacts cargoVendorDir;
    # cargoLock.lockFile = ../Cargo.lock;

    checkFlags = [
      # requires network
      "--skip=sources::tests::the_proxys_own_name_may_lead_home"
    ];
    # The app loads these at run time rather than linking them. wrapGAppsHook3 builds the
    # wrapper from gappsWrapperArgs only (makeWrapperArgs isn't read for a Rust package).
    preFixup = ''
      gappsWrapperArgs+=(
        --prefix LD_LIBRARY_PATH : "${
          lib.makeLibraryPath [
            libGL
            libx11
            libxkbcommon
            libxcursor
            libxi
            libxrandr
            vulkan-loader
            wayland
          ]
        }"
        # Recognize song records with parec: the system's first, if it has one.
        --suffix PATH : "${lib.makeBinPath [ pulseaudio ]}"
      )
    '';

    # nixpkgs' OpenSSL, not the copy the other Linux builds compile in (Cargo.toml).
    env.OPENSSL_NO_VENDOR = "1";

    passthru.postInstall = ''
      install -Dm644 linux/ytm-rs.desktop $out/share/applications/ytm-rs.desktop
      install -Dm644 assets/icon/icon.png $out/share/icons/hicolor/256x256/apps/ytm-rs.png
      install -Dm644 LICENSE $out/share/licenses/ytm-rs/LICENSE
    '';

    meta = {
      description = "Aeri, a native YouTube Music client";
      homepage = "https://github.com/grapedjuice/ytm-rs";
      license = lib.licenses.gpl3Only;
      mainProgram = "ytm-rs";
      platforms = lib.platforms.linux;
    };
  }
)
