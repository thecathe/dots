# dictation: voice dictation into the focused window (dots.dictation), with its
# session supervisor and key binds.
{
  features.home.dictation = {
    description = "Offline voice dictation (voxtype with a Parakeet model).";
    modules = [./_home];
  };
}
