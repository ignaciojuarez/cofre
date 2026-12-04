# CofreUI

CofreUI is the SwiftUI launcher package. Llave also uses its tokens and
components on macOS. `Package.swift` defines the platform and target boundaries.

## Build, test and preview

From `app/UI`:

```sh
swift test
xcodebuild -scheme CofreUI -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

Set `COFRE_SIM_UDID` to an existing shared simulator and run `scripts/test.sh`
from the repo root to also run the UI tests. Set
`TEST_RUNNER_COFRE_SNAPSHOT_DIR` to retain the Join sheet render-test images.

For an interactive preview, regenerate `PreviewHost/CofrePreviewHost.xcodeproj`
with `xcodegen` in `PreviewHost` after changing its project spec. Build and
install the preview host on an existing simulator. Its launch options are in
[`PreviewHost.swift`](PreviewHost/Sources/PreviewHost.swift).

For the Air integration, see
[`CofreRootViewController`](../Shell/CofreRootViewController.swift) and the
[runner guide](../../scripts/RUNNERS.md).
