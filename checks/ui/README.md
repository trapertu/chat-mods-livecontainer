# iPhone editor check

Run **Check iPhone editors** manually. It builds a separate simulator app from the unmodified editor sources in telegram-ios.patch, the icon catalog and the pinned Telegram SVG renderer. The host has no Telegram account, credentials, signing profile or photo library. It does not send network requests. This check is independent of the IPA build.

Expected recording, in order

1. Six readable tab titles and six reorder handles. Chats and Settings must stay locked. Hiding Calls must change only its icon and caption, then moving it to the top must leave every row aligned.
2. The Solar list must show the icon, Russian label and resource name on each row. Its title and controls must fit, including in dark mode.
3. Selecting the first row slides the picker in from the right, with its grid, background and header together. The standard navigation transition should settle within about half a second without a blank frame, detached controls or overshoot. Solar starts with exactly one highlighted cell. Switching families shows Remix masks. Choosing another mask slides the picker back out to the right. Only the edited row should turn blue.
4. An unmatched search should leave a readable empty state. Clearing it restores the list. The edited pack should survive saving and reloading. The host also checks a PNG, a simple SVG and an in-memory .icons round trip.
5. The recording is variable-rate. Review the push and pop against actual frame timestamps using the pinned Telegram tools/animation_sheet.py. A simulator result covers these editors only. Device tests are still needed for the real tab bar, split navigation, file picker and Telegram integration.

6. The drawer editor must show distinct visible and hidden groups. The runtime drawer slides from the left in about 300 ms. Its title, close button, rows and section line must move as one, with no gap at the left. The light variant shifts the underlying screen by 30% of the panel width and the dark immersive variant by 100%. Both must return exactly to the starting position. A row selection must dispatch once. Escape must dismiss without dispatching a second action.

7. The next pair of transitions previews the AOSP motion samples on the tab editor over the menu editor. The foreground should fade in while sliding 96 points from the right, and fade out while moving back to the right, over 450 ms. The background must cover the screen for every frame. This tests the same pose samples, without the Telegram navigation stack.

8. The player panel begins with a centered music note on a square gradient under three equal tabs. Changing tabs should replace only the body, immediately, leaving the selector at the same position. Local text should replace the offline hint once, then highlight the third and fourth lines consecutively. Selection should follow playback within 0.2 s, and any automatic scroll should settle without oscillation. The lyrics panel must not remain over the queue or bleed through after a track change. The two-source disclosure and load action must stay legible in dark mode and remain reachable at 280 points wide. The host supplies a plain background, not Telegram transport controls or a playlist. It checks an explicit network action with a counter in place of a network factory.

The 10-second M4A fixture contains synthesized silence and five original lines in the lyrics tag at 0, 2, 4, 6 and 8 seconds. Only the simulator host copies it to its application bundle.

9. The first M4A highlight should paint the full height of every partially covered character, moving along one axis only. The first three player captures use light mode and the later captures use dark mode. The TTML check must show three paired Japanese and Russian lines, then three Japanese lines with romanization, plus one final line without a subtitle. The second line stays active. Horizontal and vertical fills must keep the same text baseline and must never tint the subtitle or crop either row.

10. The palette chart tests the production thumbnail extractor on eight hues and three surfaces. Neutral and transparent images must use the theme. Each pair of left/right samples must retain its hue and readable title, subtitle and progress line on light and dark backgrounds. All samples should appear at once without clipping. The chart is a color test, not the Telegram mini-player header.

11. The offline music test generates a private 440 Hz PCM tone without playing through the device speaker. It checks which Audio Unit the production code selects and applies the same parameter to an offline AVAudioEngine. Positive zero crossings should indicate about 330, 440 and 660 Hz at 0.75, 1 and 1.5 times speed. Telegram's graph, route changes and voice playback still need a device check.

12. The two profile samples use the pinned ProfileModel and the production tint policy. The first leaves the lower page light, the second keeps a blue background under the card and the tabs. The two states should change in place without moving text, card edges, avatar or tabs. Labels must stay readable. The host checks a pinned chat tab, a media tab, an uncolored profile and a very light profile in code. The samples demonstrate the color model, not the signed-in profile layout or its scrolling transitions.

13. A local WKWebView renders an in-memory Russian newspaper fixture. It has no network resources and includes a restrictive content security policy. With the filter off the amber ad and the white story are both visible. Once the production list is compiled, reloading must remove only the ad and the paragraph beneath it must move up with the story card. Turning the switch off should restore both. Neither the separate profile sample nor this test is a logged-in Telegram session.
