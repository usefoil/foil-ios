# Foil Dictation 0.1.0 (48) · Ten-minute dictation

[Join the public beta](https://testflight.apple.com/join/uraQHmqj) · [Set up your Mac](https://foil.neonwatty.com/docs/iphone/)

Apple approved 0.1.0 (48) for external testing on December 25, 2026. App Store Connect confirmed the signed upload and import as valid, external eligibility, and membership in the public Foil iPhone Beta group alongside build 47. The invitation opened without signing in and offered View in TestFlight. Build 48 expires March 25, 2027.

## Beta app description

Dictate on your iPhone using the local Whisper model on your Mac. Pair once with a QR code. Choose Foil Keyboard in a text field, tap the mic to speak and tap again to insert your words. Your Mac transcribes over encrypted Wi-Fi.

Use iOS 17 or later and Foil for Mac 1.17.1 or later on macOS 14 or later for long recordings. Keep Foil open on your Mac and both devices on the same private Wi-Fi network. Some apps and secure fields restrict custom keyboards.

## What to test

Update Foil on your Mac to 1.17.1 or later before trying longer dictations. Earlier Mac versions reject long recordings.

Both recording modes now support up to ten minutes. In Manual mode, pause as often as you like. Tap again to finish early or let the last 30 seconds count down. At ten minutes, Foil automatically sends the recording for transcription.

Try a long dictation in a blank note. Check that the text appears once. If you use the optional app session, start within five minutes. You can finish after that window closes. Try Discard on a separate recording and confirm nothing appears.

Send feedback through TestFlight with the app name, iOS version and steps. Leave out private text, audio, QR codes and keys.

## Beta App Review notes

No sign-in, subscription or API key is required for the Mac route. Install Foil 1.17.1 or later from https://github.com/usefoil/foil/releases/tag/v1.17.1 on a Mac on the same private Wi-Fi network with peer traffic allowed. Start a local Whisper model in Transcription. Allow time for the first model download.

In iPhone Dictation on the Mac, select Pair iPhone. In Foil on iPhone, choose Scan QR code. Grant Camera and Local Network access. Compare the codes and approve the connection on the Mac. Enable one-tap dictation and grant microphone access when prompted. In iOS Settings for Foil, open Keyboards and enable Foil Keyboard and Allow Full Access. Return to Foil, tap Try dictation here and select Foil Keyboard with the globe.

Tap the visible keyboard mic, allow microphone access if asked, wait for Listening, speak and tap again. The text should appear once. A bundled WKWebView recorder uses getUserMedia after a user tap. Full Access enables communication and networking. One-tap consent shares the pairing through the device-only Keychain. A finished clip goes to the paired Mac for local transcription. Typed keys and surrounding text are excluded. If the Mac is unavailable, there is no automatic cloud fallback. Groq is a separate option requiring the user's own key.

For the alternate mode, tap Use app and manually switch to Foil within 20 seconds. When Mic ready appears, return to the field and tap the keyboard mic. Background audio keeps the microphone active with the iOS mic indicator. Idle audio is discarded. Start a clip within five minutes. An active recording can continue after the start window ends. Turn off mic in Foil ends the session early.

Both modes default to Manual with optional pause detection. Tap again to finish or tap Discard to cancel. At ten minutes, recording ends and the clip goes for transcription automatically after a 30-second countdown. The Release keyboard never launches another app. With Full Access off or without a Mac, test ordinary typing and the globe.

## Evidence

See the [two-mode physical checks](evidence/keyboard-mic/ten-minute-dictation.md) for the accelerated microphone checks and separate ten-minute file tests. Continuous ten-minute live capture and installation of the Apple-delivered build remain unverified.

The Release simulator suite passed 121 tests, plus 22 recorder tests and 20 offline harness checks. The external export passed Apple validation and local checks for both signed targets, the App Group, the bundled recorder, the session fallback, icon and privacy resources, and absence of the development launch link.

IPA SHA-256 `8120bea66d4a11acb17405fdaf8b70f1a9ede8883d7e4bd9608f54b63279d6ac`.
