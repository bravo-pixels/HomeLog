# Screenshot shot list

Demo data: `demo-data.sql`, loaded into `DemoHome/` (git-ignored), opened in
HomeLog Dev. Set the appearance in HomeLog's own Settings and put it back to
System afterwards.

Capture each window without its shadow, at full Retina resolution:
`screencapture -x -o -l <window id> <file>.png`. Then remove the Debug
build's markings: cover " Dev" in the title bar and the DEV badge at the
bottom-left of the sidebar with the colour next to them. The 2026-12
shots were 1512 × 948 pt windows (3024 × 1896 px). There " Dev" spans
x 468–540 and y 34–76, and the badge spans x 22–102 and y 1835–1875.

The files in `docs/images/` are:

| # | File | Mode | What to show |
|---|---|---|---|
| 1 | `dashboard.png` | Light | Dashboard, top of the page: the stat tiles and Systems Overview. This is the README hero shot. |
| 2 | `dashboard-dark.png` | Dark | Same view as 1, scrolled to show the spending charts. |
| 3 | `system-detail.png` | Light | Systems → Plumbing, Tasks tab (Upcoming). |
| 4 | `item-detail.png` | Light | Plumbing → Items → Water Heater. |
| 5 | `tasks.png` | Light | Tasks page, **Upcoming** filter. |
| 6 | `task-edit.png` | Light | Tasks → Edit "Test sump pump": the sheet shows Repeat: Custom, "First Saturday of each month". Cancel afterwards. |
| 7 | `spending.png` | Light | Spending page, **All**. |
| 8 | `contractors.png` | Dark | Contractors page. |
| 9 | `settings.png` | Light | Settings window, with Apple Reminders visible (leave sync off). |

## Screencast (`docs/images/tour.gif`, 41 seconds, dark mode)

Record the window on its own with ScreenCaptureKit
(`SCContentFilter(desktopIndependentWindow:)`), not a screen area: an area
recording picks up any window or overlay on top of it. Then cut out the
pauses, cover the DEV markings at the same pixels as the stills, cover
macOS's capture icon (drawn where the window buttons are) with the top-left
corner of a still, and encode to H.264 at 1512 px wide with ffmpeg.

It's published as a GIF because GitHub doesn't play a video stored in the
repository (it serves the file as a download). Convert the MP4 with
`fps=12,scale=1200:-1:flags=lanczos`, then `palettegen=max_colors=128:stats_mode=diff`
and `paletteuse=dither=none:diff_mode=rectangle` (about 1.3 MB).

1. On the Dashboard, check off the overdue "Replace furnace filter".
2. Open HVAC: the next filter change is already scheduled 3 months later.
3. Go to Items → Furnace → Records.
4. Type "water" in **Search everything…**.
5. Finish on Spending.

Afterwards, uncheck the completed task (Tasks → All) so the demo data is
back to its seeded state.
