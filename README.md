# P1 Desk

An independent macOS development preview for Hollyland MELO P1. Not affiliated with or endorsed by Hollyland.

## Status

- A previous 0.3.0 build launched on an Intel iMac and detected the connected MELO P1 over USB. This curated source archive has been checked statically and has not been rebuilt on a Mac.
- Mixer, effects, headphones and cue controls edit local presets, not the physical mixer.
- Studio mode includes host-side input measurement and an explicit WAV recording option. End-to-end recording has not been verified for this release candidate.
- This is not a replacement for HollyAudio. It does not send USB control or firmware commands.

## Build

Requires macOS 13 or later and Apple's command line developer tools. Build for the Mac you are using:

```sh
./build-macos.sh
open "build/P1 Desk.app"
```

Plug in MELO P1 using a USB data cable. To use Studio audio tools, select the desired input in macOS Sound settings and grant microphone access when prompted. Audio is not routed back to the speakers by the app. WAV is saved only when you select a destination.

## Next milestone

Verify reconnect after unplugging/replugging without restarting the app, and verify local recording end to end. Device control is a separate future milestone.

Please omit serial numbers, private recordings and personal information from bug reports.

## License

[MIT](LICENSE).
