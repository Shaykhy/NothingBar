# Security

## Reporting a vulnerability

Please report security issues privately through GitHub's
[private vulnerability reporting](../../security/advisories/new) rather than a public issue.
You should get a response within a week.

## Security model

NothingBar's only input from outside your Mac is the Bluetooth control channel of a paired
Nothing ear (1). It treats everything received there as untrusted:

- **Paired devices only.** It talks only to devices you have paired that report the name "Nothing ear (1)",
  and only over the Nothing control service found via SDP. It never guesses a channel.
- **Bounded, validated parsing.** Frames are capped at 255 bytes of payload and the receive buffer at 265 bytes.
  Unknown commands and out-of-range values are dropped; battery levels are clamped to 0–100 and text from the
  device is stripped of control characters and length-limited before it reaches the UI or the log.
  The parser is fuzzed in CI (`scripts/test.sh`).
- **App Sandbox.** The app runs sandboxed with a single entitlement, Bluetooth. It has no access to your files,
  the network, the camera or the microphone.
- **Hardened Runtime** is enabled.
- **Private logs.** The log file is created with `0600` permissions inside the app's sandbox container,
  is capped at 1 MB, and only records raw packets if you turn on verbose logging.

## Verifying a download

Each release includes `SHA256SUMS.txt` and a signed [build provenance attestation](https://docs.github.com/actions/security-for-github-actions/using-artifact-attestations)
proving the zip was built by this repository's GitHub Actions workflow from the tagged commit:

```bash
shasum -a 256 -c SHA256SUMS.txt
gh attestation verify NothingBar-<version>.zip --repo Shaykhy/NothingBar
```

Release builds are ad-hoc signed and not notarized by Apple, so macOS asks you to approve the app on
first launch. Verify the download as above before doing that.
