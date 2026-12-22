# Builds both apps and runs the Mac app's tests. Werkstatt runs this before it opens a pull request.
verify:
    xcodebuild test -project RealExporter.xcodeproj -scheme RealExporter \
        -destination 'platform=macOS' -derivedDataPath DerivedData \
        -onlyUsePackageVersionsFromResolvedFile \
        CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO
    xcodebuild build -project RealExporter.xcodeproj -scheme 'RealExporter iOS' \
        -destination 'generic/platform=iOS Simulator' -derivedDataPath DerivedData \
        -onlyUsePackageVersionsFromResolvedFile CODE_SIGNING_ALLOWED=NO
