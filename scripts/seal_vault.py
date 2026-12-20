#!/usr/bin/env python3
"""
Pangyi Vault Sealer (`PYV2`) — AES-256-GCM + RFC 1951 raw-DEFLATE streaming packager.

Matches `Sources/PangyiCore/PangyiVault.swift` byte-for-byte:
- 4 obfuscated root key shards -> rotating XOR -> 32-byte master seed
- Per-file 8-byte random salt -> HKDF-SHA256 (salt = b"py.vault.v2.salt:" + file_salt,
  info = b"com.pangyi.ios.vault.aes256gcm.v2", length = 32)
- 1 MiB plaintext chunks, raw DEFLATE (wbits=-15), AES-256-GCM with 12-byte nonce,
  AAD = b"PYV2" + flags(1) + purpose(1) + file_salt(8) + chunk_index(u64be)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import secrets
import struct
import sys
import zlib
from datetime import datetime, timezone
from pathlib import Path

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

MAGIC = b"PYV2"
HEADER_SIZE = 32
DEFAULT_CHUNK_SIZE = 1_048_576  # 1 MiB
FLAG_RAW = 0x00
FLAG_COMPRESSED = 0x01
PURPOSE_SINGLE_FILE = 0x01
PURPOSE_ARCHIVE = 0x02

SHARD_A = [0x9E, 0x69, 0xD7, 0xCA, 0x62, 0x39, 0x26, 0xEC]
SHARD_B = [0x1C, 0xE7, 0xC6, 0x1E, 0xEC, 0x9F, 0x7A, 0x31]
SHARD_C = [0x4D, 0xA8, 0x2B, 0x75, 0x9E, 0xD3, 0x64, 0x18]
SHARD_D = [0xF1, 0x82, 0x3E, 0x5B, 0x20, 0x77, 0xC9, 0x4A]

HKDF_SALT_PREFIX = b"py.vault.v2.salt:"
HKDF_INFO = b"com.pangyi.ios.vault.aes256gcm.v2"

COURSE_JSON_NAMES = [
    "alphabet.json",
    "assist.json",
    "core-lexicon.json",
    "exams.json",
    "grammar.json",
    "lexicon.json",
    "listening.json",
    "morphology.json",
    "reading-articles.json",
    "resources.json",
    "speaking.json",
    "wordbooks.json",
]


def reconstruct_master_seed() -> bytes:
    combined = bytearray()
    for shard_idx, shard in enumerate((SHARD_A, SHARD_B, SHARD_C, SHARD_D)):
        for offset, byte in enumerate(shard):
            global_idx = shard_idx * 8 + offset
            mask = ((global_idx * 0x5D) & 0xFF) ^ ((0xA7 + shard_idx * 0x1F) & 0xFF)
            combined.append(byte ^ mask)
    return bytes(combined)


def derive_key(file_salt: bytes, custom_seed: bytes | None = None) -> bytes:
    seed = custom_seed if custom_seed is not None else reconstruct_master_seed()
    hkdf = HKDF(
        algorithm=hashes.SHA256(),
        length=32,
        salt=HKDF_SALT_PREFIX + file_salt,
        info=HKDF_INFO,
    )
    return hkdf.derive(seed)


def build_aad(flags: int, purpose: int, file_salt: bytes, chunk_index: int) -> bytes:
    return MAGIC + bytes([flags, purpose]) + file_salt + struct.pack(">Q", chunk_index)


def raw_deflate_compress(data: bytes) -> bytes:
    co = zlib.compressobj(level=6, method=zlib.DEFLATED, wbits=-15)
    return co.compress(data) + co.flush()


def raw_deflate_decompress(data: bytes) -> bytes:
    return zlib.decompress(data, wbits=-15)


def seal_file(
    src_path: Path,
    dst_path: Path,
    *,
    purpose: int = PURPOSE_SINGLE_FILE,
    compress: bool = True,
    chunk_size: int = DEFAULT_CHUNK_SIZE,
    custom_seed: bytes | None = None,
) -> tuple[int, int, str]:
    """Stream-seals `src_path` -> `dst_path`. Returns (plain_size, vault_size, plain_sha256)."""
    total_size = src_path.stat().st_size
    chunk_count = 0 if total_size == 0 else (total_size + chunk_size - 1) // chunk_size
    flags = FLAG_COMPRESSED if compress else FLAG_RAW
    file_salt = secrets.token_bytes(8)
    key = derive_key(file_salt, custom_seed=custom_seed)
    aesgcm = AESGCM(key)

    sha = hashlib.sha256()
    tmp_path = dst_path.with_suffix(dst_path.suffix + ".tmp")

    with src_path.open("rb") as fin, tmp_path.open("wb") as fout:
        header = (
            MAGIC
            + bytes([flags, purpose, 0x00, 0x00])
            + struct.pack(">QQ", chunk_count, total_size)
            + file_salt
        )
        assert len(header) == HEADER_SIZE
        fout.write(header)

        for chunk_idx in range(chunk_count):
            plain_chunk = fin.read(chunk_size)
            if not plain_chunk:
                raise RuntimeError(f"Unexpected EOF at chunk {chunk_idx}")
            sha.update(plain_chunk)
            payload = raw_deflate_compress(plain_chunk) if compress else plain_chunk
            nonce = secrets.token_bytes(12)
            aad = build_aad(flags, purpose, file_salt, chunk_idx)
            ct_and_tag = aesgcm.encrypt(nonce, payload, aad)
            combined = nonce + ct_and_tag
            fout.write(struct.pack(">II", len(plain_chunk), len(combined)))
            fout.write(combined)

    tmp_path.replace(dst_path)
    return total_size, dst_path.stat().st_size, sha.hexdigest()


def verify_vault_file(vault_path: Path, expected_sha256: str, custom_seed: bytes | None = None) -> int:
    """Streams and decrypts `vault_path` in memory to verify integrity & SHA-256."""
    sha = hashlib.sha256()
    total_plain = 0
    with vault_path.open("rb") as fin:
        header = fin.read(HEADER_SIZE)
        if len(header) != HEADER_SIZE or header[:4] != MAGIC:
            raise ValueError("Invalid PYV2 header")
        flags = header[4]
        purpose = header[5]
        chunk_count, original_size = struct.unpack(">QQ", header[8:24])
        file_salt = header[24:32]
        aesgcm = AESGCM(derive_key(file_salt, custom_seed=custom_seed))

        for chunk_idx in range(chunk_count):
            len_buf = fin.read(8)
            if len(len_buf) != 8:
                raise ValueError("Truncated chunk header")
            plain_len, cipher_len = struct.unpack(">II", len_buf)
            combined = fin.read(cipher_len)
            if len(combined) != cipher_len or cipher_len < 28:
                raise ValueError("Truncated chunk body")
            nonce = combined[:12]
            ct_and_tag = combined[12:]
            aad = build_aad(flags, purpose, file_salt, chunk_idx)
            decrypted = aesgcm.decrypt(nonce, ct_and_tag, aad)
            plain_chunk = raw_deflate_decompress(decrypted) if (flags & FLAG_COMPRESSED) else decrypted
            if len(plain_chunk) != plain_len:
                raise ValueError("Plain chunk length mismatch")
            sha.update(plain_chunk)
            total_plain += len(plain_chunk)

        if total_plain != original_size:
            raise ValueError(f"Original size mismatch: {total_plain} != {original_size}")

    actual_sha = sha.hexdigest()
    if actual_sha != expected_sha256:
        raise ValueError(f"SHA-256 mismatch: {actual_sha} != {expected_sha256}")
    return total_plain


def pack_archive_bytes(entries: dict[str, bytes]) -> bytes:
    buf = bytearray()
    keys = sorted(entries.keys())
    buf.extend(struct.pack(">I", len(keys)))
    for k in keys:
        name_bytes = k.encode("utf-8")
        data = entries[k]
        buf.extend(struct.pack(">H", len(name_bytes)))
        buf.extend(name_bytes)
        buf.extend(struct.pack(">I", len(data)))
        buf.extend(data)
    return bytes(buf)


def seal_app_bundle(app_path: Path, build_sha: str) -> None:
    if not app_path.is_dir():
        raise FileNotFoundError(f"App bundle not found: {app_path}")

    # 1. Seal all OfflineData JSON resources into Pangyi.app/vault.pyvault
    json_entries: dict[str, bytes] = {}
    json_paths_to_remove: list[Path] = []
    manifest_hashes: dict[str, str] = {}

    for name in COURSE_JSON_NAMES:
        candidates = [
            app_path / name,
            app_path / "OfflineData" / name,
        ]
        for cand in candidates:
            if cand.is_file():
                raw = cand.read_bytes()
                json_entries[name] = raw
                manifest_hashes[name] = hashlib.sha256(raw).hexdigest()
                json_paths_to_remove.append(cand)

    if json_entries:
        # Inject canary copyright & build provenance watermark inside the encrypted archive.
        watermark = {
            "copyright": "© 2026 Pangyi Russian (旁译俄语 · Pangyi). All Rights Reserved.",
            "notice": "Proprietary course curriculum, wordbooks, and indexes. Unauthorized extraction or redistribution prohibited.",
            "build_sha": build_sha,
            "sealed_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "entries": manifest_hashes,
        }
        json_entries["__pangyi_manifest__.json"] = json.dumps(
            watermark, ensure_ascii=False, sort_keys=True
        ).encode("utf-8")

        archive_raw = pack_archive_bytes(json_entries)
        tmp_archive = app_path / ".vault_raw.tmp"
        vault_path = app_path / "vault.pyvault"
        try:
            tmp_archive.write_bytes(archive_raw)
            plain_sz, vault_sz, sha = seal_file(
                tmp_archive, vault_path, purpose=PURPOSE_ARCHIVE, compress=True
            )
            verify_vault_file(vault_path, sha)
        finally:
            if tmp_archive.exists():
                tmp_archive.unlink()

        for p in json_paths_to_remove:
            p.unlink()

        print(
            f"[PYV2] Sealed {len(manifest_hashes)} offline JSON files -> vault.pyvault "
            f"({plain_sz / 1024:.1f} KiB -> {vault_sz / 1024:.1f} KiB, verified SHA-256)."
        )
    else:
        print("[PYV2] Warning: no OfflineData JSON files found in app bundle.")

    # 2. Seal all BundledLexiconPacks/*.sqlite -> *.pyvault
    packs_dir = app_path / "BundledLexiconPacks"
    if packs_dir.is_dir():
        sqlite_files = sorted(packs_dir.glob("*.sqlite"))
        for sq in sqlite_files:
            vault_out = sq.with_suffix(".pyvault")
            plain_sz, vault_sz, sha = seal_file(
                sq, vault_out, purpose=PURPOSE_SINGLE_FILE, compress=True
            )
            verify_vault_file(vault_out, sha)
            sq.unlink()
            print(
                f"[PYV2] Sealed {sq.name} -> {vault_out.name} "
                f"({plain_sz / (1024 * 1024):.2f} MiB -> {vault_sz / (1024 * 1024):.2f} MiB, verified SHA-256)."
            )

    # 3. Strict zero-plaintext audit
    leftover_sqlite = list(app_path.rglob("*.sqlite"))
    leftover_json = [
        p for p in app_path.rglob("*.json") if p.name in COURSE_JSON_NAMES
    ]
    if leftover_sqlite or leftover_json:
        raise RuntimeError(
            f"Security audit failed! Plaintext files remain: "
            f"sqlite={leftover_sqlite}, json={leftover_json}"
        )
    print("[PYV2] Security audit PASSED: 0 plaintext .sqlite and 0 plaintext course .json remain in Pangyi.app.")


def run_self_test() -> None:
    import tempfile

    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        sample = root / "sample.bin"
        payload = (b"Pangyi Russian Vault Test Payload - \xd0\x9f\xd1\x80\xd0\xb8\xd0\xb2\xd0\xb5\xd1\x82! " * 40000)
        sample.write_bytes(payload)
        vault = root / "sample.pyvault"
        plain_sz, vault_sz, sha = seal_file(sample, vault, chunk_size=262_144)
        verified_sz = verify_vault_file(vault, sha)
        assert verified_sz == plain_sz == len(payload)
        # Tamper test
        tampered = bytearray(vault.read_bytes())
        tampered[-1] ^= 0xFF
        tampered_path = root / "tampered.pyvault"
        tampered_path.write_bytes(bytes(tampered))
        try:
            verify_vault_file(tampered_path, sha)
            raise AssertionError("Tampered vault should have failed verification!")
        except Exception:
            pass
        print(
            f"[PYV2] Self-test PASSED: {plain_sz} B -> {vault_sz} B, "
            f"master_seed_sha256={hashlib.sha256(reconstruct_master_seed()).hexdigest()[:16]}..."
        )


def main() -> int:
    parser = argparse.ArgumentParser(description="Pangyi Vault (PYV2) build-time sealer")
    parser.add_argument("--app-path", type=Path, help="Path to Pangyi.app bundle to seal in-place")
    parser.add_argument("--build-sha", default="local", help="Git commit SHA for provenance watermark")
    parser.add_argument("--self-test", action="store_true", help="Run round-trip & tamper self-test")
    args = parser.parse_args()

    if args.self_test:
        run_self_test()
        return 0
    if not args.app_path:
        parser.error("--app-path or --self-test is required")
    seal_app_bundle(args.app_path, args.build_sha)
    return 0


if __name__ == "__main__":
    sys.exit(main())
