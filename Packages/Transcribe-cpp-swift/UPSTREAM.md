# Upstream provenance

This package vendors the official Swift bindings from
[`handy-computer/transcribe.cpp`](https://github.com/handy-computer/transcribe.cpp).

- Release: `v0.6.0`
- Source commit: `fcdf11ce393741db1bf7a84c9d3b6d74c6684866`
- Swift sources: `bindings/swift/Sources/TranscribeCpp`, copied unchanged
- License files: `bindings/swift/LICENSE`, `bindings/swift/THIRD-PARTY-LICENSES.md`
- Binary: the release asset `TranscribeCpp.xcframework.zip`, pinned by checksum in `Package.swift`

To upgrade, copy the same files from the new tag, then update the asset URL and
`swift package compute-checksum` result in `Package.swift`.
