# Foil Studio for iPad · 0.2.0 (54)

The scope is the app, its keyboard layout, and simulator UX verification. Build 53 and the live TestFlight group are unchanged. [Screen review and test evidence](receipts.md)

## 1 · Adaptive History

Done when an iPad can rotate and resize without the portrait compatibility frame, losing the selected item, or showing a transcript outside the current search.

- [x] Use all four iPad orientations and retain portrait-only iPhone metadata.
- [x] Keep native History and Settings tabs on iPad. Put search inside History and keep the three iPhone tabs.
- [x] Use a list and reader from 900 pt. Use one column below 900 pt and at accessibility text sizes. Collapse the connection card below 580 pt at standard text sizes.
- [x] Keep one copy of the Mac status, the original pairing actions, row copy in a single column and the transcript sheet for review.
- [x] Test matching and empty results, dismissal, selection, deletion, cancellation and rotation after scrolling.

## 2 · Setup and keyboard

Done when Settings and setup use readable columns, Mac instructions match real controls, and key hit tests pass across host sizes and both appearances.

- [x] Center Settings and pairing. Use iPad iconography, labels, local name and storage copy. Retain the Mac control names and existing route IDs.
- [x] Limit the balanced shortcuts to a 420 pt group, keep the thumb mic at its selected edge, and center the key rows at up to 900 pt.
- [x] Retain mic diameter, key actions and phone sizing. Exercise light and dark appearances with a hosted keyboard controller.

## 3 · Verification

Done when the simulator checks have observable results and a signed build contains the intended extension and orientation metadata.

- [x] Exercise iPad portrait, both landscape directions, floating windows, large text and an external paste destination.
- [x] Exercise iPhone History, Search, Settings, manual pairing and preference persistence.
- [x] Verify the signed Release app and extension locally. Keep upload and distribution separate.

## Hardware follow-up

- [ ] With a physical iPad, verify scanner framing, pairing, keyboard activation in another app, hardware keyboard switching, secure fields and a single authorized dictation with exactly one insertion. No audio or live credentials are needed for the simulator pass.
