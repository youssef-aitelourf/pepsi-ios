"""Generate AltStore/SideStore source.json pointing to the rolling latest GitHub Release."""
import json
import os
import sys
from datetime import datetime, timezone


def main() -> int:
    if len(sys.argv) < 5:
        print("Usage: generate-source.py <repo> <version> <build_number> <ipa_path> [out_path]")
        return 1
    repo, version, build_num, ipa_path = sys.argv[1:5]
    out_path = sys.argv[5] if len(sys.argv) > 5 else "build/source.json"
    base = f"https://github.com/{repo}/releases/download/latest"
    size = os.path.getsize(ipa_path)
    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    source = {
        "name": "Pepsi iOS",
        "identifier": "com.youssef.pepsi.source",
        "subtitle": "Pepsi voice assistant for iOS (SideStore)",
        "sourceURL": f"{base}/source.json",
        "apps": [
            {
                "name": "Pepsi",
                "bundleIdentifier": "com.youssef.pepsi",
                "developerName": "Youssef",
                "subtitle": "Assistant vocal synchronisé avec ton serveur Pepsi",
                "localizedDescription": (
                    "Client iOS léger pour ton serveur Pepsi personnel : micro TalkFlow, "
                    "voix iOS FR/EN, contrôle maison (eWeLink + TV/PlayStation), listes, rappels et Bouton Action."
                ),
                "iconURL": f"{base}/AppIcon.png",
                "tintColor": "#4A90E2",
                "category": "utilities",
                "version": version,
                "versionDate": now_iso,
                "versionDescription": f"Build {build_num}",
                "downloadURL": f"{base}/Pepsi.ipa",
                "size": size,
                "versions": [
                    {
                        "version": version,
                        "buildVersion": str(build_num),
                        "date": now_iso,
                        "localizedDescription": f"Build {build_num}",
                        "downloadURL": f"{base}/Pepsi.ipa",
                        "size": size,
                        "minOSVersion": "17.0",
                    }
                ],
                "appPermissions": {
                    "entitlements": [],
                    "privacy": {
                        "NSMicrophoneUsageDescription": "Pepsi écoute ta voix lorsque tu lances une commande vocale."
                    },
                },
            }
        ],
        "news": [],
    }
    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    with open(out_path, "w") as f:
        json.dump(source, f, indent=2, ensure_ascii=False)
    print(f"Wrote {out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
