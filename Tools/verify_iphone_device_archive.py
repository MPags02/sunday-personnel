"""Verify the project settings and resources carried into the unsigned iPhone archive."""
import argparse
import json
from pathlib import Path
import plistlib


def read_plist(path):
    with path.open("rb") as stream:
        return plistlib.load(stream)


def check(condition, message):
    if not condition:
        raise ValueError(message)


def inspect(archive, source, revision, build_number, architectures):
    application = archive / "Products/Applications/SundayPersonnel.app"
    app = read_plist(application / "Info.plist")
    archive_metadata = read_plist(archive / "Info.plist")
    expected_document_settings = read_plist(source / "Configuration/CareerFiles.plist")
    project_privacy = read_plist(source / "App/PrivacyInfo.xcprivacy")
    shipped_privacy = read_plist(application / "PrivacyInfo.xcprivacy")

    check(app["CFBundleIdentifier"] == "com.mpags02.SundayPersonnel", "Wrong bundle identifier")
    check(app["CFBundlePackageType"] == "APPL", "The archive is missing an app bundle")
    check(app["CFBundleVersion"] == build_number, "The planned build number was not applied")
    check(app["CFBundleSupportedPlatforms"] == ["iPhoneOS"] and app["DTPlatformName"] == "iphoneos",
          "The release archive must be built for devices")
    check("arm64" in architectures and all(arch.startswith("arm64") for arch in architectures),
          "The device executable has unexpected architectures")
    check(int(app["DTPlatformVersion"].split(".")[0]) >= 26, "The build did not use the project's expected iOS SDK")
    check(app["MinimumOSVersion"] == "17.0" and app["UIDeviceFamily"] == [1],
          "The archived deployment target or device family differs from the project")
    encryption = app.get("ITSAppUsesNonExemptEncryption")
    check(encryption is False, "The archive did not retain the release encryption setting")
    for key, value in expected_document_settings.items():
        check(app.get(key) == value, f"The career document setting {key} changed in the archive")
    definition = next((entry for entry in app["UTExportedTypeDeclarations"]
                       if entry.get("UTTypeIdentifier") == "com.mpags02.sundaypersonnel.career"), {})
    extensions = definition.get("UTTypeTagSpecification", {}).get("public.filename-extension")
    check(extensions == ["career"], "The archive lost the career file extension")

    check(shipped_privacy == project_privacy, "The privacy manifest differs from the tracked file")
    icons = app.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {})
    check(icons.get("CFBundleIconName") == "AppIcon", "The archive lost the selected AppIcon")
    binary = application / app["CFBundleExecutable"]
    assets = application / "Assets.car"
    check(binary.stat().st_size > 0 and assets.stat().st_size > 0, "The app executable or compiled assets are empty")
    stray = [str(path.relative_to(application)) for path in application.rglob("*")
             if path.name.endswith((".career", ".career.lzma", ".xctest"))]
    check(not stray, f"Test files were embedded in the device archive: {stray}")
    application_properties = archive_metadata.get("ApplicationProperties", {})
    check(application_properties.get("CFBundleIdentifier") == app["CFBundleIdentifier"],
          "The archive metadata does not describe the built app")

    return {
        "revision": revision,
        "bundleIdentifier": app["CFBundleIdentifier"],
        "marketingVersion": app["CFBundleShortVersionString"],
        "buildNumber": app["CFBundleVersion"],
        "platform": app["DTPlatformName"],
        "sdk": app["DTPlatformVersion"],
        "minimumOS": app["MinimumOSVersion"],
        "architectures": architectures,
        "primaryIcon": icons["CFBundleIconName"],
        "careerExtensions": extensions,
        "privacyAPIs": shipped_privacy["NSPrivacyAccessedAPITypes"],
        "hasTestFixtures": bool(stray),
        "assetBytes": assets.stat().st_size,
        "executableBytes": binary.stat().st_size,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("source", type=Path)
    parser.add_argument("revision")
    parser.add_argument("build_number")
    parser.add_argument("architectures", nargs="+")
    args = parser.parse_args()
    print(json.dumps(inspect(args.archive, args.source, args.revision, args.build_number, args.architectures),
                     indent=2, sort_keys=True))
