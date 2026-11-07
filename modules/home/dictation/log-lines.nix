# The lines voxtype writes to its log that the fallback notice (default.nix) reacts
# to, and the source file each comes from. voxtype has no option to say where a
# dictation went, only these log lines do.
#
# The flake check `consumer-dictation-log-lines` greps the source of the voxtype
# package in use for every text below, so a nixpkgs update that rewords one fails
# the check instead of silently turning the notification off.
{
  # The clipboard output succeeded: either the typing driver failed and the
  # clipboard was the fallback, or output.mode is "clipboard" on purpose.
  clipboard = {
    text = "Text copied to clipboard";
    file = "src/output/clipboard.rs";
  };
  # Every output method failed; voxtype notifies nobody, the text is gone.
  failed = {
    text = "Output failed";
    file = "src/daemon.rs";
  };
}
