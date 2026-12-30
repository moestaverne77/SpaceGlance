# SpaceGlance – Manual

[Deutsch](Hilfe.md)

## Installation
1. [Download the latest version](https://github.com/moestaverne77/SpaceGlance/releases/latest) and unzip it.
2. Drag `SpaceGlance.app` into your *Applications* folder and open it.
3. Turn on SpaceGlance in *System Settings › Privacy & Security › Full Disk Access*.

## Scanning
![Scan progress](einlesen.png)

Choose a drive or folder, drag a folder into the window, or press ⌘O. Press ⌘N to open more windows for other folders or drives. The total is often lower than what macOS reports as used, for example because of snapshots and protected folders.

If a folder has changed outside SpaceGlance, choose Rescan Folder from its context menu (⇧⌘R). This is much faster than rescanning everything (⌘R). Anything you delete in SpaceGlance disappears from the view by itself.

## Exploring
- Each tile is a file or a package; its area shows the space used.
- Click to select, double-click to zoom in, ⌘↑ to go up one level.
- The bar at the bottom left shows how full the volume is. Purgeable space counts as available. Click “Not scanned” to see what is missing.
- Switch between tiles (⌘1) and columns (⌘2) at the top. In columns, the largest item is always first, and the arrow keys take you through the folders. Drag the divider to change the column width, or double-click it to show full names.
- Press Space in the folder list or in columns for a preview.
- Click a file type on the right to see only its files, enlarged to fill the view. For packages such as the Photos library, the individual files inside appear. Click again or press Esc to show everything.

![Column view](spalten.png)

## Deleting and cleaning up
- Everything goes to the Trash. Space is freed only when you empty it.
- For files owned by the administrator, the Finder asks for your password.
- **Apps:** related files are listed. Check unselected matches yourself.
- **Clean Up (⇧⌘A):** typical space hogs, nothing is preselected. Emptying the Trash and deleting local Time Machine snapshots are permanent.
- **Duplicates (⇧⌘D):** files of 1 MB or more with exactly the same content. At least one file per group is kept. In synced folders such as iCloud Drive, a deleted file also disappears from other devices. Be careful with folders managed by a program, such as games: it often needs its files exactly where they are.
- **Photos:** right-click an original in the library, then choose Show in Photos or Delete in Photos. With iCloud Photos, it disappears from all devices. Space is freed when you empty Recently Deleted in Photos. The Clean Up window shows how much is there. Deleting only works in the System Photo Library.
- **Packages** (apps, Photos library, virtual machines) are one item. SpaceGlance itself never deletes anything inside them.

## Updates and language
In Settings (⌘,) you choose the language and update checks. SpaceGlance checks at launch and every six hours after that. When there is something new, a window opens, and a button stays at the bottom left until you install or skip the update. A new version is installed only after you confirm.

## Support
SpaceGlance is free, and its source code is available to view. If you like it, buy me a coffee via [PayPal](https://paypal.me/moestaverne). In the app, the button is at the bottom left and under *Help › Support SpaceGlance*. It only opens your browser.
