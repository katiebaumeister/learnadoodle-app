import unittest

from services.differentiated_lesson_service import (
    build_differentiated_system_prompt,
    validate_differentiated_payload,
)


class DifferentiatedLessonServiceTests(unittest.TestCase):
    def test_prompt_forbids_mastery_and_persistence(self):
        prompt = build_differentiated_system_prompt()
        self.assertIn("JSON only", prompt)
        self.assertIn("mastery", prompt)
        self.assertIn("persistence", prompt)

    def test_accepts_supported_composition_and_rejects_prohibited_keys(self):
        composition = validate_differentiated_payload(
            {"schemaVersion": 1, "type": "differentiated_lesson_sequence", "title": "Solar system"}
        )
        self.assertEqual(composition["type"], "differentiated_lesson_sequence")
        with self.assertRaises(ValueError):
            validate_differentiated_payload(
                {"schemaVersion": 1, "type": "differentiated_lesson_sequence", "title": "Solar system", "mastery": True}
            )
