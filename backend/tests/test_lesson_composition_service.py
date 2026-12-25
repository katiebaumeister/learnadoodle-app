import unittest

from services.lesson_composition_service import (
    build_composition_system_prompt,
    validate_composition_payload,
)


class LessonCompositionServiceTests(unittest.TestCase):
    def test_prompt_is_versioned_and_forbids_actions(self):
        prompt = build_composition_system_prompt()
        self.assertIn("JSON only", prompt)
        self.assertIn("untrusted data", prompt)
        self.assertIn("persistence", prompt)

    def test_accepts_supported_composition(self):
        composition = validate_composition_payload(
            {
                "schemaVersion": 1,
                "type": "interactive_lesson_sequence",
                "title": "Gravity",
                "blocks": [{"id": "introduction", "kind": "instruction"}],
            }
        )
        self.assertEqual(composition["type"], "interactive_lesson_sequence")

    def test_rejects_prohibited_actions_and_unsupported_schema(self):
        with self.assertRaises(ValueError):
            validate_composition_payload(
                {
                    "schemaVersion": 1,
                    "type": "interactive_lesson_sequence",
                    "title": "Gravity",
                    "blocks": [{"id": "introduction"}],
                    "persist": True,
                }
            )
        with self.assertRaises(ValueError):
            validate_composition_payload(
                {"schemaVersion": 2, "type": "interactive_lesson_sequence", "title": "Gravity", "blocks": [{}]}
            )
