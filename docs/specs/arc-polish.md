# Arc Polish Spec

Source: Arthur Objartel's thread on why Arc beats Dia: https://x.com/arthur_objartel/status/2113386572561211881 (the thread has demo videos per point).

Goal: Arc-level design craft and polish, not a feature-bloated, lifeless UI.

1. Spaces that are effortless to create: swipe right in the sidebar or click a + button. People make a new space for every project, trip or reading list.
1.1 Each space gets its own icon; the space switcher at the bottom shows those icons, not plain dots.
1.2 The active tab gets a soft, refined shadow, never a hard cut-off one.
2. Sidebar power-user layout: in vertical tabs mode, the URL bar and back/forward/reload controls live in the left sidebar, not on the right.
2.1 Horizontal tabs with auto-hide must animate smoothly with no jarring jumps (verify in slow motion).
3. Split view: drag one tab onto another to merge them; support vertical and horizontal splits. Creating a split reuses existing tabs instead of opening a new one. Borrow Dia's indicator showing tabs can be merged on the right.
3.1 Three or more tabs in a split: drag a tab straight into the group; managing the group stays easy.
4. Peek: open a link in a floating preview over the current page without making a new tab.
5. A real theme editor for colors and gradients per space, like Arc's, not a dropdown.
6. Make the UI feel alive with small motion: a clicked tab moves and responds.
6.1 Use continuous (squircle) corner smoothing for corner radii, not plain circular ones.
6.2 Great folders: nestable, collapsible, with easy drag and drop.
7. Pinned tabs that persist; Arc Max style AI features, especially tidy tabs and smart download renaming; Arc Search style AI search; Chromium underneath is a plus.
