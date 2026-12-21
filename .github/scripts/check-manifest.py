#!/usr/bin/env python3
"""Checks the merged release manifest (ci.yml, job "app-android").

Decisions 0012 (C1), 0011 (B), 0018, 0026 and 0024, and README: the app asks
only for CAMERA, INTERNET, USE_BIOMETRIC (the app lock), RECORD_AUDIO (voice
messages, the owner's decision 6 in 0018), NFC (the meeting, 0026) and
POST_NOTIFICATIONS (notifications when the app is closed, 0024), and
no hardware feature is
required, so a phone without a camera or a microphone can still install the
app and show its QR code. Libraries may add permissions and
features of their own (the camera plugin adds
WRITE_EXTERNAL_STORAGE, the merger READ_EXTERNAL_STORAGE with it, and
media3 through CameraX's video use case ACCESS_NETWORK_STATE); the app's
manifest removes them, and this check fails if one gets through.

androidx.core adds the app's own DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION,
which no other app can hold; it is allowed.

The application element must keep allowBackup="false" and
usesCleartextTraffic="false" (README, 0002), and the only component other
apps may start is the launcher activity: every activity, activity-alias,
service, receiver and provider says exported explicitly, and only a
component with the MAIN/LAUNCHER intent filter may say "true"
(helhetsgranskningen 2026-11, f-small). The one exception is the NFC card
service of 0026, and only disabled, guarded by BIND_NFC_SERVICE and with
the HCE action alone, and the receiver and service of UnifiedPush (F35,
0024), only disabled and with exactly their standard actions.

Usage: check-manifest.py MANIFEST.xml [APPLICATION_ID]
The merged release manifest from Gradle. APPLICATION_ID defaults to the
manifest's package attribute.

No component or other element in the application may have a name from
Google Play services (com.google.android.gms.*): 0015, "Manifestet".
"""
import sys
import xml.etree.ElementTree as ET

ANDROID = "{http://schemas.android.com/apk/res/android}"
REQUIRED = {
    "android.permission.CAMERA",
    "android.permission.INTERNET",
    # The app lock (F4, 0011 (B)): the phone's own fingerprint, face or PIN.
    "android.permission.USE_BIOMETRIC",
    # Voice messages (F27, 0018): asked for at the first recording.
    "android.permission.RECORD_AUDIO",
    # NFC at the meeting (F31, 0026): a normal permission, no prompt.
    "android.permission.NFC",
    # Notifications when the app is closed (F35, 0024, the owner's answer 8):
    # asked for when the user turns them on.
    "android.permission.POST_NOTIFICATIONS",
}

# The one service other apps' code may reach (0026, decision 5): the NFC
# card at the meeting. Only the phone's NFC service can bind to it
# (BIND_NFC_SERVICE), and it is disabled until the meeting page turns NFC on.
NFC_SERVICE = "se.sha.sha.nfc.NfcCardService"
NFC_ACTION = "android.nfc.cardemulation.action.HOST_APDU_SERVICE"

# The two components the ntfy app reaches for notifications when SHA is
# closed (F35, 0024, UnifiedPush AND_3): disabled in the manifest (on only
# while notifications are), and each with exactly its standard actions.
PUSH_COMPONENTS = {
    ("receiver", "se.sha.sha.push.PushReceiver"): {
        "org.unifiedpush.android.connector.NEW_ENDPOINT",
        "org.unifiedpush.android.connector.MESSAGE",
        "org.unifiedpush.android.connector.UNREGISTERED",
        "org.unifiedpush.android.connector.REGISTRATION_FAILED",
    },
    ("service", "se.sha.sha.push.PushRaiseService"): {
        "org.unifiedpush.android.connector.RAISE_TO_FOREGROUND",
    },
}


def problems(manifest, application_id=None):
    root = ET.fromstring(manifest)
    package = application_id or root.get("package", "")
    allowed = REQUIRED | {f"{package}.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"}
    found = set()
    for tag in ("uses-permission", "uses-permission-sdk-23"):
        for element in root.iter(tag):
            found.add(element.get(ANDROID + "name", ""))
    out = []
    for name in sorted(found - allowed):
        out.append(f"permission not allowed: {name}")
    for name in sorted(REQUIRED - found):
        out.append(f"permission missing: {name}")
    for element in root.iter("uses-feature"):
        if element.get(ANDROID + "required", "true") != "false":
            name = element.get(ANDROID + "name", "?")
            out.append(f"feature required: {name}")
    out.extend(application_problems(root))
    return out


def is_launcher(component):
    """Whether the component has the MAIN/LAUNCHER intent filter."""
    for f in component.iter("intent-filter"):
        actions = {a.get(ANDROID + "name") for a in f.iter("action")}
        categories = {c.get(ANDROID + "name") for c in f.iter("category")}
        if ("android.intent.action.MAIN" in actions
                and "android.intent.category.LAUNCHER" in categories):
            return True
    return False


def is_nfc_card(component):
    """Whether the component is the NFC card service, guarded as 0026 says."""
    if component.tag != "service":
        return False
    if component.get(ANDROID + "name") != NFC_SERVICE:
        return False
    if component.get(ANDROID + "permission") != "android.permission.BIND_NFC_SERVICE":
        return False
    if component.get(ANDROID + "enabled") != "false":
        return False
    actions = {a.get(ANDROID + "name") for a in component.iter("action")}
    return actions == {NFC_ACTION}


def is_push(component):
    """Whether the component is one of F35's, disabled and as 0024 says."""
    want = PUSH_COMPONENTS.get((component.tag, component.get(ANDROID + "name")))
    if want is None or component.get(ANDROID + "enabled") != "false":
        return False
    filters = list(component.iter("intent-filter"))
    if len(filters) != 1 or list(filters[0].iter("category")) or list(filters[0].iter("data")):
        return False
    actions = {a.get(ANDROID + "name") for a in filters[0].iter("action")}
    return actions == want


def application_problems(root):
    out = []
    app = root.find("application")
    if app is None:
        return ["application element missing"]
    for attr in ("allowBackup", "usesCleartextTraffic"):
        value = app.get(ANDROID + attr)
        if value != "false":
            out.append(f'application {attr} is {value!r}, not "false"')
    for tag in ("activity", "activity-alias", "service", "receiver", "provider"):
        for component in app.iter(tag):
            name = component.get(ANDROID + "name", "?")
            exported = component.get(ANDROID + "exported")
            if exported is None:
                out.append(f"{tag} {name}: exported not set")
            elif (exported == "true" and not is_launcher(component)
                    and not is_nfc_card(component)
                    and not is_push(component)):
                out.append(f"{tag} {name}: exported, but not the launcher")
    # 0015, "Manifestet": the picture chooser that Google Play services can
    # add to older phones is asked for with a component of this name. The
    # app does not ask for it, whatever a package would add.
    for element in app.iter():
        name = element.get(ANDROID + "name", "")
        if name.startswith("com.google.android.gms."):
            out.append(f"{element.tag} {name}: Google Play services")
    return out


def main(path, application_id=None):
    with open(path, encoding="utf-8") as f:
        found = problems(f.read(), application_id)
    for line in found:
        print(line)
    if not found:
        print(
            "manifest ok: only CAMERA, INTERNET, USE_BIOMETRIC, "
            "RECORD_AUDIO, NFC and POST_NOTIFICATIONS, "
            "no required feature, no backup, no cleartext, "
            "only the launcher, the guarded NFC card and the disabled "
            "UnifiedPush receiver and service exported"
        )
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:3]))
