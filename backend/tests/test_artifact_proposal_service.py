import unittest

from services.artifact_proposal_service import (
    build_proposal_system_prompt,
    validate_proposal_payload,
)


class ArtifactProposalServiceTests(unittest.TestCase):
    def test_prompt_is_versioned_and_forbids_actions(self):
        prompt = build_proposal_system_prompt()
        self.assertIn("JSON only", prompt)
        self.assertIn("untrusted data", prompt)
        self.assertIn("persistence", prompt)

    def test_accepts_none_and_eligible_types(self):
        none = validate_proposal_payload(
            {"schemaVersion": 1, "type": "none", "reason": "No fit"},
            ["interactive_lesson_builder"],
        )
        self.assertEqual(none["type"], "none")
        lesson = validate_proposal_payload(
            {"schemaVersion": 1, "type": "interactive_lesson_builder", "title": "A lesson"},
            ["interactive_lesson_builder"],
        )
        self.assertEqual(lesson["type"], "interactive_lesson_builder")

    def test_rejects_prohibited_actions_and_ineligible_types(self):
        with self.assertRaises(ValueError):
            validate_proposal_payload(
                {"schemaVersion": 1, "type": "interactive_lesson_builder", "persist": True},
                ["interactive_lesson_builder"],
            )
        with self.assertRaises(ValueError):
            validate_proposal_payload(
                {"schemaVersion": 1, "type": "interactive_routine_builder"},
                ["interactive_lesson_builder"],
            )


if __name__ == "__main__":
    unittest.main()
