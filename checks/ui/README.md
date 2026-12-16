# iPhone editor check

Run **Check iPhone editors** manually. It builds a separate simulator app from the unmodified editor sources in telegram-ios.patch, the icon catalog and the pinned Telegram SVG renderer. The host has no Telegram account, credentials, signing profile or photo library. It does not send network requests. This check is independent of the IPA build.

Expected recording, in order

1. Six readable tab titles and six reorder handles. Chats and Settings must stay locked. Hiding Calls must change only its icon and caption, then moving it to the top must leave every row aligned.
2. The Solar list must show the icon, Russian label and resource name on each row. Its title and controls must fit, including in dark mode.
3. Selecting the first row slides the picker in from the right, with its grid, background and header together. The standard navigation transition should settle within about half a second without a blank frame, detached controls or overshoot. Solar starts with exactly one highlighted cell. Switching families shows Remix masks. Choosing another mask slides the picker back out to the right. Only the edited row should turn blue.
4. An unmatched search should leave a readable empty state. Clearing it restores the list. The edited pack should survive saving and reloading. The host also checks a PNG, a simple SVG and an in-memory .icons round trip.
5. The recording is variable-rate. Review the push and pop against actual frame timestamps using the pinned Telegram tools/animation_sheet.py. A simulator result covers these editors only. Device tests are still needed for the real tab bar, split navigation, file picker and Telegram integration.
