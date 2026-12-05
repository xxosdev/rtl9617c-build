# Source patches

`patches/common/*.patch` are applied to the source tree for every device.
Device patches go to `boards/<device>/patches/`.

Patches are applied with `git apply -p1`; a patch that does not apply cleanly
fails the build immediately instead of being skipped.
