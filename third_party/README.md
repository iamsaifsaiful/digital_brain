# Vendored packages

`tflite_flutter/` — TensorFlow Lite for Flutter (Apache 2.0, LICENSE inside), copied from
https://github.com/tensorflow/flutter-tflite (0.12.1) because pub.dev cannot be reached from the
build environment. Desktop platforms, examples and dev dependencies were removed; the GPU delegate
Android library was dropped (the on-phone NLU model runs on the CPU), which keeps the APK smaller.

`speech_to_text/` — speech_to_text 7.5.0 (BSD 3-Clause, LICENSE inside), copied from pub.dev
with its example, tests and dev dependencies removed, and two Android changes (owner's problem log,
29 Nov), both marked "My Assistant" in `SpeechToTextPlugin.kt`:
- after `error_client`, `error_busy` or `error_server_disconnected` the recogniser is let go, so the
  next try gets a fresh one (the same broken one used to fail all 3 tries: "error_client (after 3 tries)");
- initialize with no context answered twice ("Reply already submitted"); it answers once now.
