#!/usr/bin/env python3
"""Mneme private manual-sync service, reachable only on its Tailscale address."""

from __future__ import annotations

import json
import os
import tempfile
import threading
import time
from copy import deepcopy
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any


HOST = os.environ.get("MNEME_SYNC_HOST", "127.0.0.1")
PORT = int(os.environ.get("MNEME_SYNC_PORT", "19487"))
DATA_PATH = Path(os.environ.get("MNEME_SYNC_DATA", "/home/jason/mneme-sync/library.json"))
MAX_BODY_BYTES = 16 * 1024 * 1024
STORE_LOCK = threading.RLock()


class ArchiveError(ValueError):
    pass


def _timestamp(value: Any, field: str) -> float:
    if not isinstance(value, (int, float)):
        raise ArchiveError(f"{field} 必须是时间戳")
    return float(value)


def _optional_timestamp(value: Any, field: str) -> float | None:
    if value is None:
        return None
    return _timestamp(value, field)


def _identifier(value: Any, field: str) -> str:
    if not isinstance(value, str) or not value:
        raise ArchiveError(f"{field} 必须是非空标识")
    return value.lower()


def _tombstone_key(record: dict[str, Any]) -> tuple[str, str]:
    kind = record.get("entityKind")
    if kind not in {"deck", "card"}:
        raise ArchiveError("删除记录类型无效")
    return kind, _identifier(record.get("recordID"), "recordID")


def validate_archive(archive: Any) -> dict[str, Any]:
    if not isinstance(archive, dict):
        raise ArchiveError("资料库必须是 JSON 对象")
    version = archive.get("formatVersion")
    if not isinstance(version, int) or version not in {1, 2, 3}:
        raise ArchiveError("资料库格式版本不受支持")

    decks = archive.get("decks")
    cards = archive.get("cards")
    tombstones = archive.get("tombstones") or []
    if not isinstance(decks, list) or not isinstance(cards, list) or not isinstance(tombstones, list):
        raise ArchiveError("卡组、卡片和删除记录必须是数组")

    deck_ids: set[str] = set()
    system_deck_count = 0
    deck_names: set[str] = set()
    for deck in decks:
        if not isinstance(deck, dict):
            raise ArchiveError("卡组记录无效")
        deck_id = _identifier(deck.get("id"), "deck.id")
        if deck_id in deck_ids:
            raise ArchiveError("存在重复的卡组标识")
        deck_ids.add(deck_id)
        name = deck.get("name")
        if not isinstance(name, str) or not name.strip():
            raise ArchiveError("卡组名称不能为空")
        _timestamp(deck.get("createdAt"), "deck.createdAt")
        _timestamp(deck.get("updatedAt"), "deck.updatedAt")
        if not isinstance(deck.get("sortOrder"), int) or not isinstance(deck.get("isSystemDeck"), bool):
            raise ArchiveError("卡组字段无效")
        if deck["isSystemDeck"]:
            system_deck_count += 1
        else:
            normalized_name = name.strip().casefold()
            if normalized_name in deck_names:
                raise ArchiveError("存在重复的卡组名称")
            deck_names.add(normalized_name)
    if system_deck_count != 1:
        raise ArchiveError("必须包含且只能包含一个未分类卡组")

    card_ids: set[str] = set()
    for card in cards:
        if not isinstance(card, dict):
            raise ArchiveError("卡片记录无效")
        card_id = _identifier(card.get("id"), "card.id")
        if card_id in card_ids:
            raise ArchiveError("存在重复的卡片标识")
        card_ids.add(card_id)
        if not isinstance(card.get("question"), str) or not card["question"].strip():
            raise ArchiveError("卡片问题不能为空")
        if not isinstance(card.get("answer"), str) or not card["answer"].strip():
            raise ArchiveError("卡片答案不能为空")
        _timestamp(card.get("createdAt"), "card.createdAt")
        _timestamp(card.get("updatedAt"), "card.updatedAt")
        _timestamp(card.get("placementUpdatedAt"), "card.placementUpdatedAt")
        _optional_timestamp(card.get("lastReviewedAt"), "card.lastReviewedAt")
        _optional_timestamp(card.get("favoriteUpdatedAt"), "card.favoriteUpdatedAt")
        if card.get("isFavorite") is not None and not isinstance(card.get("isFavorite"), bool):
            raise ArchiveError("卡片收藏状态无效")
        if _identifier(card.get("deckID"), "card.deckID") not in deck_ids:
            raise ArchiveError("卡片指向不存在的卡组")

    tombstone_keys: set[tuple[str, str]] = set()
    for tombstone in tombstones:
        if not isinstance(tombstone, dict):
            raise ArchiveError("删除记录无效")
        key = _tombstone_key(tombstone)
        if key in tombstone_keys:
            raise ArchiveError("存在重复的删除记录")
        tombstone_keys.add(key)
        _timestamp(tombstone.get("deletedAt"), "tombstone.deletedAt")
        if (key[0] == "deck" and key[1] in deck_ids) or (key[0] == "card" and key[1] in card_ids):
            raise ArchiveError("删除记录与现有记录冲突")

    return archive


def _newer_optional(lhs: Any, rhs: Any) -> Any:
    if lhs is None:
        return rhs
    if rhs is None:
        return lhs
    return max(lhs, rhs)


def _merge_card(cloud: dict[str, Any], incoming: dict[str, Any]) -> dict[str, Any]:
    result = deepcopy(cloud)
    if incoming["updatedAt"] > cloud["updatedAt"]:
        result["question"] = incoming["question"]
        result["answer"] = incoming["answer"]
        result["updatedAt"] = incoming["updatedAt"]
    if incoming["placementUpdatedAt"] > cloud["placementUpdatedAt"]:
        result["deckID"] = incoming["deckID"]
        result["placementUpdatedAt"] = incoming["placementUpdatedAt"]
    result["lastReviewedAt"] = _newer_optional(
        cloud.get("lastReviewedAt"), incoming.get("lastReviewedAt")
    )
    incoming_favorite_date = incoming.get("favoriteUpdatedAt")
    cloud_favorite_date = cloud.get("favoriteUpdatedAt")
    if (
        incoming.get("isFavorite") is not None
        and incoming_favorite_date is not None
        and (cloud_favorite_date is None or incoming_favorite_date > cloud_favorite_date)
    ):
        result["isFavorite"] = incoming["isFavorite"]
        result["favoriteUpdatedAt"] = incoming_favorite_date
    return result


def merge_archives(cloud: dict[str, Any] | None, incoming: dict[str, Any]) -> dict[str, Any]:
    validate_archive(incoming)
    if cloud is None:
        cloud = {
            "formatVersion": 3,
            "exportedAt": incoming.get("exportedAt", time.time() * 1000),
            "decks": [],
            "cards": [],
            "tombstones": [],
        }
    else:
        validate_archive(cloud)

    cloud = deepcopy(cloud)
    incoming = deepcopy(incoming)
    cloud_system = next((deck for deck in cloud["decks"] if deck["isSystemDeck"]), None)
    incoming_system = next(deck for deck in incoming["decks"] if deck["isSystemDeck"])
    if cloud_system is None:
        cloud_system = deepcopy(incoming_system)
        cloud["decks"].append(cloud_system)

    cloud_system_id = cloud_system["id"]
    incoming_system_id = incoming_system["id"]
    for card in incoming["cards"]:
        if card["deckID"].lower() == incoming_system_id.lower():
            card["deckID"] = cloud_system_id

    tombstones: dict[tuple[str, str], dict[str, Any]] = {}
    for record in (cloud.get("tombstones") or []) + (incoming.get("tombstones") or []):
        key = _tombstone_key(record)
        current = tombstones.get(key)
        if current is None or record["deletedAt"] > current["deletedAt"]:
            tombstones[key] = deepcopy(record)
    deleted_decks = {key[1]: value for key, value in tombstones.items() if key[0] == "deck"}
    deleted_cards = {key[1] for key in tombstones if key[0] == "card"}

    decks = {deck["id"].lower(): deepcopy(deck) for deck in cloud["decks"]}
    for deck in incoming["decks"]:
        deck_id = deck["id"].lower()
        if deck["isSystemDeck"] or deck_id in deleted_decks:
            continue
        current = decks.get(deck_id)
        if current is None or deck["updatedAt"] > current["updatedAt"]:
            decks[deck_id] = deepcopy(deck)
    decks = {
        deck_id: deck
        for deck_id, deck in decks.items()
        if deck["isSystemDeck"] or deck_id not in deleted_decks
    }

    cards = {card["id"].lower(): deepcopy(card) for card in cloud["cards"]}
    for card in incoming["cards"]:
        card_id = card["id"].lower()
        if card_id in deleted_cards:
            continue
        current = cards.get(card_id)
        cards[card_id] = deepcopy(card) if current is None else _merge_card(current, card)
    cards = {card_id: card for card_id, card in cards.items() if card_id not in deleted_cards}

    live_deck_ids = set(decks)
    for card in cards.values():
        deck_id = card["deckID"].lower()
        if deck_id not in live_deck_ids:
            deletion = deleted_decks.get(deck_id)
            if deletion is None:
                raise ArchiveError("合并后有卡片指向不存在的卡组")
            card["deckID"] = cloud_system_id
            card["placementUpdatedAt"] = max(
                card["placementUpdatedAt"], deletion["deletedAt"]
            )

    result = {
        "formatVersion": 3,
        "exportedAt": time.time() * 1000,
        "decks": sorted(
            decks.values(), key=lambda deck: (deck["sortOrder"], deck["id"].lower())
        ),
        "cards": sorted(cards.values(), key=lambda card: card["id"].lower()),
        "tombstones": sorted(
            tombstones.values(),
            key=lambda record: (record["entityKind"], record["recordID"].lower()),
        ),
    }
    return validate_archive(result)


def load_archive() -> dict[str, Any] | None:
    if not DATA_PATH.exists():
        return None
    with DATA_PATH.open("r", encoding="utf-8") as handle:
        return validate_archive(json.load(handle))


def save_archive(archive: dict[str, Any]) -> None:
    DATA_PATH.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary_name = tempfile.mkstemp(
        prefix="library-", suffix=".tmp", dir=DATA_PATH.parent
    )
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            json.dump(archive, handle, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary_name, DATA_PATH)
    finally:
        if os.path.exists(temporary_name):
            os.unlink(temporary_name)


class SyncHandler(BaseHTTPRequestHandler):
    server_version = "MnemeSync/1"

    def do_GET(self) -> None:
        if self.path != "/health":
            self._json_response(404, {"error": "接口不存在"})
            return
        self._json_response(200, {"status": "ok"})

    def do_POST(self) -> None:
        if self.path != "/v1/sync":
            self._json_response(404, {"error": "接口不存在"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self._json_response(400, {"error": "Content-Length 无效"})
            return
        if length <= 0 or length > MAX_BODY_BYTES:
            self._json_response(413, {"error": "资料库为空或超过 16 MB"})
            return
        try:
            incoming = json.loads(self.rfile.read(length).decode("utf-8"))
            with STORE_LOCK:
                merged = merge_archives(load_archive(), incoming)
                save_archive(merged)
            self._json_response(200, merged)
        except (ArchiveError, json.JSONDecodeError, UnicodeDecodeError) as error:
            self._json_response(400, {"error": str(error)})
        except Exception:
            self.log_error("同步请求处理失败")
            self._json_response(500, {"error": "服务器内部错误"})

    def _json_response(self, status: int, payload: dict[str, Any]) -> None:
        body = json.dumps(payload, ensure_ascii=False, sort_keys=True).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)


def main() -> None:
    server = ThreadingHTTPServer((HOST, PORT), SyncHandler)
    print(f"Mneme sync listening on {HOST}:{PORT}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
