Citadel is vendored from [senatov/Citadel at 7b7ead8](https://github.com/senatov/Citadel/tree/7b7ead8938c34e4bd0a95bc665dbfce969a7ebb3), based on [orlandos-nl/Citadel 0.12.1](https://github.com/orlandos-nl/Citadel/tree/ae8562f895de06ccb86fdb1cbb65fd99c8976e12).

The local package includes the library targets and the upstream MIT license. MiMiNavigator also carries two SFTP v3 patches that encode RENAME according to the negotiated protocol and close directory handles after READDIR. Preserve both patches when updating the vendored sources.

Builds require a Swift 6.4 or newer toolchain. Citadel uses Swift 5 language mode.

MiMiNavigator retains its SwiftPM mirror of SwiftNIO SSH at the patched 0.3.7 tag. That tag includes the code in Wellz26's 0.4.0 and adds the ECDSA signature bounds fix.
