#!/usr/bin/env python3
"""
build_sqlite_lexicon.py

Offline, zero-cost, license-compliant SQLite + FTS5 builder for Pangyi Russian dictionaries.
Supports combining:
  - Chinese Wiktionary JSONL (Simplified + Traditional via kaikki.org, CC BY-SA 4.0)
  - Optional Russian Wiktionary JSONL (via kaikki.org, CC BY-SA 4.0) for unambiguous canonical stress enrichment
  - Optional UniMorph Russian TSV (CC BY-SA 3.0) for inflected-form reverse lookup

Produces a compact, read-only SQLite 3 database with:
  - meta (schemaVersion, license, attribution, entryCount, stressCoverage, formCoverage, updatedAt)
  - entries (id, lemma, norm_lemma, stress, pos, gloss, norm_gloss, examples_json, source)
  - forms (norm_form, entry_id, surface, label) + idx_forms_norm_form
  - idx_entries_norm_lemma
  - entries_fts (FTS5 index on lemma, gloss for fast substring/prefix lookup)
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import os
import re
import sqlite3
import sys
from collections import defaultdict
from datetime import datetime, timezone
from typing import Dict, List, Optional, Set, Tuple

ACUTE = "\u0301"
CYRILLIC_VOWELS = set("аеёиоуыэюяАЕЁИОУЫЭЮЯ")
CYRILLIC_WORD_RE = re.compile(r"^[а-яёА-ЯЁ\u0301-]+$")

POS_ZH_MAP = {
    "noun": "名词",
    "verb": "动词",
    "adj": "形容词",
    "adv": "副词",
    "pron": "代词",
    "prep": "介词",
    "conj": "连词",
    "num": "数词",
    "intj": "感叹词",
    "name": "专有名词",
    "phrase": "短语",
    "particle": "语气词",
    "proverb": "谚语",
    "prefix": "前缀",
    "suffix": "后缀",
    "det": "限定词",
}

# Residue patterns from legacy imported dictionary entries in Wiktionary
RESIDUE_WIKI_EXAMPLE_RE = re.compile(r"\s*#::.*$")
RESIDUE_BRACKETS_RE = re.compile(r"〔[^〕]{1,12}〕|〈[^〉]{1,12}〉")
RESIDUE_INFLECT_TAIL_RE = re.compile(r"[,，]\s*-[а-яёА-ЯЁ\u0301]+(?:\s*或\s*-[а-яёА-ЯЁ\u0301]+)*")
MULTISPACE_RE = re.compile(r"\s+")
DUP_PUNCT_RE = re.compile(r"([，,；;。\.])\1+")
LEAD_PUNCT_RE = re.compile(r"^[，,；;、:\s]+")
TRAIL_PUNCT_RE = re.compile(r"[，,；;、\s]+$")


def strip_acute(text: str) -> str:
    return (text or "").replace(ACUTE, "")


def normalize_key(text: str) -> str:
    return strip_acute(text).strip().lower().replace("ё", "е")


def is_valid_stressed_russian(stressed: str) -> bool:
    if not stressed or not CYRILLIC_WORD_RE.match(stressed):
        return False
    for i, ch in enumerate(stressed):
        if ch == ACUTE:
            if i == 0 or stressed[i - 1] not in CYRILLIC_VOWELS:
                return False
    return True


def localize_pos(pos: str) -> str:
    raw = (pos or "").strip()
    if raw.lower() == "unknown":
        return ""
    return POS_ZH_MAP.get(raw.lower(), raw)


def clean_gloss(raw: str, max_len: int = 96) -> Tuple[str, bool]:
    """Removes legacy dictionary bracket tags and broken inflection fragments from Chinese glosses."""
    original = (raw or "").replace("\r", " ").replace("\n", " ").strip()
    if not original:
        return "", False
    cleaned = RESIDUE_WIKI_EXAMPLE_RE.sub("", original)
    cleaned = RESIDUE_BRACKETS_RE.sub(" ", cleaned)
    cleaned = RESIDUE_INFLECT_TAIL_RE.sub("", cleaned)
    cleaned = MULTISPACE_RE.sub(" ", cleaned)
    cleaned = DUP_PUNCT_RE.sub(r"\1", cleaned)
    cleaned = LEAD_PUNCT_RE.sub("", cleaned)
    cleaned = TRAIL_PUNCT_RE.sub("", cleaned)
    was_cleaned = cleaned != original
    if len(cleaned) > max_len:
        cleaned = cleaned[:max_len].rstrip("，,；;、 ") + "…"
    return cleaned, was_cleaned


def extract_canonical_stress(obj: dict) -> Optional[str]:
    forms = obj.get("forms")
    if isinstance(forms, list):
        for fm in forms:
            tags = fm.get("tags") or []
            form = fm.get("form")
            if "canonical" in tags and isinstance(form, str):
                cand = form.strip()
                if ACUTE in cand and is_valid_stressed_russian(cand):
                    return cand
    if isinstance(forms, list):
        for fm in forms:
            tags = fm.get("tags") or []
            form = fm.get("form")
            if "nominative" in tags and "singular" in tags and isinstance(form, str):
                cand = form.strip()
                if ACUTE in cand and is_valid_stressed_russian(cand):
                    return cand
    word = obj.get("word")
    if isinstance(word, str) and ACUTE in word and is_valid_stressed_russian(word.strip()):
        return word.strip()
    return None


def load_ruwiktionary_stress_map(paths: List[str]) -> Dict[str, str]:
    """
    Extracts unambiguous canonical stressed forms from Russian Wiktionary JSONL files.
    If a normalized lemma maps to 2+ distinct stressed forms (e.g. homographs за́мок / замо́к),
    it is intentionally excluded so we never guess stress ambiguously.
    """
    candidates: Dict[str, Set[str]] = defaultdict(set)
    for path in paths:
        if not path or not os.path.exists(path):
            continue
        opener = gzip.open if path.endswith(".gz") else open
        with opener(path, "rt", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    obj = json.loads(line)
                except json.JSONDecodeError:
                    continue
                lang = str(obj.get("lang_code") or obj.get("lang") or "").lower()
                if lang not in ("ru", "russian", "俄语", "俄語"):
                    continue
                lemma = strip_acute(obj.get("word") or "").strip()
                key = normalize_key(lemma)
                if not key:
                    continue
                stressed = extract_canonical_stress(obj)
                if stressed:
                    candidates[key].add(stressed)
    return {k: next(iter(vs)) for k, vs in candidates.items() if len(vs) == 1}


def load_unimorph_tsv(path: Optional[str], max_forms_per_lemma: int = 16) -> Dict[str, List[Tuple[str, str]]]:
    forms_map: Dict[str, List[Tuple[str, str]]] = defaultdict(list)
    seen_per_lemma: Dict[str, Set[Tuple[str, str]]] = defaultdict(set)
    if not path or not os.path.exists(path):
        return {}
    with open(path, "r", encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) < 3:
                continue
            lemma_raw, form_raw, features_raw = parts[0], parts[1].strip(), parts[2].strip()
            key = normalize_key(lemma_raw)
            if not key or not form_raw or not features_raw:
                continue
            pair = (form_raw, features_raw)
            if len(forms_map[key]) < max_forms_per_lemma and pair not in seen_per_lemma[key]:
                seen_per_lemma[key].add(pair)
                forms_map[key].append(pair)
    return dict(forms_map)


def build_sqlite_database(
    zh_jsonl_paths: List[str],
    out_db_path: str,
    unimorph_path: Optional[str] = None,
    ru_stress_paths: Optional[List[str]] = None,
    max_forms_per_lemma: int = 16,
    max_examples: int = 2,
    max_glosses: int = 3,
    skip_unknown_pos: bool = False,
    skip_form_of: bool = True,
    convert_t2s: bool = False,
    ru_fallback_paths: Optional[List[str]] = None,
    ru_fallback_max: int = 0,
) -> dict:
    converter = None
    if convert_t2s:
        try:
            import opencc  # type: ignore
            converter = opencc.OpenCC("t2s")
        except ImportError:
            converter = None
    ru_stress_map = load_ruwiktionary_stress_map(ru_stress_paths or [])
    unimorph_map = load_unimorph_tsv(unimorph_path, max_forms_per_lemma=max_forms_per_lemma)

    os.makedirs(os.path.dirname(os.path.abspath(out_db_path)), exist_ok=True)
    if os.path.exists(out_db_path):
        os.remove(out_db_path)

    conn = sqlite3.connect(out_db_path)
    cur = conn.cursor()
    cur.execute("PRAGMA journal_mode = OFF;")
    cur.execute("PRAGMA synchronous = OFF;")
    cur.execute(
        """
        CREATE TABLE meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        );
        """
    )
    cur.execute(
        """
        CREATE TABLE entries (
            id TEXT PRIMARY KEY,
            lemma TEXT NOT NULL,
            norm_lemma TEXT NOT NULL,
            stress TEXT,
            pos TEXT,
            gloss TEXT NOT NULL,
            norm_gloss TEXT NOT NULL,
            examples_json TEXT,
            source TEXT NOT NULL
        );
        """
    )
    cur.execute(
        """
        CREATE TABLE forms (
            norm_form TEXT NOT NULL,
            entry_id TEXT NOT NULL,
            surface TEXT NOT NULL,
            label TEXT NOT NULL
        );
        """
    )

    seen_keys: Set[str] = set()
    covered_lemmas: Set[str] = set()
    stats = {
        "totalLines": 0,
        "accepted": 0,
        "skippedNonRussian": 0,
        "skippedFormOf": 0,
        "skippedUnknownPos": 0,
        "skippedNoGloss": 0,
        "glossCleaned": 0,
        "withStress": 0,
        "stressEnrichedFromRu": 0,
        "withForms": 0,
        "totalFormRows": 0,
        "withExamples": 0,
        "ruFallbackAdded": 0,
        "ftsEnabled": False,
    }

    entry_batch = []
    form_batch = []

    for jsonl_path in zh_jsonl_paths:
        if not jsonl_path or not os.path.exists(jsonl_path):
            continue
        source_label = os.path.basename(jsonl_path)
        with open(jsonl_path, "r", encoding="utf-8") as f:
            for raw in f:
                line = raw.strip()
                if not line:
                    continue
                stats["totalLines"] += 1
                try:
                    obj = json.loads(line)
                except json.JSONDecodeError:
                    continue

                lang = str(obj.get("lang_code") or obj.get("lang") or "").lower()
                if lang not in ("ru", "russian", "俄语", "俄語"):
                    stats["skippedNonRussian"] += 1
                    continue

                pos_raw = str(obj.get("pos") or "").strip()
                if skip_unknown_pos and (not pos_raw or pos_raw.lower() == "unknown"):
                    stats["skippedUnknownPos"] += 1
                    continue

                senses = obj.get("senses") if isinstance(obj.get("senses"), list) else []
                if (
                    skip_form_of
                    and senses
                    and all(
                        isinstance(s.get("tags"), list) and ("form-of" in s["tags"] or "alt-of" in s["tags"])
                        for s in senses
                    )
                ):
                    stats["skippedFormOf"] += 1
                    continue

                lemma = strip_acute(obj.get("word") or "").strip()
                norm_lemma = normalize_key(lemma)
                if not lemma or not norm_lemma:
                    continue

                glosses: List[str] = []
                examples: List[str] = []
                for s in senses:
                    if isinstance(s.get("glosses"), list):
                        for g in s["glosses"]:
                            cg, was_cleaned = clean_gloss(str(g))
                            if converter and cg:
                                cg = converter.convert(cg)
                            if was_cleaned:
                                stats["glossCleaned"] += 1
                            if cg and cg not in glosses:
                                glosses.append(cg)
                    if isinstance(s.get("examples"), list):
                        for ex in s["examples"]:
                            txt = str(ex.get("text") or "").strip()
                            tr = str(ex.get("translation") or "").strip()
                            if txt and len(examples) < max_examples:
                                examples.append(f"{txt}\n{tr}" if tr else txt)

                if not glosses:
                    stats["skippedNoGloss"] += 1
                    continue

                stressed = extract_canonical_stress(obj)
                if not stressed and norm_lemma in ru_stress_map:
                    stressed = ru_stress_map[norm_lemma]
                    stats["stressEnrichedFromRu"] += 1

                pos = localize_pos(pos_raw)
                gloss_joined = "；".join(glosses[:max_glosses])
                full_gloss = f"{pos} · {gloss_joined}" if pos else gloss_joined
                dedup_key = f"{stressed or norm_lemma}|{pos}|{gloss_joined[:28]}"
                if dedup_key in seen_keys:
                    continue
                seen_keys.add(dedup_key)
                covered_lemmas.add(norm_lemma)

                stats["accepted"] += 1
                entry_id = f"sq-{stats['accepted']}-{norm_lemma}"
                if stressed:
                    stats["withStress"] += 1
                if examples:
                    stats["withExamples"] += 1

                morph_forms = unimorph_map.get(norm_lemma) or []
                if morph_forms:
                    stats["withForms"] += 1
                    for surface, label in morph_forms:
                        form_batch.append((normalize_key(surface), entry_id, surface, label))
                        stats["totalFormRows"] += 1

                entry_batch.append(
                    (
                        entry_id,
                        lemma,
                        norm_lemma,
                        stressed,
                        pos,
                        full_gloss,
                        full_gloss.lower(),
                        json.dumps(examples, ensure_ascii=False) if examples else None,
                        source_label,
                    )
                )

                if len(entry_batch) >= 2000:
                    cur.executemany(
                        "INSERT INTO entries VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);",
                        entry_batch,
                    )
                    entry_batch.clear()
                if len(form_batch) >= 5000:
                    cur.executemany(
                        "INSERT INTO forms VALUES (?, ?, ?, ?);",
                        form_batch,
                    )
                    form_batch.clear()


    # Optional L2 Russian-Wiktionary fallback pass to expand coverage beyond 200,000+ headwords
    if ru_fallback_paths and ru_fallback_max > 0:
        for ru_path in ru_fallback_paths:
            if not ru_path or not os.path.exists(ru_path):
                continue
            if stats["ruFallbackAdded"] >= ru_fallback_max:
                break
            opener = gzip.open if ru_path.endswith(".gz") else open
            with opener(ru_path, "rt", encoding="utf-8") as f:
                for raw in f:
                    if stats["ruFallbackAdded"] >= ru_fallback_max:
                        break
                    line = raw.strip()
                    if not line:
                        continue
                    try:
                        obj = json.loads(line)
                    except json.JSONDecodeError:
                        continue
                    lang = str(obj.get("lang_code") or obj.get("lang") or "").lower()
                    if lang not in ("ru", "russian"):
                        continue
                    lemma = strip_acute(obj.get("word") or "").strip()
                    norm_lemma = normalize_key(lemma)
                    if not lemma or not norm_lemma or norm_lemma in covered_lemmas:
                        continue
                    if not CYRILLIC_WORD_RE.match(lemma):
                        continue
                    senses = obj.get("senses") if isinstance(obj.get("senses"), list) else []
                    if not senses or all(
                        isinstance(s.get("tags"), list) and ("form-of" in s["tags"] or "alt-of" in s["tags"])
                        for s in senses
                    ):
                        continue
                    ru_glosses: List[str] = []
                    for s in senses:
                        for g in (s.get("glosses") or []):
                            cg, _ = clean_gloss(str(g), max_len=80)
                            if cg and cg not in ru_glosses:
                                ru_glosses.append(cg)
                            if len(ru_glosses) >= 2:
                                break
                        if len(ru_glosses) >= 2:
                            break
                    if not ru_glosses:
                        continue
                    stressed = extract_canonical_stress(obj) or ru_stress_map.get(norm_lemma)
                    pos = localize_pos(str(obj.get("pos") or ""))
                    gloss_joined = "；".join(ru_glosses)
                    full_gloss = f"{pos} · 俄解：{gloss_joined}" if pos else f"俄解：{gloss_joined}"
                    covered_lemmas.add(norm_lemma)
                    stats["accepted"] += 1
                    stats["ruFallbackAdded"] += 1
                    entry_id = f"sq-ru-{stats['accepted']}-{norm_lemma}"
                    if stressed:
                        stats["withStress"] += 1
                    morph_forms = unimorph_map.get(norm_lemma) or []
                    if morph_forms:
                        stats["withForms"] += 1
                        for surface, label in morph_forms:
                            form_batch.append((normalize_key(surface), entry_id, surface, label))
                            stats["totalFormRows"] += 1
                    entry_batch.append(
                        (
                            entry_id,
                            lemma,
                            norm_lemma,
                            stressed,
                            pos,
                            full_gloss,
                            full_gloss.lower(),
                            None,
                            "ruwiktionary",
                        )
                    )
                    if len(entry_batch) >= 2000:
                        cur.executemany("INSERT INTO entries VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);", entry_batch)
                        entry_batch.clear()
                    if len(form_batch) >= 5000:
                        cur.executemany("INSERT INTO forms VALUES (?, ?, ?, ?);", form_batch)
                        form_batch.clear()

    if entry_batch:
        cur.executemany("INSERT INTO entries VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);", entry_batch)
    if form_batch:
        cur.executemany("INSERT INTO forms VALUES (?, ?, ?, ?);", form_batch)

    cur.execute("CREATE INDEX idx_entries_norm_lemma ON entries(norm_lemma);")
    cur.execute("CREATE INDEX idx_forms_norm_form ON forms(norm_form);")

    # Enable FTS5 for fast Chinese / Russian full-text search
    try:
        cur.execute(
            """
            CREATE VIRTUAL TABLE entries_fts USING fts5(
                entry_id UNINDEXED,
                lemma,
                gloss,
                tokenize='unicode61'
            );
            """
        )
        cur.execute("INSERT INTO entries_fts(entry_id, lemma, gloss) SELECT id, lemma, gloss FROM entries;")
        stats["ftsEnabled"] = True
    except sqlite3.OperationalError:
        stats["ftsEnabled"] = False

    stress_pct = (100.0 * stats["withStress"] / stats["accepted"]) if stats["accepted"] else 0.0
    form_pct = (100.0 * stats["withForms"] / stats["accepted"]) if stats["accepted"] else 0.0
    attribution = (
        "Chinese Wiktionary via Wiktextract / kaikki.org (CC BY-SA 4.0)"
        + (" & Russian Wiktionary (CC BY-SA 4.0)" if ru_stress_paths else "")
        + (" & UniMorph Russian (CC BY-SA 3.0)" if unimorph_path else "")
    )
    meta_rows = [
        ("schemaVersion", "1"),
        ("license", "CC BY-SA 4.0 / CC BY-SA 3.0" if unimorph_path else "CC BY-SA 4.0"),
        ("licenseURL", "https://creativecommons.org/licenses/by-sa/4.0/"),
        ("attribution", attribution),
        ("entryCount", str(stats["accepted"])),
        ("stressCoveragePct", f"{stress_pct:.1f}"),
        ("formCoveragePct", f"{form_pct:.1f}"),
        ("ftsEnabled", "1" if stats["ftsEnabled"] else "0"),
        ("updatedAt", datetime.now(timezone.utc).strftime("%Y-%m-%d")),
    ]
    cur.executemany("INSERT INTO meta(key, value) VALUES (?, ?);", meta_rows)

    conn.commit()
    cur.execute("VACUUM;")
    conn.close()

    with open(out_db_path, "rb") as db_f:
        raw_bytes = db_f.read()
    sha256 = hashlib.sha256(raw_bytes).hexdigest()
    stats["byteSize"] = len(raw_bytes)
    stats["sha256"] = sha256
    stats["stressCoveragePct"] = round(stress_pct, 1)
    stats["formCoveragePct"] = round(form_pct, 1)
    return stats


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Build SQLite + FTS5 Russian dictionary database for Pangyi iOS.")
    parser.add_argument("--zh-jsonl", action="append", required=True, help="Path to zhwiktionary JSONL file (repeatable).")
    parser.add_argument("--ru-stress-jsonl", action="append", default=[], help="Optional ruwiktionary JSONL for stress enrichment.")
    parser.add_argument("--unimorph", default=None, help="Optional UniMorph Russian TSV path.")
    parser.add_argument("--out-db", required=True, help="Output SQLite database path.")
    parser.add_argument("--max-forms", type=int, default=16)
    parser.add_argument("--max-examples", type=int, default=2)
    parser.add_argument("--skip-unknown-pos", action="store_true")
    parser.add_argument("--t2s", action="store_true", help="Convert Traditional Chinese glosses to Simplified Chinese via OpenCC.")
    parser.add_argument("--ru-fallback-jsonl", action="append", default=[], help="Optional ruwiktionary JSONL(.gz) for additional Russian-defined headwords beyond zhwiktionary.")
    parser.add_argument("--ru-fallback-max", type=int, default=0, help="Max additional Russian-defined headwords to append from ru-fallback-jsonl.")
    args = parser.parse_args(argv)

    stats = build_sqlite_database(
        zh_jsonl_paths=args.zh_jsonl,
        out_db_path=args.out_db,
        unimorph_path=args.unimorph,
        ru_stress_paths=args.ru_stress_jsonl,
        max_forms_per_lemma=args.max_forms,
        max_examples=args.max_examples,
        skip_unknown_pos=args.skip_unknown_pos,
        convert_t2s=args.t2s,
        ru_fallback_paths=args.ru_fallback_jsonl,
        ru_fallback_max=args.ru_fallback_max,
    )
    print(json.dumps(stats, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
