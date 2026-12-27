#!/usr/bin/env python3
"""Checks the merged release manifest (ci.yml, job "app-android").

Decisions 0012 (C1), 0011 (B), 0018, 0026 and 0030, and README: the app asks
only for CAMERA, INTERNET, USE_BIOMETRIC (the app lock), RECORD_AUDIO (voice
messages, the owner's decision 6 in 0018), NFC (the meeting, 0026) and, for
the check in the background (0030, the owner's answer 6),
POST_NOTIFICATIONS, RECEIVE_BOOT_COMPLETED and ACCESS_NETWORK_STATE, and
no hardware feature is
required, so a phone without a camera or a microphone can still install the
app and show its QR code. Libraries may add permissions and
features of their own (the camera plugin adds
WRITE_EXTERNAL_STORAGE and the merger READ_EXTERNAL_STORAGE with it); the
app's manifest removes them, and this check fails if one gets through.

The check in the background is a job service that only Android's job
scheduler may bind to: not exported, and guarded by BIND_JOB_SERVICE.

androidx.core adds the app's own DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION,
which no other app can hold; it is allowed.

The application element must keep allowBackup="false" and
usesCleartextTraffic="false" (README, 0002), and the only component other
apps may start is the launcher activity: every activity, activity-alias,
service, receiver and provider says exported explicitly, and only a
component with the MAIN/LAUNCHER intent filter may say "true"
(helhetsgranskningen 2026-11, f-small). The one exception is the NFC card
service of 0026, and only disabled, guarded by BIND_NFC_SERVICE and with
the HCE action alone.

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
    # The check in the background (F37, 0030): the notice "Nytt
    # meddelande", the job kept over a restart, and the job's network
    # condition.
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "android.permission.ACCESS_NETWORK_STATE",
}

# The check in the background (0030): only the job scheduler binds to it.
JOB_SERVICE = "se.sha.sha.background.BackgroundJob"

# The one service other apps' code may reach (0026, decision 5): the NFC
# card at the meeting. Only the phone's NFC service can bind to it
# (BIND_NFC_SERVICE), and it is disabled until the meeting page turns NFC on.
NFC_SERVICE = "se.sha.sha.nfc.NfcCardService"
NFC_ACTION = "android.nfc.cardemulation.action.HOST_APDU_SERVICE"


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
                    and not is_nfc_card(component)):
                out.append(f"{tag} {name}: exported, but not the launcher")
    jobs = [s for s in app.iter("service")
            if s.get(ANDROID + "name") == JOB_SERVICE]
    if not jobs:
        out.append(f"service {JOB_SERVICE}: missing")
    for job in jobs:
        if job.get(ANDROID + "permission") != "android.permission.BIND_JOB_SERVICE":
            out.append(f"service {JOB_SERVICE}: not guarded by BIND_JOB_SERVICE")
        if job.find("intent-filter") is not None:
            out.append(f"service {JOB_SERVICE}: has an intent filter")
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
            "RECORD_AUDIO, NFC, POST_NOTIFICATIONS, "
            "RECEIVE_BOOT_COMPLETED and ACCESS_NETWORK_STATE, "
            "no required feature, no backup, no cleartext, "
            "only the launcher and the guarded NFC card exported"
        )
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:3]))
