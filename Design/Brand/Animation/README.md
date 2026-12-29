# Pocket launch animation

Open preview.html in a browser. Both themes play together; the replay button restarts the animation.
pocket-launch-light.svg and pocket-launch-dark.svg are separate vector animations that play on their own.

Duration: 1.8 seconds. Plays once and holds on the logo.

- 0–1062 ms: the coin falls from above and disappears completely into the pocket.
- 1062–1188 ms: the coin briefly stays fully inside.
- 1188–1674 ms: it bounces back and settles half visible.
- 990–1530 ms: the pocket stretches on impact and recovers.
- 1260–1800 ms: the brand name and slogan appear.

If Reduce Motion is on, the static final frame is shown.

The chosen pocket + P design was redrawn as vectors for the animation; it is not a pixel-exact copy of the PNG.
These files are the web/SVG preview. The app implements the same motion in SwiftUI under `Pocket/Features/Launch`.
