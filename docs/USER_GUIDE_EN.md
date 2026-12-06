# EhViewer HarmonyOS Complete User Guide

English · [简体中文](USER_GUIDE.md)

This guide applies to EhViewer HarmonyOS `0.1.0`. Button positions may vary with the device, system version, window size, and permissions, but the entry points and behavior are the same. Portrait screenshots show the phone layout; landscape screenshots use the unfolded foldable to demonstrate the tablet layout. Every reader screenshot in this guide was reached through `Subscriptions → Gallery details → Read`.

> Tip: the app follows the system proxy and language by default. On a working network, advanced options such as custom hosts, SNI fronting, and DoH are normally unnecessary.

## Contents

1. [Installation and first launch](#1-installation-and-first-launch)
2. [Login and site selection](#2-login-and-site-selection)
3. [Main interface](#3-main-interface)
4. [Browsing, list modes, and split view](#4-browsing-list-modes-and-split-view)
5. [Searching galleries](#5-searching-galleries)
6. [Gallery details and actions](#6-gallery-details-and-actions)
7. [Reader](#7-reader)
8. [Title, comment, and manga translation](#8-title-comment-and-manga-translation)
9. [Downloads and local reading](#9-downloads-and-local-reading)
10. [Favorites, history, tags, and comment blocklist](#10-favorites-history-tags-and-comment-blocklist)
11. [Appearance, language, and privacy](#11-appearance-language-and-privacy)
12. [Network and proxy](#12-network-and-proxy)
13. [Backup, restore, and Wi-Fi Direct transfer](#13-backup-restore-and-wi-fi-direct-transfer)
14. [Migrating downloads from the original EhViewer](#14-migrating-downloads-from-the-original-ehviewer)
15. [Updates, logs, and troubleshooting](#15-updates-logs-and-troubleshooting)

## 1. Installation and first launch

### 1.1 Downloading the app

1. Open the project's [GitHub Releases](https://github.com/suahk1/EhViewer_HM/releases).
2. Download the latest `EhViewer_HM_version.hap`.
3. The package is an unsigned HAP. It can be installed with tools such as [Auto Installer](https://github.com/likuai2010/auto-installer).

The project targets API `26.0.0` and is compatible with API `6.0.0(20)`. Devices below API 23 can install it, but incompatible SNI fronting enhancements are automatically disabled.

### 1.2 Recommended first-launch setup

1. Read and accept the app's initial notice.
2. Open the side drawer and choose `Settings → EH`, then select E-Hentai or ExHentai.
3. Log in if you need favorites, subscriptions, My Tags, or ExHentai.
4. Configure the download location, worker count, and reader preload count under `Settings → Downloads`.
5. Enable title or manga translation under `Settings → Translation` only if needed.

## 2. Login and site selection

### 2.1 Selecting a site

Open `Settings → EH → Gallery site`:

- E-Hentai is the public site and is suitable for normal browsing.
- ExHentai requires valid account cookies and permission to access the site.

The selection affects home, search, favorites, gallery details, and metadata recovery. If metadata recovery from E-Hentai fails while a valid account is available, the app may retry through ExHentai.

### 2.2 Login methods

The app supports in-app login, web login, and cookie login. Logging out or clearing cookies requires confirmation.

- In-app login opens an ArkWeb page after the credentials are submitted. Complete any visible Cloudflare/Turnstile check manually; the app collects the identity cookies after the site finishes login.
- Web login opens the site's normal login flow. Do not repeatedly refresh a Cloudflare page; wait for verification and the automatic redirect.
- Cookie login accepts `ipb_member_id`, `ipb_pass_hash`, and `igneous` separately, or extracts them from a complete Cookie string.

If the web page remains signed in after an app logout, use the app's `Log out/Clear cookies` action first, then reopen web login.

### 2.3 Refreshing account configuration after login

After a successful login, the app tries to open the current site's settings page and collect `uconfig` automatically. Daily check-in also opens the current site's `news.php` in a background WebView with the saved Cookie session; when it succeeds, the result dialog remains visible in the foreground. If gallery covers, reader images, or quota information still fail to load, do this before changing network options:

1. Open `Settings → EH → Account configuration`.
2. Wait until the page body appears, then return to the app. You normally do not need to press Apply on the website.
3. Return to the failed page and pull to refresh or tap the failed image.

This refreshes account-specific image loading, size, region, and filtering options. Repeat it after changing sites or logging in again if images stop loading. Identity cookies remain local. The local `igneous` value is never exported and is never replaced by an incoming backup or direct transfer.

## 3. Main interface

The main interface contains the title bar, gallery list, floating action button, and side drawer.

The drawer opens Home, Subscriptions, Popular, Toplists, Favorites, History, Downloads, and Settings. The floating action menu changes by page and may expose layout, filters, refresh, translation, or status controls.

Subscriptions show galleries matched by followed tags and are the starting point for the reader walkthrough in this guide.

Common list gestures:

- Tap a card to open gallery details.
- Long-press a card for supported quick actions such as favorite, download, share, history removal, or multi-select.
- Pull down to refresh the current page.
- Scroll to the bottom to load another page.

## 4. Browsing, list modes, and split view

### 4.1 List modes

Open `Settings → EH → List mode` and choose:

- Details: cover, title, uploader, language, pages, rating, and category.
- Thumbnails: an equal-width waterfall whose height follows each image; rating and language can be hidden independently.
- Extended: the detail card plus a horizontally scrollable tag row.

Detail and Extended use the detail-size setting; Thumbnail uses the thumbnail-size setting. `Show tag translations` controls translated tag, language, and category labels.

The mode only changes card layout; search conditions, pagination, and download state remain the same. Details favors text scanning, Thumbnails maximizes cover density, and Extended exposes representative tags directly in each card.

### 4.2 Split view on wide screens

Enable `Settings → EH → Split view` on tablets, unfolded foldables, and PCs.

- The left pane keeps the list or parent page; the right pane shows details or another child page.
- Drag the divider to resize the panes. Its position is shared across supported pages.
- Back first affects the pane that currently owns focus.
- The embedded reader overlays the current page while the underlying list remains mounted. The independent reader still uses a separate full-screen window and never opens inside a split pane.
- Gallery lists keep a stable edge inset on wide windows instead of adding extra side whitespace as the window grows.

## 5. Searching galleries

Use the search button in the title bar. Search supports keywords, uploader, tags, subscriptions, and advanced filters.

### 5.1 Keywords and multiple tags

Submit text for a normal search. Tapping a tag in gallery details opens the full search page and creates a removable tag condition. Add more tags to narrow the results, or remove an existing chip. Tapping an uploader creates a nested uploader search; Back restores the previous conditions, list position, and detail state. Search suggestions refresh automatically after persisted search history finishes loading.

### 5.2 Advanced search and saved searches

Use the advanced button beside the search field to select categories, name/tag/description/torrent scope, and other conditions. Save a useful combination as a search bookmark and restore it later from the bookmark row.

Open Bookmark settings from the bookmark drawer to edit a bookmark's name, keywords, and advanced options. Delete all in the top-right asks for confirmation before clearing search bookmarks; it does not remove favorites or downloads. Export a backup first if needed.

Android imports and the first load of older bookmarks after upgrading normalize tag syntax while preserving spaces in names and terminators inside quotes. A chip may display a Chinese translation, but its actual search query retains the original English tag and namespace.

### 5.3 Image search

Select a photo or file, then choose Similar image or Cover search. The corresponding actions in gallery details reuse the same search page and route state.

## 6. Gallery details and actions

Gallery details contain the cover, titles, uploader, category, page count, size, date, rating, tags, comments, and previews.

Common actions include:

- Favorite in a cloud or local favorite list.
- Submit a star rating.
- Open the HarmonyOS system share panel.
- View Torrent entries and copy a magnet link.
- Request an original/resampled archive or H@H download into the public Download root.
- Search for similar galleries or the current cover.
- Post a comment from the bottom composer on the comments page using the circular send button. A valid login is required. The field starts at one line, grows with the draft, and scrolls after reaching its height limit; successful posts refresh the comments.
- Add the gallery to the download queue.
- Open the embedded reader over the current page, or enter the independent full-screen reader when that mode is selected.

Tap a tag to search it. Use the add button beside the tag section to enter tag editing and voting. Translated tag names and categories follow `Show tag translations`, independently of the app language.

The tag action popup places upvote and downvote buttons side by side. Selections update immediately in green and red respectively.

Long-press a tag to copy it, subscribe to it, or block it:

- Subscribe to Tag adds it to the website account's My Tags and avoids duplicate submissions.
- Block Tag on Account updates the website account's blocked tags. It requires login and follows the website's account configuration.
- Filter Tag Locally adds a rule under `Settings → EH → Filters` without changing website account data.

Account actions submit the original English tag and namespace, not its translated display name, while retaining existing watch/hide flags, colors, and weights.

Closing gallery details or the reader restores the previous list position, split-pane focus, and floating toolbar state.

## 7. Reader

The embedded reader overlays the current page while the list stays mounted; the independent reader uses a separate full-screen window. Tap the center to show or hide controls. Use the side regions to turn pages, double-tap for quick zoom, pinch for continuous zoom, and long-press the image for image actions. Exiting restores the list position and split-view state.

Visible pages take loading priority, and requests outside the preload range stop after rapid navigation. Offscreen animations pause and restart when revisited. If a second page becomes ready late in adaptive spread mode, the first image stays visible while the new page slides in from the reading direction and settles into place. With system animations disabled, the layout changes immediately.

### 7.1 Direction, scaling, and display

The reader panel and `Settings → Reading` can configure:

- left-to-right, right-to-left, or top-to-bottom reading;
- original size, fit width, fit height, fit screen, or a fixed scale as allowed by the direction;
- default, portrait, landscape, sensor rotation, or match-image rotation;
- upscaling, SDR-to-HDR, full screen, keep screen on, custom brightness, and extra-dark mode;
- auto page turn, volume-key turn, translation, clock, progress, and battery overlays.

### 7.2 Adaptive two-page mode

When enabled, a portrait screen may place two suitable wide pages vertically, while a landscape screen may place two narrow pages side by side. This mode limits reading to horizontal directions, forces Fit screen, and disables Match image rotation.

### 7.3 Preloading and scheduling

`Settings → Downloads → Multi-thread downloads` controls the shared number of reader and download image workers. `Preload images` controls how many later reader pages are fetched. The current reader page has the highest priority and is not left behind a long background queue.

### 7.4 Reader presets

Open the Layout tab and choose Reader preset. A preset stores direction, scaling, rotation, two-page mode, border cropping, and image-processing settings. Create, save, update, rename, or delete custom presets. Built-in presets can be updated but not renamed or removed. Switching presets applies immediately.

### 7.5 Image adjustment and enhancement

- Image adjustment controls exposure, brightness, contrast, highlights, shadows, clarity, sharpening, and related values.
- Upscaling targets the current display area. API 26 devices can use Core Vision AI; other environments use the system capability.
- SDR-to-HDR enhances brightness, highlights, and color on supported devices.
- Automatic white/black border cropping removes near-solid outer margins during pre-rendering without altering the original file.

These options can coexist. Pre-rendering follows `image adjustments → upscaling → HDR`. Cached results include settings and the upscaling target size, and work outside the active pre-render range is released. A long-press save prefers the currently displayed processed result.

If tiled Detail enhancer processing fails on a large image, the app attempts supported whole-image processing. SR and HDR badges stay at the bottom-left of the visible image area, including while zooming or reading continuously.

## 8. Title, comment, and manga translation

Open `Settings → Translation`:

1. Enable Translation to show title, detail, and comment translation actions.
2. Enable Manga translation to show the edge-aligned reader button.
3. Select a target language and service.

Without AI translation, the app can use Google, Bing, Baidu, Youdao, MyMemory, or Lingva web services. AI translation supports DeepSeek, OpenAI, Gemini, and custom OpenAI-compatible endpoints. Custom endpoints can store multiple names, URLs, keys, and models.

Tap the reader translation button to show or hide the current gallery's translated overlays. Long-press it to rerun OCR and translation for the current page. Current, next, and following pages have priority. Downloaded results are stored with download metadata; online-reading results are stored in history. Leaving the reader cancels pending and interruptible work.

For OCR placement problems, enable OCR debug recording, reproduce once, export the record, and include the original image and a display screenshot in the issue.

## 9. Downloads and local reading

Use Download in gallery details or a card's long-press menu.

### 9.1 Download settings

- Location: app files or the public Downloads directory.
- Multi-thread downloads: a single shared worker count for reader and download tasks. Workers are calculated across all galleries; when the active gallery has fewer remaining images than available workers, the next queued gallery can start.
- Preload images: number of later reader images fetched early.
- Resolution/Original images: requested image size.
- Timeout, file order, and large-list pagination.

When switching between app files and public Downloads, choose Migrate to copy existing files or Switch only to leave them in place. Migration verifies copies before cleaning up the old files and keeps the authorized root folder. If some old files cannot be cleaned up, the new location still takes effect with a warning; verify that the new copies are complete and readable before manually removing leftovers. A copy failure leaves the selected location and source files unchanged.

### 9.2 Download page

- Tap a task to open its local details.
- Long-press a card to enter multi-select.
- Delete shows the selected count and asks for confirmation.
- The status filter chooses Waiting, Downloading, Completed, Failed, and other visible states.
- Expand the floating toolbar and choose Sort to order by gallery ID, added time, artist, name, rating, or file size in either direction. The choice is remembered. Name ordering keeps every volume of the same series together, sorted by volume number (volume 10 comes after volume 2). Artist ordering uses artist tags and puts unknown artists last; unknown ratings and sizes are placed last as well. Sorting only affects the list, not the download queue order.
- Expand the floating toolbar and choose Duplicate check: the app finds duplicated download records by gallery ID, storage directory, content fingerprint, and normalized titles, grouped into exact duplicates and suspected duplicates. After ticking items, Delete marked asks for confirmation first — deleting removes the records, local files, and cover images together, and the list stays where it is afterwards; tick "Do not ask again" to skip the dialog in the future. Tap an item to compare the galleries, or Ignore to skip a suspected group.
- With no gallery selected, Download and Pause act on the galleries visible under the current status filter rather than every gallery.
- Export writes a ZIP to the public Download root.

Notifications show state, progress, and speed. Privacy mode hides gallery and file details.

### 9.3 Recovering download items

Open `Settings → Downloads → Recover download items`. The app scans gallery folders and unencrypted ZIP files in the public Download root. It can restore app exports, compatible legacy EhViewer ZIPs, and site archives whose gallery ID can be read from the filename. Unsupported, encrypted, or metadata-less archives are skipped without modification. A completion dialog reports recovered, processed, and skipped counts.

## 10. Favorites, history, tags, and comment blocklist

- Favorites supports cloud and local collections. Long-press a favorite for quick actions.
- Opening details writes history; reading progress and online manga translation results are stored there. Configure the maximum under `Settings → EH`.
- `Settings → EH → My Tags` manages subscribed and blocked tags and requires login.
- `Settings → EH → Filters` controls tag, uploader, keyword, and rating filters.
- The comment blocklist hides comments by exact username locally. It does not change website account data or block the user's uploads.

JSON backup, supported Android database import, and Wi-Fi Direct transfer can carry the comment blocklist. Incoming entries are merged by username.

To rename a cloud favorite collection, open `Settings → EH → Account configuration`, edit its name in the webpage's Favorites section, and click Apply. Reopening the add-favorite dialog retrieves the current site's custom names. Local favorites and numbered fallback slots remain available when the network is unavailable.

## 11. Appearance, language, and privacy

The Settings home groups options under EH, Reading, Downloads, Privacy, Translation, Advanced, and About.

`Settings → EH` supports light, dark, black, and follow-system themes, plus several theme colors. Open `Settings → Advanced → App language` for Follow system, English, Simplified Chinese, or Traditional Chinese. Tag translation is independent of the app language.

The Follow system dark mode switch reflects its saved state immediately without reopening Settings. When enabled, the app's light/dark appearance follows the system.

`Settings → Privacy` includes app authentication, screenshot/task-preview protection, private download notifications, saved error bodies, and crash logs. Enable diagnostic storage only while investigating a problem and clear it afterward.

Buttons, floating toolbars, and dialogs use Gaussian-blur materials. Newer HarmonyOS releases restrict immersive light effects, so API 26 and older systems use a visible compatible material instead of becoming fully transparent or gray.

## 12. Network and proxy

Keep defaults when the site works normally.

### 12.1 Proxy

`Settings → Advanced → Proxy` supports System, Direct/Bypass system proxy, HTTP, and SOCKS5. HTTP and SOCKS5 support server/port and optional authentication; SOCKS5 also supports exclusions and proxy DNS where compatible. Translation requests follow proxy settings but do not use EH-specific hosts, SNI, or direct-detection enhancements.

### 12.2 DoH, hosts, and SNI fronting

- DoH provides encrypted DNS through supported providers.
- Built-in hosts should be enabled only when normal DNS resolution fails.
- EX hosts only targets ExHentai-related names.
- SNI fronting is for networks that block SNI; speed tests and IP weighting apply only when it is enabled.
- Direct-connect detection keeps proxy and DoH behavior, but can bypass hosts/SNI enhancements when direct access works.

Run Network diagnostics after changing these options to test E-Hentai, ExHentai, the forum, and the project repository separately.

## 13. Backup, restore, and Wi-Fi Direct transfer

### 13.1 File backup

Under `Settings → Advanced`, Export data writes settings, history, download metadata, favorites, bookmarks, filters, and the comment blocklist to JSON. Import data accepts this backup and supported original Android databases. Export the current state before a large import.

### 13.2 Wi-Fi Direct transfer

Open `Settings → Advanced → Wi-Fi Direct transfer`. Choose Send on one nearby device and Receive on the other. The sender creates a Wi-Fi Direct group; the receiver scans and selects it. Keep both pages open until the application data channel finishes.

Multiple categories can be selected together:

- Reading progress is merged in both directions by latest real page-turn time; ties keep the larger page number.
- App settings and login cookies transfer portable preferences and login state. Device paths, file permissions, caches, and other device-specific state remain local.
- Search bookmarks, local favorites, and the comment blocklist merge into the receiver.
- Download records and images carry metadata and downloaded image files.

OCR translation results are not included in progress sync. Local `igneous` is never exported, and imports or incoming transfers ignore any supplied value so the receiver keeps its own persistent value.

### 13.3 WebDAV multi-device sync

Open `Settings → Downloads → Remote storage`, configure the same server and folder on both devices, and enable its data-sync purpose. Enable download mirroring separately if image files should also transfer; syncing the download list is not the same as copying images.

Tap a profile to edit its name, URL, port, credentials, folder, or purposes. Choose Save and wait for completion before leaving. Saved is shown only after persistence succeeds; failures preserve the draft and show an error for retry. Reopening the profile or restarting the app should show the last successfully saved values.

After upgrading to 0.1.0, history shards are rechecked to merge previously missed records in actual browse-time order. Download-list merging preserves local download progress. Update both devices; there is no need to clear local history or delete the cloud folder.

## 14. Migrating downloads from the original EhViewer

1. In the file manager, locate the old directory, commonly `My phone → Compatible app data → EhViewer → download`.
2. Copy each gallery folder into the HarmonyOS-accessible `My phone → Download → EhViewer → EhViewer` directory.
3. Run `Settings → Downloads → Recover download items`.
4. Wait while the app recognizes folders, normalizes image names, and fetches missing metadata.

If only ZIP files are available, place supported unencrypted archives in the public Download root and run the same recovery action. Later downloads reorganize changed gallery and image names without downloading existing pages again.

## 15. Updates, logs, and troubleshooting

### 15.1 Updating

Use `Settings → About → Check for updates`, or visit [GitHub Releases](https://github.com/suahk1/EhViewer_HM/releases). The tag translation database has a separate version check.

### 15.2 Covers or images do not load

If an older version returns 403 only for ExHentai covers while lists and reader pages work, upgrade to 0.1.0 and retry first. This version corrects the cover request Referer. If the problem remains, continue below.

1. First open `Settings → EH → Account configuration`, wait for the page to load, return, and retry the image.
2. Confirm that a browser can reach the selected site.
3. Check the proxy setting and run Network diagnostics.
4. Try DoH, built-in hosts, and SNI fronting one at a time only when needed.
5. Tap a failed image or pull to refresh after the network becomes ready.

### 15.3 ExHentai or quota does not load

1. Confirm that ExHentai is selected.
2. Open Account configuration and return after it loads.
3. Log in again and verify `ipb_member_id`, `ipb_pass_hash`, and the local `igneous`.
4. Run Network diagnostics, then enable hosts/SNI only if direct access fails.

### 15.4 Translation or OCR problems

Use Test translation under Translation settings. For web-service 403/rate limits, switch services or retry later. For AI providers, check the URL, key, model, and balance. For manga OCR placement, long-press the reader translation button, then collect OCR debug information if the problem remains.

### 15.5 Exporting diagnostic information

When reporting an issue, include:

- the page and exact reproduction steps;
- app version, device model, system version, and selected site;
- a screenshot or recording;
- `Settings → Advanced → Export logs`, with all private data removed;
- OCR debug export for manga translation issues when relevant.

Never publish account cookies, API keys, or other private information.

---

[Back to English README](../README_EN.md) · [Submit an issue](https://github.com/suahk1/EhViewer_HM/issues) · [View releases](https://github.com/suahk1/EhViewer_HM/releases)
