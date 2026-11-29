#!/usr/bin/env python3
"""Host regression tests of the actual OrbisWeb extension package reader."""
import os
import pathlib
import struct
import subprocess
import tempfile
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "app/src/ui/ext"
HARNESS = r'''
#include "package.h"
#include <iostream>
int main(int argc, char** argv) {
    if (argc != 3) return 2;
    auto result = wisp::ext::unpack_package(argv[1], argv[2]);
    if (!result.ok) std::cerr << result.error << "\n";
    return result.ok ? 0 : 1;
}
'''
def main():
    with tempfile.TemporaryDirectory() as directory:
        tmp = pathlib.Path(directory)
        harness = tmp / "main.cpp"
        harness.write_text(HARNESS)
        binary = tmp / "unpack"
        subprocess.run([os.environ.get("CXX", "c++"), "-std=c++20", "-Wall", "-Wextra",
                        "-I", str(SRC), str(harness), str(SRC / "package.cpp"),
                        "-lz", "-lcrypto", "-o", str(binary)], check=True)
        def run(label, payload, expected, check_empty=False):
            package = tmp / label
            package.write_bytes(payload)
            out = tmp / (label + "-out")
            result = subprocess.run([str(binary), str(package), str(out)], capture_output=True)
            assert result.returncode == expected, (label, result.stderr)
            if check_empty:
                assert (out / "noopcss.css").read_bytes() == b""
                assert (out / "nooptext.js").read_bytes() == b""
                assert (out / "manifest.json").read_bytes() == b'{"manifest_version":2}'
            print("PASS", label)
        for compression in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
            original = tmp / "fixture.zip"
            with zipfile.ZipFile(original, "w", compression=compression) as z:
                z.writestr("noopcss.css", b"")
                z.writestr("nooptext.js", b"")
                z.writestr("manifest.json", b'{"manifest_version":2}')
            payload = original.read_bytes()
            run(f"empty-{compression}.xpi", payload, 0, True)
            # Synthetic CRX3 framing, not a signed store package.
            run(f"empty-{compression}.crx", b"Cr24" + struct.pack("<II", 3, 0) + payload, 0, True)
            bad_crc = bytearray(payload)
            central = bad_crc.index(b"PK\x01\x02")
            bad_crc[central + 16] ^= 1
            run(f"bad-crc-{compression}.zip", bad_crc, 1)
            bad_length = bytearray(payload)
            struct.pack_into("<I", bad_length, central + 24, 0xffffffff)
            run(f"oversize-{compression}.zip", bad_length, 1)
            bad_name_length = bytearray(payload)
            struct.pack_into("<H", bad_name_length, central + 28, 0xffff)
            run(f"bad-name-length-{compression}.zip", bad_name_length, 1)
            encrypted = bytearray(payload)
            flags = struct.unpack_from("<H", encrypted, central + 8)[0]
            struct.pack_into("<H", encrypted, central + 8, flags | 1)
            run(f"encrypted-{compression}.zip", encrypted, 1)
            bad_dir = bytearray(payload)
            eocd = bad_dir.rindex(b"PK\x05\x06")
            struct.pack_into("<I", bad_dir, eocd + 12, 0xffffffff)
            run(f"bad-directory-{compression}.zip", bad_dir, 1)

        with zipfile.ZipFile(original, "w") as z:
            z.writestr("../escape.txt", "not safe")
        run("traversal.zip", original.read_bytes(), 1)
        assert not (tmp / "escape.txt").exists()
if __name__ == "__main__":
    main()
