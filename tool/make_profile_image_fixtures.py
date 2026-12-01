#!/usr/bin/env python3
"""Writes integration_test/profile_image_fixtures.dart (F24b, 0015).

Two small pictures with four coloured quarters, so that a test can see
which way the picture is turned:

- a JPEG with Exif (orientation 6, a description, GPS), an XMP block and an
  IPTC block (APP13);
- a PNG with a text chunk.

Each block holds the text HEMLIG-PLATS, which must not be found in what the
app makes of them. Needs Pillow. Run from the repository root:

    python3 -I tool/make_profile_image_fixtures.py
"""
import base64
import io
import struct

from PIL import Image, PngImagePlugin

SECRET = b"HEMLIG-PLATS"
W, H = 96, 64
RED, GREEN, BLUE, YELLOW = (220, 30, 30), (30, 180, 30), (30, 30, 220), (230, 220, 40)


def quarters():
    img = Image.new("RGB", (W, H))
    for y in range(H):
        for x in range(W):
            top, left = y < H // 2, x < W // 2
            img.putpixel(
                (x, y),
                RED if top and left else GREEN if top else BLUE if left else YELLOW,
            )
    return img


def segment(marker, payload):
    return b"\xff" + bytes([marker]) + struct.pack(">H", len(payload) + 2) + payload


def jpeg():
    img = quarters()
    exif = Image.Exif()
    exif[0x0112] = 6  # Orientation: turn 90 degrees clockwise to show
    exif[0x010E] = SECRET.decode()  # ImageDescription
    gps = exif.get_ifd(0x8825)
    gps[1] = "N"
    gps[2] = (57.0, 42.0, 30.0)
    gps[3] = "E"
    gps[4] = (11.0, 58.0, 12.0)
    out = io.BytesIO()
    img.save(out, "JPEG", quality=90, exif=exif.tobytes())
    data = out.getvalue()
    assert data[:2] == b"\xff\xd8"
    xmp = (
        b"http://ns.adobe.com/xap/1.0/\x00"
        b'<x:xmpmeta xmlns:x="adobe:ns:meta/"><plats>' + SECRET + b"</plats></x:xmpmeta>"
    )
    iptc = b"Photoshop 3.0\x008BIM\x04\x04\x00\x00\x00\x00\x00\x11\x1c\x02\x5a\x00\x0c" + SECRET
    # After JFIF and Exif, where cameras put them.
    i = 2
    while data[i + 1] in (0xE0, 0xE1):
        i += 2 + struct.unpack(">H", data[i + 2 : i + 4])[0]
    return data[:i] + segment(0xE1, xmp) + segment(0xED, iptc) + data[i:]


def png():
    info = PngImagePlugin.PngInfo()
    info.add_text("Comment", SECRET.decode())
    out = io.BytesIO()
    quarters().save(out, "PNG", pnginfo=info)
    return out.getvalue()


def dart(name, data):
    text = base64.b64encode(data).decode()
    lines = [text[i : i + 72] for i in range(0, len(text), 72)]
    body = "\n".join(f"  '{line}'" for line in lines)
    return f"final Uint8List {name} = base64.decode(\n{body},\n);\n"


def main():
    j, p = jpeg(), png()
    for data in (j, p):
        assert SECRET in data
    assert b"Exif" in j and b"ns.adobe.com/xap" in j and b"\xff\xed" in j
    with open("integration_test/profile_image_fixtures.dart", "w") as f:
        f.write(
            "// Made by tool/make_profile_image_fixtures.py. Do not edit by hand.\n"
            "import 'dart:convert';\n"
            "import 'dart:typed_data';\n\n"
            "/// 96 x 64 as stored: red and green on top, blue and yellow below.\n"
            "/// Exif says orientation 6, so it is shown as 64 x 96 with blue\n"
            "/// and red on top. Holds Exif with GPS, XMP and IPTC.\n"
            + dart("jpegWithMetadata", j)
            + "\n/// The same quarters as a PNG with a text chunk, not turned.\n"
            + dart("pngWithText", p)
        )


if __name__ == "__main__":
    main()
