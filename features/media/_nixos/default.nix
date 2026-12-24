{lib, ...}: {
  imports = [
    ./music
    ./thumbnails
    ./immich
    ./meelo
  ];
  options.dots.media.enable = lib.mkEnableOption "the music player and the thumbnail generators";
}
