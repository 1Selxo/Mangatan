import copy
import json
import unittest
from pathlib import Path

from repo.update_source import apply_source_identity, format_description, load_config


class ReleaseDescriptionTest(unittest.TestCase):
    def test_release_notes_preserve_hyphens_and_url_fragments(self) -> None:
        url = "https://github.com/1Selxo/Mangatan/blob/v1.3.4/docs/default-video-player.md#windows"
        text = f"## Jimaku\n- **Live-action** tracks\n  - [Setup]({url})\nSee #106."
        self.assertEqual(
            format_description(text),
            f"Jimaku\n• Live-action tracks\n  • [Setup]({url})\nSee #106.",
        )


class SourceIdentityTest(unittest.TestCase):
    def test_source_and_app_match_mangatan_bundle(self) -> None:
        root = Path(__file__).resolve().parent.parent
        config = load_config(str(root / "repo" / "config.json"))
        with (root / "repo" / "source.json").open(encoding="utf-8") as source:
            data = json.load(source)

        updated = copy.deepcopy(data)
        apply_source_identity(updated, config)

        self.assertEqual(updated, data)
        self.assertEqual(data["identifier"], "com.selxo.mangatan")
        self.assertEqual(
            data["apps"][0]["bundleIdentifier"],
            "com.selxo.mangatan",
        )
        self.assertEqual(data["apps"][0]["name"], "Mangatan")
        # The identity must not point at upstream; release notes may still
        # mention it, as v1.2.24's do for the Mangayomi version it merged.
        identity = copy.deepcopy(data)
        identity.pop("news", None)
        for app in identity["apps"]:
            app.pop("versions", None)
            app.pop("versionDescription", None)
        self.assertNotIn("kodjodevf/mangayomi", json.dumps(identity).lower())


if __name__ == "__main__":
    unittest.main()
