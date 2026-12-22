# Foil Dictation 0.1.0 (47) · External TestFlight candidate

Prepared December 22, 2026. Apple package validation passed. Upload, processing,
Beta App Review and invitations are separate steps. This is a distribution
change from [internal build 46](testflight-46.md). App and keyboard source are unchanged.

## Beta app description

Dictate on your iPhone using the local Whisper model on your Mac. Choose Foil
Keyboard in a text field, tap the mic to speak and tap again to insert your
words. Pair once with a QR code. Your Mac transcribes over encrypted Wi-Fi.

For local dictation, use iOS 17 or later and Foil 1.17.0 or later on macOS 14
or later. Keep Foil open on your Mac and both devices on the same private
Wi-Fi network. Some apps and secure fields restrict custom keyboards.

## What to test

1. Start a local model in Foil on your Mac. Open iPhone Dictation, choose Pair
   iPhone and scan the code in Foil on your phone. Approve matching numbers.
2. Enable one-tap dictation, microphone access, Foil Keyboard and Allow Full
   Access. Try the practice field, then a blank note. Hold the globe to select
   Foil. Tap the mic, wait for Listening, say a sentence with a pause, then
   tap again. Check that the text appears once in the same field.
3. Try Discard, switch apps and try another dictation. Let us know if pairing,
   recording or insertion fails. Include the app name, iOS version and steps
   in TestFlight feedback. Leave out private text, audio, QR codes and keys.

## Beta App Review notes

No sign-in, subscription or API key is required for the Mac route. Use a Mac
on the same Wi-Fi network with peer traffic allowed. Install Foil 1.17.0 from
https://github.com/usefoil/foil/releases/tag/v1.17.0 and start a local Whisper
model in Transcription. Allow time for the first model download.

In iPhone Dictation on the Mac select Pair iPhone. In Foil on iPhone choose
Scan QR code. Grant Camera and Local Network access. Allow the connection on
the Mac after comparing both codes. Choose Enable one-tap dictation and grant
microphone access when prompted. In iOS Settings for Foil, open Keyboards and
enable Foil Keyboard and Allow Full Access. Return to Foil, tap Try dictation
here and select Foil Keyboard with the globe.

Tap the visible keyboard mic, allow microphone access if asked, wait for
Listening, speak and tap again. The text should appear once. A bundled
WKWebView recorder uses getUserMedia after a user tap. Full Access enables
communication and networking. One-tap consent shares the pairing through the
device-only Keychain. A finished clip goes to the paired Mac for local
transcription. Typed keys and surrounding text are excluded. Discard cancels
the clip. Manual is the default, with optional pause detection and a 60-second
direct recording limit. If the Mac is unavailable, there is no automatic
cloud fallback. Groq is a separate option requiring the user's own key.

For the alternate mode, tap Use app and manually switch to Foil within 20
seconds. When Mic ready appears, return to the field and tap the keyboard mic
to start and finish a clip. Background audio keeps the microphone active for
up to five minutes with the iOS mic indicator. Idle audio is discarded. An
unfinished clip is discarded at 90 seconds or session end. Turn off mic in
Foil ends the session early. The Release keyboard never launches another app.
With Full Access off or without a Mac, test ordinary typing and the globe.

## Operator checklist

- [x] Xcode export for App Store Connect with internal-only testing disabled.
  [Package checks](ios-testflight-upload-runbook.md) verified app and keyboard
  signatures, versions, entitlements, icons, privacy resources, recorder,
  fallback and absence of the development launch link. The external settings
  check rejected the internal-only export of 46.
- [x] 117 Release simulator tests, 21 recorder tests and 20 offline harness
  tests passed. Apple validation returned no errors. IPA SHA-256
  `0c7d0e25f9482877267d0b4da224a39fd63b06ef5b2feecc116bd0156d2e4a26`.
- [ ] Check the Mac download in the review notes after public release. Do not
  submit those notes while the link is unavailable. Verify the
  [privacy policy](https://github.com/usefoil/foil-ios/blob/main/FoiliOS/FoilIOSApp/PrivacyPolicy.txt)
  and [pairing guide](https://github.com/usefoil/foil/blob/main/docs/iphone-wifi-dictation.md).
- [ ] Enter a monitored feedback email and reviewer contact (first name, last
  name, phone and email) privately in App Store Connect. Add the description
  and review notes above. Confirm the no-sign-in setting.
- [ ] Confirm upload and internal distribution scope first. One internal group
  has automatic access to all builds. Verify the checksum, upload the validated
  IPA, check processing and external eligibility, and obtain the owner’s
  export compliance answer for 47 if required.
- [ ] Install the processed build on a test iPhone. Verify pairing, persistence,
  direct and session recording, cancellation and revocation with the signed
  Mac release. Device evidence from 46 covers that build only.
- [ ] Create a private external group, add 47 and What to Test, and submit
  for Beta App Review with automatic notification off. Keep invitations
  separate until approved. Watch for reviewer questions about keyboard mic
  access and background audio. Keep a public join link disabled.
