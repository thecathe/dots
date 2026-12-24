# The home `office` profile: applications for documents, spreadsheets and slides.
# Today that is LibreOffice; other document tools can join it.
{
  config,
  lib,
  pkgs,
  ...
}: {
  config = {
    home.packages = [pkgs.libreoffice];
  };
}
