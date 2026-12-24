# niri-close-window
#
# What Mod+Q runs, in place of niri's own `close-window` action: the same close, but never in
# the middle of niri-close-view's focus moves.
#
# Why: after a close, niri-close-view focuses a neighbour or two and comes back (one burst,
# about 5 ms in niri). A second Mod+Q that lands in those few milliseconds closes whichever
# window has the focus then, which is a neighbour, not the one you meant. (Seen in a nested
# niri: one in 22 gaps between two quick closes, at 58 ms.) niri-close-view holds a lock while
# it moves the focus; this takes the same lock around the close, so a close waits for the
# moves to be done (about 25 ms at most, normally not at all) and then closes the window the
# moves have put the focus back on.
#
# Without the listener nothing ever holds the lock, so this is a plain close. If the lock
# cannot be had within half a second (a stuck listener), the window is closed all the same.
# Other ways of closing a window (the mouse, an app's own button) do not take the lock; only a
# key repeated within milliseconds of the moves is a realistic way to hit the neighbour.

lock="${XDG_RUNTIME_DIR:-/tmp}/niri-close-view.lock"
flock --timeout 0.5 "$lock" niri msg action close-window || niri msg action close-window
