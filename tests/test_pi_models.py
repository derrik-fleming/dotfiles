"""Check the selected headroom entries against GitHub Copilot's models.dev catalog."""

import json
from pathlib import Path
import unittest

MODELS = Path(__file__).resolve().parents[1] / "private_dot_config/pi/models.json"

# Hand-checked against https://models.dev/api.json (github-copilot models).
# Pi's supported input types are text/image; models.dev also lists PDF input.
EXPECTED = {
    "gpt-6-sol": ("GPT-6 Sol", 1050000, 128000, 2, 10, .2, 2.5, 272000, 4, 15, .4, 5),
    "gpt-6-luna": ("GPT-6 Luna", 1050000, 128000, .1, .5, .01, .125, 272000, .2, .75, .02, .25),
    "gpt-6-astra": ("GPT-6 Astra", 1050000, 128000, 10, 50, 1, 12.5, 272000, 20, 75, 2, 25),
    "claude-opus-5.5": ("Claude Opus 5.5", 1000000, 128000, 4, 20, .2, 5, None, None, None, None, None),
    # models.dev omits Grok cache-write pricing; Pi requires it, so use 0.
    "grok-4.5": ("Grok 4.5", 500000, 128000, 2, 6, .5, 0, 200000, 4, 12, 1, 0),
    "grok-4.6": ("Grok 4.6", 500000, 128000, 2, 6, .5, 0, 200000, 4, 12, 1, 0),
    "grok-4.7": ("Grok 4.7", 500000, 128000, 2, 6, .5, 0, 200000, 4, 12, 1, 0),
}


class HeadroomModelTest(unittest.TestCase):
    def test_requested_copilot_models_are_present_with_correct_limits_and_pricing(self):
        models = json.loads(MODELS.read_text())["providers"]["headroom"]["models"]
        ids = [model["id"] for model in models]
        self.assertEqual(len(ids), len(set(ids)), "headroom model IDs must be unique")
        by_id = {model["id"]: model for model in models}
        for id, (name, context, output, input_cost, output_cost, cache_read, cache_write,
                 threshold, tier_input, tier_output, tier_read, tier_write) in EXPECTED.items():
            with self.subTest(model=id):
                self.assertTrue(id in by_id, f"missing headroom/{id}")
                if id not in by_id:
                    continue
                model = by_id[id]
                self.assertEqual(model["name"], name)
                self.assertTrue(model["reasoning"])
                self.assertEqual(model["input"], ["text", "image"])
                self.assertEqual(model["contextWindow"], context)
                self.assertEqual(model["maxTokens"], output)
                self.assertEqual(model["cost"]["input"], input_cost)
                self.assertEqual(model["cost"]["output"], output_cost)
                self.assertEqual(model["cost"]["cacheRead"], cache_read)
                self.assertEqual(model["cost"].get("cacheWrite"), cache_write)
                if threshold is not None:
                    self.assertEqual(model["cost"]["tiers"][0], {
                        "inputTokensAbove": threshold,
                        "input": tier_input,
                        "output": tier_output,
                        "cacheRead": tier_read,
                        **({"cacheWrite": tier_write} if tier_write is not None else {}),
                    })


if __name__ == "__main__":
    unittest.main()
