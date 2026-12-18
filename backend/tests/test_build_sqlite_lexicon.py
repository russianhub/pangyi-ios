import json
import os
import sqlite3
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
import build_sqlite_lexicon as mod


class TestBuildSQLiteLexicon(unittest.TestCase):
    def test_clean_gloss_strips_legacy_residues(self):
        cleaned, changed = mod.clean_gloss("汽油，, -а或-у〔阳〕汽油.")
        self.assertTrue(changed)
        self.assertNotIn("〔阳〕", cleaned)
        self.assertNotIn("-а", cleaned)
        self.assertIn("汽油", cleaned)

    def test_unambiguous_stress_enrichment_preserves_homographs(self):
        with tempfile.TemporaryDirectory() as tmp:
            zh_path = os.path.join(tmp, "zh.jsonl")
            ru_path = os.path.join(tmp, "ru.jsonl")
            morph_path = os.path.join(tmp, "rus.tsv")
            db_path = os.path.join(tmp, "lex.sqlite")

            zh_rows = [
                {"lang": "俄语", "word": "столица", "pos": "noun", "senses": [{"glosses": ["首都"]}]},
                {"lang": "俄语", "word": "замок", "pos": "noun", "forms": [{"form": "за\u0301мок", "tags": ["canonical"]}], "senses": [{"glosses": ["城堡"]}]},
                {"lang": "俄语", "word": "замок", "pos": "noun", "forms": [{"form": "замо\u0301к", "tags": ["canonical"]}], "senses": [{"glosses": ["锁"]}]},
                {"lang": "俄语", "word": "студента", "pos": "noun", "senses": [{"glosses": ["студент的属格"], "tags": ["form-of"]}]},
                {"lang": "俄語", "word": "бензин", "pos": "noun", "senses": [{"glosses": ["汽油，, -а或-у〔阳〕汽油."]}]},
                {"lang": "英语", "word": "hello", "pos": "intj", "senses": [{"glosses": ["你好"]}]},
            ]
            ru_rows = [
                {"lang_code": "ru", "word": "столица", "pos": "noun", "forms": [{"form": "столи\u0301ца", "tags": ["canonical"]}]},
                {"lang_code": "ru", "word": "бензин", "pos": "noun", "forms": [{"form": "бензи\u0301н", "tags": ["canonical"]}]},
                # Ambiguous homograph in ruwiktionary — must NOT overwrite arbitrarily
                {"lang_code": "ru", "word": "замок", "pos": "noun", "forms": [{"form": "за\u0301мок", "tags": ["canonical"]}]},
                {"lang_code": "ru", "word": "замок", "pos": "noun", "forms": [{"form": "замо\u0301к", "tags": ["canonical"]}]},
            ]
            with open(zh_path, "w", encoding="utf-8") as f:
                for r in zh_rows:
                    f.write(json.dumps(r, ensure_ascii=False) + "\n")
            with open(ru_path, "w", encoding="utf-8") as f:
                for r in ru_rows:
                    f.write(json.dumps(r, ensure_ascii=False) + "\n")
            with open(morph_path, "w", encoding="utf-8") as f:
                f.write("столица\tстолицы\tN;INAN;FEM;SG;GEN\n")

            stats = mod.build_sqlite_database(
                zh_jsonl_paths=[zh_path],
                out_db_path=db_path,
                unimorph_path=morph_path,
                ru_stress_paths=[ru_path],
            )
            self.assertEqual(stats["accepted"], 4)  # столица + за́мок + замо́к + бензин
            self.assertEqual(stats["skippedFormOf"], 1)
            self.assertEqual(stats["skippedNonRussian"], 1)
            self.assertEqual(stats["stressEnrichedFromRu"], 2)  # столица + бензин
            self.assertEqual(stats["withStress"], 4)
            self.assertEqual(stats["withForms"], 1)
            self.assertTrue(stats["ftsEnabled"])

            conn = sqlite3.connect(db_path)
            stresses = dict(conn.execute("SELECT lemma, stress FROM entries WHERE lemma IN ('столица','бензин')").fetchall())
            self.assertEqual(stresses["столица"], "столи\u0301ца")
            self.assertEqual(stresses["бензин"], "бензи\u0301н")
            homos = conn.execute("SELECT stress, gloss FROM entries WHERE lemma='замок' ORDER BY stress").fetchall()
            self.assertEqual(len(homos), 2)
            # Inflected-form reverse lookup
            hit = conn.execute(
                "SELECT e.lemma FROM forms f JOIN entries e ON e.id = f.entry_id WHERE f.norm_form = ?",
                ("столицы",),
            ).fetchone()
            self.assertEqual(hit[0], "столица")
            conn.close()


if __name__ == "__main__":
    unittest.main()
