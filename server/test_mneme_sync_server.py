import unittest

from mneme_sync_server import merge_archives, validate_archive


def deck(identifier, name, updated, *, system=False, order=0):
    return {
        "id": identifier,
        "name": name,
        "createdAt": 100,
        "updatedAt": updated,
        "sortOrder": order,
        "isSystemDeck": system,
    }


def card(identifier, deck_id, updated, placement, question="问题"):
    return {
        "id": identifier,
        "question": question,
        "answer": "答案",
        "createdAt": 100,
        "updatedAt": updated,
        "placementUpdatedAt": placement,
        "lastReviewedAt": None,
        "isFavorite": False,
        "favoriteUpdatedAt": None,
        "deckID": deck_id,
    }


def archive(system_id, decks=None, cards=None, tombstones=None):
    return {
        "formatVersion": 3,
        "exportedAt": 100,
        "decks": [deck(system_id, "未分类", 100, system=True)] + (decks or []),
        "cards": cards or [],
        "tombstones": tombstones or [],
    }


class MergeTests(unittest.TestCase):
    def test_remaps_another_devices_system_deck(self):
        cloud = archive("cloud-system")
        incoming = archive(
            "phone-system",
            cards=[card("card-1", "phone-system", 200, 200)],
        )

        merged = merge_archives(cloud, incoming)

        self.assertEqual(merged["cards"][0]["deckID"], "cloud-system")
        validate_archive(merged)

    def test_merges_content_and_placement_independently(self):
        cloud = archive(
            "system",
            decks=[deck("deck-a", "A", 100, order=1), deck("deck-b", "B", 100, order=2)],
            cards=[card("card-1", "deck-a", 300, 100, question="新问题")],
        )
        incoming = archive(
            "system",
            decks=[deck("deck-a", "A", 100, order=1), deck("deck-b", "B", 100, order=2)],
            cards=[card("card-1", "deck-b", 200, 400, question="旧问题")],
        )

        merged = merge_archives(cloud, incoming)

        self.assertEqual(merged["cards"][0]["question"], "新问题")
        self.assertEqual(merged["cards"][0]["deckID"], "deck-b")

    def test_deleted_deck_moves_concurrent_card_to_system_deck(self):
        cloud = archive(
            "system",
            tombstones=[
                {"entityKind": "deck", "recordID": "deck-a", "deletedAt": 500}
            ],
        )
        incoming = archive(
            "phone-system",
            decks=[deck("deck-a", "A", 100, order=1)],
            cards=[card("card-1", "deck-a", 600, 600)],
        )

        merged = merge_archives(cloud, incoming)

        self.assertEqual(merged["cards"][0]["deckID"], "system")
        self.assertNotIn("deck-a", {item["id"] for item in merged["decks"]})

    def test_card_tombstone_prevents_stale_card_return(self):
        cloud = archive(
            "system",
            tombstones=[
                {"entityKind": "card", "recordID": "card-1", "deletedAt": 500}
            ],
        )
        incoming = archive(
            "phone-system",
            cards=[card("card-1", "phone-system", 100, 100)],
        )

        merged = merge_archives(cloud, incoming)

        self.assertEqual(merged["cards"], [])


if __name__ == "__main__":
    unittest.main()
