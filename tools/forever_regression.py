"""Collect independent, resumable regression evidence for the exact Forever archive."""

from __future__ import annotations

import argparse
from collections import Counter
from csv import DictReader
import hashlib
from itertools import product
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

from tests import forever_defense_publications as defense_publications
from tools.forever_coverage_vm import build, digest
from tools import forever_capture_publications as captured_table
from tools import forever_open_inspector_model as open_inspector
from tools import forever_ring_history_model as ring_history
from tools import forever_wishlist_acquisition_model as wishlist_acquisition
from tools import forever_wishlist_ring_model as wishlist_ring
from tools.project import ROOT, lua_value, write_text

TOC = "BigBiSList_Camelot.toc"
PACKAGE_ROOT = "BigBiSList"
PENDING_UI = (
    "Crossing Compare purposes, alternative reference copies, equipment groups and origins beyond By Slot and My Gear",
    "Settings sections, persistent collections, Gear Guide activities, other My Gear outfits and states, and Wishlist filters",
    "Native bags and bank, live and cached Baganator, tooltips, badges, corner competitors and context menus",
    "Crossing saved focus and scroll with combat, cache history, interrupted requests and failed facts",
    "Recycled controls and alternate event orderings across the connected model and external hosts",
    "Additional Auction House tabs, searches, payouts, listing sets and event histories across the addon workspace",
)
CONNECTED_DRIVER = ROOT / "tests/replay_forever_connected.lua"
CONNECTED_SECTIONS = {"appearance": "appearance", "tooltips": "tooltips", "hidden": "hidden", "highlights": "gearhighlights"}
CONNECTED_ACTIONS = {
    "L": ("available", "wishlist", "gear", "leveling", "settings", "inspect", "compare", "focus", "star", "back"),
    "W": ("list", "gear", "settings", "inspect", "compare", "star", "back"),
    # Wishlist Details (Y), row-menu Compare (M) and Details Compare (Z) require a saved row.
    "Y": ("back", "compare"), "M": ("back",), "Z": ("back",),
    "G": ("list", "wishlist", "back"), "D": ("endgame",),
    "I": ("back", "compare", "star"), "X": ("back",), "C": ("back",), "F": ("back",),
    "S": (*CONNECTED_SECTIONS, "back", "list"), "T": (*CONNECTED_SECTIONS, "back", "list"),
}
GUIDE_PREREQUISITE_CARDS = ROOT / "tests/replay_forever_guide_prerequisite_cards.lua"
HIDDEN_FILTERS = ROOT / "tests/replay_forever_hidden_filters.lua"
HIDDEN_FILTER_STATES = tuple(f"{pane}{flags:03b}" for pane in "LH" for flags in range(8))
HIDDEN_FILTER_ACTIONS = ("settings", "back", "available", "clear", "hide", "restore", "undo", "expire", "matchingFact", "otherFact")
ADAPTIVE_HIDDEN = ROOT / "tests/replay_forever_adaptive_hidden.lua"
SETTINGS_ROUTES = ROOT / "tests/replay_forever_settings_routes.lua"
NATIVE_SCROLL_DRIVER = ROOT / "tests/forever_native_scroll.lua"
SETTINGS_SECTIONS = {"appearance": "A", "tooltips": "T", "hidden": "H", "highlights": "G"}
SETTINGS_ROUTE_STATES = tuple(f"{pane}{section}{flag}{scroll}" for pane in "SW" for section in "AGHT" for flag in "01"
                              for scroll in ("01" if pane == "S" and section in "GT" else "0"))
SETTINGS_ROUTE_ACTIONS = ("settings", "back", *SETTINGS_SECTIONS, "toggle", "bottom", "top")
FACET_ROUTE_DRIVER = ROOT / "tests/replay_forever_facet_routes.lua"
FACET_ROUTE_STATES = tuple(f"{pane}{flags:03b}" for pane in "CDSZ" for flags in range(8))
FACET_ROUTE_ACTIONS = ("drawer", "source", "zone", "outside", "crafted", "dungeon", "spire",
                       "clearSource", "clearZone", "removeCrafted", "removeDungeon", "removeZone",
                       "clearAll", "drawerClear")
ACQUISITION_DETAIL_STATES = tuple(f"{pane}{flags:02b}" for pane in "abABXYpqPQUV" for flags in range(4))
ACQUISITION_DETAIL_ACTIONS = ("lionheart", "stalwart", "routes", "compare", "close", "settings", "back")
HEAD_COMPARE_SORT_ACTIONS = ("list", "gear", "compare", "recommended", "owned", "all", "guideOrder", "itemName",
                             "change", "back")
HEAD_COMPARE_OWNED_SORT_ACTIONS = (*HEAD_COMPARE_SORT_ACTIONS, "sourceName", "ownedState", "guideHeading",
                                  "itemHeading", "changeHeading", "sourceHeading", "ownedHeading")
WISHLIST = ROOT / "tests/replay_forever_wishlist.lua"
WISHLIST_STATES = tuple(f"{pane}{saved}{undo}"
                        for pane in ("list", "wishlist", "settings-list", "settings-wishlist")
                        for saved in "-+" for undo in "-u")
WISHLIST_ACTIONS = ("list", "wishlist", "settings", "back", "star", "menu", "undo", "expire", "browse")
SHARED_BROKER = ROOT / "tests/replay_forever_shared_broker.lua"
MINIMAP_SETTINGS = ROOT / "tests/replay_forever_minimap_settings.lua"
NATIVE_BANK_TOOLTIP = ROOT / "tests/replay_forever_native_bank_tooltip.lua"
NATIVE_BANK_TOOLTIP_SETTINGS = ROOT / "tests/replay_forever_native_bank_tooltip_settings.lua"
NATIVE_BANK_TOOLTIP_SETTINGS_STATES = tuple(pane + toggle + position + item
                                           for pane in "WT" for toggle in "10" for position in "HL" for item in "AB")
NATIVE_BANK_TOOLTIP_SETTINGS_ACTIONS = ("settings", "back", "toggle", "hover", "leave", "replace", "unrelated")
PINNED_TOOLTIP_REFRESH = ROOT / "tests/forever_pinned_tooltip_refresh.lua"
NATIVE_BANK_WISHLIST = ROOT / "tests/replay_forever_native_bank_wishlist.lua"
NATIVE_BANK_WISHLIST_ACTIONS = ("settings", "back", "openBank", "closeBank", "changeSlot", "restrict", "recover", "duplicate")
NATIVE_BANK_WISHLIST_STATES = tuple(
    pane + visibility + read + physical + saved + dirty
    for pane in "WT" for visibility in "CO" for read in "RF" for physical in "AB" for saved in "AB"
    if read == "F" or physical == saved
    for dirty in ("01" if pane == "T" else ("",))
)
WISHLIST_STORAGE = ROOT / "tests/replay_forever_wishlist_storage.lua"
WISHLIST_NATIVE_BAG = ROOT / "tests/forever_wishlist_native_bag.lua"
WISHLIST_STORAGE_STATES = tuple(pane + relevance + owned + dirty
                                for pane in "LWMST" for relevance in "asc" for owned in "01"
                                for dirty in ("01" if pane == "T" else ("",)))
WISHLIST_STORAGE_ACTIONS = ("list", "wishlist", "settings", "back", "menu", "dismiss", "all", "spec", "class",
                            "take", "remove", "duplicate")
AMMO_COMPARE = ROOT / "tests/replay_forever_ammo_compare.lua"
AMMO_COMPARE_STATES = ("list", "details", "unselected", "razor", "doomshot")
AMMO_COMPARE_ACTIONS = ("details", "close", "compare", "back", "previousPhase", "nextPhase",
                        "dropdownRazor", "dropdownDoomshot", "menuRazor", "menuDoomshot")
MY_GEAR_SLOTS = ROOT / "tests/replay_forever_my_gear_slots.lua"
SAVED_GEAR_SHAPE = ROOT / "tests/replay_forever_saved_gear_shape.lua"
MY_GEAR_KEYS = ("Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet",
               "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "OffHand", "Ranged")
MY_GEAR_STATES = tuple(pane + slot for slot in MY_GEAR_KEYS for pane in "GS")
MY_GEAR_ACTIONS = (*(f"select-{slot}" for slot in MY_GEAR_KEYS), "settings", "back")
MY_GEAR_FIXTURES = tuple(ROOT / "tests" / "fixtures" / name for name in ("forever_ret59_gear.lua", "forever_level56_gear.lua"))
PHASE_RANKINGS = ROOT / "tests/replay_forever_phase_rankings.lua"
PHASE_RANKING_STATES = tuple(f"{pane}{flag}{cache}" for cache in "xy" for pane in "pbPB" + cache.upper() for flag in "01") + tuple(
    f"P1{cell}{cache}" for cache in "xy" for cell in range(3, 9))
PHASE_RANKING_ACTIONS = ("rankedRing", "unlistedRing", "toggle", "compare", "back", "close", "leave",
                         *(f"hover{cell}" for cell in range(3, 9)))
SELECTED_SLOT_HEADERS = '        if shortlist and (trim(filters.search) == "" or #rows == 0 and next(filters.slots or {})) then'
ITEM_MENU_STATES = tuple("LABWMXYZ")
ITEM_MENU_ACTIONS = ("list", "wishlist", "lionheart", "stalwart", "outside", "buttonUp", "compare", "back")
RING_MENU_ACTIONS = ("list", "gear", "compare", "referenceMenu", "purposeMenu", "ownershipMenu", "outside",
                     "first", "second", "survival", "threat", "recommended", "owned", "all", "back")
AVAILABILITY_LIFECYCLE = ROOT / "tests/replay_forever_available_lifecycle.lua"
AVAILABILITY_OVERLAYS = ROOT / "tests/replay_forever_availability_overlays.lua"
AVAILABILITY_OVERLAY_ACTIONS = {
    pane + phase: ("compare", "settings", "back", "match", "fail", "timeout", "other", "duplicate")
    + (("equip",) if pane == "L" else ())
    for pane in "LCST" for phase in "PRF"
}
NATIVE_ESCAPE_DRIVER = ROOT / "tests/forever_native_escape.lua"
NATIVE_SLOT_ESCAPE = ROOT / "tests/replay_forever_slot_escape.lua"
GUIDE_REFERENCE = ROOT / "tests/replay_forever_guide_reference.lua"
GUIDE_ITEM_MENU = ROOT / "tests/replay_forever_guide_item_menu.lua"
WISHLIST_COMPARE_SETTINGS = ROOT / "tests/replay_forever_wishlist_compare_settings.lua"
WISHLIST_RING = ROOT / "tests/replay_forever_wishlist_ring.lua"
WISHLIST_INSPECTOR = ROOT / "tests/replay_forever_wishlist_inspector.lua"
RING_INSPECTOR_BRIDGE = ROOT / "tests/forever_ring_inspector_bridge.lua"
OPEN_INSPECTOR_ROUTES = ROOT / "tests/replay_forever_open_inspector_routes.lua"
RING_HISTORY_CONTROLS = ("return", "delayed", "unvisited")
RING_WISHLIST_RETURN_ORIGINS = ("WXSAR", "WXSBR", "WXTAR", "WXTBR")
RING_INSPECTOR_CASES = (
    ("remembered", ("memory", "Finger1", "survival", "owned", "-")),
    ("previous-purpose", ("memory", "Finger1", "threat", "owned", "-")),
    ("unvisited", ("empty", "Finger1", "threat", "all", "-")),
    ("pending-search", ("memory", "Finger0", "threat", "owned", "delay-search")),
    ("failed-search", ("memory", "Finger1", "threat", "all", "fail-search")),
    ("departed-search", ("memory", "Finger1", "threat", "owned", "leave-search")),
)
WISHLIST_SORT = ROOT / "tests/replay_forever_wishlist_sort.lua"
WISHLIST_ACQUISITION = ROOT / "tests/replay_forever_wishlist_acquisition.lua"
WISHLIST_SORT_OWNERSHIP = ROOT / "tests/replay_forever_wishlist_sort_ownership.lua"
WISHLIST_SORT_ORDERS = {
    "priority": {"asc": "18718,12640,22253,22334", "desc": "22334,22253,12640,18718"},
    "item": {"asc": "22334,18718,12640,22253", "desc": "22253,12640,18718,22334"},
    "slot": {"asc": "18718,12640,22334,22253", "desc": "22253,22334,18718,12640"},
    "source": {"asc": "12640,22334,18718,22253", "desc": "22334,18718,22253,12640"},
    "location": {"asc": "12640,18718,22253,22334", "desc": "22334,22253,18718,12640"},
    "owned": {"asc": "18718,12640,22253,22334", "desc": "22334,18718,12640,22253"},
    "best_upgrade": {"asc": "18718,12640,22253,22334", "desc": "18718,12640,22253,22334"},
}
WISHLIST_SORT_HEADINGS = {"itemHeading": "item", "sourceHeading": "source", "ownedHeading": "owned"}
WISHLIST_SORT_ACTIONS = ("menu", "dismiss", "settings", "back", "direction", *WISHLIST_SORT_HEADINGS, *WISHLIST_SORT_ORDERS)
WISHLIST_COMPARE_SETTINGS_ACTIONS = ("details", "close", "menu", "dismiss", "compareDetails", "compareMenu", "settings", "back")
WISHLIST_COMPARE_SETTINGS_EDGES = {
    "W": {"details": "D", "menu": "WM", "settings": "WS"},
    "D": {"details": "D", "close": "W", "menu": "DM", "compareDetails": "Y", "settings": "DS"},
    "WM": {"dismiss": "W", "compareMenu": "X", "settings": "WS"},
    "DM": {"dismiss": "D", "compareMenu": "Z", "settings": "DS"},
    "X": {"back": "W", "settings": "XS"},
    "Y": {"back": "D", "settings": "YS"},
    "Z": {"back": "D", "settings": "ZS"},
    "WS": {"back": "W", "settings": "WS"},
    "DS": {"back": "D", "settings": "DS"},
    "XS": {"back": "X", "settings": "XS"},
    "YS": {"back": "Y", "settings": "YS"},
    "ZS": {"back": "Z", "settings": "ZS"},
}
GUIDE_COMPARE_SETTINGS = ROOT / "tests/replay_forever_guide_compare_settings.lua"
GUIDE_COMPARE_SETTINGS_ACTIONS = ("item-menu", "compare", "ownership-menu", "all", "owned", "outside", "settings", "return", "guide")
GUIDE_COMPARE_SETTINGS_EDGES = {
    "G": {"item-menu": "GM", "settings": "GS"},
    "GM": {"item-menu": "GM", "compare": "A", "outside": "G", "settings": "GS"},
    "GS": {"settings": "GS", "return": "G"},
    "A": {"ownership-menu": "AM", "settings": "AS", "guide": "G"},
    "AM": {"ownership-menu": "A", "all": "A", "owned": "O", "outside": "A", "settings": "AS", "guide": "G"},
    "AS": {"settings": "AS", "return": "A"},
    "O": {"ownership-menu": "OM", "settings": "OS", "guide": "G"},
    "OM": {"ownership-menu": "O", "all": "A", "owned": "O", "outside": "O", "settings": "OS", "guide": "G"},
    "OS": {"settings": "OS", "return": "O"},
}
GUIDE_SELLER_SEARCH = ROOT / "tests/replay_forever_guide_seller_search.lua"
REPORTED_SELLERS = ROOT / "tests/replay_forever_reported_sellers.lua"
GUIDE_SELLER_ACTIONS = ("searchA", "searchB", "inspect", "settings", "back")
GUIDE_SELLER_DESTINATIONS = {
    "AE": ("AE", "BE", "AD", "SAE", None),
    "AD": ("AD", "BE", "AD", "SAD", None),
    "BE": ("AE", "BE", "BD", "SBE", None),
    "BD": ("AE", "BD", "BD", "SBD", None),
    "SAE": (None, None, None, "SAE", "AE"),
    "SAD": (None, None, None, "SAD", "AD"),
    "SBE": (None, None, None, "SBE", "BE"),
    "SBD": (None, None, None, "SBD", "BD"),
}
CARRIED_VARIANT = ROOT / "tests/replay_forever_owned_variant_recovery.lua"
GUIDE_REFERENCE_ACTIONS = {
    "G": ("find", "settings"),
    "R": ("gear", "picker", "compare", "settings"),
    "P": ("gear", "picker", "escape", "compare", "settings"),
    "C": ("back", "settings"),
    "SG": ("back",),
    "SR": ("back",),
    "SC": ("back",),
}
ADAPTIVE_SORT = ROOT / "tests/replay_forever_adaptive_sort.lua"
TRANSITION_WALK = ROOT / "tests/forever_transition_walk.lua"
PLAN28_BROWSE = ROOT / "tests/replay_forever_spec_priorities.lua"
PLAN28_ROUTES = ROOT / "tests/replay_forever_plan28_routes.lua"
PLAN28_DISPLAY = ROOT / "tests/fixtures/forever_plan28_display.lua"
PLAN28_ROUTE_ACTIONS = ("top-three", "spec-guide", "slot-filter", "clear-filter")
PLAN28_DUNGEON_ACTIONS = ("by-slot", "dungeons", "dungeon-details", "back")
PLAN28_MODE_ACTIONS = ("endgame", "leveling", "top-three")
PLAN28_ROUTE_CASES = (
    ("pre-raid", "endgame", "ordered-routes", "R111"),
    ("leveling", "leveling", "ordered-routes", "S111"),
    ("mode-switch", "endgame", "ordered-modes", "E10"),
)
AVAILABILITY_ACTIONS = ("available", "drawer", "worse", "clearWorse", "clearAll", "match", "fail",
                        "timeout", "other", "late", "equip")
BAGANATOR_BANK_EVENTS = ROOT / "tests/replay_forever_bank_host_events.lua"
BAGANATOR_SKIN_ROUTES = ROOT / "tests/replay_forever_baganator_skin.lua"
BAGANATOR_SKIN_STATES = tuple(skin + bags + combat for skin in "AB" for bags in "01" for combat in "01")
BAGANATOR_SKIN_ACTIONS = ("skinA", "skinB", "bags", "combat", "peace")
NATIVE_LEVEL = ROOT / "tests/replay_forever_native_level.lua"
NATIVE_DRUID_RELIC = ROOT / "tests/forever_native_druid_relic.lua"
NATIVE_LEVELING_TOOLTIPS = ROOT / "tests/forever_native_leveling_tooltips.lua"
NATIVE_ITEM_EVENTS = ROOT / "tests/forever_native_item_events.lua"
NATIVE_DEFENSE = ROOT / "tests/replay_forever_native_defense.lua"
NATIVE_DEFENSE_BUDGET = ROOT / "tests/forever_defense_budget.lua"
NATIVE_DEFENSE_STATES = ("L", "H", "U", "UL", "UH")
NATIVE_DEFENSE_ACTIONS = ("apply439", "apply440", "restrict", "stage439", "stage440", "skills", "wait")
DEFENSE_WORKSPACE_STATES = tuple(pane + defense for pane in "clsx" for defense in NATIVE_DEFENSE_STATES)
DEFENSE_WORKSPACE_ACTIONS = (*NATIVE_DEFENSE_ACTIONS, "window", "settings", "back", "skillsBack", "backSkills")
NATIVE_RECIPE = ROOT / "tests/replay_forever_native_recipe.lua"
NATIVE_SPELLBOOK = ROOT / "tests/replay_forever_native_spellbook.lua"
NATIVE_SPELLBOOK_DRIVER = ROOT / "tests/forever_native_spellbook.lua"
NATIVE_SPELLBOOK_STATES = tuple(f"{surface}{panel}{rank}{remembered}"
                                for surface in "LGAB" for panel in "ch" for rank in "01"
                                for remembered in ("01" if surface in "AB" else ("",)))
NATIVE_SPELLBOOK_ACTIONS = ("list", "gear", "settings", "back", "spellbook", "rank", "duplicate")
NATIVE_BAG_BUTTONS = ROOT / "tests/forever_bag_buttons.lua"
NATIVE_TALENT_ROUTES = ROOT / "tests/replay_forever_native_talent_routes.lua"
NATIVE_TALENT_STATES = tuple(f"{spec}{pane}" for spec in "RP" for pane in ("L", "G", "A0", "A1", "B0", "B1"))
NATIVE_TALENT_ACTIONS = ("list", "gear", "settings", "back", "talent", "points", "sameTalent", "samePoints")
NATIVE_TALENT_CONFIGURATION = ("config", "sameConfig", "trait", "otherTrait")
NATIVE_TALENT_DRIVER = ROOT / "tests/forever_native_talent_config.lua"
NATIVE_MERCHANT_ROUTES = ROOT / "tests/replay_forever_native_merchant_routes.lua"
NATIVE_MERCHANT_STATES = tuple(panel + window for panel in ("C", "P0", "P1", "Q0", "Q1", "A0", "A1", "B0", "B1")
                               for window in "co")
NATIVE_MERCHANT_ACTIONS = ("open", "close", "prev", "next", "offers", "buyback", "hover", "leave", "refresh", "list")
NATIVE_QUEST_ROUTES = ROOT / "tests/replay_forever_native_quest_routes.lua"
NATIVE_QUEST_FACTS = ROOT / "tests/forever_native_quest_facts.lua"
NATIVE_PROFESSIONS = ROOT / "tests/replay_forever_native_professions.lua"
NATIVE_PROFESSION_SETTINGS = ROOT / "tests/forever_native_profession_settings.lua"
NATIVE_CRAFTED_TOOLTIP = ROOT / "tests/forever_native_crafted_tooltip.lua"
NATIVE_PROFESSION_STATES = tuple(f"{native}{addon}{enabled}" for native in "CB" for addon in "LS" for enabled in "01")
NATIVE_PROFESSION_ACTIONS = ("overview", "craft", "settings", "settingsCommand", "back", "toggle")
NATIVE_CHAT = ROOT / "tests/forever_native_chat.lua"
NATIVE_QUEST_STATES = ("C00c", "C00o") + tuple(f"{quest}{choice}{hover}{window}" for quest in "AB"
                                              for choice in "012" for hover in "01" for window in "co")
NATIVE_QUEST_ACTIONS = ("offerA", "offerB", "finish", "choose1", "choose2", "claim", "hover", "leave", "refresh", "list")
NATIVE_TRADE_ROUTES = ROOT / "tests/replay_forever_native_trade_routes.lua"
NATIVE_TRADE_STATES = ("C", "E0", "E1", "G0", "G1", "G2", "L0", "L1")
NATIVE_TRADE_ACTIONS = ("open", "close", "cancel", "gear", "cloth", "remove", "hover", "leave", "update")
NATIVE_MAIL_ROUTES = ROOT / "tests/replay_forever_native_mail_routes.lua"
NATIVE_MAIL_STATES = ("C", "I", "G0", "G1", "G2", "L0", "L1")
NATIVE_MAIL_ACTIONS = ("open", "close", "gear", "cloth", "hover", "leave", "update")
LAUNCHER = ROOT / "tests/replay_forever_launcher.lua"
LAUNCHER_ACTIONS = ("settings-command", "config-command", "slash", "left", "right", "list", "gear",
                    "settings", "back", "icon")
LAUNCHER_STATES = tuple(f"{tab}{pane}{opened}{icon}" for tab in "LG" for pane in "WS"
                        for opened in "01" for icon in "01")
LAUNCHER_POSITION_ACTIONS = (*LAUNCHER_ACTIONS, "dragEast", "dragWest", "hover")
LAUNCHER_POSITION_STATES = tuple(state + position for state in LAUNCHER_STATES for position in "EW")
NATIVE_LOOT_ROUTES = ROOT / "tests/replay_forever_native_loot_routes.lua"
NATIVE_LOOT_STATES = ("C", "G0", "G1", "L0", "L1", "E")
NATIVE_LOOT_ACTIONS = ("open", "escape", "gear", "cloth", "hover", "leave", "take")
NATIVE_AUCTION_ROUTES = ROOT / "tests/replay_forever_native_auction_routes.lua"
NATIVE_AUCTION_PAIRS = ROOT / "tests/replay_forever_native_auction_pairs.lua"
NATIVE_AUCTION_TABS = ROOT / "tests/replay_forever_native_auction_tabs.lua"
AUCTION_WORKSPACES = ROOT / "tests/replay_forever_auction_workspaces.lua"
NATIVE_AUCTION_STATES = ("C", "B", "P", "E", "A0", "A1", "S0", "S1", "U0", "U1")
NATIVE_AUCTION_ACTIONS = ("open", "close", "browse", "back", "pending", "empty", "add", "owned", "unreadable",
                          "hover", "leave", "duplicate")
NATIVE_GROUP_LOOT_ROUTES = ROOT / "tests/replay_forever_native_group_loot_routes.lua"
NATIVE_GROUP_LOOT_STATES = ("C", "G0", "G1", "F0", "F1", "D0", "D1", "L0", "L1")
NATIVE_GROUP_LOOT_ACTIONS = ("gear", "linkless", "ineligible", "cloth", "hover", "leave", "need", "greed", "pass",
                             "cancel", "cancelAll", "unrelated")
NATIVE_GROUP_LOOT_QUEUE = ROOT / "tests/replay_forever_group_loot_queue.lua"
NATIVE_GROUP_LOOT_QUEUE_STATES = ("E", "P0", "P1", "Q0", "Q1", "W0", "W1", "R0", "R1", "T")
NATIVE_GROUP_LOOT_QUEUE_ACTIONS = ("fill", "queue", "cancelWaiting", "cancelFront", "clear", "hover", "leave", "unrelated")
NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT = "54f86ff5bfd687956cfc3585770224eed2a6a509cef28d8684d79167d952e718"
GUIDE_DETAILS_PACKAGE_FINGERPRINT = "0b140e069bdd86bf4fdb07ad35baf3511067524e9a7a4eda5465f46a149348f7"
CACHED_BADGE_ALIAS_PACKAGE_FINGERPRINT = "fb7b118a1bd2c9a263c8ccff57e4b680e481cb82b1919a51d60828967d8ddd15"
SAVED_ROUTE_PACKAGE_FINGERPRINT = "2d4591749f511b82d06db2c9efdfd882e359c14274f24a8ad32d11eb5f4e39c8"
WISHLIST_TAB_PACKAGE_FINGERPRINT = "2a3ba4951bad4c90d156a0c92b90edfb8ab761a129bf1c526c43abbda8db9fb7"
OPEN_INSPECTOR_PACKAGE_FINGERPRINT = "5b4ce88232c4060d26a91453b6a1f7bcc96fb455c8a8f38518b2b3a44e0ff410"
APPLIED_LEVEL_TOOLTIP_PACKAGE_FINGERPRINT = "8a22a42c427884afbd1421bfbcdd8d14b1d75ad16897af412c12bc88c81f3665"
RING_INSPECTOR_PACKAGE_FINGERPRINT = "3db601be7f0ab552306b2cfd55dceb48368c8fcf201c74f0bbadcd7732d42de8"
RING_COMPARE_RETURN_PACKAGE_FINGERPRINT = "b9deb504196dafa980485c9064d2cae5e49b08729d00d840b93edd328b2bb95d"
WISHLIST_FACET_PACKAGE_FINGERPRINT = "c4902ffcf9999c752588f6e1c8bfc4452587ac5446a192834ba1d7fb8551ff95"
# The later packages preserve the reviewed workspace, tooltip callers and Guide startup checks.
WISHLIST_TAB_RETURN_LAYOUT_FINGERPRINTS = {
    "dbead7b4cbe089569432e3c4dbd374e00d83d2e5f9496e134fda93d57045319f",
    "4614b4d1f36efb13ac16c2d955ad8694e17a6c1218ab1f0eec04ac42472baad3",
    "12d569d259269988723ef9521f9eace9f5eaf52511c62f5a6f6aa1136d6db7db",
}
OPEN_INSPECTOR_LAYOUT_FINGERPRINTS = {
    OPEN_INSPECTOR_PACKAGE_FINGERPRINT, APPLIED_LEVEL_TOOLTIP_PACKAGE_FINGERPRINT, RING_INSPECTOR_PACKAGE_FINGERPRINT,
    RING_COMPARE_RETURN_PACKAGE_FINGERPRINT, WISHLIST_FACET_PACKAGE_FINGERPRINT, *WISHLIST_TAB_RETURN_LAYOUT_FINGERPRINTS,
}
WISHLIST_TAB_FINGERPRINTS = {WISHLIST_TAB_PACKAGE_FINGERPRINT, *OPEN_INSPECTOR_LAYOUT_FINGERPRINTS}
HIDDEN_COLLECTION_PACKAGE_FINGERPRINTS = {
    "90529bad2a767f67b58719d9b2b0e0d6450848c25162fb6b27e38104013ed6b9",
    "308666b15e36edd3b7f62c6dbf660f3c0ec4762553e8a1e8b63797eeac82ef84",
    # Both follow-ups retain the earlier proof sites.
    "de7f196820777387f23e1736a2fe09e7cd47b7bcfcc67bf309bb4b5a4dfe7d4d",
    CACHED_BADGE_ALIAS_PACKAGE_FINGERPRINT,
    SAVED_ROUTE_PACKAGE_FINGERPRINT,
    *WISHLIST_TAB_FINGERPRINTS,
}
DETAILS_LAYOUT_FINGERPRINTS = {GUIDE_DETAILS_PACKAGE_FINGERPRINT, *HIDDEN_COLLECTION_PACKAGE_FINGERPRINTS}
NATIVE_TOOLTIP_DRIVER = ROOT / "tests/forever_native_tooltip.lua"
DROPDOWN_DRIVER = ROOT / "tests" / "lua_dropdown_client.lua"


def git(*args: str) -> bytes:
    return subprocess.check_output(["git", "-C", ROOT, *args])


def dump(path: Path, data) -> None:
    write_text(path, json.dumps(data, sort_keys=True, indent=2) + "\n")


def safe_path(value: str) -> str:
    name = value.replace("\\", "/")
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts or path.as_posix() != name or ":" in name:
        raise ValueError(f"Invalid package path {value!r}")
    return name


def package_inventory(commit: str) -> tuple[list[str], list[str]]:
    toc = git("show", f"{commit}:{TOC}").decode("utf-8")
    entries = [safe_path(line) for raw in toc.splitlines() if (line := raw.strip()) and not line.startswith("#")]
    if not entries or len(set(entries)) != len(entries) or any(not path.endswith(".lua") for path in entries):
        raise ValueError("Review Forever TOC load order and support any new runtime entry types explicitly")
    icon = re.search(r"^## IconTexture:\s*Interface\\AddOns\\BigBiSList\\(.+)$", toc, re.MULTILINE)
    icon_paths = {safe_path(icon.group(1).strip())} if icon else set()
    asset_paths = git("ls-tree", "-r", "--name-only", "-z", commit, "--", "assets").decode().strip("\0").split("\0")
    return entries, sorted({TOC, *entries, *icon_paths, *(safe_path(path) for path in asset_paths if path)})


def create_archive(archive: Path, commit: str, files: list[str]) -> None:
    with tempfile.TemporaryDirectory(dir=archive.parent) as temp:
        temporary = Path(temp) / archive.name
        with zipfile.ZipFile(temporary, "w") as package:
            for name in files:
                info = zipfile.ZipInfo(f"{PACKAGE_ROOT}/{name}")
                info.compress_type = zipfile.ZIP_DEFLATED
                package.writestr(info, git("show", f"{commit}:{name}"))
        temporary.replace(archive)


def verified_package(out: Path, commit: str, provided: Path | None):
    order, files = package_inventory(commit)
    archive = provided if provided else out / "BigBiSList-forever.zip"
    if not archive.is_file():
        if provided:
            raise ValueError("The specified Forever archive does not exist")
        create_archive(archive, commit, files)
    package_sha256 = digest(archive)
    target = out / "archives" / package_sha256 / PACKAGE_ROOT
    meta_path = target.parent / "package.json"
    expected = {f"{PACKAGE_ROOT}/{name}" for name in files}
    if not meta_path.exists():
        target.mkdir(parents=True, exist_ok=True)
        member_hashes = {}
        with zipfile.ZipFile(archive) as package:
            if set(package.namelist()) != expected or len(package.namelist()) != len(files):
                raise ValueError("Archive membership differs from the Forever TOC and Git assets")
            for name in files:
                data = package.read(f"{PACKAGE_ROOT}/{name}")
                if data != git("show", f"{commit}:{name}"):
                    raise ValueError(f"The packaged {name} differs from the requested commit")
                member = target / name
                member.parent.mkdir(parents=True, exist_ok=True)
                member.write_bytes(data)
                member_hashes[name] = hashlib.sha256(data).hexdigest()
        dump(meta_path, {"commit": commit, "archive_sha256": package_sha256, "members": member_hashes, "toc_order": order})
    snapshot = json.loads(meta_path.read_text())
    if (snapshot["commit"] != commit or snapshot["archive_sha256"] != package_sha256
            or snapshot["toc_order"] != order or set(snapshot["members"]) != set(files)
            or set(p.relative_to(target).as_posix() for p in target.rglob("*") if p.is_file()) != set(files)
            or any(digest(target / name) != snapshot["members"][name] for name in files)):
        raise ValueError("The extracted package or its checkpoint differs from the selected archive")
    return target, snapshot


def run_once(out: Path, name: str, command, key, *, extra_env=None, files=(), timeout=600):
    # The shared availability fixture also supports historical standalone replays.
    # Bind its default selector to the gate's exact client and require a runtime witness.
    fixture_build = None
    if len(command) > 1 and Path(command[1]).name == "replay_forever_available_now.lua" and isinstance(key.get("client"), dict):
        fixture_build = key["client"]["build"].rsplit(".", 1)[1]
        extra_env = {**(extra_env or {}), "BBL_REPLAY_BUILD": fixture_build}
        key = {**key, "required_replay_build": fixture_build}
    # Compare in the format persisted by the receipt, including tuple-valued model inputs.
    key = json.loads(json.dumps(key))
    receipt = out / f"{name}.json"
    output = out / f"{name}.log"
    if receipt.is_file():
        try:
            record = json.loads(receipt.read_text(encoding="utf-8"))
        except ValueError:
            # A partial artifact download must not stop recovery of this case.
            receipt.unlink()
        else:
            if (isinstance(record, dict) and record.get("inputs") == key and record.get("exit") == 0
                    and isinstance(record.get("files"), dict) and output.is_file()
                    and record.get("output") == digest(output)
                    and all(path.is_file() and digest(path) == record["files"].get(path.name) for path in files)):
                return {**record, "checkpoint_reused": True}, output
    for file in files:
        file.unlink(missing_ok=True)
    environment = {name: value for name, value in {**os.environ, **(extra_env or {})}.items() if value is not None}
    with output.open("wb") as stream:
        try:
            exit_code = subprocess.run(command, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT,
                                       env=environment, timeout=timeout).returncode
        except subprocess.TimeoutExpired:
            exit_code = 124
    if exit_code == 0 and fixture_build is not None:
        with output.open(encoding="utf-8") as replay:
            witnesses = [line.rstrip("\r\n") for line in replay if line.startswith("forever-replay-build\t")]
        if witnesses != [f"forever-replay-build\t{fixture_build}"]:
            with output.open("a", encoding="utf-8") as replay:
                replay.write(f"Expected a single active replay build witness for {fixture_build}.\n")
            exit_code = 1
    record = {"inputs": key, "exit": exit_code, "output": digest(output),
              "files": {p.name: digest(p) for p in files if p.is_file()}}
    dump(receipt, record)
    return record, output


def my_gear_restore_args(runtime, build, seed, shape=None):
    source, target = (str(seed), "-") if shape else ("-", str(seed))
    mode = "reload" if shape else "seed"
    args = ["60", "Equipped", source, target, "-", "180", build, "-", "default", mode, runtime]
    if shape:
        args.extend(("-", "saved-gear-shape", shape))
    return args


def sites(path: Path):
    lines = path.read_text(encoding="utf-8").splitlines()
    if not lines or lines.pop() != "end":
        raise ValueError(f"Coverage report is incomplete: {path.name}")
    modules = set()
    values = {}
    for row in lines:
        record = row.split("\t")
        if record[0] == "module" and len(record) == 2:
            modules.add(record[1])
        elif record[0] == "site" and len(record) == 8:
            _, module, proto, pc, source_line, opcode, const, observed = record
            key = (module, int(proto), int(pc), int(source_line), opcode, int(const))
            if key in values:
                raise ValueError(f"Duplicate coverage site {key}")
            values[key] = int(observed)
        else:
            raise ValueError(f"Unexpected coverage row in {path.name}")
    if any(key[0] not in modules for key in values):
        raise ValueError("Coverage site without a module")
    return modules, values


def instruction_graph(path: Path, inventory):
    edges, reads, closures, booleans = {}, {}, {}, {}
    with path.open(encoding="utf-8") as stream:
        for row in stream:
            if row == "end\n":
                if stream.read(1):
                    raise ValueError("Unexpected data after the instruction graph")
                break
            member, ordinal, pc, opcode, first, second, *operand = row.rstrip("\n").split("\t")
            address = int(pc)
            function = member, int(ordinal)
            graph = edges.setdefault(function, {})
            if address in graph:
                raise ValueError("Duplicate instruction address in the graph")
            graph[address] = (opcode, int(first), int(second))
            if opcode == "CLOSURE":
                if len(operand) != 4 or operand[0] != "creates":
                    raise ValueError("Closure has no prototype in the instruction graph")
                child, definition = map(int, operand[1:3])
                local_name = operand[3]
                created = member, child
                if child <= function[1] or definition < 1 or created in closures:
                    raise ValueError("Invalid or repeated closure creation in the instruction graph")
                closures[created] = ((*function, address), definition, local_name)
            elif operand and operand[0] == "literal":
                if (opcode not in {"TEST", "TESTSET"} or len(operand) != 4
                        or operand[2] not in {"LOADBOOL", "LOADNIL", "LOADK"}
                        or operand[3] not in {"0", "1"} or not 0 <= int(operand[1]) < address):
                    raise ValueError("Invalid literal operand in the instruction graph")
                booleans[(*function, address)] = int(operand[1]), operand[2], int(operand[3])
            elif operand and operand[0] == "boolean":
                if opcode not in {"TEST", "TESTSET"} or len(operand) != 2 or operand[1] not in {"0", "1"}:
                    raise ValueError("Invalid Boolean operand in the instruction graph")
                booleans[(*function, address)] = int(operand[1])
            elif operand:
                flag, expected, *origins = operand
                if (flag not in {"isForever", "supportsLeveling", "ForeverGearRating"}
                        or expected not in {"0", "1"} or len(origins) not in {0, 2}):
                    raise ValueError("Invalid flag operand in the instruction graph")
                object_pc, field_pc = map(int, origins) if origins else (address - 2, address - 1)
                if not 0 <= object_pc < field_pc < address:
                    raise ValueError("Invalid flag producer addresses in the instruction graph")
                reads[(*function, address)] = flag, int(expected), object_pc, field_pc
        else:
            raise ValueError("The instruction graph is incomplete")
    for member, ordinal, pc, _, opcode, _ in inventory:
        if edges.get((member, ordinal), {}).get(pc, (None,))[0] != opcode:
            raise ValueError("The instruction graph does not match the coverage inventory")
    if closures.keys() != {function for function in edges if function[1] != 1}:
        raise ValueError("The instruction graph does not account for every nested Lua prototype")
    return edges, reads, closures, booleans


def verified_flag_reads(edges, reads):
    selected, incoming = {}, {}
    for (member, ordinal, pc), (flag, expected, object_pc, field_pc) in reads.items():
        function = member, ordinal
        graph = edges[function]
        producer = graph.get(object_pc, (None,))[0]
        markers = {"BBLSTATEMENT", "BBLCONSTANT"}
        if (graph[pc][0] not in {"TEST", "TESTSET"} or producer not in {"GETGLOBAL", "GETUPVAL"}
                or graph.get(field_pc, (None,))[0] != "GETTABLE"
                or any(graph.get(address, (None,))[0] not in markers
                       for address in range(object_pc + 1, pc) if address != field_pc)
                or any(graph[address][1:] != (address + 1, -1) for address in range(object_pc, pc))):
            raise ValueError(f"Unexpected flag read instructions in {member} prototype {ordinal}")
        if function not in incoming:
            parents = {}
            for address, (_, first, second) in graph.items():
                for destination in (first, second):
                    if destination >= 0:
                        parents.setdefault(destination, set()).add(address)
            incoming[function] = parents
        if all(incoming[function].get(address) == {address - 1} for address in range(object_pc + 1, pc + 1)):
            selected[member, ordinal, pc] = flag, expected, producer
    return selected


def compiler_boolean_outcomes(edges, covered, booleans):
    """Prove truth tests from a literal register write with no bypass."""
    proofs, incoming = {}, {}
    for site, hits in covered.items():
        address = site[:3]
        if address not in booleans:
            continue
        function, pc = address[:2], address[2]
        graph = edges[function]
        witness = booleans[address]
        # The earlier runner emitted only immediately preceding LOADBOOL.
        producer, opcode, excluded = (pc - 1, "LOADBOOL", witness) if isinstance(witness, int) else witness
        if graph.get(producer, (None,))[0] != opcode:
            raise ValueError("A recorded truth test has no matching literal producer")
        if function not in incoming:
            parents = {}
            for prior, (_, first, second) in graph.items():
                for destination in (first, second):
                    if destination != -1:
                        parents.setdefault(destination, set()).add(prior)
            incoming[function] = parents

        current = producer
        while current < pc:
            _, following, alternate = graph[current]
            if not current < following <= pc or alternate != -1 or incoming[function].get(following) != {current}:
                break
            current = following
            if current != pc and graph[current][0] not in {"BBLSTATEMENT", "BBLCONSTANT"}:
                break
        if current == pc:
            if hits & (1 << excluded):
                raise ValueError("An excluded compiler truth outcome executed")
            proofs[site] = excluded, (f"Only {opcode} at pc {producer} feeds the tested register. "
                                      "Intervening coverage markers leave that register unchanged.")
    return proofs


def unreachable_instructions(edges, known_outcomes=None):
    """Prove instructions unreachable from their own prototype entry."""
    guards = {}
    for (member, ordinal, pc, line, _, _), (outcome, _) in (known_outcomes or {}).items():
        guards.setdefault((member, ordinal), {})[pc] = (outcome, line)
    unreachable = {}
    base_proof = "No path from prototype entry in instruction-successors.tsv, with both edges of each dynamic test"
    for (member, ordinal), graph in edges.items():
        if 0 not in graph or any(target != -1 and target not in graph for _, first, second in graph.values()
                                 for target in (first, second)):
            raise ValueError(f"Invalid instruction successor in {member} prototype {ordinal}")
        def reachable(excluded):
            seen, remaining = set(), [0]
            while remaining:
                pc = remaining.pop()
                if pc in seen:
                    continue
                seen.add(pc)
                for outcome, target in enumerate(graph[pc][1:]):
                    if target != -1 and target not in seen and outcome != excluded.get(pc):
                        remaining.append(target)
            return seen
        ordinary = reachable({})
        for pc in graph.keys() - ordinary:
            unreachable[member, ordinal, pc] = base_proof
        decisions = guards.get((member, ordinal))
        if decisions:
            allowed = reachable({pc: decision[0] for pc, decision in decisions.items()})
            witness = ", ".join(f"line {line} at pc {pc}, excluded {outcome}"
                                for pc, (outcome, line) in sorted(decisions.items()))
            for pc in ordinary - allowed:
                unreachable[member, ordinal, pc] = f"No path in instruction-successors.tsv after certified guard outcomes ({witness})"
    return unreachable


def propagate_unreachable_closures(edges, closures, unreachable):
    # Lua 5.1.5 can create a nested function only at an OP_CLOSURE in
    # its parent prototype. Parent ordinals precede their descendants.
    for function, (creation, _, _) in sorted(closures.items()):
        reason = unreachable.get(creation)
        if reason is None:
            continue
        _, parent, pc = creation
        proof = f"Requires closure creation at prototype {parent} pc {pc}. {reason}"
        for address in edges[function]:
            unreachable.setdefault((*function, address), proof)


def reviewed_unused_locals(runtime, order, edges, closures):
    # A lexical binding with no reference cannot escape its defining chunk.
    # Leave it unexplained if any packaged Lua could be using stack reflection.
    reflection = re.compile(r"\b(?:debug|getlocal|setlocal|getupvalue|setupvalue)\b")
    declaration = re.compile(r"(?m)^local function ([A-Za-z_][A-Za-z0-9_]*)[ \t]*\(")
    identifier = re.compile(r"\b[A-Za-z_][A-Za-z0-9_]*\b")
    root_creations = {}
    for function, (creation, definition, local_name) in closures.items():
        member, parent, pc = creation
        if parent == 1:
            root_creations.setdefault((member, definition, local_name), []).append((function, pc))
    proofs, reviewed = {}, []
    for member in order:
        source = (runtime / member).read_text(encoding="utf-8")
        if reflection.search(source):
            return {}, {"reviewed": [], "reflection_witness": member}
        declarations = list(declaration.finditer(source))
        if not declarations:
            continue
        uses = Counter(identifier.findall(source))
        for declared in declarations:
            name = declared[1]
            line = source.count("\n", 0, declared.start()) + 1
            creation = root_creations.get((member, line, name), ())
            if uses[name] != 1 or len(creation) != 1:
                continue
            function, pc = creation[0]
            proof = (f"Private local {name} occurs only at its declaration on line {line}. "
                     f"The compiler records its closure at prototype 1 pc {pc}, with no package stack reflection.")
            proofs.update({(*function, address): proof for address in edges[function]})
            reviewed.append({"module": member, "local": name, "line": line, "creation_pc": pc, "prototype": function[1]})
    return proofs, {"reviewed": reviewed}


def ring_inspector_source_line(fingerprint, member, line):
    if fingerprint in WISHLIST_TAB_RETURN_LAYOUT_FINGERPRINTS:
        line = ring_inspector_source_line(WISHLIST_FACET_PACKAGE_FINGERPRINT, member, line)
        return line + 2 if member == "UI.lua" and line >= 4690 else line
    if fingerprint == WISHLIST_FACET_PACKAGE_FINGERPRINT:
        line = ring_inspector_source_line(RING_COMPARE_RETURN_PACKAGE_FINGERPRINT, member, line)
        if member == "UI.lua":
            return line + (13 if line >= 3512 else 0) + (2 if line >= 4734 else 0) + (2 if line >= 10109 else 0)
        return line
    if fingerprint not in {RING_INSPECTOR_PACKAGE_FINGERPRINT, RING_COMPARE_RETURN_PACKAGE_FINGERPRINT}:
        return line
    if fingerprint == RING_COMPARE_RETURN_PACKAGE_FINGERPRINT and member == "ComparisonUI.lua" and line >= 268:
        return line + 14
    # Prior positions of unchanged proof witnesses in the applied-level package.
    offsets = {
        "UI.lua": ((13582, 18), (7690, 17), (4665, 12), (4572, 11), (4423, 10), (4418, 9),
                   (4377, 8), (4319, 4), (4315, 3)),
        "ForeverBrowse.lua": ((1875, 12), (1872, 11), (1778, 9), (1415, 6)),
        "ComparisonUI.lua": ((246, 1),),
    }
    return line + next((shift for start, shift in offsets.get(member, ()) if line >= start), 0)


def wishlist_tab_source_line(fingerprint, line):
    if fingerprint in WISHLIST_TAB_FINGERPRINTS and line > 4660:
        line += 17
    if fingerprint in OPEN_INSPECTOR_LAYOUT_FINGERPRINTS and line > 7684:
        line += 4
    return ring_inspector_source_line(fingerprint, "UI.lua", line)


def guide_details_source_line(fingerprint, member, line):
    route_projection = fingerprint in {SAVED_ROUTE_PACKAGE_FINGERPRINT, *WISHLIST_TAB_FINGERPRINTS}
    if route_projection and member == "ForeverBrowse.lua" and line >= 201:
        return ring_inspector_source_line(fingerprint, member, line + 19)
    if fingerprint in WISHLIST_TAB_FINGERPRINTS and member == "ComparisonUI.lua":
        return ring_inspector_source_line(fingerprint, member, line + (2 if line > 425 else 0) + (1 if line >= 960 else 0))
    if member != "UI.lua" or fingerprint not in DETAILS_LAYOUT_FINGERPRINTS:
        return line
    # Both archives retain the same Guide Details insertion points. The
    # hidden collection change inserts eight lines before the later proofs.
    details_offset = 6 if line > 11249 else 3 if line > 7604 else 0
    hidden_offset = 8 if fingerprint in HIDDEN_COLLECTION_PACKAGE_FINGERPRINTS and line > 4825 else 0
    return wishlist_tab_source_line(fingerprint, line + details_offset + hidden_offset)


def reviewed_detached_local_helpers(runtime, coverage, edges, closures, unreachable, local_review, fingerprint):
    """Account for private helpers whose only callers are already excluded."""
    report = {"ordered_lua_sha256": fingerprint, "functions": [], "pending": []}
    if (fingerprint not in {NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT, *DETAILS_LAYOUT_FINGERPRINTS}
            or local_review.get("reflection_witness")):
        return {}, report

    reviewed = (
        ("UI.lua", "rankMeaning", 566, 354, (5819,), None),
        ("DataIndex.lua", "optionMatchesSourceFilter", 3422, 183, (3438,), None),
        ("UI.lua", "gearLabelWidth", 9239, 581, (9292, 9296, 9340, 9341, 9342, 9345, 9346, 9360, 9363,
                                                 9367, 9372, 9378), 9287),
    )
    sources = {member: (runtime / member).read_text(encoding="utf-8").splitlines()
               for member in ("UI.lua", "DataIndex.lua")}
    roots = {(function[0], definition, name): (function, creation)
             for function, (creation, definition, name) in closures.items()
             if creation[1] == 1}
    statements = {(site[:2], site[3]): site[2] for site in coverage if site[4] == "BBLSTATEMENT"
                  and site[:2] in {(entry[0], entry[3]) for entry in reviewed}}
    proofs = {}
    for member, name, line, ordinal, references, tail_start in reviewed:
        line = guide_details_source_line(fingerprint, member, line)
        references = tuple(guide_details_source_line(fingerprint, member, position) for position in references)
        if tail_start is not None:
            tail_start = guide_details_source_line(fingerprint, member, tail_start)
        identity = {"member": member, "name": name, "line": line, "caller_prototype": ordinal,
                    "caller_lines": list(references)}
        term = re.compile(rf"\b{re.escape(name)}\b")
        locations = tuple(position for position, source in enumerate(sources[member], 1)
                          for _ in term.finditer(source))
        binding = roots.get((member, line, name))
        caller = member, ordinal
        if (binding is None or locations != (line, *references)
                or any((caller, position) not in statements for position in references)):
            report["pending"].append({**identity, "reason": "The lexical binding or its compiled references changed"})
            continue

        first = 0 if tail_start is None else statements.get((caller, tail_start))
        if first is None or any((*caller, pc) not in unreachable for pc in edges[caller] if pc >= first):
            report["pending"].append({**identity, "reason": "A caller region lacks an instruction-level exclusion"})
            continue

        function, creation = binding
        locations = ", ".join(map(str, references))
        witness = unreachable[(*caller, first)]
        proof = (f"Private local {name} only occurs at its declaration and on {member} lines {locations}. "
                 f"The compiler places those references in excluded prototype {ordinal} from pc {first}. {witness}")
        proofs.update({(*function, pc): proof for pc in edges[function]})
        report["functions"].append({**identity, "prototype": function[1], "creation_pc": creation[2],
                                    "excluded_caller_from_pc": first, "proof": proof})
    return proofs, report


def verify_runner(out, binary, lua, inputs):
    directory = out / "self-test"
    directory.mkdir(exist_ok=True)
    original = ROOT / "tests" / "forever_coverage_fixture.lua"
    fixture = directory / original.name
    shutil.copyfile(original, fixture)
    probe = out / "runner-self-test.tsv"
    flow = out / "runner-self-test-flow.tsv"
    key = {**inputs, "runner": digest(binary), "fixture": digest(fixture)}
    stock, _ = run_once(out, "stock-self-test", [lua, fixture], key)
    traced, _ = run_once(out, "runner-self-test", [binary, fixture.as_posix()], key, files=(probe, flow),
                         extra_env={"BBL_COVERAGE_ROOT": directory.as_posix(), "BBL_COVERAGE_LOG": str(probe),
                                    "BBL_COVERAGE_FLOW": str(flow)})
    if stock["exit"] or traced["exit"]:
        raise ValueError("Stock Lua and the coverage runner must both pass the VM control")
    _, coverage = sites(probe)
    edges, reads, closures, booleans = instruction_graph(flow, coverage)
    site_hits = {site[:3]: hits for site, hits in coverage.items()}
    verified = verified_flag_reads(edges, reads)
    witnesses = {(flag, producer) for address, (flag, expected, producer) in verified.items()
                 if site_hits.get(address) == 1 << expected}
    if witnesses != {("isForever", "GETGLOBAL"), ("supportsLeveling", "GETGLOBAL"),
                     ("isForever", "GETUPVAL"), ("ForeverGearRating", "GETGLOBAL")}:
        raise ValueError("The VM did not record the literal flag operands")
    marker_lines = {marker: index for index, text in enumerate(fixture.read_text().splitlines(), 1)
                    for marker in ("retained flag register control", "flag register bypass control") if marker in text}
    by_line = {site[3]: site[:3] for site in coverage if site[4] == "TEST" and site[3] in marker_lines.values()}
    across_marker = by_line[marker_lines["retained flag register control"]]
    with_bypass = by_line[marker_lines["flag register bypass control"]]
    if across_marker not in verified or not reads[across_marker][3] < across_marker[2] - 1:
        raise ValueError("The VM did not certify the retained flag register across a coverage marker")
    if with_bypass not in reads or with_bypass in verified or site_hits[with_bypass] != 3:
        raise ValueError("The VM did not preserve both results of a bypassed flag read")
    address = next(iter(verified))
    test_edges = dict(edges[address[:2]])
    test_edges[max(test_edges) + 1] = ("JMP", address[2], -1)
    if verified_flag_reads({address[:2]: test_edges}, {address: reads[address]}):
        raise ValueError("A jump around a flag operand was incorrectly certified")
    constant_tests = compiler_boolean_outcomes(edges, coverage, booleans)
    observed_boolean = next((site for site, (excluded, _) in constant_tests.items()
                             if coverage[site] == 1 << (1 - excluded)), None)
    if observed_boolean is None:
        raise ValueError("No executed Boolean branch validated the compiler operand proof")
    fn, address = observed_boolean[:2], observed_boolean[:3]
    branch_graph = dict(edges[fn])
    branch_graph[max(branch_graph) + 1] = ("JMP", address[2], -1)
    if compiler_boolean_outcomes({fn: branch_graph}, {observed_boolean: coverage[observed_boolean]}, booleans):
        raise ValueError("A jump around the compiler Boolean operand was incorrectly certified")
    literal_producers = {booleans[site[:3]][1] for site, (excluded, _) in constant_tests.items()
                         if isinstance(booleans[site[:3]], tuple) and coverage[site] == 1 << (1 - excluded)}
    if not {"LOADNIL", "LOADK"} <= literal_producers:
        raise ValueError("The VM did not validate each literal producer through an executed test")
    bypass_line = next(number for number, text in enumerate(fixture.read_text().splitlines(), 1)
                       if "literal bypass control" in text)
    if not any(site[3] == bypass_line and site[4] == "TEST" and hits == 3 and site not in constant_tests
               for site, hits in coverage.items()):
        raise ValueError("The graph discarded a reachable alternative to a literal value")
    fixture_source = fixture.read_text().splitlines()
    for marker in ("table-allocation control", "closure-allocation control"):
        line = next(number for number, text in enumerate(fixture_source, 1) if marker in text)
        if not any(site[3] == line and site[4] == "TEST" and hits and site not in constant_tests
                   for site, hits in coverage.items()):
            raise ValueError("Allocation was incorrectly treated as a literal register write")
    unreachable = unreachable_instructions(edges, constant_tests)
    locals_without_reference, review = reviewed_unused_locals(directory, [fixture.name], edges, closures)
    unreachable.update(locals_without_reference)
    propagate_unreachable_closures(edges, closures, unreachable)
    if [entry["local"] for entry in review["reviewed"]] != ["unreferenced"]:
        raise ValueError("The graph did not preserve the difference between a declared and referenced local")
    if any(hits and address[:3] in unreachable for address, hits in coverage.items()):
        raise ValueError("The VM executed an instruction outside the compiler graph")
    if not any(address[3] == 9 and address[4] == "BBLSTATEMENT" and address[:3] in unreachable
               for address in coverage):
        raise ValueError("The graph missed the body of an impossible literal branch")
    fixture_lines = fixture.read_text().splitlines()
    for marker, expected_depth in (("unreachable nested closure", 2), ("uncalled but created", 0)):
        line = next(index for index, text in enumerate(fixture_lines, 1) if marker in text)
        seen = [unreachable.get(site[:3], "").count("Requires closure creation") for site, hits in coverage.items()
                if site[3] == line and site[4] == "BBLSTATEMENT" and hits == 0]
        if not seen or set(seen) != {expected_depth}:
            raise ValueError("The graph did not distinguish an uninstantiated closure from an uncalled function")
    observed = {}
    for (_, proto, pc, line, opcode, const), hits in coverage.items():
        observed.setdefault(opcode, []).append((proto, pc, line, const, hits))
    def shows_both(opcode):
        return any(site[-1] == 3 for site in observed.get(opcode, []))
    same_line = [entry for entry in observed.get("BBLSTATEMENT", []) if entry[2] == 5 and entry[-1] == 1]
    after_yield = any(entry[2] == 11 and entry[-1] == 1 for entry in observed.get("BBLSTATEMENT", []))
    if (len(same_line) < 4 or not after_yield
            or not all(shows_both(opcode) for opcode in ("TEST", "TESTSET", "EQ", "FORLOOP", "TFORLOOP"))
            or (1, 2) not in {(entry[-2], entry[-1]) for entry in observed.get("BBLCONSTANT", [])}):
        raise ValueError("The VM coverage control missed same-line, loop, short-circuit, constant or resumed execution")


def locked_forever_outcomes(runtime, order, covered, operand_reads=None):
    sources = {name: (runtime / name).read_text(encoding="utf-8") for name in order}
    data = sources.get("DataForever.lua", "")
    config = sources.get("Config.lua", "")
    metadata = data.partition('\n    ["meta"] = {\n')[2].partition('\n    },\n')[0]
    flavor = re.search(r'(?m)^ *\["flavor"\] = "forever",\s*$', metadata)
    expected = ('BigBiSList.flavor = datasetMeta.flavor or "anniversary"',
                'BigBiSList.isForever = BigBiSList.flavor == "forever"')
    reads_metadata = "local datasetMeta = BigBiSListData and BigBiSListData.meta or {}"
    if not flavor or not all(line in config.splitlines() for line in (reads_metadata, *expected)):
        return {}
    if order.index("DataForever.lua") > order.index("Config.lua"):
        return {}
    support_assignment = 'BigBiSList.supportsLeveling = not BigBiSList.isForever or datasetMeta.supports_leveling == true'
    supports_leveling = bool(support_assignment in config.splitlines()
                            and re.search(r'(?m)^ *\["supports_leveling"\] = true,\s*$', metadata))
    # Verify the current runtime has no later writer of the packaged flags.
    field_write = re.compile(r'''(?:\.(?:isForever|flavor|supportsLeveling)|\[\s*["'](?:isForever|flavor|supportsLeveling)["']\s*\])\s*=(?!=)''')
    writes = sorted((name, line.strip()) for name, source in sources.items() for line in source.splitlines()
                    if field_write.search(line))
    expected_writes = (*expected, support_assignment) if supports_leveling else expected
    allowed = sorted([("Config.lua", line) for line in expected_writes] + [("DataForever.lua", '["flavor"] = "forever",')])
    if writes != allowed:
        return {}
    indexed_write = re.compile(r"\b(?:addon|BigBiSList)\[[^]\n]+\]\s*=(?!=)")
    if any(indexed_write.search(source) for source in sources.values()):
        return {}
    if any(re.search(r'''rawset\(\s*(?:addon|BigBiSList)\s*,|rawset\([^,]+,\s*["'](?:flavor|isForever|supportsLeveling)["']''', source)
           for source in sources.values()):
        return {}
    lines = {name: source.splitlines() for name, source in sources.items()}
    # The packaged bootstrap assignments preserve the already loaded addon table.
    # A different binding or a parameter with this name invalidates this proof.
    binding = re.compile(r"\bBigBiSList(?:\s*,\s*\w+)*\s*=(?!=)|\blocal\s+(?:\w+\s*,\s*)*BigBiSList\b")
    allowed_bindings = {"BigBiSList = BigBiSList or {}", "local BigBiSList = _G.BigBiSList"}
    if any(binding.search(line) and line.strip() not in allowed_bindings
           for statements in lines.values() for line in statements):
        return {}
    if any(re.search(r'''rawset\([^,]+,\s*["']BigBiSList["']''', source) for source in sources.values()):
        return {}
    parameter = re.compile(r"\bfunction[^()]*\([^)]*\bBigBiSList\b[^)]*\)")
    proven_members = {member for member, source in sources.items() if not parameter.search(source)}
    alias_declaration = {"local addon = BigBiSList", "local addon, UI = BigBiSList, BigBiSList.UI"}
    alias_write = re.compile(r"\baddon(?:\s*,\s*\w+)*\s*=(?!=)|\blocal\s+(?:\w+\s*,\s*)*addon\b")
    alias_parameter = re.compile(r"\bfunction[^()]*\([^)]*\baddon\b[^)]*\)")
    alias_members = set()
    for member in proven_members:
        writes = [line.strip() for line in lines[member] if alias_write.search(line)]
        if len(writes) == 1 and writes[0] in alias_declaration:
            early_declaration = writes[0] in [line.strip() for line in lines[member][:10]]
            if early_declaration and not alias_parameter.search(sources[member]):
                alias_members.add(member)
    decisions = {}
    simple = re.compile(r"(?:if|elseif) (?:not )?BigBiSList\.isForever then(?: return(?: (?:true|false|nil))? end)?")
    for site, hits in covered.items():
        member, _, _, line, opcode, _ = site
        if opcode == "TEST" and member in proven_members and line and simple.fullmatch(lines[member][line - 1].strip()):
            decisions.setdefault((member, line), []).append((site, hits))
    witness = ("The Forever TOC loads DataForever.lua metadata before Config.lua. Config assigns the flag once. "
               "The package has no later field writer. The module retains the same addon table and this isolated TEST "
               "reads its flag. One dispatch outcome was observed.")
    proofs = {entries[0][0]: (2 - entries[0][1], witness)
              for entries in decisions.values() if len(entries) == 1 and entries[0][1] in (1, 2)}
    if not operand_reads:
        return proofs
    locations = {member: index for index, member in enumerate(order)}
    flags = {"isForever": ("Config.lua", config.splitlines().index(expected[1]) + 1)}
    if supports_leveling:
        flags["supportsLeveling"] = "Config.lua", config.splitlines().index(support_assignment) + 1
    rating = lines.get("ForeverGearRating.lua", [])
    rating_assignment = "addon.ForeverGearRating = rating"
    rating_store = re.compile(r"""(?:\.ForeverGearRating|\[\s*["']ForeverGearRating["']\s*\])\s*=(?!=)""")
    rating_writes = [(member, line.strip()) for member, source in lines.items()
                     for line in source if rating_store.search(line)]
    rating_reflection = re.compile(r"""rawset\([^,]+,\s*["']ForeverGearRating["']""")
    if (rating[:3] == ["local addon = BigBiSList", "local rating = {}", rating_assignment]
            and rating_writes == [("ForeverGearRating.lua", rating_assignment)]
            and not any(rating_reflection.search(source) for source in sources.values())):
        flags["ForeverGearRating"] = "ForeverGearRating.lua", 3
    for site, hits in covered.items():
        operand = operand_reads.get(site[:3])
        if not operand or site[0] not in proven_members:
            continue
        flag, taken, producer = operand
        if producer == "GETUPVAL" and site[0] not in alias_members:
            continue
        owner = flags.get(flag)
        if not owner or (flag == "ForeverGearRating" and site[0] != "UI.lua"):
            continue
        owner_member, owner_line = owner
        if (locations[site[0]], site[3]) <= (locations[owner_member], owner_line):
            continue
        excluded = 1 - taken
        if hits & (1 << excluded):
            raise ValueError(f"Packaged flag {flag} executed the excluded outcome at {site[0]}:{site[3]}")
        if site in proofs and proofs[site][0] != excluded:
            raise ValueError(f"Flag operand and observed direct test disagree at {site[0]}:{site[3]}")
        table = "the original addon upvalue" if producer == "GETUPVAL" else "a global BigBiSList read"
        assignment = ("The packaged scoring member installs the ForeverGearRating table before UI.lua."
                      if flag == "ForeverGearRating" else f"Forever TOC metadata and Config fix {flag} to true.")
        reason = f"{assignment} Instruction predecessors prove that only {table} and the literal {flag} field feed this Lua test."
        proofs[site] = excluded, reason
    return proofs



def reviewed_broker_upgrade_boundary(runtime, order, coverage, edges):
    """Keep the broker's post-registration version guard visible in the ledger."""
    stub = "lib/LibStub/LibStub.lua"
    broker = "lib/LibDataBroker-1.1/LibDataBroker-1.1.lua"
    expected = {
        stub: "186bac9553513504fac3a5c4550ff59f3aee9e8a497376134f3ca01de2ed18d0",
        broker: "f3d4758f2060215492c9764b1d7dc2a336826d4cd253cd54ff9ff7c6d78f04e2",
    }
    report = {"members": {}, "branches": []}
    if not expected.keys() <= set(order) or order.index(stub) >= order.index(broker):
        return {}, report
    report["members"] = {name: digest(runtime / name) for name in expected}
    if report["members"] != expected:
        return {}, report
    paths = {
        (stub, 2, 28): ("LE", 30, 33), (stub, 2, 32): ("RETURN", -1, -1),
        (broker, 1, 21): ("TEST", 23, 25), (broker, 1, 24): ("RETURN", -1, -1),
        (broker, 1, 100): ("LT", 102, 121),
    }
    if any(edges.get((member, prototype), {}).get(pc) != branch
           for (member, prototype, pc), branch in paths.items()):
        raise ValueError("The reviewed broker registration flow changed")
    site = (broker, 1, 100, 68, "LT", -1)
    early_return = (broker, 1, 23, 6, "BBLSTATEMENT", -1)
    if not coverage.get(early_return) or not coverage.get(site):
        return {}, report
    if coverage[site] & 2:
        raise ValueError("The reviewed broker minor-version outcome executed")
    reason = ("LibStub NewLibrary returns no library when the saved minor is four or newer. "
              "The broker returns before its last guard in that case. An absent or lower minor "
              "therefore always enters the guarded branch on a successful registration. "
              "A preloaded shared LibStub must preserve its public registration contract.")
    report["branches"].append({"member": broker, "prototype": 1, "pc": 100, "line": 68,
                               "excluded": 1, "proof": reason})
    return {site: (1, reason)}, report


def reviewed_minimap_library_guards(runtime, order, coverage, edges):
    """Check package-owned dependencies and the deferred minimap record invariant."""
    member = "lib/LibDBIcon-1.0/LibDBIcon-1.0.lua"
    expected = {
        "lib/LibStub/LibStub.lua": "186bac9553513504fac3a5c4550ff59f3aee9e8a497376134f3ca01de2ed18d0",
        CALLBACK_HANDLER: "ff908c26615aefebdf1134648718acb1fede6a697166f94698a1b96aa0a8e13e",
        "lib/LibDataBroker-1.1/LibDataBroker-1.1.lua": "f3d4758f2060215492c9764b1d7dc2a336826d4cd253cd54ff9ff7c6d78f04e2",
        member: "df0457ba7f8e483ee9333975d739c3e865efaaf7f9e5cefb3c0c576ac42e1130",
    }
    report = {"members": {}, "branches": []}
    if member not in order or tuple(order[order.index(member)-3:order.index(member)+1]) != tuple(expected):
        return {}, report
    report["members"] = {name: digest(runtime / name) for name in expected}
    if report["members"] != expected:
        return {}, report

    guards = (
        (1, 6, 10, ("TEST", 8, 14),
         "The consecutive Camelot TOC entries initialize a compatible LibStub before LibDBIcon reads it."),
        (1, 20, 12, ("TEST", 22, 28),
         "The preceding broker creates its LibStub registration or retains an already registered compatible broker."),
        (17, 10, 308, ("TEST", 12, 16),
         "Register is the only public writer of deferred records and stores a present database in field 2. "
         "Creating the button removes the whole record. A compatible earlier embedder uses the same record shape."),
    )
    outcomes = {}
    for prototype, pc, line, instruction, reason in guards:
        site = member, prototype, pc, line, "TEST", -1
        if edges.get((member, prototype), {}).get(pc) != instruction or site not in coverage:
            raise ValueError(f"The reviewed minimap library guard changed at line {line}")
        if coverage[site] & 1:
            raise ValueError(f"A reviewed minimap library exclusion executed at line {line}")
        if coverage[site] & 2:
            outcomes[site] = 0, reason
            report["branches"].append({"prototype": prototype, "pc": pc, "line": line, "excluded": 0, "proof": reason})
    return outcomes, report


def reviewed_workspace_dispatch(runtime, order, coverage, edges):
    # Bind the call-graph review to every executable member and its load order.
    inventory = [(name, digest(runtime / name)) for name in order]
    fingerprint = hashlib.sha256(json.dumps(inventory, separators=(",", ":")).encode()).hexdigest()
    reviews = {
        # The archived package used the earlier renderer prototype numbers.
        "a0234879f426ecf825fda599fcde9294268b576fbb52abfe61054ee1e879157b": (735, 11938, 550, 8811, 8822, 605, 9835, 9861),
        # The full 71346 package, followed by the bounded sort notification change.
        "96cea4ec30c02937edc0465e8739b8a7fc3fc55223af1bb332a1a545ae03ce16": (736, 11975, 551, 8847, 8858, 606, 9872, 9898),
        "03c69f4239fc45070a71ade983fcd57c57935190ce845484c14b46232f6a8e93": (736, 11980, 551, 8852, 8863, 606, 9877, 9903),
        "79fc95a0ac5f70d43245abc91285e8c8e15f2b2980c9c16f2f96525b624c1a80": (736, 11980, 551, 8852, 8863, 606, 9877, 9903),
        "537c6a833236941a45b7ba71b62267ca521d93da13b42bec7d7377f1e882c553": (736, 11980, 551, 8852, 8863, 606, 9877, 9903),
        "fafdf86745f50a51e49bc65a13d21bbafe39840bbcc60e4a8305a6be250bd61b": (736, 11980, 551, 8852, 8863, 606, 9877, 9903),
        "4a0a1fe2ded0e177f39202c11bb89d55a8c9a90328adba40385a26bc7fe39065": (736, 11980, 551, 8852, 8863, 606, 9877, 9903),
        "564d71021b014f369635f428fcee743b2037d57d789b87b2ab7181bb4db93df9": (736, 11980, 551, 8852, 8863, 606, 9877, 9903),
        "b13d58694cada9bddd3768afc7aa218619ef0713fa7b35907387319dcdb447cb": (736, 11980, 551, 8852, 8863, 606, 9877, 9903),
        "e4d23f7a55594e80c9a6b6efcdbeded73c83d9f4e7afc42723606908ce232149": (736, 11980, 551, 8852, 8863, 606, 9877, 9903),
        "98d47e2f236711ff32eb4059ca5c347fd7f635dfae1d3b8ea2315fed685a9a5b": (737, 11996, 552, 8868, 8879, 607, 9893, 9919),
        "a93cfc5c4875daca6423206e84e5dff544a3cd240097dd49d3721f8314296d58": (737, 11996, 552, 8868, 8879, 607, 9893, 9919),
        "1a553f83ca5070be2e6b23e96c39a95626e4eb213b5c173f8c23804dceac09a9": (737, 11996, 552, 8868, 8879, 607, 9893, 9919),
        "a7f9d0fa4d3b05a8cb1b539f5c9b6f566b1575d760d8db213081b75b9e6c93ec": (737, 11996, 552, 8868, 8879, 607, 9893, 9919),
        # First saved storage validation changes only acquisition inputs. It
        # adds no caller of the legacy workspace or compiler paths.
        "43b91dac3726c97acf74166397019881feb6a814f41fe1becda9895570b6401b": (737, 11996, 552, 8868, 8879, 607, 9893, 9919),
        "a226591b9407e801b6527a15f731bb67fb2f906de0f1134f04cbdbb72ef36cbc": (737, 11996, 552, 8868, 8879, 607, 9893, 9919),
        "4a3a4ae26256633ece25c2033db27ac1e09bb3e97048eb4af0e5d3c18dd392cf": (737, 11996, 552, 8868, 8879, 607, 9893, 9919),
        # Rechecked after the native picker and ownership-input changes.
        "5cda773526a074b89c6b424d784083368ee62d904f8fb446b4db53b156e3f38f": (741, 12042, 552, 8868, 8879, 611, 9939, 9965),
        # The Wishlist repair leaves the dispatch and renderer bytecode in place.
        "86745ad550332c5b8a238185e75625541e366e41209aa10b4d24d35f075188f0": (741, 12048, 552, 8871, 8882, 611, 9942, 9968),
        "c26f0779be3bbc6b6b95a238e947c6cd696652fd412ec97e10fdda2aa47ba4fe": (741, 12056, 552, 8879, 8890, 611, 9950, 9976),
        "ca237234aac0165cb713ea6ee50b2fd36067909c25e73f63f02919631436b34b": (741, 12056, 552, 8879, 8890, 611, 9950, 9976),
        "9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44": (741, 12056, 552, 8879, 8890, 611, 9950, 9976),
        "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0": (741, 12056, 552, 8879, 8890, 611, 9950, 9976),
        NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT: (741, 12056, 552, 8879, 8890, 611, 9950, 9976),
        GUIDE_DETAILS_PACKAGE_FINGERPRINT: (741, 12062, 552, 8882, 8893, 611, 9953, 9979),
        **dict.fromkeys(HIDDEN_COLLECTION_PACKAGE_FINGERPRINTS, (741, 12070, 552, 8890, 8901, 611, 9961, 9987)),
        WISHLIST_TAB_PACKAGE_FINGERPRINT: (741, 12087, 552, 8907, 8918, 611, 9978, 10004),
        **dict.fromkeys(OPEN_INSPECTOR_LAYOUT_FINGERPRINTS, (741, 12091, 552, 8911, 8922, 611, 9982, 10008)),
        **dict.fromkeys((RING_INSPECTOR_PACKAGE_FINGERPRINT, RING_COMPARE_RETURN_PACKAGE_FINGERPRINT),
                        (741, 12108, 552, 8928, 8939, 611, 9999, 10025)),
        WISHLIST_FACET_PACKAGE_FINGERPRINT: (741, 12125, 552, 8943, 8954, 611, 10014, 10040),
        **dict.fromkeys(WISHLIST_TAB_RETURN_LAYOUT_FINGERPRINTS, (741, 12127, 552, 8945, 8956, 611, 10016, 10042)),
    }
    review = reviews.get(fingerprint)
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": review is not None,
              "branches": [], "renderer_prototypes": []}
    if review is None:
        return {}, {}, result
    refresh, first_guard, planner, planner_start, planner_end, enhance, enhance_start, enhance_end = review

    # Config normalizes all saved tab writers. Only UI:OpenSettings creates
    # the Settings selection, and Refresh dispatches that overlay first.
    body = edges["UI.lua", refresh]
    guards = (
        (141, 0, (143, 148), 0, "Upgrades normalizes to the current mode's default gear tab."),
        (148, 2, (150, 155), 0, "Enhance is rejected by both Forever tab allowlists."),
        (162, 6, (164, 169), 0, "Settings can only reach Refresh through its earlier overlay dispatch."),
        (176, 10, (178, 183), 1, "Only By Slot is left after Equipped, Wishlist and Gear Guide dispatch."),
    )
    branch_proofs = {}
    for pc, offset, successors, excluded, reason in guards:
        line = first_guard + offset
        site = ("UI.lua", refresh, pc, line, "EQ", -1)
        if site not in coverage or body.get(pc) != ("EQ", *successors):
            raise ValueError(f"Reviewed workspace decision changed at UI.lua:{line}")
        hits = coverage[site]
        if hits & (1 << excluded):
            raise ValueError(f"Reviewed workspace exclusion executed at UI.lua:{line}")
        if hits & (1 << (1 - excluded)):
            branch_proofs[site] = excluded, reason
            result["branches"].append({"prototype": refresh, "pc": pc, "line": line, "excluded": excluded, "proof": reason})

    # These are the only callers in the verified TOC. The preparation
    # closures are local to their respective renderer bodies.
    renderers = (
        ("RenderPlannerTab", {planner, planner + 1, planner + 2}, planner_start, planner_end, {141, 176}),
        ("RenderEnhanceTab", {enhance, enhance + 1}, enhance_start, enhance_end, {148}),
    )
    approved = {site[2] for site in branch_proofs}
    renderer_proofs = {}
    for name, prototypes, first, last, callers in renderers:
        if not callers <= approved:
            continue
        seen = set()
        for (module, proto, pc, line, _, _), hits in coverage.items():
            if module != "UI.lua" or proto not in prototypes:
                continue
            if hits or not first <= line <= last:
                raise ValueError(f"Reviewed {name} call graph disagrees with bytecode at UI.lua:{line}")
            seen.add(proto)
            renderer_proofs[module, proto, pc] = f"The reviewed package calls {name} only on excluded Forever tab dispatch paths."
        if seen != prototypes:
            raise ValueError(f"Missing packaged prototypes for {name}")
        result["renderer_prototypes"].append({"renderer": name, "prototypes": sorted(prototypes),
                                              "caller_pcs": sorted(callers)})
    return branch_proofs, renderer_proofs, result


def reviewed_legacy_enhancement_paths(runtime, order, coverage, edges, workspace):
    fingerprint = workspace["ordered_lua_sha256"]
    reviewed = {"96cea4ec30c02937edc0465e8739b8a7fc3fc55223af1bb332a1a545ae03ce16",
                "e4d23f7a55594e80c9a6b6efcdbeded73c83d9f4e7afc42723606908ce232149",
                "98d47e2f236711ff32eb4059ca5c347fd7f635dfae1d3b8ea2315fed685a9a5b",
                "a93cfc5c4875daca6423206e84e5dff544a3cd240097dd49d3721f8314296d58",
                "1a553f83ca5070be2e6b23e96c39a95626e4eb213b5c173f8c23804dceac09a9",
                "a7f9d0fa4d3b05a8cb1b539f5c9b6f566b1575d760d8db213081b75b9e6c93ec",
                "43b91dac3726c97acf74166397019881feb6a814f41fe1becda9895570b6401b",
                "a226591b9407e801b6527a15f731bb67fb2f906de0f1134f04cbdbb72ef36cbc",
                "4a3a4ae26256633ece25c2033db27ac1e09bb3e97048eb4af0e5d3c18dd392cf",
                "5cda773526a074b89c6b424d784083368ee62d904f8fb446b4db53b156e3f38f",
                "86745ad550332c5b8a238185e75625541e366e41209aa10b4d24d35f075188f0",
                "c26f0779be3bbc6b6b95a238e947c6cd696652fd412ec97e10fdda2aa47ba4fe",
                "ca237234aac0165cb713ea6ee50b2fd36067909c25e73f63f02919631436b34b",
                "9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
                "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
                NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
                *DETAILS_LAYOUT_FINGERPRINTS}
    member = "DataIndex.lua"
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": fingerprint in reviewed,
              "branches": [], "helper_prototypes": []}
    if not result["reviewed_lua_matches"]:
        return {}, {}, result
    if not any(row["renderer"] == "RenderEnhanceTab" for row in workspace["renderer_prototypes"]):
        result["pending"] = "The packaged legacy renderer requires its Forever dispatch proof"
        return {}, {}, result

    # The pinned call graph takes its tab from the Forever workspace or the
    # character selection normalized by Config, including the slash smoke test.
    # The five legacy convenience getters have no packaged caller.
    selector = 405
    reason = ("The reviewed callers pass a normalized Forever workspace or Settings selection. "
              "Config excludes both legacy Enhance spellings from its saved selection and the UI tab allowlists.")
    branches = {}
    for pc, successors, excluded in ((23, (25, 27), 1), (25, (27, 57), 0)):
        site = member, selector, pc, 8246, "EQ", -1
        if edges[member, selector].get(pc) != ("EQ", *successors) or site not in coverage:
            raise ValueError("The reviewed enhancement facet selector changed")
        if coverage[site] & (1 << excluded):
            raise ValueError("An excluded enhancement facet decision executed")
        if coverage[site] & (1 << (1 - excluded)):
            branches[site] = excluded, reason
            result["branches"].append({"prototype": selector, "pc": pc, "line": 8246,
                                       "excluded": excluded, "proof": reason})
    if len(branches) != 2:
        result["pending"] = "Both reachable non-enhancement facet decisions must be observed"
        return branches, {}, result

    helpers = {
        "consumableCategoryLabel": (143, 2662, 2664), "consumableDetailLabel": (144, 2666, 2672),
        "gemDetailLabel": (145, 2674, 2680), "enchantDetailLabel": (146, 2682, 2687),
        "enchantRecommendationSummary": (147, 2689, 2694), "consumableRecommendationSummary": (148, 2696, 2705),
        "consumableCanGroupAlternatives": (149, 2707, 2723), "consumableDisplayName": (150, 2725, 2738),
        "consumableSourceSummary": (151, 2740, 2751), "appendAccessOptions": (152, 2753, 2757),
        "buildConsumableAccessOptions": (153, 2759, 2769), "enhancementReadyAccessFromOptions": (154, 2782, 2830),
        "enhancementReadyAccessFromSummary": (155, 2832, 2847), "consumableReadyAccessOverride": (156, 2859, 2870),
        "applyEnhancementReadyAccess": (157, 2872, 2883), "applyItemMetaToEnhancementRow": (414, 8422, 8438),
        "annotateEnhancementAccessFacets": (415, 8440, 8498), "enhancementAppliedValue": (416, 8500, 8540),
        "enhancementValueIsApplied": (417, 8542, 8554), "enhancementRowMatchesLocalFilters": (418, 8556, 8576),
        "cloneFiltersForEnhancementRows": (419, 8578, 8588), "finishEnhancementRow": (420, 8590, 8620),
        "GetEnhancementRows": (421, 8622, 8773),
    }
    ref = re.compile(r"\b(?:" + "|".join(helpers) + r")\b")
    callers = []
    for path in order:
        for line, text in enumerate((runtime / path).read_text(encoding="utf-8").splitlines(), 1):
            for match in ref.finditer(text):
                name = match.group()
                if path == member and any(first <= line <= last for _, first, last in helpers.values()):
                    continue
                if name == "GetEnhancementRows" and ((path, line) == (member, 8247)
                        or path == "UI.lua" and "local sections = BigBiSList:GetEnhancementRows(" in text):
                    callers.append((path, line))
                    continue
                raise ValueError(f"The reviewed enhancement helper gained a caller at {path}:{line}")
    if sorted(path for path, _ in callers) != [member, "UI.lua"]:
        raise ValueError("The reviewed enhancement call sites changed")
    result["callers"] = callers

    proof = ("This prototype belongs to the legacy enhancement renderer or its local helpers. "
             "The reviewed package reaches it only from the excluded workspace dispatch and facet selector.")
    bounds = {prototype: (first, last) for prototype, first, last in helpers.values()}
    proofs, seen = {}, set()
    for (path, prototype, pc, line, _, _), hits in coverage.items():
        if path != member or prototype not in bounds:
            continue
        first, last = bounds[prototype]
        if hits or not first < line <= last:
            raise ValueError(f"The reviewed enhancement prototype disagrees with runtime coverage at {path}:{line}")
        seen.add(prototype)
        proofs[path, prototype, pc] = proof
    if seen != bounds.keys():
        raise ValueError("The packaged enhancement helper inventory is incomplete")
    result["helper_prototypes"] = sorted(seen)
    return branches, proofs, result


ACQUISITION_SCOPE_REVIEWED_PACKAGES = {
    "308666b15e36edd3b7f62c6dbf660f3c0ec4762553e8a1e8b63797eeac82ef84",
    "de7f196820777387f23e1736a2fe09e7cd47b7bcfcc67bf309bb4b5a4dfe7d4d",
    CACHED_BADGE_ALIAS_PACKAGE_FINGERPRINT,
    SAVED_ROUTE_PACKAGE_FINGERPRINT,
    *WISHLIST_TAB_FINGERPRINTS,
}


def reviewed_source_requirement_loop(out, lua, runtime, inputs, coverage, edges, closures, legacy):
    member, payload = "DataIndex.lua", "DataForever.lua"
    fingerprint = legacy["ordered_lua_sha256"]
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": fingerprint in ACQUISITION_SCOPE_REVIEWED_PACKAGES}
    if not result["reviewed_lua_matches"]:
        return {}, {}, result
    if not {153, 421} <= set(legacy["helper_prototypes"]):
        result["pending"] = "The legacy enhancement entry points lack a complete exclusion"
        return {}, {}, result

    source = (runtime / member).read_text(encoding="utf-8").splitlines()
    references = {
        "buildAccessOptions": (1753, 1979, 2763, 8637, 8695, 8747),
        "sourceMatchesRequirement": (1056, 1791),
        "idFromUrl": (1047, 1065, 1070),
        "forceSourceScopedEquip": (825, 830, 1930, 8697),
        "sourceRequirements": (820, 833, 1761, 1769, 1774, 1777, 1787),
    }
    for name, expected in references.items():
        observed = tuple(number for number, line in enumerate(source, 1) if re.search(rf"\b{name}\b", line))
        if observed != expected:
            raise ValueError(f"The reviewed acquisition references changed for {name}")
    if (source[1955].strip() != "local sourceRecords = context.sourceRecords"
            or source[1957].strip() != "local combined = {{sources = extra}}"):
        raise ValueError("The supplemental acquisition records gained outer requirements")

    guard = member, 94, 165, 1787, "TFORLOOP", -1
    entry = (member, 94)
    helpers = {(member, 56): (1047, "idFromUrl"), (member, 57): (1056, "sourceMatchesRequirement")}
    if (edges[entry].get(165) != ("TFORLOOP", 167, 111)
            or tuple(edges[entry][pc][0] for pc in range(125, 129)) != ("GETUPVAL", "GETTABLE", "MOVE", "CALL")
            or any(closures.get(function, ())[1:] != source_binding for function, source_binding in helpers.items())):
        raise ValueError("The compiled outer requirement loop or its private calls changed")
    if coverage[guard] != 1 or any(hits for site, hits in coverage.items() if site[:2] in helpers):
        result["pending"] = "The observed outer requirement loop or helper behavior disagrees with the review"
        return {}, {}, result

    driver = ROOT / "tests/forever_coverage_source_scopes.lua"
    key = {**inputs, "driver": digest(driver), "payload": digest(runtime / payload), "lua": digest(Path(lua))}
    command = [lua, driver, runtime / payload]
    census, log = run_once(out, "compact-source-requirements", command, key)
    fault, fault_log = run_once(out, "compact-source-requirements-alternate", [*command, "alternate-scope"],
                                {**key, "alternate_scope": True})
    counts = ("item 2771 5", "item_fallback 0 0", "use 1232 0", "leveling_gear 40 0",
              "leveling_recommendation 0 0", "columnar 99323")
    observed = tuple(" ".join(line.split()) for line in log.read_text(encoding="utf-8").splitlines())
    if (census["exit"] or observed != counts or fault["exit"] in (0, 124)
            or "Unreviewed outer source requirement" not in fault_log.read_text(encoding="utf-8")):
        raise ValueError("The packaged outer requirement census or its alternate-scope control changed")
    reason = ("Ordinary acquisition callers pass compact rows without source-scoped outer requirements. "
              "Published supplemental routes wrap sources and their nested facts still enter option evaluation. "
              "The remaining callers and the force-source override belong to the excluded enhancement flow.")
    result.update({"references": references, "excluded_loop_outcome": 1, "helper_prototypes": [56, 57],
                   "census": counts, "census_sha256": digest(log), "alternate_scope_sha256": digest(fault_log)})
    return {guard: (1, reason)}, {(*function, pc): reason for function in helpers for pc in edges[function]}, result


def reviewed_legacy_enhancement_consumers(runtime, order, coverage, edges, closures, legacy):
    fingerprint = legacy["ordered_lua_sha256"]
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": fingerprint in ACQUISITION_SCOPE_REVIEWED_PACKAGES}
    if not result["reviewed_lua_matches"]:
        return {}, {}, result
    if 421 not in legacy["helper_prototypes"]:
        result["pending"] = "The legacy enhancement renderer lacks an exclusion"
        return {}, {}, result

    member, index = "UI.lua", "DataIndex.lua"
    ui = (runtime / member).read_text(encoding="utf-8")
    scans = {
        "tag_writes": r"(?:\benhancement_kind|['\"]enhancement_kind['\"]\])\s*=(?!=)",
        "applied_callback": r"\bgetEnhancementAppliedState\b",
        "applied_summary": r"\bGetEnhancementAppliedSummary\b",
        "applied_matches": r"\bGetEnhancementAppliedMatches\b",
    }
    observed = {name: [] for name in scans}
    for path in order:
        contents = (runtime / path).read_text(encoding="utf-8")
        for name, pattern in scans.items():
            observed[name].extend((path, contents.count("\n", 0, match.start()) + 1)
                                  for match in re.finditer(pattern, contents))
    expected = {
        "tag_writes": [(index, line) for line in (8648, 8675, 8732, 8755)],
        "applied_callback": [(index, 8515), (member, 3194), (member, 3417)],
        "applied_summary": [(member, line) for line in (3195, 3418, 5640, 5721, 11415)],
        "applied_matches": [(member, 5616), (member, 5647)],
    }
    expected = {name: [(file, wishlist_tab_source_line(fingerprint, line) if file == member else line)
                       for file, line in sites] for name, sites in expected.items()}
    if expected != observed or 'if key == "enhance" then return build(checkpoint, progress) end' not in ui:
        raise ValueError("The packaged enhancement row producers, view persistence or display consumers changed")
    slot_references = tuple(number for number, line in enumerate(ui.splitlines(), 1)
                            if re.search(r"\benhancementSlotsContain\b", line))
    if slot_references != tuple(wishlist_tab_source_line(fingerprint, line) for line in (960, 5563, 5568)):
        raise ValueError("The enhancement slot helper gained a caller")

    guards = ((346, 46, 5720, 1, (48, 51)), (346, 49, 5720, 0, (51, 70)),
              (710, 759, 11414, 1, (761, 764)), (710, 762, 11414, 0, (764, 806)))
    reason = ("Only the excluded legacy enhancement row builder writes the gem and enchant tags. "
              "The version-11 saved view route has always bypassed legacy enhancement persistence. "
              "The normal Forever ownership and Details rows have neither tag.")
    branches = {}
    for prototype, pc, line, excluded, successors in guards:
        line = wishlist_tab_source_line(fingerprint, line)
        site = member, prototype, pc, line, "EQ", -1
        if edges[member, prototype].get(pc) != ("EQ", *successors):
            raise ValueError("A compiled enhancement tag guard changed")
        if coverage[site] != (1 << (1 - excluded)):
            result["pending"] = f"The observed enhancement tag decision at UI.lua:{line} disagrees with the review"
            return {}, {}, result
        branches[site] = excluded, reason
    helpers = {(member, ordinal) for ordinal in (*range(336, 345), 40, 159, 177)}
    if (closures.get((member, 40), ())[1:] != (960, "enhancementSlotsContain")
            or edges[member, 338].get(13, (None,))[0] != "GETUPVAL"
            or edges[member, 338].get(34, (None,))[0] != "GETUPVAL"):
        raise ValueError("The compiled enhancement slot helper references changed")
    if not helpers <= closures.keys():
        raise ValueError("A reviewed enhancement helper prototype changed")
    if any(hits for site, hits in coverage.items() if site[:2] in helpers):
        result["pending"] = "An enhancement display helper was observed executing"
        return {}, {}, result
    result.update({"references": observed, "helper_prototypes": sorted(ordinal for _, ordinal in helpers),
                   "branches": [{"prototype": prototype, "pc": pc, "line": line, "excluded": excluded}
                                for (_, prototype, pc, line, _, _), (excluded, _) in branches.items()]})
    return branches, {(*function, pc): reason for function in helpers for pc in edges[function]}, result


def reviewed_guide_compiler_method(runtime, order, coverage, fingerprint):
    """Keep the Guide pack compiler-only body visible as unexecuted."""
    reviewed = {
        "96cea4ec30c02937edc0465e8739b8a7fc3fc55223af1bb332a1a545ae03ce16",
        "564d71021b014f369635f428fcee743b2037d57d789b87b2ab7181bb4db93df9",
        "b13d58694cada9bddd3768afc7aa218619ef0713fa7b35907387319dcdb447cb",
        "e4d23f7a55594e80c9a6b6efcdbeded73c83d9f4e7afc42723606908ce232149",
        "98d47e2f236711ff32eb4059ca5c347fd7f635dfae1d3b8ea2315fed685a9a5b",
        "a93cfc5c4875daca6423206e84e5dff544a3cd240097dd49d3721f8314296d58",
        "1a553f83ca5070be2e6b23e96c39a95626e4eb213b5c173f8c23804dceac09a9",
        "a7f9d0fa4d3b05a8cb1b539f5c9b6f566b1575d760d8db213081b75b9e6c93ec",
        "43b91dac3726c97acf74166397019881feb6a814f41fe1becda9895570b6401b",
        "a226591b9407e801b6527a15f731bb67fb2f906de0f1134f04cbdbb72ef36cbc",
        "4a3a4ae26256633ece25c2033db27ac1e09bb3e97048eb4af0e5d3c18dd392cf",
        "5cda773526a074b89c6b424d784083368ee62d904f8fb446b4db53b156e3f38f",
        "86745ad550332c5b8a238185e75625541e366e41209aa10b4d24d35f075188f0",
        "c26f0779be3bbc6b6b95a238e947c6cd696652fd412ec97e10fdda2aa47ba4fe",
        "ca237234aac0165cb713ea6ee50b2fd36067909c25e73f63f02919631436b34b",
        "9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
        "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
        NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
        *DETAILS_LAYOUT_FINGERPRINTS,
    }
    member, first, last, prototype = "DataIndex.lua", 5043, 5075, 273
    name = "GetGuideTargetActivities"
    result = {"ordered_lua_sha256": fingerprint, "method": name, "reviewed_lua_matches": fingerprint in reviewed}
    if not result["reviewed_lua_matches"]:
        return {}, result

    # The reviewed package has no dynamic lookup of this method. Check that
    # its sole literal reference is the definition that sets up the closure.
    reference = re.compile(r"\b" + name + r"\b")
    references = []
    for path in order:
        with (runtime / path).open(encoding="utf-8") as source:
            references.extend((path, line_no, line.strip()) for line_no, line in enumerate(source, 1)
                              if reference.search(line))
    if references != [(member, first, f"function BigBiSList:{name}(context, options)")]:
        raise ValueError("The packaged Guide compiler method gained a runtime reference")

    body = {site: hits for site, hits in coverage.items() if site[:2] == (member, prototype)}
    if not body or any(hits or not first < site[3] <= last for site, hits in body.items()):
        raise ValueError("The Guide compiler-only prototype disagrees with the package coverage")
    reason = ("The reviewed TOC has no recorded caller or dynamic dispatch of this method. "
              "Its only project entry points are the offline Guide compiler and source audit.")
    result.update(definition={"member": member, "line": first}, prototype=prototype, proof=reason,
                  offline_callers=["tools/build_forever_guide.lua", "tools/audit_forever_guide_routes.lua"],
                  statements=sum(site[4] == "BBLSTATEMENT" for site in body),
                  branch_outcomes=2 * sum(site[4] != "BBLSTATEMENT" for site in body))
    return {site[:3]: reason for site in body}, result


def reviewed_unused_runtime_methods(runtime, order, coverage, edges, closures, fingerprint):
    """Keep detached shared methods and their callbacks in the package inventory."""
    reviewed = {"9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
                "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
                NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
                *DETAILS_LAYOUT_FINGERPRINTS}
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": fingerprint in reviewed,
              "methods": [], "counterexamples": []}
    if fingerprint not in reviewed:
        return {}, result

    methods = {
        ("UI.lua", "UI"): {
            "GetAccessStatus": 2063, "FormatSellerOptions": 2666, "GetContextSourceSummary": 2749,
            "ClearTransientCaches": 3159, "ValidateSourceTypeFilter": 3307, "ValidateZoneFilter": 3330,
            "ValidateReputationFilter": 3353, "CreateOwnershipBadge": 5732, "CreateAccessBadge": 5774,
            "CreateRankBadge": 5799, "GetGearUsefulThrough": 5928, "CreateSettingsSectionHeader": 10106,
            "CreateDetailsTitle": 10746, "BuildPhaseUseText": 11189,
        },
        ("DataIndex.lua", "BigBiSList"): {
            "FormatSourceRate": 1124, "GetSlotOrder": 4486, "GetPhaseShortName": 4516, "GetItemMeta": 4979,
            "GetItemLevelingRecommendationUses": 6050, "GetLevelingEquipmentComparison": 6125,
            "GetItemNextLevelingUseForSpec": 6150, "GetAvailableFilterSourceTypes": 8388,
            "GetAvailableFilterZones": 8392, "GetAvailableFilterCosts": 8396,
            "GetAvailableFilterVendors": 8400, "GetAvailableFilterReputations": 8404,
        },
        ("Config.lua", "BigBiSList"): {"GetTooltipSpecFilterKey": 1157, "ApplyDetectedDefaultSelection": 1201},
        ("Widgets.lua", "Widgets"): {
            "SwapAdvice": 1347, "AddGearAdviceLines": 1515, "MeasureTextHeight": 1794,
            "ClearChildren": 2441, "CreateSectionHeader": 2460,
        },
    }
    ui_source = (runtime / "UI.lua").read_text(encoding="utf-8")
    if fingerprint in {WISHLIST_FACET_PACKAGE_FINGERPRINT, *WISHLIST_TAB_RETURN_LAYOUT_FINGERPRINTS}:
        methods["ForeverGuide.lua", "rating"] = {"RestoreSavedAction": 1682}
        methods["ForeverGearRating.lua", "rating"] = {"HasGuideRoleStats": 2863, "GetQualifyingUpgrade": 5666}
    steps = re.findall(r'(?m)^    local steps = \{([^{}]+)\}$', ui_source)
    names = re.findall(r'"([^"]+)"', steps[0]) if len(steps) == 1 else []
    expected = ["CreateHeader", "CreateContextBar", "CreatePhaseBar", "CreateTabBar", "CreateBody", "CreateStatusBar"]
    if names != expected or ui_source.count("self[steps[step]](self, frame)") != 1:
        raise ValueError("The reviewed UI construction dispatch changed")
    result["constructed_ui_calls"] = names

    # The fingerprint binds the other indirect calls to the reviewed receivers:
    # native tooltip lines, frame texture getters, local dispatch tables and
    # library registrations. None dispatches a method on these addon tables.
    references = {name.encode(): [] for group in methods.values() for name in group}
    sources = {}
    for member in order:
        sources[member] = (runtime / member).read_bytes()
        for word in re.finditer(rb"[A-Za-z_]\w*", sources[member]):
            if word[0] in references:
                references[word[0]].append((member, word.start()))

    roots = {(function[0], line): (function, creation, local_name)
             for function, (creation, line, local_name) in closures.items() if creation[1] == 1}
    sites_by_address = {site[:3]: (site, mask) for site, mask in coverage.items()}
    proofs = {}
    for (member, owner), group in methods.items():
        source = sources[member]
        source_lines = source.splitlines()
        for name, line in group.items():
            line = guide_details_source_line(fingerprint, member, line)
            locations = references[name.encode()]
            definition_only = (len(locations) == 1 and locations[0][0] == member
                               and source.count(b"\n", 0, locations[0][1]) + 1 == line
                               and source_lines[line - 1].startswith(f"function {owner}:{name}(".encode()))
            function, creation, local_name = roots[member, line]
            opcode, bind, alternate = edges[creation[:2]][creation[2]]
            if (not definition_only or opcode != "CLOSURE" or alternate != -1 or local_name != "-"
                    or edges[creation[:2]].get(bind, (None,))[0] != "SETTABLE"):
                raise ValueError(f"The reviewed package binding for {name} changed")

            reason = (f"The exact package only binds {owner}:{name} in {member} at line {line}. "
                      "No packaged reference or reviewed indirect dispatch names the method.")
            body = {(*function, address): reason for address in edges[function]}
            propagate_unreachable_closures(edges, closures, body)
            body_sites = [sites_by_address[address] for address in body if address in sites_by_address]
            if not body_sites:
                raise ValueError(f"The reviewed method {name} has no measured coverage inventory")
            observed = [{"prototype": site[1], "pc": site[2], "line": site[3], "hit_mask": mask}
                        for site, mask in body_sites if mask]
            if observed:
                result["counterexamples"].append({"member": member, "method": name, "observed": observed})
                continue
            proofs.update(body)
            result["methods"].append({"member": member, "owner": owner, "method": name, "line": line,
                                      "prototype": function[1], "creation_pc": creation[2], "binding_pc": bind,
                                      "proof": reason})
    return proofs, result


def reviewed_detached_widget_advice(runtime, order, coverage, edges, closures, fingerprint):
    """Prove formatters reached only from the detached SwapAdvice method."""
    reviewed = {"9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
                "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
                NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
                *DETAILS_LAYOUT_FINGERPRINTS}
    report = {"ordered_lua_sha256": fingerprint, "functions": []}
    if fingerprint not in reviewed:
        return {}, report
    member = "Widgets.lua"
    layout = {
        "SwapAdvice": (1347, False, ()),
        "SwapDecisionSummary": (1164, False, (("SwapAdvice", 1362),)),
        "DecisionReason": (1280, False, (("SwapDecisionSummary", 1168), ("SwapDecisionSummary", 1171))),
        "tradeoff": (1068, True, (("SwapDecisionSummary", 1183), ("DecisionReason", 1324))),
        "mechanicReason": (1084, True, (("SwapDecisionSummary", 1174), ("DecisionReason", 1310))),
        "joinBenefits": (1128, True, (("armorTradeoff", 1161), ("armorTradeoff", 1161),
            ("SwapDecisionSummary", 1186), ("SwapDecisionSummary", 1195), ("SwapDecisionSummary", 1199),
            ("SwapDecisionSummary", 1199), ("SwapDecisionSummary", 1205))),
        "procDamage": (1144, True, (("SwapDecisionSummary", 1180), ("SwapDecisionSummary", 1182))),
        "armorTradeoff": (1150, True, (("SwapDecisionSummary", 1177),)),
    }
    terms = re.compile(r"\b(" + "|".join(layout) + r")\b")
    locations = {name: [] for name in layout}
    for path in order:
        with (runtime / path).open(encoding="utf-8") as source:
            for line, text in enumerate(source, 1):
                for name in terms.findall(text):
                    locations[name].append((path, line))
    roots = {(definition, local_name): (function, creation)
             for function, (creation, definition, local_name) in closures.items()
             if creation[:2] == (member, 1)}
    source_lines = (runtime / member).read_text(encoding="utf-8").splitlines()
    measured_lines = {(site[:2], site[3]) for site in coverage if site[0] == member}
    functions, proofs = {}, {}
    for name, (line, local, _) in layout.items():
        signature = ("local function " if local else "function Widgets:") + name + "("
        function, creation = roots[line, name if local else "-"]
        opcode, binder, alternate = edges[creation[:2]][creation[2]]
        if (not source_lines[line - 1].startswith(signature) or opcode != "CLOSURE" or alternate != -1
                or not local and edges[creation[:2]].get(binder, (None,))[0] != "SETTABLE"):
            raise ValueError(f"The reviewed comparison formatter binding changed at {member}:{line}")
        functions[name] = function
    for name, (line, _, callers) in layout.items():
        expected = sorted((member, position) for position in (line, *(site for _, site in callers)))
        if sorted(locations[name]) != expected or any(
                (functions[caller], site) not in measured_lines for caller, site in callers):
            raise ValueError(f"The reviewed comparison formatter reference changed for {name}")
        if not callers:
            continue
        function = functions[name]
        reason = (f"The only packaged references to {name} are from the reviewed detached SwapAdvice call tree. "
                  f"Its recorded callers are {', '.join(f'{caller}:{site}' for caller, site in callers)}.")
        proofs.update({(*function, pc): reason for pc in edges[function]})
        report["functions"].append({"name": name, "member": member, "line": line, "prototype": function[1],
                                    "callers": [dict(name=caller, line=site) for caller, site in callers], "proof": reason})
    propagate_unreachable_closures(edges, closures, proofs)
    return proofs, report


def reviewed_legacy_planner_paths(runtime, coverage, edges, fingerprint):
    """Keep legacy planner branches and helper bodies in the package denominator."""
    reviewed = {
        "96cea4ec30c02937edc0465e8739b8a7fc3fc55223af1bb332a1a545ae03ce16",
        "e4d23f7a55594e80c9a6b6efcdbeded73c83d9f4e7afc42723606908ce232149",
        "98d47e2f236711ff32eb4059ca5c347fd7f635dfae1d3b8ea2315fed685a9a5b",
        "a93cfc5c4875daca6423206e84e5dff544a3cd240097dd49d3721f8314296d58",
        "1a553f83ca5070be2e6b23e96c39a95626e4eb213b5c173f8c23804dceac09a9",
        "a7f9d0fa4d3b05a8cb1b539f5c9b6f566b1575d760d8db213081b75b9e6c93ec",
        "43b91dac3726c97acf74166397019881feb6a814f41fe1becda9895570b6401b",
        "a226591b9407e801b6527a15f731bb67fb2f906de0f1134f04cbdbb72ef36cbc",
        "4a3a4ae26256633ece25c2033db27ac1e09bb3e97048eb4af0e5d3c18dd392cf",
        "5cda773526a074b89c6b424d784083368ee62d904f8fb446b4db53b156e3f38f",
        "86745ad550332c5b8a238185e75625541e366e41209aa10b4d24d35f075188f0",
        "c26f0779be3bbc6b6b95a238e947c6cd696652fd412ec97e10fdda2aa47ba4fe",
        "ca237234aac0165cb713ea6ee50b2fd36067909c25e73f63f02919631436b34b",
        "9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
        "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
        NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
        *DETAILS_LAYOUT_FINGERPRINTS,
    }
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": fingerprint in reviewed,
              "branches": [], "helper_prototypes": []}
    if not result["reviewed_lua_matches"]:
        return {}, {}, result
    member, planner = "DataIndex.lua", 379
    lines = (runtime / member).read_text(encoding="utf-8").splitlines()
    guard = ("local upgradeBaselines = not self.isForever and "
             "buildUpgradeBaselines(self, className, specName, selectedPhaseKey, filters.ownedItems)")
    use_guard = "if upgradeBaselines then"
    if [lines[line - 1].strip() for line in (7841, 7927)] != [guard, use_guard]:
        raise ValueError("The reviewed legacy planner guards have changed")
    branches = (
        (28, 7841, (30, 38), "The reviewed planner callers bind self to BigBiSList, whose packaged isForever flag is true."),
        (401, 7927, (403, 411), "The guarded assignment leaves upgradeBaselines false and the value has no later writer."),
    )
    proofs = {}
    for pc, line, successors, reason in branches:
        site = (member, planner, pc, line, "TEST", -1)
        if site not in coverage or edges[member, planner].get(pc) != ("TEST", *successors):
            raise ValueError(f"Reviewed legacy planner decision changed at {member}:{line}")
        if coverage[site] & 1:
            raise ValueError(f"Reviewed legacy planner path executed at {member}:{line}")
        if coverage[site] & 2:
            proofs[site] = 0, reason
            result["branches"].append({"prototype": planner, "pc": pc, "line": line, "excluded": 0, "proof": reason})
    if len(proofs) != len(branches):
        return proofs, {}, result

    # Only the excluded caller edges can enter these local helpers.
    helpers = (
        (322, 6170, 6185, "addOwnedUseContext"), (323, 6187, 6206, "addOwnedItemToUpgradeBaseline"),
        (324, 6208, 6214, "sortUpgradeBaseline"), (325, 6211, 6211, "sortUpgradeBaseline comparator"),
        (326, 6216, 6236, "buildUpgradeBaselines"), (327, 6238, 6250, "applyPlannerUpgradeMetadata"),
        (328, 6252, 6296, "annotatePlannerUpgradeGroup"), (329, 6292, 6292, "owned alternative comparator"),
    )
    body_proofs = {}
    for proto, first, last, method in helpers:
        body = {site: hits for site, hits in coverage.items() if site[:2] == (member, proto)}
        if not body or any(hits or not first <= site[3] <= last for site, hits in body.items()):
            raise ValueError(f"Reviewed legacy planner helper {method} disagrees with package coverage")
        reason = f"The reviewed local helper {method} is reachable only from the excluded planner edges at 7841 and 7927."
        body_proofs.update({site[:3]: reason for site in body})
        result["helper_prototypes"].append({"name": method, "prototype": proto, "first": first, "last": last})
    return proofs, body_proofs, result


def reviewed_prepared_planner_dispatch(runtime, order, coverage, edges, workspace):
    """Retain the retired Planner mode inside shared preparation in the inventory."""
    fingerprint = workspace["ordered_lua_sha256"]
    reviewed = {"9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
                "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
                NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
                *DETAILS_LAYOUT_FINGERPRINTS}
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": fingerprint in reviewed,
              "branches": [], "counterexamples": []}
    if fingerprint not in reviewed or not any(entry["renderer"] == "RenderPlannerTab"
                                          for entry in workspace["renderer_prototypes"]):
        return {}, {}, result

    # A remembered target only comes from GetWorkspaceTarget's allowlist.
    # UI:RenderPhaseTab always passes phase. The only other explicit Planner
    # call is inside the independently excluded legacy renderer.
    ui, browse = "UI.lua", "ForeverBrowse.lua"
    sources = {member: (runtime / member).read_text(encoding="utf-8").splitlines() for member in (ui, browse)}
    expected = {
        (ui, 3531): 'if tab ~= "Gear Guide" and tab ~= "Equipped" and tab ~= "Wishlist" and tab ~= "By Slot" then return end',
        (ui, 3557): 'local target = {key = key, tab = tab, mode = mode, selection = selection, phase = phase, level = level, owned = owned,',
        (ui, 8659): 'if self.RenderEndgamePage and self:RenderEndgamePage("phase", selection, filters) then return end',
        (ui, 8882): 'if self.RenderEndgamePage and self:RenderEndgamePage("planner", selection, filters) then return end',
        (ui, 8890): 'self:RenderListModel(self:BuildPlannerModel(rows, actions))',
        (ui, 13411): 'local target = self:GetWorkspaceTarget(location[1], location[2])',
        (ui, 13417): 'self:PrepareWorkspaceTarget(target)',
        (ui, 13452): 'self:RenderEndgamePage(tab == "Upgrades" and "planner" or "phase", selection, filters, target)',
        (browse, 2012): 'model = self:BuildPlannerModel(rows, actions, target)',
    }
    if any(sources[member][guide_details_source_line(fingerprint, member, line) - 1].strip() != value
           for (member, line), value in expected.items()):
        raise ValueError("The reviewed Forever planner caller source changed")
    references = {
        "PrepareWorkspaceTarget": [(ui, 13417), (ui, 13443)],
        "RenderEndgamePage": [(ui, 8659), (ui, 8882), (ui, 13452), (browse, 1890)],
        "BuildPlannerModel": [(ui, 8890), (ui, 8900), (browse, 2012)],
    }
    references = {name: [(member, guide_details_source_line(fingerprint, member, line))
                         for member, line in calls] for name, calls in references.items()}
    pattern = re.compile(r"\b(" + "|".join(references) + r")\b")
    observed = {name: set() for name in references}
    for member in order:
        with (runtime / member).open(encoding="utf-8") as stream:
            for line, value in enumerate(stream, 1):
                for name in pattern.findall(value):
                    observed[name].add((member, line))
    if any(observed[name] != set(calls) for name, calls in references.items()):
        raise ValueError("The reviewed Forever planner references changed")
    result["references"] = references

    argument = (ui, 904, 33, guide_details_source_line(fingerprint, ui, 13452), "EQ", -1)
    if argument not in coverage or edges[ui, 904].get(33) != ("EQ", 35, 38):
        raise ValueError("The reviewed workspace Planner argument no longer has the same bytecode")
    if not coverage[argument]:
        return {}, {}, result

    decisions = (
        (ui, 904, 33, 13452, 0, 35, 38),
        (browse, 104, 106, 1907, 0, 108, 111),
        (browse, 104, 113, 1908, 0, 115, 118),
        (browse, 104, 248, 1935, 1, 250, 260),
        (browse, 107, 13, 1940, 0, 15, 16),
        (browse, 108, 78, 1994, 0, 80, 93),
        (browse, 108, 160, 2010, 0, 162, 184),
        (browse, 104, 407, 2037, 0, 409, 413),
        (browse, 104, 417, 2040, 0, 419, 423),
        (browse, 104, 424, 2041, 0, 426, 429),
    )
    reason = ("The remembered target must be in GetWorkspaceTarget's allowlist. Its endgame preparation "
              "passes phase. The only other reachable caller, RenderPhaseTab, also passes phase.")
    outcomes = {}
    for member, ordinal, pc, line, excluded, first, second in decisions:
        line = guide_details_source_line(fingerprint, member, line)
        site = member, ordinal, pc, line, "EQ", -1
        if site not in coverage or edges[member, ordinal].get(pc) != ("EQ", first, second):
            raise ValueError(f"The reviewed Planner outcome changed at {member}:{line}")
        if coverage[site] & (1 << excluded):
            result["counterexamples"].append({"member": member, "prototype": ordinal, "pc": pc, "line": line,
                                              "observed_excluded_outcome": excluded})
        outcomes[site] = excluded, reason
        result["branches"].append({"member": member, "prototype": ordinal, "pc": pc, "line": line,
                                   "excluded": excluded, "proof": reason})

    function = ui, 556
    body = {site: hits for site, hits in coverage.items() if site[:2] == function}
    first, last = (guide_details_source_line(fingerprint, ui, line) for line in (8901, 8919))
    if not body or any(not first <= site[3] <= last for site in body):
        raise ValueError("The reviewed Planner list builder does not match its prototype")
    for site, hits in body.items():
        if hits:
            result["counterexamples"].append({"member": ui, "prototype": site[1], "pc": site[2],
                                              "line": site[3], "observed_hit_mask": hits})
    if result["counterexamples"]:
        mismatch = result["counterexamples"][0]
        raise ValueError(f"The reviewed prepared Planner path executed at {mismatch['member']}:{mismatch['line']}")
    result["builder_prototype"] = function[1]
    unreachable = {(*function, address): "BuildPlannerModel has only the excluded legacy renderer and the excluded Planner preparation caller."
                   for address in edges[function]}
    return outcomes, unreachable, result


def reviewed_endgame_prepared_target(runtime, order, coverage, edges, workspace, indexed):
    """Prove which endgame renderer accepts a reachable prepared workspace."""
    fingerprint = workspace["ordered_lua_sha256"]
    report = {"ordered_lua_sha256": fingerprint, "branches": [], "references": {}}
    if fingerprint not in {
        "9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
        "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
        NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
        *DETAILS_LAYOUT_FINGERPRINTS,
    } or not indexed["branches"] or not any(entry["renderer"] == "RenderPlannerTab"
                                            for entry in workspace["renderer_prototypes"]):
        return {}, report
    ui, browse, rating = "UI.lua", "ForeverBrowse.lua", "ForeverGearRating.lua"
    source = {name: (runtime / name).read_text(encoding="utf-8").splitlines() for name in (ui, browse, rating)}
    expected = {
        (ui, 3136): "self.currentFilterPayload, self.currentWorkspaceTarget = nil, nil",
        (ui, 3147): "self.currentFilterPayload, self.currentWorkspaceTarget = nil, nil",
        (ui, 3428): 'return BigBiSList.isForever and (tab == "By Slot" or tab == "Gear Guide")',
        (ui, 3429): "and self.HasIndexedGear and self:HasIndexedGear()",
        (ui, 3457): "if not active or not self:IsWorkspaceTargetActive(active) then return end",
        (ui, 3465): "if revision ~= self.browseDisplayRevision or active ~= self.currentWorkspaceTarget",
        (ui, 3466): "or not self:IsWorkspaceTargetActive(active) then return end",
        (ui, 3470): 'if active.mode == "leveling" then self:RenderLevelingTab() else self:RenderPhaseTab() end',
        (ui, 3526): "self.currentWorkspaceTarget = self.HasIndexedGear and self:HasIndexedGear() and self:GetWorkspaceTarget(tab, mode)",
        (ui, 3531): 'if tab ~= "Gear Guide" and tab ~= "Equipped" and tab ~= "Wishlist" and tab ~= "By Slot" then return end',
        (ui, 3549): "local unified = self:IsPreparedBisList(tab)",
        (ui, 3558): "filters = filters, access = access, state = presentation, density = density, unified = unified}",
        (ui, 3581): "and normalizeTabName(self:GetSelection().tab) == target.tab and self:IsLevelingMode() == (target.mode == \"leveling\")",
        (ui, 4479): 'self:Invalidate("presentation", "settings-return")',
        (ui, 4664): 'self:Invalidate("query", "tab")',
        (ui, 8657): "local filters = self.currentFilterPayload or self:BuildFilterPayload()",
        (ui, 12030): "self.refreshInProgress = true",
        (ui, 12039): "self:BuildFilterPayload()",
        (ui, 12066): 'elseif tabName == "By Slot" then',
        (ui, 12067): "self:RenderPhaseTab()",
        (ui, 13411): "local target = self:GetWorkspaceTarget(location[1], location[2])",
        (ui, 13417): "self:PrepareWorkspaceTarget(target)",
        (ui, 13451): "else",
        (ui, 13452): 'self:RenderEndgamePage(tab == "Upgrades" and "planner" or "phase", selection, filters, target)',
        (browse, 1891): "local target = prepare or self.currentWorkspaceTarget",
        (browse, 1897): "if target and target.unified then return self:RenderPreparedEndgame(target, context, prepare) end",
        (rating, 271): "if addon.UI and (addon.UI.refreshInProgress or addon.UI.guidePainting) then return end",
    }
    for (name, line), text in expected.items():
        line = guide_details_source_line(fingerprint, name, line)
        if source[name][line - 1].strip() != text:
            raise ValueError(f"The reviewed endgame target invariant changed at {name}:{line}")
    references = {
        "RenderEndgamePage": {(ui, 8659), (ui, 8882), (ui, 13452), (browse, 1890)},
        "RenderPhaseTab": {(ui, 3470), (ui, 8655), (ui, 12067)},
        "PrepareWorkspaceTarget": {(ui, 13417), (ui, 13443)},
        "GetWorkspaceTarget": {(ui, 3526), (ui, 3530), (ui, 13411)},
    }
    references = {name: {(member, guide_details_source_line(fingerprint, member, line))
                         for member, line in calls} for name, calls in references.items()}
    pattern = re.compile(r"\b(" + "|".join(references) + r")\b")
    observed = {name: set() for name in references}
    for name in order:
        with (runtime / name).open(encoding="utf-8") as text:
            for line, statement in enumerate(text, 1):
                for identifier in pattern.findall(statement):
                    observed[identifier].add((name, line))
    if observed != references:
        raise ValueError("The reviewed endgame target has new callers or writers")
    report["references"] = {name: sorted(sites) for name, sites in observed.items()}

    writes = [(line, value.strip()) for line, value in enumerate(source[ui], 1)
              if re.search(r"\b(?:self|self\.UI)\.currentWorkspaceTarget\s*=(?!=)", value)]
    expected_writes = [guide_details_source_line(fingerprint, ui, line) for line in (3136, 3147, 3526, 3657, 14121)]
    if [line for line, _ in writes] != expected_writes:
        raise ValueError("The reviewed workspace target has new assignments")
    report["target_writers"] = writes

    reason = ("The indexed Forever table keeps its By Slot target paired with the controls payload. "
              "Visible refresh and scheduled redraw select the current prepared tab. "
              "Remembered phase preparation only accepts the By Slot target there. "
              "The target constructor marks these tabs unified before they enter the endgame renderer.")
    outcomes = {}
    line = guide_details_source_line(fingerprint, browse, 1897)
    for pc, successor in ((56, 58), (59, 61)):
        key = browse, 104, pc, line, "TEST", -1
        if key not in coverage or edges[browse, 104].get(pc) != ("TEST", successor, 68):
            raise ValueError(f"The reviewed endgame target decision changed at {browse}:{line}/{pc}")
        if coverage[key] & 2:
            raise ValueError(f"The reviewed endgame target fallback executed at {browse}:{line}/{pc}")
        if coverage[key] & 1:
            outcomes[key] = 1, reason
            report["branches"].append({"member": browse, "prototype": 104, "pc": pc,
                                       "line": line, "excluded": 1, "proof": reason})
    return outcomes, report


def reviewed_guide_purpose_arguments(runtime, order, coverage, edges, fingerprint):
    """Certify the packaged Guide's omitted comparison arguments."""
    reviewed = fingerprint in WISHLIST_TAB_RETURN_LAYOUT_FINGERPRINTS
    report = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": reviewed, "references": [], "branches": []}
    if not reviewed:
        return {}, report
    member = "ForeverGearRating.lua"
    terms = re.compile(r"\b(?:GetGearPurpose|statPurpose)\b")
    references = [(name, number, line.strip()) for name in order
                  for number, line in enumerate((runtime / name).read_text(encoding="utf-8").splitlines(), 1)
                  for _ in terms.finditer(line)]
    expected = [
        (member, 6050, "local function statPurpose(context, item, swap)"),
        (member, 6081, "function rating:GetGearPurpose(context, item, swap, note)"),
        (member, 6089, "return purpose or reviewedPurpose(context, note) or statPurpose(context, item, swap), effect"),
        ("UI.lua", 6320, 'view.today = service:GetGearPurpose(context, item) or target.purpose or "Special use"'),
    ]
    if sorted(references) != sorted(expected):
        raise ValueError("The reviewed Guide purpose call sites changed")
    report["references"] = [{"member": name, "line": number, "source": source} for name, number, source in references]
    # The exact packed order and source fingerprint bind the reviewed method
    # dispatch. The one caller omits swap and note. Lua initializes them to
    # nil, and the method forwards the same swap to the private fallback.
    reason = "The only shipped Guide purpose caller omits swap, and the method forwards that nil to the private fallback."
    fixed = {}
    for ordinal, pc, line, successors in ((325, 3, 6051, (5, 13)), (327, 1, 6082, (3, 10))):
        site = (member, ordinal, pc, line, "TEST", -1)
        if site not in coverage or edges[member, ordinal].get(pc) != ("TEST", *successors):
            raise ValueError(f"The reviewed Guide purpose nil guard changed at {member}:{line}")
        if coverage[site] & 1:
            report["counterexample"] = {"prototype": ordinal, "pc": pc, "line": line, "hit_mask": coverage[site]}
            report["branches"] = []
            return {}, report
        fixed[site] = 0, reason
        report["branches"].append({"prototype": ordinal, "pc": pc, "line": line, "excluded": 0, "proof": reason})
    return fixed, report


def reviewed_comparison_arguments(runtime, order, coverage, edges, excluded, fingerprint):
    """Prove argument and service guards without excluding the comparison caller."""
    callers = {
        "43b91dac3726c97acf74166397019881feb6a814f41fe1becda9895570b6401b": (10964, 697, 0),
        "a226591b9407e801b6527a15f731bb67fb2f906de0f1134f04cbdbb72ef36cbc": (10964, 697, 0),
        "4a3a4ae26256633ece25c2033db27ac1e09bb3e97048eb4af0e5d3c18dd392cf": (10964, 697, 0),
        "5cda773526a074b89c6b424d784083368ee62d904f8fb446b4db53b156e3f38f": (11010, 701, 0),
        "86745ad550332c5b8a238185e75625541e366e41209aa10b4d24d35f075188f0": (11016, 701, 0),
        "c26f0779be3bbc6b6b95a238e947c6cd696652fd412ec97e10fdda2aa47ba4fe": (11024, 701, 0),
        "ca237234aac0165cb713ea6ee50b2fd36067909c25e73f63f02919631436b34b": (11024, 701, 11),
        "9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44": (11024, 701, 11),
        "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0": (11024, 701, 11),
        NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT: (11024, 701, 11),
        GUIDE_DETAILS_PACKAGE_FINGERPRINT: (11027, 701, 11),
        **dict.fromkeys(HIDDEN_COLLECTION_PACKAGE_FINGERPRINTS, (11035, 701, 11)),
        WISHLIST_TAB_PACKAGE_FINGERPRINT: (11052, 701, 13),
        **dict.fromkeys(OPEN_INSPECTOR_LAYOUT_FINGERPRINTS, (11056, 701, 13)),
        RING_INSPECTOR_PACKAGE_FINGERPRINT: (11073, 701, 14),
        RING_COMPARE_RETURN_PACKAGE_FINGERPRINT: (11073, 701, 27),
        WISHLIST_FACET_PACKAGE_FINGERPRINT: (11090, 701, 27),
        **dict.fromkeys(WISHLIST_TAB_RETURN_LAYOUT_FINGERPRINTS, (11092, 701, 27)),
    }
    caller = callers.get(fingerprint)
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": caller is not None, "branches": [], "references": []}
    if caller is None:
        return {}, result

    name, member, prototype = "CompareRecommendationItems", "DataIndex.lua", 302
    ui_line, ui_prototype, comparison_offset = caller
    references = [(file, index, line.strip()) for file in order
                  for index, line in enumerate((runtime / file).read_text(encoding="utf-8").splitlines(), 1)
                  if name in line]
    if [(file, line) for file, line, _ in references] != [
        (member, 5590), (member, 6265), (member, 6286), (member, 6467), ("UI.lua", ui_line),
        ("ComparisonUI.lua", 549 + comparison_offset), ("ComparisonUI.lua", 555 + comparison_offset),
    ]:
        raise ValueError("The reviewed comparison call sites changed")
    result["references"] = [{"member": file, "line": line, "source": code} for file, line, code in references]
    ui_call = ("UI.lua", ui_prototype, 191)
    if ui_call not in excluded:
        result["pending"] = "The only eight-argument comparison call requires its Forever graph exclusion."
        return {}, result

    # The exact TOC always assigns the table before any caller can run. The
    # reviewed package never replaces it. The remaining callers bind self to the addon.
    service, index = "ForeverGearRating.lua", order.index(member)
    if order.index(service) > index or (runtime / service).read_text(encoding="utf-8").splitlines()[:3] != [
            "local addon = BigBiSList", "local rating = {}", "addon.ForeverGearRating = rating"]:
        raise ValueError("The reviewed comparison service initialization changed")
    argument = "Every remaining packaged comparison call omits candidateRow, so the argument and its derived link are nil."
    rating = "The Forever TOC initializes the rating table before DataIndex. All remaining callers bind self to the addon."
    argument_guards = (
        (55, 5601, "TESTSET", (57, 58), 0, argument),
        (59, 5602, "TEST", (61, 67), 0, argument),
        (73, 5604, "TEST", (75, 82), 0, argument),
    )
    service_guards = (
        (42, 5600, "TEST", (44, 151), 1, rating),
        (161, 5622, "TEST", (163, 173), 0, rating),
        (176, 5623, "TEST", (178, 239), 0, "The false scoring fallback guard leaves state false."),
    )
    # Scoring oracles can directly provide an exact candidate row. Keep those
    # observed branches and withhold the dependent graph exclusions as a group.
    argument_hits = []
    proof = {}
    for pc, line, opcode, successors, outcome, reason in argument_guards + service_guards:
        site = (member, prototype, pc, line, opcode, -1)
        if site not in coverage or edges[member, prototype].get(pc) != (opcode, *successors):
            raise ValueError(f"The reviewed comparison decision changed at {member}:{line}")
        if reason == argument and coverage[site] & (1 << outcome):
            argument_hits.append({"prototype": prototype, "pc": pc, "line": line, "hit_mask": coverage[site]})
    result["argument_proof_counterexamples"] = argument_hits
    for pc, line, opcode, _, outcome, reason in service_guards + (() if argument_hits else argument_guards):
        site = (member, prototype, pc, line, opcode, -1)
        if coverage[site] & (1 << outcome):
            raise ValueError(f"A reviewed excluded comparison outcome executed at {member}:{line}")
        proof[site] = outcome, reason
        result["branches"].append({"prototype": prototype, "pc": pc, "line": line, "excluded": outcome, "proof": reason})
    result["excluded_ui_call"] = {"member": ui_call[0], "prototype": ui_call[1], "pc": ui_call[2],
                                  "proof": excluded[ui_call]}
    return proof, result


def reviewed_compact_data_index(runtime, order, coverage, edges, fingerprint):
    """Derive the index's legacy path exclusion from the exact generated payload."""
    reviewed = {
        "43b91dac3726c97acf74166397019881feb6a814f41fe1becda9895570b6401b",
        "5cda773526a074b89c6b424d784083368ee62d904f8fb446b4db53b156e3f38f",
        "86745ad550332c5b8a238185e75625541e366e41209aa10b4d24d35f075188f0",
        "c26f0779be3bbc6b6b95a238e947c6cd696652fd412ec97e10fdda2aa47ba4fe",
        "ca237234aac0165cb713ea6ee50b2fd36067909c25e73f63f02919631436b34b",
        "9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
        "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
        NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
        *DETAILS_LAYOUT_FINGERPRINTS,
    }
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": fingerprint in reviewed, "branches": []}
    if not result["reviewed_lua_matches"]:
        return {}, result
    data, index = "DataForever.lua", "DataIndex.lua"
    if order.index(data) >= order.index(index):
        raise ValueError("The reviewed compact payload must load before the index")
    generated = (runtime / data).read_text(encoding="utf-8").splitlines()
    writes = ((2, "BigBiSListData = {"), (168253, '    ["format"] = 2,'),
              (176979, '    ["source_types"] = {'), (676222, '    ["zones"] = {'),
              (676322, "local index = BigBiSListData.runtime_indexes"),
              (676324, "index.fallback_records = BigBiSListData.item_fallbacks"))
    if any(generated[line - 1] != source for line, source in writes):
        raise ValueError("The reviewed top-level compact data fields changed")
    indexes = generated[176727 - 1]
    if (not indexes.startswith('    ["runtime_indexes"] = {')
            or not all(field in indexes for field in ('["uses_by_phase"]={["PR"]=', '["item_fallbacks"]={'))):
        raise ValueError("The reviewed generated index tables changed")

    # The reviewed TOC has a single top-level data table assignment. Package
    # consumers read this table and write only other fields or values below it.
    # A changed archive requires renewed review of aliases and dynamic writes.
    result["generated_fields"] = [{"member": data, "line": line, "source": source.strip()} for line, source in writes]
    source = (runtime / index).read_text(encoding="utf-8").splitlines()
    expected = {4669: "local data = BigBiSListData or {}", 4670: "local compact = data.format == 2",
                4671: "local sharedBase = indexIsCurrent and compact and self.progressionBase or nil",
                4702: "sourceTypes = compact and (data.source_types or {}) or {},",
                4703: "zones = compact and (data.zones or {}) or {},",
                4732: "if compact then", 4733: "local generated = data.runtime_indexes",
                4749: ('byId("itemRecordsById", "item", data.items, '
                       'generated and generated.item_records == data.items and generated.items)'),
                4751: "generated and generated.fallback_records == data.item_fallbacks and generated.item_fallbacks)",
                4772: "local generatedUses = generated and generated.uses_by_phase",
                4773: "and generated.use_records == data.uses and generated.uses_by_phase[contentPhase]",
                4965: "if compact and not sharedBase then"}
    if any(source[line - 1].strip() != text for line, text in expected.items()):
        raise ValueError("The reviewed compact index conditions changed")
    prototype = 257
    compact = "The reviewed Forever payload fixes format to 2 and this index function never reassigns compact."
    present = "The reviewed TOC initializes BigBiSListData before any index consumer and the data root has no later writer."
    fields = "The reviewed Forever payload always supplies this top-level table."
    indexed = "The reviewed Forever constructor supplies runtime_indexes and its uses_by_phase table before the consumers."
    fallback_records = ("The compact payload binds fallback_records to the exact item_fallbacks table. "
                        "The reviewed packaged modules have no later writer of either entry.")
    guards = (
        (68, 4669, "TEST", (70, 71), 0, present),
        (73, 4670, "EQ", (75, 76), 0, compact),
        (80, 4671, "TEST", (82, 85), 1, compact),
        (145, 4702, "TEST", (147, 153), 1, compact),
        (148, 4702, "TEST", (150, 154), 0, fields),
        (155, 4703, "TEST", (157, 163), 1, compact),
        (158, 4703, "TEST", (160, 164), 0, fields),
        (239, 4732, "TEST", (241, 722), 1, compact),
        (256, 4749, "TESTSET", (258, 266), 1, indexed),
        (272, 4751, "TESTSET", (274, 282), 1, indexed),
        (276, 4751, "EQ", (278, 280), 1, fallback_records),
        (312, 4772, "TESTSET", (314, 326), 1, indexed),
        (315, 4773, "TEST", (317, 326), 1, indexed),
        (1164, 4965, "TEST", (1166, 1183), 1, compact),
    )
    single_progression = fingerprint in {SAVED_ROUTE_PACKAGE_FINGERPRINT, *WISHLIST_TAB_FINGERPRINTS}
    if single_progression:
        phase_table = ('    ["phase_schedules"] = {},', '    ["phases"] = {',
                       '        {["key"]="PR",["name"]="Pre-Raid"},', '    },')
        bindings = ("local index = BigBiSListData.runtime_indexes", "index.item_records = BigBiSListData.items",
                    "index.fallback_records = BigBiSListData.item_fallbacks",
                    "index.leveling_records = BigBiSListData.leveling_recommendations",
                    "index.use_records = BigBiSListData.uses")
        if (generated[2] != '    ["active_schedule"] = nil,' or tuple(generated[176722:176726]) != phase_table
                or tuple(generated[676321:676326]) != bindings
                or any(key not in indexes for key in ('["items"]={', '["leveling_by_item"]={', '["leveling_by_profile"]={'))):
            raise ValueError("The reviewed progression key or generated array bindings changed")
        if (source[4659].strip() != "if phaseIndex(contentPhase) == 999 then contentPhase = livePhase end"
                or source[4664].strip() != "self.dataIndex = self.progressionIndexes[contentPhase]"
                or source[4963].strip() != "self.dataIndex = index"
                or source[4970].strip() != "putBoundedCache(self.progressionIndexes, self.progressionIndexOrder, contentPhase, index, 3)"
                or any("checkpoint" in line or "coroutine" in line for line in source[4958:4973])):
            raise ValueError("The reviewed progression index publication changed")
        only_pre_raid = ("The normalized content key is always PR. The index owner commits this key with each current index "
                        "without yielding. A current index returns through that entry before constructing a base.")
        indexed_records = "The exact constructor binds the generated index to the same packaged record arrays and its PR key."
        guards += (
            (38, 4662, "EQ", (40, 47), 1, only_pre_raid),
            (41, 4662, "EQ", (43, 47), 1, only_pre_raid),
            (53, 4664, "TEST", (55, 66), 1, only_pre_raid),
            (57, 4664, "TEST", (59, 66), 1, only_pre_raid),
            (78, 4671, "TEST", (80, 85), 0, only_pre_raid),
            (225, 4728, "TEST", (227, 238), 0, only_pre_raid),
            (244, 4734, "TEST", (246, 283), 1, only_pre_raid),
            (260, 4749, "EQ", (262, 264), 1, indexed_records),
            (319, 4773, "EQ", (321, 324), 1, indexed_records),
            (327, 4774, "TEST", (329, 346), 1, indexed_records),
            (476, 4808, "TEST", (478, 720), 1, only_pre_raid),
            (532, 4818, "TEST", (534, 551), 1, indexed_records),
            (536, 4818, "EQ", (538, 551), 1, indexed_records),
            (1151, 4959, "TEST", (1153, 1161), 1, only_pre_raid),
            (1166, 4965, "TEST", (1168, 1183), 1, only_pre_raid),
            (1185, 4969, "TEST", (1187, 1188), 0, only_pre_raid),
            (1191, 4970, "TEST", (1193, 1194), 0, only_pre_raid),
        )
        result["progression_content_key"] = "PR"
    proofs = {}
    for pc, line, opcode, successors, excluded, reason in guards:
        site = index, prototype, pc, line, opcode, -1
        if site not in coverage or edges[index, prototype].get(pc) != (opcode, *successors):
            raise ValueError(f"The reviewed compact index decision changed at {index}:{line}")
        if coverage[site] & (1 << excluded):
            raise ValueError(f"A reviewed excluded compact index outcome executed at {index}:{line}")
        proofs[site] = excluded, reason
        result["branches"].append({"prototype": prototype, "pc": pc, "line": line, "excluded": excluded, "proof": reason})
    if single_progression:
        calls = [line for line, text in enumerate(source, 1) if re.search(r"\bbyId\b", text)]
        site = index, 258, 1, 4736, "TEST", -1
        if (calls != [4735, 4749, 4750] or site not in coverage or edges[index, 258].get(1) != ("TEST", 3, 15)
                or coverage[site] & 2):
            raise ValueError("The compact generated item index gained a fallback caller")
        proofs[site] = 1, indexed_records
        result["branches"].append({"prototype": 258, "pc": 1, "line": 4736, "excluded": 1, "proof": indexed_records})
    result["phase_fallback"] = ("The reviewed table supplies Pre-Raid. "
                                "Availability of a generated index for the selected content phase is a separate decision.")
    # buildUse is local. Its only six-argument call is in the excluded
    # unpacked-catalog path. The remaining sites supply the index and a record.
    references = [(line, text.strip()) for line, text in enumerate(source, 1) if re.search(r"\bbuildUse\b", text)]
    if [line for line, _ in references] != [2889, 4913, 5291, 5311, 6425, 6454, 7305, 7329, 7856]:
        raise ValueError("The reviewed use-record call sites changed")
    if any(not re.search(r"buildUse\(index, (?:useRef|ref)\)", text) for _, text in references[2:]):
        raise ValueError("A reachable use-record call gained a legacy argument")
    legacy_call = index, prototype, 982
    index_edges = {(index, prototype): edges[index, prototype]}
    if (edges[index, prototype].get(982) != ("CALL", 983, -1)
            or legacy_call not in unreachable_instructions(index_edges, proofs)):
        raise ValueError("The legacy use-record caller is no longer excluded by the compact index")
    result["use_record_references"] = [{"line": line, "source": text} for line, text in references]
    use_prototype = 159
    reason = "Every reachable use-record caller omits itemEntry and slotEntry. The compact index excludes the legacy caller."
    for pc, line, opcode, successors, excluded in (
        (7, 2894, "TEST", (9, 36), 1),
        (89, 2916, "TEST", (91, 94), 0),
        (102, 2917, "TESTSET", (104, 105), 0),
    ):
        site = index, use_prototype, pc, line, opcode, -1
        if site not in coverage or edges[index, use_prototype].get(pc) != (opcode, *successors):
            raise ValueError(f"The reviewed use-record decision changed at {index}:{line}")
        if coverage[site] & (1 << excluded):
            raise ValueError(f"A reviewed excluded use-record outcome executed at {index}:{line}")
        proofs[site] = excluded, reason
        result["branches"].append({"prototype": use_prototype, "pc": pc, "line": line, "excluded": excluded, "proof": reason})
    return proofs, result


def reviewed_compact_use_rank_variants(out, lua, runtime, inputs, coverage, edges, closures, compact, planner):
    """The exact compact use catalog has no input to the private rank-variant formatter."""
    fingerprint = compact["ordered_lua_sha256"]
    reviewed = {
        "308666b15e36edd3b7f62c6dbf660f3c0ec4762553e8a1e8b63797eeac82ef84",
        "de7f196820777387f23e1736a2fe09e7cd47b7bcfcc67bf309bb4b5a4dfe7d4d",
        CACHED_BADGE_ALIAS_PACKAGE_FINGERPRINT,
        SAVED_ROUTE_PACKAGE_FINGERPRINT,
        *WISHLIST_TAB_FINGERPRINTS,
    }
    proof = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": fingerprint in reviewed, "sites": 0}
    if not proof["reviewed_lua_matches"]:
        return {}, proof
    member, catalog, helper = "DataIndex.lua", "DataForever.lua", ("DataIndex.lua", 112)
    if (not compact.get("use_record_references") or not planner["reviewed_lua_matches"]
            or not any(row["name"] == "applyPlannerUpgradeMetadata" for row in planner["helper_prototypes"])):
        proof["pending"] = "Rank formatter reachability needs the compact index and legacy Planner witnesses."
        return {}, proof

    index = (runtime / member).read_text(encoding="utf-8").splitlines()
    references = {
        "bisVariantLabel": (2146, 2221, 2244),
        "rankShortLabel": (2217, 6241, 8828),
        "displayRankInfo": (2235, 2954, 6820),
        "tooltipRankShortLabel": (8822, 8837, 8848, 8913),
        "tooltipUseDedupeKey": (8840, 8995, 9054),
    }
    for name, expected in references.items():
        observed = tuple(number for number, line in enumerate(index, 1) if re.search(rf"\b{name}\b", line))
        if observed != expected:
            raise ValueError(f"The reviewed rank formatter call sites changed for {name}")
    if (closures.get(helper, ())[1:] != (2146, "bisVariantLabel")
            or any(tuple(edges[member, caller][pc][0] for pc in range(call - 2, call + 1)) != ("GETUPVAL", "MOVE", "CALL")
                   for caller, call in ((114, 13), (115, 32)))):
        raise ValueError("The compiled rank formatter call changed")
    helper_coverage = {site: hits for site, hits in coverage.items() if site[:2] == helper}
    if any(helper_coverage.values()):
        raise ValueError("The exact package executed the private rank-variant formatter")

    driver = ROOT / "tests/forever_coverage_use_catalog.lua"
    key = {**inputs, "driver": digest(driver), "catalog": digest(runtime / catalog), "lua": digest(Path(lua))}
    command = [lua, driver, runtime / catalog]
    census, log = run_once(out, "compact-use-rank-census", command, key)
    fault, fault_log = run_once(out, "compact-use-rank-census-alternate", [*command, "alternate-rank"], {**key, "alternate": True})
    if (census["exit"] or log.read_text(encoding="utf-8").split() != ["ranked", "Alt", "1232", "4928", "1"]
            or fault["exit"] in (0, 124) or "Unreviewed compact use rank" not in fault_log.read_text(encoding="utf-8")):
        raise ValueError("The exact compact use catalog or its alternate-rank control did not match the reviewed input")
    reason = (
        "The compact catalog and generated references supply ranked/Alt only. The other My Gear rank inputs either "
        "come from leveling builders with option or carry a preformatted history label. Tooltip lookups use the same "
        "compact or leveling rows. The only other rankShortLabel caller is excluded by the Forever Planner guard."
    )
    statements = sum(site[4] == "BBLSTATEMENT" for site in helper_coverage)
    proof.update({"sites": len(helper_coverage), "proof": reason, "statements": statements,
                  "branch_outcomes": 2 * (len(helper_coverage) - statements),
                  "definition": {"module": member, "line": 2146, "prototype": 112}, "references": references,
                  "compact_records": 1232, "generated_references": 4928, "catalog_sha256": key["catalog"],
                  "census_sha256": digest(log), "alternate_rank_exit": fault["exit"], "alternate_rank_sha256": digest(fault_log)})
    return {(*helper, pc): reason for pc in edges[helper]}, proof


def reviewed_single_phase_layout(runtime, order, coverage, edges, fingerprint):
    """Keep unexecuted tier labels and pagination in the package inventory."""
    offsets = {
        "86745ad550332c5b8a238185e75625541e366e41209aa10b4d24d35f075188f0": (0, 0),
        "c26f0779be3bbc6b6b95a238e947c6cd696652fd412ec97e10fdda2aa47ba4fe": (8, 0),
        "ca237234aac0165cb713ea6ee50b2fd36067909c25e73f63f02919631436b34b": (8, 11),
        "9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44": (8, 11),
        "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0": (8, 11),
        NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT: (8, 11),
        GUIDE_DETAILS_PACKAGE_FINGERPRINT: (8, 11),
        **dict.fromkeys(HIDDEN_COLLECTION_PACKAGE_FINGERPRINTS, (8, 11)),
    }
    reviewed = offsets.get(fingerprint)
    result = {"ordered_lua_sha256": fingerprint, "reviewed_lua_matches": reviewed is not None, "branches": []}
    if reviewed is None:
        return {}, result

    data, index = "DataForever.lua", "DataIndex.lua"
    with (runtime / data).open(encoding="utf-8") as source:
        phases = next(tuple(source.readline().strip() for _ in range(2))
                      for line in source if line == '    ["phases"] = {\n')
    if phases != ('{["key"]="PR",["name"]="Pre-Raid"},', '},') or order.index(data) >= order.index(index):
        raise ValueError("The reviewed phase table or TOC order changed")
    definitions = {
        18: "PHASE_ORDER = {}",
        21: "PHASE_ORDER[#PHASE_ORDER + 1] = phase.key",
        264: "BigBiSList.phaseOrder = PHASE_ORDER",
        4483: "return PHASE_ORDER",
        4556: 'local currentPhase = "PR"',
        4564: "currentPhase = phaseKey",
        4700: "phaseOrder = PHASE_ORDER,",
    }
    lines = (runtime / index).read_text(encoding="utf-8").splitlines()
    if any(lines[number - 1].strip() != text for number, text in definitions.items()):
        raise ValueError("The reviewed phase order initialization or references changed")

    # The reviewed TOC exposes the fixed list through read-only consumers.
    # In the live accessor, the initial and only loop-assigned values are PR.
    references = []
    term = re.compile(r"\b(?:GetPhaseOrder|phaseOrder|PHASE_ORDER|ChangeComparisonPhasePage)\b")
    for member in order:
        with (runtime / member).open(encoding="utf-8") as source:
            references.extend({"member": member, "line": number, "source": line.strip()}
                              for number, line in enumerate(source, 1) if term.search(line))
    result.update(phases=["PR"], phase_order_sources=references, live_phase="PR")
    option = "The single packaged Forever phase supplies Pre-Raid and an explicit label and width."
    live = "The reviewed live phase accessor defaults to PR and can only select PR from the packaged phase list."
    pager = ("The legacy comparison has one phase and capacity at least two. Compact and stat-rank layouts also "
             "return pages = 1. The current page starts at one and every page assignment keeps it there.")
    sites = (
        ("UI.lua", 763, 51, 12268, "EQ", (53, 56), 0, option),
        ("UI.lua", 763, 62, 12269, "TEST", (64, 65), 0, option),
        ("UI.lua", 764, 9, 12272, "EQ", (11, 15), 1, option),
        ("UI.lua", 764, 32, 12274, "EQ", (34, 38), 1, live),
        ("UI.lua", 766, 25, 12294, "EQ", (27, 30), 1, live),
        ("UI.lua", 704, 172, 11118, "TEST", (174, 175), 0, option),
        ("UI.lua", 704, 188, 11119, "EQ", (190, 261), 1, live),
        ("UI.lua", 704, 262, 11128, "EQ", (264, 312), 1, live),
        ("ComparisonUI.lua", 38, 260, 671, "LE", (262, 276), 1, pager),
        ("ComparisonUI.lua", 74, 538, 1129, "LT", (540, 543), 0, pager),
        ("ComparisonUI.lua", 74, 660, 1147, "LT", (662, 663), 1, pager),
        ("ComparisonUI.lua", 74, 669, 1147, "LT", (671, 672), 1, pager),
        ("ComparisonUI.lua", 74, 678, 1148, "LT", (680, 681), 1, pager),
        ("ComparisonUI.lua", 74, 688, 1148, "LT", (690, 691), 1, pager),
        ("ComparisonUI.lua", 74, 699, 1150, "LT", (701, 711), 0, pager),
        ("ComparisonUI.lua", 74, 724, 1152, "LT", (726, 732), 0, pager),
    )
    proofs = {}
    line_offsets = dict(zip(("UI.lua", "ComparisonUI.lua"), reviewed))
    for member, prototype, pc, line, opcode, successors, excluded, reason in sites:
        line = guide_details_source_line(fingerprint, member, line + line_offsets[member])
        site = member, prototype, pc, line, opcode, -1
        if site not in coverage or edges[member, prototype].get(pc) != (opcode, *successors):
            raise ValueError(f"The reviewed single-phase decision changed at {member}:{line}")
        if coverage[site] & (1 << excluded):
            raise ValueError(f"A reviewed excluded single-phase outcome executed at {member}:{line}")
        proofs[site] = excluded, reason
        result["branches"].append({"member": member, "prototype": prototype, "pc": pc, "line": line,
                                   "excluded": excluded, "proof": reason})
    return proofs, result


def reviewed_details_source_methods(runtime, order, coverage, edges, closures, fingerprint):
    """Check the exact TOC binding behind the Details source capability tests."""
    report = {"ordered_lua_sha256": fingerprint, "branches": []}
    member, ui = "DetailsSources.lua", "UI.lua"
    if fingerprint not in DETAILS_LAYOUT_FINGERPRINTS or not order.index(ui) < order.index(member) < order.index("Core.lua"):
        return {}, report
    methods = {
        "CreateDetailsSourceItems": (291, 24, 91, 96),
        "DescribeAcquisitionRoute": (431, 34, 117, 118),
        "GetAcquisitionRouteFields": (497, 36, 123, 124),
        "CreateAcquisitionSteps": (589, 39, 132, 137),
        "CreateDetailsSourceRoutes": (637, 42, 139, 146),
    }
    detail_source = (runtime / member).read_text().splitlines()
    ui_source = (runtime / ui).read_text().splitlines()
    if detail_source[:3] != ["local addon = BigBiSList", "local UI = addon.UI", "local widgets = addon.Widgets"] or ui_source[5:7] != ["local UI = {}", "BigBiSList.UI = UI"]:
        raise ValueError("The reviewed Details owner binding changed")
    head = edges[member, 1]
    tail = max(head)
    constructors = {"BBLSTATEMENT", "GETGLOBAL", "GETTABLE", "LOADK", "CLOSURE", "SETTABLE"}
    if (head[tail] != ("RETURN", -1, -1) or any(opcode not in constructors or alternate != -1 or successor <= pc
                                              for pc, (opcode, successor, alternate) in head.items() if pc != tail)
            or unreachable_instructions({(member, 1): head})):
        raise ValueError("Details source methods no longer load through one constructor path")
    terms = "|".join(methods)
    assignments = re.compile(rf"[.\[]\s*[\"']?(?:{terms})\b[^\n]*?\s=(?!=)")
    direct = re.compile(r"\bBigBiSList\.UI\s*=(?!=)")
    dynamic = re.compile(r"\b(?:UI|self|ui)\[[^]]+\]\s*=(?!=)")
    roots, variable = [], []
    for path in order:
        with (runtime / path).open(encoding="utf-8") as source:
            for line, value in enumerate(source, 1):
                if assignments.search(value):
                    raise ValueError("A packaged assignment can replace the reviewed Details method")
                if direct.search(value):
                    roots.append((path, line, value.strip()))
                if dynamic.search(value):
                    variable.append((path, line))
    selection = next(line for line in (runtime / "ComparisonUI.lua").read_text().splitlines() if line.startswith("local SELECTION_FIELDS ="))
    if roots != [(ui, 7, "BigBiSList.UI = UI")] or [path for path, _ in variable] != ["ComparisonUI.lua"] or re.search(rf"\b(?:{terms})\b", selection):
        raise ValueError("The package can replace the reviewed Details source owner or method")
    for method, (line, prototype, creation, binding) in methods.items():
        if (not detail_source[line - 1].startswith(f"function UI:{method}(")
                or closures.get((member, prototype)) != ((member, 1, creation), line, "-")
                or head.get(creation) != ("CLOSURE", binding, -1) or head.get(binding) != ("SETTABLE", binding + 1, -1)):
            raise ValueError(f"The packaged binding for {method} changed")
    cases = (
        ("DescribeAcquisitionRoute", 135, 42, 2686, 44, 54),
        ("CreateDetailsSourceItems", 710, 1523, 11567, 1525, 1536),
        ("GetAcquisitionRouteFields", 710, 1545, 11571, 1547, 1554),
        ("CreateAcquisitionSteps", 710, 1885, 11618, 1887, 1901),
        ("CreateDetailsSourceItems", 710, 1903, 11623, 1905, 1929),
        ("CreateDetailsSourceRoutes", 710, 1975, 11637, 1977, 2018),
        ("CreateDetailsSourceRoutes", 710, 2050, 11650, 2052, 2093),
        ("DescribeAcquisitionRoute", 710, 2179, 11670, 2181, 2204),
        ("CreateDetailsSourceRoutes", 710, 2252, 11684, 2254, 2269),
    )
    outcomes, candidates, witnesses = {}, [], set()
    for method, prototype, pc, line, entered, omitted in cases:
        if fingerprint != GUIDE_DETAILS_PACKAGE_FINGERPRINT and line > 4825:
            line += 8
        line = wishlist_tab_source_line(fingerprint, line)
        site = ui, prototype, pc, line, "TEST", -1
        caller = edges[ui, prototype]
        incoming = {prior for prior, (_, first, second) in caller.items() if pc in (first, second)}
        if (site not in coverage or method not in ui_source[line - 1] or caller.get(pc) != ("TEST", entered, omitted)
                or caller.get(pc - 1) != ("GETTABLE", pc, -1) or incoming != {pc - 1}):
            raise ValueError(f"The reviewed {method} read changed in {ui}:{line}")
        if coverage[site] & 2:
            raise ValueError(f"A reviewed Details source method absence executed in {ui}:{line}")
        if coverage[site] & 1:
            witnesses.add(method)
        candidates.append((method, site))
    for method, site in candidates:
        if method in witnesses:
            reason = f"The exact TOC binds {method} on the same frame owner before player callbacks. Its instruction read has a single predecessor."
            outcomes[site] = 1, reason
            report["branches"].append({"method": method, "prototype": site[1], "pc": site[2], "line": site[3], "excluded": 1, "proof": reason})
    return outcomes, report


def review_guide_load_order(runtime, order, coverage, edges):
    """Prove the rank pack's generation guards from the packaged load order."""
    names = ("DataForever.lua", "PublishedGearForever.lua", "GuideDataForever.lua", "GuideRanksForever.lua")
    result = {"members": names, "branches": []}
    if not all(name in order for name in names) or tuple(order[order.index(names[0]):][:len(names)]) != names:
        return {}, {**result, "pending": "The generated data, index and rank pack are not consecutive TOC entries"}
    data, published, writer, reader = names
    with (runtime / data).open("rb") as stream:
        stream.readline(256)
        data_start = stream.readline(256).strip()
    with (runtime / writer).open("rb") as stream:
        stream.readline(256)
        writer_start = stream.readline(384).strip()
        stream.seek(-min(384, (runtime / writer).stat().st_size), os.SEEK_END)
        writer_end = stream.read().rstrip().rsplit(b"\n", 1)[-1]
    with (runtime / reader).open("rb") as stream:
        stream.readline(256)
        reader_start = stream.readline(256).strip()
    assigned = re.fullmatch(rb'BigBiSListData\.guide_index\.generation="([0-9a-f]{64})"', writer_end)
    tested = re.fullmatch(rb'if BigBiSListData\.guide_index and BigBiSListData\.guide_index\.generation == "([0-9a-f]{64})" then',
                         reader_start)
    # Older immutable packages guarded the entire second chunk. Larger
    # ranks now return on mismatch before any class data can be assigned.
    early = re.fullmatch(rb'if not BigBiSListData\.guide_index or BigBiSListData\.guide_index\.generation ~= "([0-9a-f]{64})" then return end',
                         reader_start)
    tested = early or tested
    if (data_start != b"BigBiSListData = {" or not writer_start.startswith(b"BigBiSListData.guide_index = {version=")
            or not assigned or not tested or assigned[1] != tested[1]):
        return {}, {**result, "pending": "The constructor and rank guard do not establish the same literal generation"}

    constructors = {"BBLSTATEMENT", "GETGLOBAL", "GETTABLE", "LOADBOOL", "LOADK", "LOADNIL", "NEWTABLE",
                    "SETGLOBAL", "SETLIST", "SETTABLE"}
    for member in (data, published, writer):
        body = edges[member, 1]
        last = max(body)
        if (body[last] != ("RETURN", -1, -1)
                or any(opcode not in constructors or not pc < successor <= last or alternate != -1
                       for pc, (opcode, successor, alternate) in body.items() if pc != last)):
            return {}, {**result, "pending": f"{member} contains a non-constructor instruction"}
    # The tail store and return have one predecessor chain, with no calls or
    # branches between the assignment and the reader's consecutive TOC entry.
    body = edges[writer, 1]
    end = max(body)
    write = end - 6
    store = ("BBLSTATEMENT", "GETGLOBAL", "GETTABLE", "LOADK", "LOADK", "SETTABLE")
    writer_sites = [site for site in coverage if site[:3] == (writer, 1, write) and site[4] == "BBLSTATEMENT"]
    if (tuple(body.get(pc) for pc in range(write, end)) != tuple(
            (opcode, pc + 1, -1) for pc, opcode in enumerate(store, write))
            or len(writer_sites) != 1 or not coverage[writer_sites[0]]):
        return {}, {**result, "pending": "The packaged writer did not witness its final generation store"}
    body = edges[reader, 1]
    end = max(body)
    guard = ("BBLSTATEMENT", "GETGLOBAL", "GETTABLE", "TEST", "JMP", "GETGLOBAL", "GETTABLE", "GETTABLE", "EQ", "JMP")
    successors = ((1, -1), (2, -1), (3, -1), (5, end), (end, -1),
                  (6, -1), (7, -1), (8, -1), (10, end), (end, -1))
    if early:
        guard += ("BBLSTATEMENT", "RETURN")
        successors = ((1, -1), (2, -1), (3, -1), (5, 10), (10, -1),
                      (6, -1), (7, -1), (8, -1), (10, 12), (12, -1), (11, -1), (-1, -1))
    if (body[end] != ("RETURN", -1, -1)
            or tuple(body.get(pc) for pc in range(len(guard))) != tuple(
                (opcode, *following) for opcode, following in zip(guard, successors, strict=True))):
        return {}, {**result, "pending": "The rank pack generation guards changed their control flow"}
    reason = ("Consecutive TOC data constructors create the Guide index and assign this exact generation "
              "before the rank pack checks it. The instruction graphs show no alternate writer path or call.")
    proofs = {}
    for pc, opcode in ((3, "TEST"), (8, "EQ")):
        site = (reader, 1, pc, 2, opcode, -1)
        hits = coverage.get(site)
        excluded = 0 if early and opcode == "EQ" else 1
        if hits is None or hits & (1 << excluded):
            raise ValueError(f"Contradictory Guide generation guard witness at {reader}:2 pc {pc}")
        if hits & (1 << (1 - excluded)):
            proofs[site] = excluded, reason
            result["branches"].append({"line": 2, "pc": pc, "kind": opcode, "excluded": excluded, "proof": reason})
    result["writer"] = {"line": writer_sites[0][3], "pc": write, "generation": assigned[1].decode("ascii")}
    return proofs, result


def reviewed_guide_bundle_startup(runtime, order, coverage, edges, workspace, guide_load):
    """Keep the full-TOC Guide bundle initialization guards independently attributable."""
    fingerprint = workspace["ordered_lua_sha256"]
    reference = {"9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
                 "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
                 NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
                 *DETAILS_LAYOUT_FINGERPRINTS}
    report = {"ordered_lua_sha256": fingerprint, "branches": []}
    if fingerprint not in reference or "writer" not in guide_load:
        return {}, report

    data, writer, reader = "DataForever.lua", "GuideDataForever.lua", "ForeverGuide.lua"
    if not order.index(data) < order.index(writer) < order.index(reader):
        raise ValueError("The reviewed Guide startup data order changed")
    with (runtime / writer).open("rb") as source:
        source.readline(256)
        header = source.readline(512)
    bundle = re.match(rb'BigBiSListData\.guide_index = \{version=4, signature="([0-9a-f]{64})"', header)
    signatures = re.findall(rb'\["guide_signature"\]\s*=\s*"([0-9a-f]{64})"', (runtime / data).read_bytes())
    lines = (runtime / reader).read_text(encoding="utf-8").splitlines()
    expected = (
        "local bundle, source = BigBiSListData.guide_index, BigBiSListData.runtime_indexes",
        "local INDEX_VERSION = 4",
        "if bundle and not (bundle.version == INDEX_VERSION and source and source.guide_signature and bundle.signature == source.guide_signature) then",
        "    BigBiSListData.guide_index = nil",
    )
    if not bundle or signatures != [bundle[1]] or tuple(lines[5:9]) != expected:
        raise ValueError("The reviewed Guide bundle version or source signature changed")
    reason = ("The reviewed full TOC creates the Guide bundle and source index with matching version and "
              "signature before control enters ForeverGuide.lua. The package owns these inputs at startup.")
    checks = ((17, "TEST", 19, 34, 1), (20, "EQ", 22, 31, 1), (22, "TEST", 24, 31, 1),
              (25, "TEST", 27, 31, 1), (29, "EQ", 31, 34, 0))
    proofs = {}
    for pc, opcode, first, second, excluded in checks:
        site = (reader, 1, pc, 8, opcode, -1)
        if site not in coverage or edges[reader, 1].get(pc) != (opcode, first, second):
            raise ValueError("The reviewed Guide startup decisions changed their instructions")
        mask = coverage[site]
        if mask & (1 << excluded):
            raise ValueError(f"A complete package contradicted the Guide startup proof at instruction {pc}")
        if mask & (1 << (1 - excluded)):
            proofs[site] = excluded, reason
            report["branches"].append({"pc": pc, "excluded": excluded, "proof": reason})
    report["bundle"] = {"version": 4, "signature": bundle[1].decode("ascii")}
    return proofs, report


def reviewed_indexed_gear_guards(runtime, order, coverage, edges):
    fingerprint = hashlib.sha256(json.dumps([(name, digest(runtime / name)) for name in order],
                                           separators=(",", ":")).encode()).hexdigest()
    report = {"ordered_lua_sha256": fingerprint, "branches": []}
    reference = {"9834f4a028b90b96fdacc07318363bfd75a8c944b70cbe8086c1c4cb18c97a44",
                 "f71eaee85a358b814f7302f7e33f9d45a7e336c2c89402239852e5d8914fc5b0",
                 NATIVE_HOVER_PRIORITY_PACKAGE_FINGERPRINT,
                 *DETAILS_LAYOUT_FINGERPRINTS}
    if fingerprint not in reference:
        return {}, report
    # The reviewed constructors publish one scoring table, and the Guide
    # bundle stores that same table. Its only replacement in the packaged
    # TOC is the startup version/signature guard. The complete package
    # enters that guard with a current signature and retains the bundle.
    data, writer, reader, owner = "DataForever.lua", "GuideDataForever.lua", "ForeverGuide.lua", "ForeverBrowse.lua"
    if not order.index(data) < order.index(writer) < order.index(reader) < order.index(owner) < order.index("Core.lua"):
        raise ValueError("The reviewed scoring and Guide load order changed")
    with (runtime / writer).open("rb") as stream:
        stream.readline(256)
        header = stream.readline(512)
    constructor = re.match(rb'BigBiSListData\.guide_index = \{version=4, signature="([0-9a-f]{64})", data=BigBiSListData\.stat_rank,', header)
    published = (runtime / data).read_bytes()
    signatures = re.findall(rb'\["guide_signature"\]\s*=\s*"([0-9a-f]{64})"', published)
    if (not constructor or signatures != [constructor[1]] or b'    ["stat_rank"] = {' not in published
            or b'    ["runtime_indexes"] = {' not in published
            or (runtime / owner).read_text(encoding="utf-8").splitlines()[5:9] != [
                "function UI:HasIndexedGear()",
                "    local core = (BigBiSListData.runtime_indexes or {}).guide_core",
                "    local bundle = BigBiSListData.guide_index",
                "    return bundle and bundle.data == BigBiSListData.stat_rank or core and core.data == BigBiSListData.stat_rank and core.items == core.data.items",
            ]):
        raise ValueError("The reviewed Guide index does not retain the published scoring data")
    # Direct callers test the method on BigBiSList.UI or test its return.
    # Every allowed outcome below follows the pinned Lua instruction for
    # the true method or table identity. Do not infer a branch from a line hit.
    tests = (
        ("Core.lua", 18, 140, 238, "TEST", 1, (142, 150)),
        ("Core.lua", 18, 144, 238, "TEST", 1, (146, 150)),
        ("ForeverBrowse.lua", 2, 3, 7, "TEST", 0, (5, 6)),
        ("ForeverBrowse.lua", 2, 16, 9, "EQ", 0, (18, 31)),
        ("ForeverBrowse.lua", 2, 11, 9, "TEST", 1, (13, 18)),
        ("ForeverBrowse.lua", 104, 17, 1893, "TEST", 1, (19, 26)),
        ("UI.lua", 156, 175, 3146, "TEST", 1, (177, 185)),
        ("UI.lua", 156, 179, 3146, "TEST", 1, (181, 185)),
        ("UI.lua", 160, 33, 3209, "TEST", 1, (35, 42)),
        ("UI.lua", 178, 16, 3429, "TEST", 1, (18, 23)),
        ("UI.lua", 188, 41, 3526, "TEST", 1, (43, 51)),
        ("UI.lua", 188, 45, 3526, "TEST", 1, (47, 51)),
        ("UI.lua", 199, 5, 3675, "TEST", 1, (7, 22)),
        ("UI.lua", 199, 9, 3675, "TEST", 1, (11, 22)),
        ("UI.lua", 322, 228, 5224, "TEST", 1, (230, 241)),
        ("UI.lua", 322, 232, 5224, "TEST", 1, (234, 241)),
        ("UI.lua", 327, 53, 5295, "TEST", 1, (55, 86)),
        ("UI.lua", 327, 57, 5295, "TEST", 1, (59, 86)),
        ("UI.lua", 537, 173, 8610, "TEST", 1, (175, 185)),
        ("UI.lua", 537, 177, 8610, "TEST", 1, (179, 185)),
        ("UI.lua", 777, 27, 12410, "TEST", 1, (29, 40)),
        ("UI.lua", 777, 31, 12410, "TEST", 1, (33, 40)),
        ("UI.lua", 860, 302, 12918, "TEST", 1, (304, 308)),
        ("UI.lua", 860, 306, 12918, "TEST", 0, (308, 312)),
        ("UI.lua", 915, 53, 13583, "TEST", 1, (55, 65)),
        ("UI.lua", 915, 57, 13583, "TEST", 1, (59, 65)),
        ("UI.lua", 939, 386, 14161, "TEST", 1, (388, 394)),
        ("UI.lua", 939, 392, 14161, "TEST", 0, (394, 403)),
        ("UI.lua", 939, 439, 14171, "TEST", 1, (441, 462)),
        ("UI.lua", 939, 445, 14171, "TEST", 1, (447, 462)),
        ("UI.lua", 939, 486, 14177, "TEST", 1, (488, 497)),
        ("UI.lua", 939, 511, 14179, "TEST", 1, (513, 529)),
        ("UI.lua", 939, 517, 14179, "TEST", 1, (519, 529)),
    )
    reason = ("The complete Forever TOC retains its signed Guide index and binds HasIndexedGear "
              "before player callbacks. The Guide index references the same packaged scoring table.")
    proofs = {}
    for member, proto, pc, line, opcode, excluded, nexts in tests:
        line = guide_details_source_line(fingerprint, member, line)
        site = member, proto, pc, line, opcode, -1
        if site not in coverage or edges[member, proto].get(pc) != (opcode, *nexts):
            raise ValueError(f"The reviewed Guide availability guard changed at {member}:{line}/{pc}")
        proofs[site] = excluded, reason
        report["branches"].append({"member": member, "prototype": proto, "pc": pc, "line": line,
                                  "excluded": excluded, "proof": reason})
    report["bundle_signature"] = constructor[1].decode("ascii")
    return proofs, report


def reviewed_indexed_leveling_fallback(runtime, order, coverage, edges, closures, index_outcomes, index_review):
    fingerprint = index_review["ordered_lua_sha256"]
    report = {"ordered_lua_sha256": fingerprint, "methods": []}
    if fingerprint not in OPEN_INSPECTOR_LAYOUT_FINGERPRINTS:
        return {}, report

    ui = "UI.lua"
    owner = (ui, 537)
    guard_line = ring_inspector_source_line(fingerprint, ui, 8642)
    guards = {site: outcome for site, outcome in index_outcomes.items() if site[:2] == owner and site[3] == guard_line}
    if {site[2] for site in guards} != {173, 177}:
        report["pending"] = "The legacy renderer requires both verified Guide index guards."
        return {}, report
    unreachable = unreachable_instructions({owner: edges[owner]}, guards)
    methods = {
        "GetLevelingSlotStatus": ("DataIndex.lua", "BigBiSList", 7593, 8659, 289),
        "GetLevelingBrowseGroups": (ui, "UI", 8596, 8647, 192),
    }
    pattern = re.compile(rb"\b(?:" + b"|".join(name.encode() for name in methods) + rb")\b")
    references = {name: [] for name in methods}
    for member in order:
        source = (runtime / member).read_bytes()
        for match in pattern.finditer(source):
            references[match[0].decode()].append((member, source.count(b"\n", 0, match.start()) + 1))

    proofs = {}
    for method, (member, receiver, line, caller, pc) in methods.items():
        line = ring_inspector_source_line(fingerprint, member, line)
        caller = ring_inspector_source_line(fingerprint, ui, caller)
        locations = references[method]
        definition = (runtime / member).read_bytes().splitlines()[line - 1]
        if (sorted(locations) != sorted([(member, line), (ui, caller)])
                or not definition.startswith(f"function {receiver}:{method}(".encode())
                or (ui, owner[1], pc, caller, "BBLSTATEMENT", -1) not in coverage
                or (*owner, pc) not in unreachable):
            raise ValueError(f"The reviewed legacy leveling caller for {method} changed")
        matches = [(function, created) for function, (created, source_line, _) in closures.items()
                   if created[:2] == (member, 1) and source_line == line]
        if len(matches) != 1:
            raise ValueError(f"Missing packaged binding for {method}")
        function, created = matches[0]
        opcode, next_pc, alternate = edges[created[:2]][created[2]]
        if (opcode != "CLOSURE" or alternate != -1 or edges[created[:2]][next_pc][0] != "SETTABLE"):
            raise ValueError(f"The reviewed packaged binding for {method} changed")
        reason = (f"The only packaged caller of {method} is the legacy leveling renderer in {ui}:{caller}. "
                  f"{unreachable[(*owner, pc)]}")
        proofs.update({(*function, address): reason for address in edges[function]})
        report["methods"].append({"member": member, "method": method, "prototype": function[1],
                                  "caller": [*owner, pc, caller], "proof": reason})
    propagate_unreachable_closures(edges, closures, proofs)
    return proofs, report


def indexed_gear_fixture_masks(inventory, edges, closures, fixed, leveling):
    if not fixed:
        return {}
    members = {site[0] for site in fixed}
    graph = {function: body for function, body in edges.items() if function[0] in members}
    children = {function: owner for function, owner in closures.items() if function[0] in members}
    unreachable = unreachable_instructions(graph, fixed)
    propagate_unreachable_closures(graph, children, unreachable)
    unreachable.update(leveling)
    result = {site: 1 << proof[0] for site, proof in fixed.items()}
    for site in inventory:
        if site[:3] in unreachable:
            result[site] = 1 if site[4] == "BBLSTATEMENT" else 3
    return result


def pinned_ui_fixture(inputs, member, source=None):
    ui_source = source or os.getenv("BBL_FOREVER_UI_SOURCE")
    if not ui_source:
        return ()
    root = Path(ui_source)
    if (root / "version.txt").read_text().strip() != inputs["client"]["build"]:
        raise ValueError(f"The client fixture for {member} does not match the pinned build")
    relative = PurePosixPath("Interface/AddOns") / member
    fixture = root / relative
    pinned = subprocess.check_output(["git", "-C", root, "show", f"{inputs['client']['commit']}:{relative}"])
    if fixture.read_bytes().replace(b"\r\n", b"\n") != pinned.replace(b"\r\n", b"\n"):
        raise ValueError(f"The client fixture for {member} differs from the pinned source")
    return (fixture,)


def input_box_fixtures(inputs):
    stem = "Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates"
    return (*pinned_ui_fixture(inputs, f"{stem}.lua"), *pinned_ui_fixture(inputs, f"{stem}.xml"))


def guide_prerequisite_fixtures(inputs):
    members = (
        "Blizzard_ObjectAPI/Mainline/AsyncCallbackSystem.lua",
        "Blizzard_ObjectAPI/Mainline/Item.lua",
        "Blizzard_UIPanels_Game/Mainline/ItemRef.lua",
        "Blizzard_APIDocumentationGenerated/ItemDocumentation.lua",
    )
    return (*input_box_fixtures(inputs), *(path for member in members for path in pinned_ui_fixture(inputs, member)))


def native_bank_fixtures(inputs):
    members = (
        "Blizzard_UIPanels_Game/Shared/PlayerInteractionFrameManager.lua",
        "Blizzard_UIPanels_Game/Mainline/BankFrameTemplates.lua",
        "Blizzard_UIPanels_Game/Camelot/BankFrame.lua",
        "Blizzard_ObjectAPI/Mainline/ItemLocation.lua",
        "Blizzard_FrameXML/Mainline/EquipmentManager.lua",
        "Blizzard_APIDocumentationGenerated/PlayerInteractionManagerConstantsDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/PlayerInteractionManagerDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/ItemConstantsDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/BagConstantsDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/BagIndexConstantsDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/BankDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def shared_broker_controls(out, lua, runtime, inputs):
    stale = mutation_copy(runtime, out, "keep-queued-broker-callback", "lib/CallbackHandler-1.0/CallbackHandler-1.0.lua", [(
        "\t\t\tregistry.insertQueue[eventname][self] = nil\n", "",
    )])
    duplicate = mutation_copy(runtime, out, "repeat-broker-attribute", "lib/LibDataBroker-1.1/LibDataBroker-1.1.lua", [(
        "\t\tif attributestorage[self][key] == value then return end\n", "",
    )])
    reset = mutation_copy(runtime, out, "discard-shared-library-state", "lib/LibStub/LibStub.lua", [(
        "LibStub = LibStub or {libs = {}, minors = {} }", "LibStub = {libs = {}, minors = {} }",
    )])
    cases = (
        ("shared-broker-upgrade", runtime, None),
        ("keep-queued-broker-callback", stale, "A callback removed while queued ran after registration"),
        ("repeat-broker-attribute", duplicate, "An unchanged assignment emitted a second attribute notice"),
        ("discard-shared-library-state", reset, "Upgrading a shared stub lost its registered library"),
    )
    key = {**inputs, "driver": digest(SHARED_BROKER), "harness": digest(ROOT / "tests/lua_ui_harness.lua")}
    results = []
    for name, target, fault in cases:
        receipt, log = run_once(out, name, [lua, SHARED_BROKER, target], {**key, "fault": fault})
        observed = receipt["exit"] == int(fault is not None) and (
            fault or "Bundled in-flight callback registration and cancellation passed") in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": observed})
    return results


def minimap_library_controls(out, lua, runtime, inputs):
    driver = ROOT / "tests/replay_forever_minimap_broker.lua"
    member = "lib/LibDBIcon-1.0/LibDBIcon-1.0.lua"
    missing = mutation_copy(runtime, out, "skip-missing-minimap-fade", member, [(
        "if not button.fadeOut then -- Upgrade to 39", "if false then -- Upgrade to 39",
    )])
    cases = (
        ("minimap-library-upgrade", runtime, None),
        ("skip-missing-minimap-fade", missing, "The upgrade failed to restore the missing fade animation or radius"),
    )
    results = []
    for name, target, fault in cases:
        key = {**inputs, "driver": digest(driver), "harness": digest(ROOT / "tests/lua_ui_harness.lua"),
               "library": digest(target / member), "fault": fault}
        receipt, log = run_once(out, name, [lua, driver, target], key)
        expected = fault or "Bundled LibStub, broker, and minimap contracts passed"
        detected = receipt["exit"] == int(fault is not None) and expected in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": detected})
    return results


def minimap_settings_controls(out, lua, runtime, inputs, build):
    delayed = mutation_copy(runtime, out, "delay-minimap-settings-entry", "Minimap.lua", [(
        "    if BigBiSList.UI then BigBiSList.UI:OpenSettings() end\n",
        "    if BigBiSList.UI then C_Timer.After(1 / 40, function() BigBiSList.UI:OpenSettings() end) end\n",
    )])
    cases = (
        ("minimap-cold-settings", runtime, "cold", None),
        ("minimap-warm-settings", runtime, "warm", None),
        ("minimap-cold-settings-delayed", delayed, "cold", "Settings missed the first eligible launcher frame"),
        ("minimap-warm-settings-delayed", delayed, "warm", "A guide table painted before Settings from the actual launcher"),
    )
    key = {**inputs, "driver": digest(MINIMAP_SETTINGS), "harness": digest(ROOT / "tests/lua_ui_harness.lua")}
    results = []
    for name, target, mode, fault in cases:
        receipt, log = run_once(out, name, [lua, MINIMAP_SETTINGS, target, mode, build],
                                {**key, "mode": mode, "minimap": digest(target / "Minimap.lua"), "fault": fault})
        observed = receipt["exit"] == int(fault is not None) and (
            fault or "Launcher Settings first visible draw passed") in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": observed})
    return results


def native_bank_tooltip_fixtures(inputs, bank_fixtures):
    if not bank_fixtures:
        return ()
    tooltip_members = (
        "Blizzard_GameTooltip/Mainline/GameTooltip.lua", "Blizzard_GameTooltip/Mainline/GameTooltip.xml",
        "Blizzard_SharedXML/SharedConstants.lua", "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua", "Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua",
    )
    callers = tuple(path for member in tooltip_members for path in pinned_ui_fixture(inputs, member))
    return (*bank_fixtures, *callers, PINNED_TOOLTIP_REFRESH, NATIVE_TOOLTIP_DRIVER)


def facet_publication_controls(out, lua, runtime, inputs, build, callers):
    ignored_zone = mutation_copy(runtime, out, "ignored-acquisition-zone", "DataIndex.lua", [(
        "            and optionMatchesAnySelectedZone(candidate, filters.zones, selectedPhaseIndex)\n", "",
    )])
    closed_menu = mutation_copy(runtime, out, "closed-multiselect-facet", "Widgets.lua", [(
        "            info.keepShownOnClick = item.keepShownOnClick\n",
        "            info.keepShownOnClick = false\n",
    )])
    delayed = mutation_copy(runtime, out, "late-facet-application", "UI.lua", [(
        'function UI:ToggleFacetFilter(tableKey, value, scalarKey)\n',
        'function UI:ToggleFacetFilter(tableKey, value, scalarKey)\n'
        '    if tableKey == "sourceTypes" and value == "crafted" and not self.__bblTestDelayedFacet then\n'
        '        local filters = self:GetFilters()\n'
        '        if filters.sourceTypes.crafted and filters.sourceTypes.dungeon_drop\n'
        '            and filters.zones["Blackrock Spire"] then\n'
        '            self.__bblTestDelayedFacet = true\n'
        '            C_Timer.After(1 / 40, function()\n'
        '                self:ToggleFacetFilter(tableKey, value, scalarKey)\n'
        '                self.__bblTestDelayedFacet = nil\n'
        '            end)\n'
        '            return\n'
        '        end\n'
        '    end\n',
    )])
    results = []
    for name, target, fault in (
        ("source-zone-filter-controls", runtime, None),
        ("ignored-acquisition-zone", ignored_zone, "Source and zone filters published wrong By Slot rows or columns"),
        ("closed-multiselect-facet", closed_menu, "A facet choice closed its open menu"),
        ("late-facet-application", delayed, "S111/crafted first saw S111, expected S011"),
    ):
        key = {**inputs, "driver": digest(FACET_ROUTE_DRIVER), "fault": fault,
               "dropdown_driver": digest(DROPDOWN_DRIVER), "walk": digest(TRANSITION_WALK),
               "runtime": [digest(target / member) for member in ("DataIndex.lua", "UI.lua", "Widgets.lua")],
               "items": digest(ROOT / "tests/fixtures/forever_ret_pre_raid_facets.lua"),
               "client_callers": {path.name: digest(path) for path in callers}}
        args = ["S111", build, *menu_source_args(callers, 4)]
        record, output = run_once(out, name, [lua, FACET_ROUTE_DRIVER, target, *args], key)
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    return results


def native_hide_first_draw_controls(out, lua, runtime, inputs, build, callers):
    queued = mutation_copy(runtime, out, "late-hidden-item-redraw", "UI.lua", [(
        '    if changesBrowseDisplay and self:IsPreparedBisList() then\n'
        '        self:RefreshListChoice(reason)\n'
        '        return\n'
        '    end\n', "",
    )])
    bypass_expiry = mutation_copy(runtime, out, "accepted-expired-undo", "UI.lua", [(
        "    if GetTime and GetTime() >= action.expiresAt then\n", "    if false then\n",
    )])
    driver = ROOT / "tests/replay_forever_item_menu.lua"
    cases = (
        ("native-hide-first-draw", runtime, "hide-first", None),
        ("late-hidden-item-redraw", queued, "hide-first", "The first Hide item draw kept the retired row"),
        ("native-expired-undo", runtime, "hide-expiry", None),
        ("accepted-expired-undo", bypass_expiry, "hide-expiry",
         "An expired Undo click restored the hidden item before its timer delivered"),
    )
    results = []
    for name, target, mode, fault in cases:
        key = {**inputs, "driver": digest(driver), "fixture": digest(DROPDOWN_DRIVER),
               "client_callers": [digest(path) for path in callers], "ui": digest(target / "UI.lua"), "fault": fault}
        arguments = ["L", build, *menu_source_args(callers, 3), mode]
        receipt, log = run_once(out, name, [lua, driver, target, *arguments], {**key, "mode": mode})
        expected = fault or ("Native expired Undo kept the hidden item" if mode == "hide-expiry"
                             else "Native Hide item first visible frame passed")
        observed = receipt["exit"] == int(fault is not None) and expected in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": observed})
    key = {**inputs, "driver": digest(GUIDE_ITEM_MENU), "fixture": digest(DROPDOWN_DRIVER),
           "client_callers": [digest(path) for path in callers[:2]], "ui": digest(runtime / "UI.lua")}
    args = [*menu_source_args(callers, 2), build, "hide-first"]
    receipt, log = run_once(out, "native-guide-hide-and-undo", [lua, GUIDE_ITEM_MENU, runtime, *args], key)
    passed = receipt["exit"] == 0 and "Gear Guide Hide and Undo first visible draws passed" in log.read_text(encoding="utf-8")
    results.append({"case": "native-guide-hide-and-undo", "exit": receipt["exit"], "detected_as_expected": passed})
    return results


def connected_publication_controls(out, lua, runtime, inputs):
    delayed = mutation_copy(runtime, out, "late-connected-wishlist", "UI.lua", [(
        '    self:ScheduleRefresh(nil, "tab")\nend\n\nfunction UI:SetFilter',
        '    if tabName == "Wishlist" then\n'
        '        C_Timer.After(1 / 40, function() self:ScheduleRefresh(nil, "tab") end)\n'
        '    else self:ScheduleRefresh(nil, "tab") end\nend\n\nfunction UI:SetFilter',
    )])
    wrong_origin = mutation_copy(runtime, out, "wrong-details-return", "UI.lua", [(
        'self:OpenSlotComparison(button.boundData, button.boundMode, button.statRank, "Details")',
        'self:OpenSlotComparison(button.boundData, button.boundMode, button.statRank, "BiS List")',
    )])
    wrong_wishlist = mutation_copy(runtime, out, "wrong-wishlist-return", "UI.lua", [(
        'self:OpenSlotComparison(data, mode, nil, returnTo)',
        'self:OpenSlotComparison(data, mode, nil, mode == "wishlist" and "BiS List" or returnTo)',
    )])
    reset_section = mutation_copy(runtime, out, "forgotten-settings-section", "UI.lua", [(
        'self.settingsSection = lower(section or self.settingsSection or "appearance")',
        'self.settingsSection = lower(section or "appearance")',
    )])
    driver = ROOT / "tests/replay_forever_available_now.lua"
    fixtures = connected_fixtures(inputs)
    key = {**inputs, "driver": digest(driver), "model": digest(CONNECTED_DRIVER),
           "fixtures": [digest(path) for path in fixtures], "harness": digest(ROOT / "tests/lua_ui_harness.lua")}
    results = []
    for name, target, start, fault in (
        ("connected-first-draw", runtime, "L01", None),
        ("late-connected-wishlist", delayed, "L01", "L01/wishlist first draw"),
        ("wrong-details-return", wrong_origin, "L01", "Native Head Compare omitted the selected recommendation or its return"),
        ("connected-wishlist", runtime, "W11", None),
        ("wrong-wishlist-return", wrong_wishlist, "W11", "Wishlist Compare lost the saved item or its return"),
        ("connected-settings", runtime, "S00", None),
        ("forgotten-settings-section", reset_section, "S00", "Settings selection did not persist across workspaces"),
    ):
        args = connected_arguments(inputs, start)
        receipt, log = run_once(out, name, [lua, driver, target, *args],
                                {**key, "args": args, "ui": digest(target / "UI.lua"), "fault": fault})
        expected = fault or "Connected publications"
        detected = receipt["exit"] == int(fault is not None) and expected in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": detected})
    return results


def guide_prerequisite_card_controls(out, lua, runtime, inputs, build):
    callers = guide_prerequisite_fixtures(inputs)
    if not callers:
        return []
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    dropped = mutation_copy(runtime, out, "lost-prerequisite-recovery", "UI.lua", [(
        '        -- A completed native load can repair the prior metadata request directly.\n'
        '        self:CompleteItemPresentation(itemId, pending, pending.sequence, {}, true)\n',
        '        -- A completed native load can repair the prior metadata request directly.\n',
    )])
    stale = mutation_copy(runtime, out, "stale-prerequisite-callback", "UI.lua", [(
        '    if not button or button.itemId ~= itemId or button.itemBindToken ~= bindToken then\n',
        '    if not button then\n',
    ), (
        '    pending.subscribers[button] = nil\n    button.__bigBisItemLoad = nil\n',
        '    button.__bigBisItemLoad = nil\n',
    )])
    proof = {**inputs, "driver": digest(GUIDE_PREREQUISITE_CARDS), "client_callers": [digest(path) for path in callers],
             "harness": digest(ROOT / "tests/lua_ui_harness.lua")}
    cases = [(f"guide-prerequisite-{step}", runtime, step, None) for step in ("ready", "failed", "withheld", "never")]
    cases.extend((
        ("lost-prerequisite-recovery", dropped, "failed", "The matching native result did not restore the current prerequisite"),
        ("stale-prerequisite-callback", stale, "ready", "A late prerequisite event rewrote the recycled recipe card"),
    ))
    results = []
    for name, target, step, fault in cases:
        receipt, log = run_once(out, name, [lua, GUIDE_PREREQUISITE_CARDS, target, build, pin, step],
            {**proof, "mode": step, "ui": digest(target / "UI.lua"), "fault": fault})
        expected = fault or ("long withheld" if step == "never" else "duplicate settled")
        detected = receipt["exit"] == int(fault is not None) and expected in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": detected})
    return results


def adaptive_hidden_input_controls(out, lua, runtime, inputs, build, callers):
    deferred = mutation_copy(runtime, out, "ignored-hidden-item-input", "UI.lua", [(
        "    if changesBrowseDisplay and self:IsPreparedBisList() then\n        self:RefreshListChoice(reason)\n",
        "    if changesBrowseDisplay and self:IsPreparedBisList() then\n        self:ScheduleBrowseDisplay(reason)\n",
    ), (
        '    if action.changesBrowseDisplay and self:IsPreparedBisList() then\n        self:RefreshListChoice("undo")\n',
        '    if action.changesBrowseDisplay and self:IsPreparedBisList() then\n        self:ScheduleBrowseDisplay("undo")\n',
    )])
    menu, global_mouse = menu_source_args(callers, 2)
    results = []
    for phase in ("score", "save"):
        for action in ("hide", "undo"):
            for label, target, fault in (("adaptive-hidden-input", runtime, None),
                                         ("ignored-hidden-item-input", deferred,
                                          "The comparison spent extended time after a hidden collection input")):
                name = f"{label}-{phase}-{action}"
                key = {**inputs, "driver": digest(ADAPTIVE_HIDDEN), "fixture": digest(DROPDOWN_DRIVER),
                       "harness": digest(ROOT / "tests/lua_ui_harness.lua"),
                       "client_callers": [digest(path) for path in callers], "ui": digest(target / "UI.lua"),
                       "phase": phase, "action": action, "fault": fault}
                receipt, log = run_once(out, name, [lua, ADAPTIVE_HIDDEN, target, menu, build, phase, action, global_mouse], key)
                expected = fault or f"protected hidden item input\t{action}\t{phase}"
                passed = receipt["exit"] == int(fault is not None) and expected in log.read_text(encoding="utf-8")
                results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": passed})
    return results


def settings_publication_controls(out, lua, runtime, inputs, fixtures):
    delayed = mutation_copy(runtime, out, "late-settings-section", "UI.lua", [(
        '                self.settingsSection = key\n'
        '                local scroll = self.settingsScroll or self.contentScroll\n'
        '                scroll:SetVerticalScroll(0)\n'
        '                self:Invalidate("presentation", "settings-section"); self:ScheduleRefresh(nil, "settings-section")\n',
        '                local function chooseSection()\n'
        '                    self.settingsSection = key\n'
        '                    local scroll = self.settingsScroll or self.contentScroll\n'
        '                    scroll:SetVerticalScroll(0)\n'
        '                    self:Invalidate("presentation", "settings-section")\n'
        '                    self:ScheduleRefresh(nil, "settings-section")\n'
        '                end\n'
        '                if key == "tooltips" then C_Timer.After(1 / 40, chooseSection) else chooseSection() end\n',
    )])
    cases = [
        ("settings-section-publications", runtime, None),
        ("late-settings-section", delayed, "SA10/tooltips first saw SA10, wanted ST10"),
    ]
    if fixtures:
        hidden = mutation_copy(runtime, out, "missing-native-settings-thumb", "Widgets.lua", [(
            "            if bar.Show then bar:Show() end\n",
            '            if name == "BigBiSListSettingsScroll" then bar:Hide()\n'
            "            elseif bar.Show then bar:Show() end\n",
        )])
        cases.append(("missing-native-settings-thumb", hidden, "The native Settings thumb disagreed with the visible viewport"))
    driver = ROOT / "tests/replay_forever_available_now.lua"
    results = []
    for name, target, fault in cases:
        key = {**inputs, "driver": digest(driver), "model": digest(SETTINGS_ROUTES), "walk": digest(TRANSITION_WALK),
               "fixtures": [digest(path) for path in fixtures],
               "runtime": [digest(target / member) for member in ("UI.lua", "Widgets.lua")], "fault": fault}
        receipt, log = run_once(out, name, [lua, driver, target, "Retribution", "settings-routes", "ST01"], key)
        expected = fault or "Settings publications checked"
        observed = receipt["exit"] == int(fault is not None) and expected in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": observed})
    return results


def native_bank_tooltip_controls(out, lua, runtime, inputs, fixtures, pin, build):
    retained = mutation_copy(runtime, out, "native-bank-keeps-retired-tooltip", "Tooltip.lua", [(
        '                    stopTooltipWork(state, matches and "tooltip advice disabled" or "hover binding changed")\n'
        '                    self.Widgets:ClearTooltipSection(tooltip)\n',
        '                    stopTooltipWork(state, matches and "tooltip advice disabled" or "hover binding changed")\n',
    )])
    driver = ROOT / "tests/replay_forever_native_bank_routes.lua"
    key = {**inputs, "driver": digest(driver), "scenario": digest(NATIVE_BANK_TOOLTIP),
           "fixtures": [digest(path) for path in fixtures]}
    results = []
    for name, target, caller_fault, expected in (
        ("native-bank-tooltip", runtime, None, "Native bank stationary refresh passed"),
        ("native-bank-keeps-retired-tooltip", retained, None,
         "A verified recycled bank row kept its previous personal advice"),
        ("native-bank-unrelated-tooltip-notice", runtime, "unrelated-notice",
         "An unrelated native instance update redrew the bank tooltip"),
    ):
        arguments = [lua, driver, target, str(pin), "stationary", build, str(NATIVE_BANK_TOOLTIP), "stationary-hover"]
        if caller_fault:
            arguments.append(caller_fault)
        receipt, log = run_once(out, name, arguments, {**key, "runtime_tooltip": digest(target / "Tooltip.lua"),
                                                        "caller_fault": caller_fault})
        observed = receipt["exit"] == int(name != "native-bank-tooltip") and expected in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": observed})
    return results


def native_bank_tooltip_settings_controls(out, lua, runtime, inputs, fixtures, pin, build):
    ignored = mutation_copy(runtime, out, "ignore-native-bank-tooltip-toggle", "UI.lua", [(
        "                profile.tooltips[key] = value\n",
        "                if key == 'enabled' and not value then return end\n"
        "                profile.tooltips[key] = value\n",
    )])
    delayed = mutation_copy(runtime, out, "delay-restored-bank-tooltip-advice", "Tooltip.lua", [(
        "    if not settings or settings.enabled == false then return end\n",
        "    if not settings then return end\n"
        "    if settings.enabled == false then self.__bblTestAdviceDisabled = true; return end\n"
        "    if self.__bblTestAdviceDisabled and tooltip == GameTooltip then\n"
        "        self.__bblTestAdviceDisabled = nil\n"
        "        C_Timer.After(1 / 40, function()\n"
        "            if tooltip:IsShown() then addTooltipInfoSafely(tooltip, tooltipData) end\n"
        "        end)\n"
        "        return\n"
        "    end\n",
    )])
    driver = ROOT / "tests/replay_forever_native_bank_routes.lua"
    cases = (
        ("native-bank-tooltip-settings", runtime, "Native bank Tooltip Settings focused actions"),
        ("ignore-native-bank-tooltip-toggle", ignored, "T1LB/toggle first saw T1/-, expected T0/-"),
        ("delay-restored-bank-tooltip-advice", delayed, "T1LA/hover first saw T1/Anative, expected T1/Aadvice"),
    )
    results = []
    for name, target, expected in cases:
        arguments = [lua, driver, target, str(pin), "focused", build, str(NATIVE_BANK_TOOLTIP_SETTINGS), "stationary-hover"]
        key = {**inputs, "driver": digest(driver), "model": digest(NATIVE_BANK_TOOLTIP_SETTINGS),
               "fixtures": [digest(path) for path in fixtures], "runtime": [digest(target / key) for key in ("UI.lua", "Tooltip.lua")]}
        receipt, log = run_once(out, name, arguments, key)
        observed = receipt["exit"] == int(target != runtime) and expected in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": observed})
    return results


def native_bank_wishlist_controls(out, lua, runtime, inputs, fixtures, pin, build):
    kept_ownership = mutation_copy(runtime, out, "native-bank-keeps-stale-snapshot", "UI.lua", [(
        "    char.bankCache = cache\n",
        "    if not char.bankCache.scanned then char.bankCache = cache end\n",
    )])
    stale_return = mutation_copy(runtime, out, "native-bank-wishlist-stale-return", "UI.lua", [(
        '        if navigationChanged or talentsChanged or wishlistOwnershipChanged then\n',
        '        if navigationChanged or talentsChanged then\n',
    )])
    driver = ROOT / "tests/replay_forever_native_bank_routes.lua"
    key = {**inputs, "driver": digest(driver), "model": digest(NATIVE_BANK_WISHLIST),
           "fixtures": [digest(path) for path in fixtures]}
    results = []
    for name, target, failure in (
        ("native-bank-wishlist", runtime, None),
        ("native-bank-wishlist-stale-return", stale_return, "back first saw"),
        ("native-bank-keeps-stale-snapshot", kept_ownership, "Wishlist ownership and the last verified personal bank copy disagreed"),
    ):
        arguments = [lua, driver, target, str(pin), "WCRAA", build, str(NATIVE_BANK_WISHLIST), "focused"]
        receipt, log = run_once(out, name, arguments, {**key, "runtime_ui": digest(target / "UI.lua"), "fault": failure})
        evidence = log.read_text(encoding="utf-8")
        detected = (receipt["exit"] == 0 and "Bank and Wishlist focused actions" in evidence if failure is None
                    else receipt["exit"] != 0 and failure in evidence)
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": detected})
    return results


def native_level_fixtures(inputs):
    members = (
        "Blizzard_APIDocumentationGenerated/UnitDocumentation.lua",
        "Blizzard_MicroMenu/Mainline/MicroMenuContainer.xml",
        "Blizzard_MicroMenu/Shared/MicroMenuContainer.lua",
        "Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua",
        "Blizzard_UIPanels_Game/Mainline/ContainerFrame.xml",
        "Blizzard_ProjectConstants/Camelot/ProjectConstants.lua",
        "Blizzard_ItemButton/Mainline/ItemButtonTemplate.lua",
        "Blizzard_GameTooltip/Mainline/GameTooltip.lua",
        "Blizzard_ObjectAPI/Mainline/ItemLocation.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_druid_relic_fixtures(inputs, level_fixtures):
    chat_sources = native_chat_fixtures(inputs)
    if not level_fixtures or not chat_sources:
        return ()
    return (*level_fixtures, *chat_sources, NATIVE_BAG_BUTTONS, NATIVE_TOOLTIP_DRIVER, NATIVE_CHAT, NATIVE_DRUID_RELIC)


def native_leveling_tooltip_fixtures(inputs, level_fixtures):
    chat_sources = native_chat_fixtures(inputs)
    if not level_fixtures or not chat_sources:
        return ()
    return (*level_fixtures, *chat_sources, NATIVE_BAG_BUTTONS, NATIVE_TOOLTIP_DRIVER, NATIVE_CHAT, NATIVE_LEVELING_TOOLTIPS)


def native_leveling_tooltip_controls(out, lua, runtime, inputs, fixtures, pin, build):
    stale = mutation_copy(runtime, out, "keep-expired-leveling-advice", "Tooltip.lua", [(
        '            ui:RunTimed("tooltip publication", addon.Widgets.InvalidateTooltipSection, addon.Widgets, tooltip)\n',
        '            state.player = player; return -- Apply the level but freeze the expired display.\n',
    )])
    class_sort = (
        "        if a.class ~= b.class then\n"
        "            return a.class < b.class\n"
        "        end\n"
        "        if a.spec ~= b.spec then\n"
        "            return a.spec < b.spec\n"
        "        end\n"
        "        if slotIndex(a.slot) ~= slotIndex(b.slot) then\n"
        "            return slotIndex(a.slot) < slotIndex(b.slot)\n"
        "        end\n"
        "        return LEVELING_HELPERS.sortForLevel(a, b, selectedLevel)\n"
    )
    reversed_specs = mutation_copy(runtime, out, "reverse-leveling-spec-order", "DataIndex.lua",
                                   [(class_sort, class_sort.replace("a.class < b.class", "a.class > b.class"))])
    results = []
    for name, mode, target, fault in (
        ("native-leveling-filters", "leveling-filters", runtime, None),
        ("native-leveling-ranges", "leveling-ranges", runtime, None),
        ("keep-expired-leveling-advice", "leveling-ranges", stale,
         "The expired authored range survived the first applied-level draw"),
        ("reverse-leveling-spec-order", "leveling-filters", reversed_specs,
         "The native leveling tooltip changed its authored items or spec order"),
    ):
        key = {**inputs, "driver": digest(NATIVE_LEVEL), "fixtures": [digest(path) for path in fixtures], "fault": fault,
               "scenario": mode, "runtime": [digest(target / path) for path in ("Tooltip.lua", "DataIndex.lua")]}
        record, output = run_once(out, name, [lua, NATIVE_LEVEL, target, pin, build, mode], key)
        log = output.read_text(encoding="utf-8")
        detected = (record["exit"] == 0 and f"native-leveling-tooltip-pass\t{mode}" in log if fault is None
                    else record["exit"] not in (0, 124) and fault in log)
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    return results


def native_item_event_fixtures(inputs, level_fixtures):
    members = ("Blizzard_APIDocumentationGenerated/ItemDocumentation.lua",
               "Blizzard_APIDocumentationGenerated/KeyBindingsDocumentation.lua")
    declarations = tuple(path for member in members for path in pinned_ui_fixture(inputs, member))
    if not level_fixtures or len(declarations) != len(members):
        return ()
    return (*level_fixtures, *declarations, NATIVE_BAG_BUTTONS, NATIVE_TOOLTIP_DRIVER, NATIVE_ITEM_EVENTS)


def native_item_event_controls(out, lua, runtime, inputs, fixtures, pin, build):
    item_event = "            modifierFrame:RegisterEvent(\"GET_ITEM_INFO_RECEIVED\")\n"
    alt_event = "        modifierFrame:RegisterEvent(\"MODIFIER_STATE_CHANGED\")\n"
    attempts = (
        ("native-stationary-item-events", runtime, None),
        ("ignore-native-stationary-item-event",
         mutation_copy(runtime, out, "ignore-native-stationary-item-event", "Tooltip.lua", [(item_event, "")]),
         "The matching item event left the stationary native hover unresolved"),
        ("ignore-native-stationary-alt-event",
         mutation_copy(runtime, out, "ignore-native-stationary-alt-event", "Tooltip.lua", [(alt_event, "")]),
         "The Alt event did not select the requested native advice"),
    )
    key = {**inputs, "replay": digest(NATIVE_LEVEL), "fixtures": [digest(path) for path in fixtures]}
    results = []
    for name, target, failure in attempts:
        receipt, log = run_once(out, name, [lua, NATIVE_LEVEL, target, pin, build, "item-events"],
                                {**key, "tooltip": digest(target / "Tooltip.lua"), "fault": failure})
        output = log.read_text(encoding="utf-8")
        detected = (receipt["exit"] == 0 and "native-stationary-item-events\t" in output if failure is None
                    else receipt["exit"] not in (0, 124) and failure in output)
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": detected})
    return results


def native_defense_fixtures(inputs):
    members = (
        "Blizzard_APIDocumentationGenerated/SkillInfoDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/UnitDocumentation.lua",
        "Blizzard_UIPanels_Game/Camelot/SkillsFrame.lua",
        "Blizzard_UIPanels_Game/Camelot/SkillsFrame.xml",
        "Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua",
        "Blizzard_UIPanels_Game/Mainline/ContainerFrame.xml",
        "Blizzard_ProjectConstants/Camelot/ProjectConstants.lua",
        "Blizzard_ItemButton/Mainline/ItemButtonTemplate.lua",
        "Blizzard_GameTooltip/Mainline/GameTooltip.lua",
        "Blizzard_ObjectAPI/Mainline/ItemLocation.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
    )
    callers = tuple(path for member in members for path in pinned_ui_fixture(inputs, member))
    return (*callers, NATIVE_BAG_BUTTONS, NATIVE_TOOLTIP_DRIVER) if callers else ()


def native_spellbook_fixtures(inputs):
    members = (
        "Blizzard_APIDocumentationGenerated/SpellBookDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/SharedTraitsDocumentation.lua",
        "Blizzard_PlayerSpells/Blizzard_PlayerSpells.toc",
        "Blizzard_PlayerSpells/SpellBook/Blizzard_SpellBookFrame.lua",
        "Blizzard_PlayerSpells/SpellBook/Blizzard_SpellBookFrame.xml",
        "Blizzard_PlayerSpells/Camelot/SpellBook/Blizzard_SpellBookFrame.lua",
        "Blizzard_PlayerSpells/Camelot/Blizzard_PlayerSpellsFrame.xml",
        "Blizzard_FrameXMLUtil/Mainline/PlayerSpellsUtil.lua",
        "Blizzard_FrameXML/Bindings_Camelot.xml",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_recipe_fixtures(inputs, spellbook):
    if not spellbook:
        return ()
    fallback = pinned_ui_fixture(inputs, "Blizzard_DeprecatedSpellBook/Deprecated_SpellBook.lua")
    caller = pinned_ui_fixture(inputs, "Blizzard_CooldownBroadcaster/Blizzard_CooldownBroadcaster.lua")
    return (*spellbook, *fallback, *caller, NATIVE_SPELLBOOK_DRIVER)


def native_reputation_fixtures(inputs, recipe):
    if not recipe:
        return ()
    members = (
        "Blizzard_APIDocumentationGenerated/PaperDollInfoDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/ReputationInfoDocumentation.lua",
        "Blizzard_UIPanels_Game/Camelot/ReputationFrame.lua",
        "Blizzard_UIPanels_Game/Camelot/ReputationFrame.xml",
        "Blizzard_SharedXMLBase/FrameUtil.lua",
        "Blizzard_SharedXML/SecureScrollTemplates.lua",
        "Blizzard_SharedXML/SecureScrollTemplates.xml",
        "Blizzard_UIPanels_Game/Mainline/ItemRef.lua",
    )
    callers = tuple(path for member in members for path in pinned_ui_fixture(inputs, member))
    return (*recipe, *callers) if callers else ()


def native_talent_fixtures(inputs):
    members = (
        "Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua",
        "Blizzard_APIDocumentationGenerated/ProfessionConstantsDocumentation.lua",
        "Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml",
        "Blizzard_APIDocumentationGenerated/PaperDollInfoDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/SpecializationInfoDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/ClassTalentsDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/TraitConfigDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/SharedTraitsDocumentation.lua",
        "Blizzard_SharedTalentUI/Blizzard_SharedTalentFrame.lua",
        "Blizzard_SharedTalentUI/Blizzard_SharedTalentFrame.xml",
        "Blizzard_PlayerSpells/ClassTalents/Blizzard_ClassTalentsFrame.lua",
        "Blizzard_PlayerSpells/Camelot/ClassTalents/Blizzard_ClassTalentsFrame.lua",
        "Blizzard_PlayerSpells/Camelot/ClassTalents/Blizzard_ClassTalentsFrame.xml",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_talent_args(fixtures, start, build, mode="-"):
    pin = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve() if fixtures else "-"
    return [start, build, *menu_source_args(fixtures, 2), mode, str(pin)]


def native_trade_fixtures(inputs):
    members = (
        "Blizzard_UIPanels_Game/Mainline/TradeFrame.lua",
        "Blizzard_UIPanels_Game/Mainline/TradeFrame.xml",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
        "Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_quest_fixtures(inputs):
    members = (
        "Blizzard_UIPanels_Game/Mainline/QuestFrame.lua",
        "Blizzard_UIPanels_Game/Mainline/QuestFrame.xml",
        "Blizzard_UIPanels_Game/Mainline/QuestInfo.lua",
        "Blizzard_UIPanels_Game/Mainline/QuestInfo.xml",
        "Blizzard_GameTooltip/Mainline/GameTooltip.lua",
        "Blizzard_SharedXML/SharedConstants.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
        "Blizzard_APIDocumentationGenerated/QuestConstantsDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/QuestLogDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/QuestOfferDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_quest_fact_fixtures(inputs, base):
    members = (
        "Blizzard_ObjectAPI/Mainline/AsyncCallbackSystem.lua",
        "Blizzard_UIPanels_Game/Mainline/QuestMapFrame.lua",
        "Blizzard_UIPanels_Game/Mainline/QuestMapFrame.xml",
    )
    return (*base, NATIVE_QUEST_FACTS, *(path for member in members for path in pinned_ui_fixture(inputs, member)))


def native_profession_fixtures(inputs):
    members = (
        "Blizzard_APIDocumentationGenerated/TradeSkillUIDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua",
        "Blizzard_Game/Mainline/EventImplementation.lua",
        "Blizzard_Game/Mainline/EventRouting.lua",
        "Blizzard_Professions/Blizzard_Professions_Bootstrap.lua",
        "Blizzard_Professions/Blizzard_ProfessionsFrame.lua",
        "Blizzard_Professions/Blizzard_ProfessionsCrafting.xml",
        "Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua",
        "Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.xml",
        "Blizzard_ProfessionsTemplates/Blizzard_Professions.lua",
        "Blizzard_ProfessionsTemplates/Blizzard_ProfessionsTemplates.lua",
        "Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeSchematicForm.lua",
        "Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeSchematicForm.xml",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_chat_fixtures(inputs, source=None):
    members = ("Mainline/ChatFrameEditBox.xml", "Shared/ChatFrameEditBox.lua",
               "Shared/ChatFrameUtil.lua", "Shared/SlashCommandsRegistry.lua")
    return tuple(path for member in members
                 for path in pinned_ui_fixture(inputs, f"Blizzard_ChatFrameBase/{member}", source))


def connected_arguments(inputs, state):
    menu, mouse = menu_source_args(dropdown_mouse_fixtures(inputs), 2)
    search, _ = menu_source_args(input_box_fixtures(inputs), 2)
    return ["Protection", "connected", state, menu, search, mouse]


def connected_fixtures(inputs):
    return (*item_menu_fixtures(inputs), *input_box_fixtures(inputs), DROPDOWN_DRIVER, TRANSITION_WALK)


def launcher_arguments(state):
    return ["Retribution", "launcher", state, os.getenv("BBL_FOREVER_UI_SOURCE") or "-"]


def launcher_fixtures(inputs):
    return (*native_chat_fixtures(inputs), NATIVE_CHAT, TRANSITION_WALK)


def native_merchant_fixtures(inputs):
    members = (
        "Blizzard_UIPanels_Game/Shared/PlayerInteractionFrameManager.lua",
        "Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua",
        "Blizzard_UIPanels_Game/Mainline/MerchantFrame.xml",
        "Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua",
        "Blizzard_GameTooltip/Mainline/GameTooltip.lua",
        "Blizzard_APIDocumentationGenerated/PlayerInteractionManagerConstantsDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/PlayerInteractionManagerDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/MerchantFrameDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_mail_fixtures(inputs):
    members = (
        "Blizzard_UIPanels_Game/Shared/PlayerInteractionFrameManager.lua",
        "Blizzard_MailFrame/MailFrame.lua",
        "Blizzard_MailFrame/MailFrame.xml",
        "Blizzard_APIDocumentationGenerated/PlayerInteractionManagerConstantsDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/PlayerInteractionManagerDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/MailInfoDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_loot_fixtures(inputs):
    members = (
        "Blizzard_UIPanels_Game/Mainline/ScrollingFlatPanel.lua",
        "Blizzard_UIPanels_Game/Mainline/LootFrame.lua",
        "Blizzard_UIPanels_Game/Mainline/LootFrame.xml",
        "Blizzard_APIDocumentationGenerated/LootDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_group_loot_fixtures(inputs):
    members = (
        "Blizzard_UIPanels_Game/Mainline/GroupLootFrame.lua",
        "Blizzard_UIPanels_Game/Mainline/GroupLootFrame.xml",
        "Blizzard_Game/Mainline/EventImplementation.lua",
        "Blizzard_Game/Mainline/EventRouting.lua",
        "Blizzard_Game/Camelot/EventRouting.lua",
        "Blizzard_Game/Blizzard_Game.toc",
        "Blizzard_UIPanels_Game/Blizzard_UIPanels_Game.toc",
        "Blizzard_ProjectConstants/Camelot/ProjectConstants.lua",
        "Blizzard_APIDocumentationGenerated/LootDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_auction_fixtures(inputs):
    auction = "Blizzard_AuctionHouseUI/"
    members = (
        auction + "Blizzard_AuctionHouseUI.toc",
        auction + "Shared/Blizzard_AuctionHouseUI_Bootstrap.lua",
        auction + "Shared/Blizzard_AuctionHouseFrame.lua",
        auction + "Shared/Blizzard_AuctionHouseBrowseResultsFrame.lua",
        auction + "Shared/Blizzard_AuctionHouseItemBuyFrame.lua",
        auction + "Shared/Blizzard_AuctionHouseItemBuyFrame.xml",
        auction + "Shared/Blizzard_AuctionHouseCommoditiesBuyFrame.lua",
        auction + "Shared/Blizzard_AuctionHouseItemList.lua",
        auction + "Shared/Blizzard_AuctionHouseUtil.lua",
        auction + "Mainline/Blizzard_AuctionHouseItemList.xml",
        auction + "Mainline/Blizzard_AuctionHouseUtil.lua",
        "Blizzard_UIPanels_Game/Shared/PlayerInteractionFrameManager.lua",
        "Blizzard_APIDocumentationGenerated/PlayerInteractionManagerConstantsDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua",
        "Blizzard_SharedXML/TableBuilder.lua",
        "Blizzard_SharedXML/Shared/Scroll/ScrollUtil.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua",
        "Blizzard_SharedXMLGame/Tooltip/TooltipUtil.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def native_auction_tab_fixtures(inputs, callers):
    auction = "Blizzard_AuctionHouseUI/"
    names = ("Shared/Blizzard_AuctionHouseFrame.xml", "Shared/Blizzard_AuctionHouseTab.lua",
             "Shared/Blizzard_AuctionHouseAuctionsFrame.lua", "Mainline/Blizzard_AuctionHouseAuctionsFrame.xml",
             "Mainline/Blizzard_AuctionHouseTab.xml")
    return (*callers, *(path for name in names for path in pinned_ui_fixture(inputs, auction + name)))


def settings_scroll_fixture(inputs):
    return pinned_ui_fixture(inputs, "Blizzard_SharedXML/SecureScrollTemplates.lua")


def viewport_scroll_fixtures(inputs):
    code = settings_scroll_fixture(inputs)
    if not code:
        return ()
    return (*code, *pinned_ui_fixture(inputs, "Blizzard_SharedXML/SecureScrollTemplates.xml"), NATIVE_SCROLL_DRIVER)


def reported_seller_inputs(inputs):
    search = input_box_fixtures(inputs)
    chat = native_chat_fixtures(inputs)
    scroll = viewport_scroll_fixtures(inputs)
    if len(search) != 2 or len(chat) != 4 or len(scroll) != 3:
        return (), ()
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    data = ROOT / "data/canonical/forever"
    npc = "data/raw/wowhead/forever/https-www-wowhead-com-forever-npc-13217-0ceb0882403630dc.json"
    witnesses = (*search, *chat, *scroll, NATIVE_CHAT, ROOT / "tests/lua_ui_harness.lua",
                 data / "published_gear.json", data / "leveling_audit.json", ROOT / npc)
    return (build, pin, *(str(path) for path in search)), witnesses


def slot_menu_fixture(inputs):
    members = (
        "Blizzard_FrameXML/Bindings_Camelot.xml",
        "Blizzard_GameMenuEsc/Blizzard_GameMenuEsc.lua",
        "Blizzard_Game/Shared/Game.lua",
        "Blizzard_GameMenu/Shared/GameMenuFrame.lua",
        "Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua",
        "Blizzard_Menu/Menu.lua",
        "Blizzard_Menu/MenuTemplates.lua",
        "Blizzard_Menu/MenuUtil.lua",
        "Blizzard_SharedXMLBase/AnchorUtil.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def guide_reference_fixtures(inputs):
    return (*slot_menu_fixture(inputs), NATIVE_ESCAPE_DRIVER, TRANSITION_WALK,
            ROOT / "tests/fixtures/forever_ret59_gear.lua")


def facet_menu_fixture(inputs):
    return pinned_ui_fixture(inputs, "Blizzard_SharedXML/Mainline/UIDropDownMenu.lua")


def dropdown_mouse_fixtures(inputs):
    return (*facet_menu_fixture(inputs),
            *pinned_ui_fixture(inputs, "Blizzard_Game/Mainline/EventImplementation.lua"))


def facet_route_fixtures(inputs):
    callers = dropdown_mouse_fixtures(inputs)
    if not callers:
        return ()
    return (*callers,
            *pinned_ui_fixture(inputs, "Blizzard_SharedXML/Mainline/UIDropDownMenuTemplates.xml"),
            *pinned_ui_fixture(inputs, "Blizzard_APIDocumentationGenerated/SystemDocumentation.lua"))


def compare_sort_fixtures(inputs):
    return (*dropdown_mouse_fixtures(inputs), DROPDOWN_DRIVER, TRANSITION_WALK,
            ROOT / "tests/fixtures/forever_ret59_gear.lua", ROOT / "tests/fixtures/forever_level56_gear.lua")


def wishlist_args(inputs, start):
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    return ["Protection", "wishlist", start, build, *menu_source_args(dropdown_mouse_fixtures(inputs), 2)]


def wishlist_fixtures(inputs):
    return (*dropdown_mouse_fixtures(inputs), DROPDOWN_DRIVER, TRANSITION_WALK)


def wishlist_storage_fixtures(inputs):
    members = ("Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua",
               "Blizzard_UIPanels_Game/Mainline/ContainerFrame.xml",
               "Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua")
    callers = (*dropdown_mouse_fixtures(inputs),
               *(path for member in members for path in pinned_ui_fixture(inputs, member)))
    if not callers:
        return ()
    return (*callers, DROPDOWN_DRIVER, TRANSITION_WALK, WISHLIST_NATIVE_BAG, ROOT / "tests/fixtures/forever_ret59_gear.lua")


def ammo_compare_fixtures(inputs):
    callers = dropdown_mouse_fixtures(inputs)
    return callers if len(callers) == 2 else ()


def item_menu_fixtures(inputs):
    return (*dropdown_mouse_fixtures(inputs),
            *pinned_ui_fixture(inputs, "Blizzard_UIPanels_Game/Mainline/ItemRef.lua"))


def menu_source_args(fixtures, count):
    return [str(path) for path in fixtures[:count]] if fixtures else ["-"] * count


def carried_variant_fixtures(inputs):
    return (*pinned_ui_fixture(inputs, "Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua"),
            *pinned_ui_fixture(inputs, "Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua"))


def item_callback_fixtures(inputs):
    members = (
        "Blizzard_ObjectAPI/Mainline/Item.lua",
        "Blizzard_ObjectAPI/Mainline/AsyncCallbackSystem.lua",
        "Blizzard_APIDocumentationGenerated/ItemDocumentation.lua",
    )
    return tuple(path for member in members for path in pinned_ui_fixture(inputs, member))


def availability_overlay_args(inputs, start, mode="direct"):
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    return ["Retribution", "availability-overlays", start, mode, build,
            *menu_source_args(dropdown_mouse_fixtures(inputs), 2)]


def availability_overlay_fixtures(inputs):
    return (AVAILABILITY_LIFECYCLE, DROPDOWN_DRIVER, *item_callback_fixtures(inputs), *dropdown_mouse_fixtures(inputs))


CALLBACK_HANDLER = "lib/CallbackHandler-1.0/CallbackHandler-1.0.lua"
CALLBACK_HANDLER_SHA256 = "ff908c26615aefebdf1134648718acb1fede6a697166f94698a1b96aa0a8e13e"


def review_generated_dispatchers(runtime, sites, boundary_verified):
    publishers = []
    for name in ("lib/LibDataBroker-1.1/LibDataBroker-1.1.lua", "lib/LibDBIcon-1.0/LibDBIcon-1.0.lua"):
        for line, source in enumerate((runtime / name).read_text(encoding="utf-8").splitlines(), 1):
            fire = re.search(r"\bcallbacks:Fire\(([^)]+)\)", source)
            if fire:
                publishers.append({"member": name, "line": line, "dispatcher_arity": len(fire[1].split(","))})

    dispatchers = {}
    guards, returns = {}, {}
    prefix = f"$generated/{CALLBACK_HANDLER}/"
    for site, hits in sites.items():
        member, proto, pc, line, opcode, _ = site
        if not member.startswith(prefix):
            continue
        source_name = bytes.fromhex(member.rsplit("/", 1)[-1]).decode()
        match = re.fullmatch(r"safecall Dispatcher\[(\d+)\]", source_name)
        if not match:
            continue
        dispatchers[member] = int(match[1])
        if proto == 3 and line == 9 and opcode == "TEST" and hits == 2:
            guards[member] = site
        if proto == 3 and line == 9 and opcode == "BBLSTATEMENT" and not hits:
            returns[member, pc] = site

    arities = set(dispatchers.values())
    # The exact template captures the forwarded argument registers and five
    # fixed upvalues. Stock Lua 5.1.5 permits 60 upvalues per closure.
    exact = digest(runtime / CALLBACK_HANDLER) == CALLBACK_HANDLER_SHA256
    expected = set(range(1, 56)) if exact and boundary_verified else set()
    proofs = {}
    if expected and expected == arities and len(arities) == len(dispatchers):
        proof = ("The pinned CallbackHandler registry checks for a nonempty handler table before its only "
                 "dispatcher call. The generated function's first next uses that same table. No callback runs in between.")
        for member, guard in guards.items():
            statement = returns.get((member, guard[2] + 2))
            if statement:
                proofs[guard, 0] = proof
                proofs[statement, 0] = proof

    missing_packaged = sorted({site["dispatcher_arity"] for site in publishers} - arities)
    review = {"packaged_publishers": publishers, "generated_arities": sorted(arities),
              "packaged_arities_missing": missing_packaged,
              "stock_api_arities_expected": sorted(expected), "stock_api_arities_missing": sorted(expected - arities),
              "stock_first_rejected_arity": 56 if boundary_verified else None,
              "generator_sha256_matches": exact, "empty_dispatch_proofs": len(proofs)}
    return review, proofs


UNIT_CODE_CONTRACTS = {
    "native-widget-states": ("test_ui_widgets.WidgetRuntimeTests", (
        "utility_icons_have_accessible_targets_and_preserve_toggle_state",
        "dropdown_toggle_survives_native_mouse_down_dismissal",
        "cell_text_is_bounded_and_full_content_survives_resize",
        "overflow_supports_classic_named_bars_and_missing_optional_apis",
    )),
    "measured-guide-publications": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "cold_native_tooltip_and_exact_search_share_the_same_helm_rank",
        "cold_window_never_asks_for_full_pools_or_hidden_facets",
        "rounded_zero_pick_stays_out_of_dungeon_and_partial_search",
    )),
    "verified-faction-and-hit-cap": ("test_forever_scoring.ForeverScoringTests", (
        "pre_raid_uses_the_verified_market_faction_for_guide_ranks",
        "shield_benchmark_hit_cap_and_flat_set_and_racial_bonus",
    )),
    "linked-weapon-recheck": ("test_forever_preparation.ForeverPreparationTests", (
        "exact_weapon_fact_rechecks_linked_slots_only",
    )),
    "felstriker-rate-reversal": ("test_forever_gear_effects.GearEffectTests", (
        "felstriker_owned_offhand_switch_can_flip_at_the_supported_rate_bounds",
    )),
    "measured-preparation-publications": ("test_forever_preparation.ForeverPreparationTests", (
        "changed_snapshot_retains_rows_but_suppresses_old_advice",
        "code_revision_expires_confirmed_positive_and_negative_badges",
        "late_facts_recheck_completed_guide_slots_in_place",
        "saved_guide_replaces_obsolete_results_during_validation_and_first_paint",
        "slot_first_endgame_keeps_reviewed_leaders_in_cold_and_restored_pages",
        "unchanged_inventory_events_cannot_starve_publication",
    )),
    "dispatcher-recovery": ("test_forever_recovery.ForeverRecoveryTests", (
        "exhausted_budget_does_not_spin_zero_delay_timers",
        "fresh_comparison_budget_yields_to_the_viewport_and_player_input",
        "fresh_native_hover_extends_without_losing_passive_badge_turns",
        "reentrant_host_callbacks_keep_their_ordinary_frame_cost",
        "refreshes_cannot_reschedule_forever_in_the_same_frame",
        "native_completion_cannot_rearm_exhausted_stats_and_later_facts_recover",
        "defense_skill_changes_invalidate_personal_comparisons_once",
        "native_failure_does_not_request_again_when_the_row_redraws",
        "failed_preparation_publication_retains_last_valid_result",
        "replaced_preparation_cannot_overwrite_new_request_state",
        "first_open_failure_shows_retry_and_recovers",
    )),
    "purpose-contexts": ("test_forever_purposes.ForeverPurposeTests", (
        "owned_items_each_keep_their_own_purpose_baseline",
        "healer_keeps_mana_and_throughput_baselines_separately",
        "each_purpose_respects_unique_pairs_and_two_hand_replacements",
        "dungeon_hit_reference_and_raid_defense_guard_are_scoped",
        "defense_requirement_includes_permanent_sets_but_not_temporary_procs",
        "threat_does_not_inherit_the_survival_block_fallback",
        "exact_defender_boots_use_the_leveling_and_boss_models_separately",
    )),
    "saved-inputs": ("test_forever_preparation.ForeverPreparationTests", (
        "stale_completion_and_failed_publication_clean_up_once",
        "dispatcher_overhead_cannot_permanently_starve_a_background_job",
        "background_budget_wait_keeps_the_next_step_queued",
        "unrelated_item_observation_keeps_completed_storage_tooltip_on_rehover",
        "unreadable_inventory_settles_and_recovers_on_an_event",
    )),
    "tooltip-comparisons": ("test_forever_tooltips.ForeverTooltipTests", (
        "alt_names_both_displaced_weapons",
        "native_percentages_take_precedence_over_raw_rating",
        "same_link_bag_replacement_waits_for_its_physical_copy",
        "short_inventory_checks_do_not_flash_updating_on_a_settled_hover",
        "row_explanation_completion_cannot_update_a_recycled_exact_variant",
        "bag_hover_compares_both_pairs_of_legs_and_the_equipped_shield",
        "missing_armor_uses_the_exact_native_total_and_blocks_only_the_affected_swap",
        "anonymous_withdrawal_cannot_fill_two_slots",
        "auction_forecast_waits_for_an_unknown_owned_equip_level",
        "tooltip_distinguishes_spec_restrictions_from_rank_scope",
    )),
    "recovery": ("test_forever_recovery.ForeverRecoveryTests", (
        "failed_ownership_worker_allows_next_equipment_event",
        "failed_ownership_publication_reports_recovery_after_clearing_its_handle",
        "equipment_event_during_a_failed_ownership_scan_is_not_lost",
        "absent_item_api_has_a_stable_recoverable_state",
        "missing_callback_times_out_and_old_callback_cannot_publish_after_retry",
        "failed_wishlist_refresh_keeps_prior_list_and_offers_explicit_retry",
        "failed_details_calculation_settles_until_explicit_retry",
        "item_actions_use_item_rows_and_rebind_the_icon",
        "item_api_failure_can_recover_on_a_new_data_event",
    )),
    "tooltip": ("test_forever_tooltip_style.ForeverTooltipStyleTests", (
        "missing_native_line_anchor_uses_colored_verdict_without_duplicate_lines",
        "restricted_native_hover_updates_the_same_block_and_recovers_its_style",
        "restricted_anchor_and_shown_reads_cannot_publish_stale_work",
        "restricted_width_and_height_fall_back_and_recover",
        "native_refills_do_not_discard_a_current_deferred_publication",
        "embedded_updates_preserve_other_addons_lines_and_quiet_period",
        "cold_style_is_staged_offscreen_and_cancels_on_close",
        "moved_native_slot_clears_without_erasing_another_addon",
        "pooled_rows_keep_rarity_names_and_hide_old_spec_icons",
        "native_tooltip_renders_independent_upgrade_strength_in_both_modes",
        "advice_is_inside_native_border_and_uses_its_body_font",
        "summary_watch_requires_the_same_readable_hover",
    )),
    "badge": ("test_forever_badge_lifecycle.BadgeLifecycleTests", (
        "failed_baganator_registration_is_isolated_and_recovers_once",
        "same_gear_snapshot_does_not_hide_or_rescore_a_warm_badge",
        "same_player_context_refresh_does_not_blank_a_badge",
        "badge_recycling_restores_geometry_and_crop_for_clock_spec_and_empty",
        "reward_recycling_restores_sell_coin_and_upgrade_paint",
    )),
    "gear-effects": ("test_forever_gear_effects.GearEffectTests", (
        "loadout_totals_and_detailed_talent_evidence_agree",
        "packaged_felstriker_refresh_and_same_swing_order",
        "packaged_weapon_enchants_follow_the_wielding_hand_and_crusader_stacks",
        "packaged_druid_set_counts_exact_mixed_variants_and_scopes_resource_events",
        "packaged_linked_damage_guardian_and_charge_rules",
        "packaged_exact_cast_ranged_and_creature_effects",
        "packaged_timed_sets_use_exact_threshold_and_distinct_events",
    )),
    "gear-views": ("test_ui_gear_workflow.GearWorkflowTests", (
        "details_project_the_guide_route_and_compare_slot_pools",
        "protection_loadout_shows_stats_and_opens_exact_slot_comparison",
        "paper_doll_fits_and_tracks_physical_slots_and_item_links",
        "late_stats_refresh_the_current_equipped_item_after_swapping",
        "leveling_activity_counts_routes_and_previews_filtered_levels",
        "leveling_run_keeps_quest_progress_slot_and_scroll_through_details",
        "compare_slot_sorts_one_basis_and_puts_conditional_swaps_last",
        "same_item_id_can_show_different_equipped_names",
        "equipped_ratings_show_selected_guide_context",
        "wishlist_keeps_exact_stars_and_legacy_any_version_through_undo",
        "upgrades_and_details_share_the_selected_route",
        "reviewed_quest_chain_reaches_reward_and_remembers_completion",
    )),
    "saved-gear-browser": ("test_forever_bis_list.ForeverBisListTests", (
        "visible_item_art_completes_after_a_slot_change",
        "legacy_soulforge_has_exact_catalog_lookup_beside_the_reviewed_recommendation",
        "legacy_gear_tabs_and_per_mode_preferences_migrate",
        "search_and_display_filters_share_the_same_prepared_rows",
        "worse_than_owned_keeps_mixed_purposes_builds_and_pending_results",
        "filters_follow_incoming_rows_without_replacing_preparation",
        "slot_menu_keeps_its_native_list_through_checks_and_clear",
    )),
    "personal-advice": ("test_forever_tooltips.ForeverTooltipTests", (
        "native_owner_refreshes_reuse_the_finished_hover_and_unrelated_items_do_nothing",
        "tooltip_ranges_reuse_the_guide_summary_and_find_the_first_stronger_item",
        "bank_snapshot_copy_counts_and_legal_weapon_and_ring_swaps",
    )),
    "request-ownership": ("test_forever_recovery.ForeverRecoveryTests", (
        "completion_callbacks_share_the_reserved_worker_dispatcher",
        "row_rebind_detaches_subscribers_and_timeout_cancels_native_callback",
        "queued_guide_refresh_cannot_reset_a_later_hover_of_the_same_row",
        "metadata_without_stats_cannot_rebuild_forever_and_event_recovers",
        "native_sell_price_is_available_for_warm_and_cold_rows",
        "repeated_item_data_events_compare_facts_before_invalidating",
    )),
    "effect-boundaries": ("test_forever_gear_effects.GearEffectTests", (
        "native_item_details_keep_spell_bound_effects_separate",
        "consecration_rate_range_can_change_an_emblem_verdict",
        "maelstrom_break_even_uses_the_owned_trinket_pair",
        "target_and_set_reversals_reach_owned_comparison",
        "teebu_retains_published_pick_and_uses_the_legal_owned_weapon_pair",
    )),
    "guide-advice-details": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "cyclopean_band_and_exact_name_lookup_for_the_equipped_id",
        "defender_gloves_explain_the_same_swap_in_rows_hover_and_details",
        "retribution_weapon_hover_uses_compact_purpose_rows_and_expanded_evidence",
        "first_page_survives_client_patches_and_index_loss",
        "saved_comparisons_survive_reload_and_change_with_the_bank",
        "swap_explanations_identify_encounters_caps_sets_and_uncertain_effects",
    )),
    "preparation-and-recovery": ("test_forever_preparation.ForeverPreparationTests", (
        "all_views_finish_after_rapid_navigation_and_hidden_updates",
        "filtered_footer_shows_item_progress_and_releases_stale_status",
        "wishlist_row_binding_uses_prepared_personal_advice",
        "deferred_exact_item_mismatch_repairs_a_restored_slot",
        "equipment_events_replace_the_guide_for_the_latest_confirmed_setup",
        "first_window_construction_failure_can_be_reopened",
        "late_guide_quest_event_discards_inflight_slot_results",
        "reopening_my_gear_recovers_failed_advice",
        "reopening_other_views_recovers_failed_preparation",
        "waiting_preparation_keeps_content_and_failure_keeps_last_valid_result",
    )),
    "scored-gear-availability": ("test_forever_scoring.ForeverScoringTests", (
        "full_guide_scores_worn_and_unowned_exact_paladin_items",
        "populated_guide_is_stable_and_live_comparisons_remain_available",
        "rank_reversal_eligibility_preview_and_equipment_pair",
    )),
    "qualified-stat-explanations": ("test_forever_stat_arithmetic.ForeverStatArithmeticTests", (
        "derived_explanations_and_leveling_attack_tradeoffs",
        "ursa_and_magnis_will_use_their_applicable_crit_channels",
    )),
    "saved-storage": ("test_forever_preparation.ForeverPreparationTests", (
        "saved_page_checks_quest_recipe_and_progression_dependencies",
        "targeted_rebuild_reuses_unchanged_physical_locations",
        "inventory_keeps_exact_links_and_reads_applied_enchant_and_last_socket",
        "saved_tooltip_lines_preserve_method_arguments_and_style",
        "equivalent_guide_generation_keeps_saved_results",
        "equivalent_scheduler_guide_rebuild_keeps_saved_results",
        "saved_table_can_restore_before_the_advice_index_finishes",
        "saved_badge_read_does_not_need_the_full_advice_index",
        "first_saved_advice_draw_reads_one_current_record",
        "retained_advice_finishes_a_save_interrupted_by_another_item",
        "compact_endgame_page_preserves_exact_values_and_rejects_damage",
    )),
    "first-glyph-storage": ("test_forever_preparation.ForeverPreparationTests", (
        "positional_saved_keys_keep_existing_bytes",
        "early_saved_badge_checks_current_root_and_singleton_witness",
    )),
    "bag-upgrades": ("test_forever_equip_from_bags.EquipFromBagsTests", (
        "recorded_retribution_legs",
        "endgame_damage_caption_uses_the_scored_playstyle",
        "exact_pair_and_same_gain_replacements_reach_the_row_hover_and_inspector",
        "packed_reach_refreshes_equal_deltas_and_reuses_a_valid_hit",
    )),
    "scoring": ("test_forever_scoring.ForeverScoringTests", (
        "guide_includes_poor_starter_gear_and_completes_partial_shield_stats_from_the_client",
        "exact_item_effects_use_attacks_and_weight_capped_active_states",
        "modern_rolls_use_exact_keys_and_keep_prophet_damage_and_healing_separate",
        "link_shape_reuse_checks_current_observed_item_facts",
        "pinned_form_and_physical_weapon_contributions",
        "guide_keeps_all_qualified_variants_and_filters_after_selection",
        "retribution_ring_swap_scores_passive_spell_power_and_filters_sidegrades",
    )),
    "combat-scoring-details": ("test_forever_scoring.ForeverScoringTests", (
        "benchmark_proc_thresholds_caps_and_shared_uses_agree_in_both_scorers",
        "damage_proc_needs_a_scored_channel_and_breakdown_includes_the_modeled_points",
        "measured_weapon_procs_apply_target_and_fight_length_in_both_scorers",
        "personal_shield_mitigation_prices_damage_blocked",
        "small_pools_spread_colors_and_keep_measured_placements",
        "stat_ranks_share_ties_and_respect_the_other_slot",
        "swap_explains_verified_set_thresholds_and_talent_contributions",
        "tooltip_set_thresholds_activate_once_and_identify_unknown_active_bonuses",
        "yielding_equipment_comparisons_publish_a_complete_baseline",
    )),
    "acquisition": ("test_forever_acquisition_highlights.AcquisitionHighlightTests", (
        "bags_and_personal_bank_mark_owned_upgrades_and_refresh_reused_slots",
        "storage_winners_obey_pair_legality_and_copy_ties",
        "reward_groups_approval_selection_and_sell_value",
        "incompatible_quest_rewards_leave_only_the_highest_sell_badge",
        "quest_choices_use_guaranteed_gear_for_each_specialization",
        "packed_quest_preempts_background_and_keeps_exact_bindings",
        "direct_loot_and_active_rolls_recycle_exact_bindings",
        "purchases_trade_mail_crafting_and_late_bank_scores",
        "situation_refreshes_a_cached_negative_and_fits_a_managed_corner",
    )),
    "acquisition-and-storage-resumption": ("test_forever_acquisition_highlights.AcquisitionHighlightTests", (
        "baganator_corner_uses_live_slots_and_clears_stale_or_disabled_items",
        "storage_refresh_slices_cold_work_and_reuses_results_after_non_gear_changes",
        "storage_refresh_discards_a_cold_hover_and_stale_gear_when_a_slot_changes",
        "future_reward_and_bag_badges_show_the_equip_level",
        "best_reward_requires_a_winner_across_provisional_stats",
        "quest_choice_badge_changes_with_owned_forecast_and_effects",
        "advisory_reward_wins_withhold_universal_cues_and_vendor_coins",
    )),
    "hover-scope-and-presentation": ("test_forever_tooltips.ForeverTooltipTests", (
        "alt_names_the_displaced_ring_without_wide_columns",
        "background_tooltip_completion_never_rebuilds_native_content_or_anchor",
        "compact_native_hover_names_each_spec_once_and_alt_adds_the_evidence",
        "cold_secondary_spec_finishes_only_on_the_same_hover",
        "retribution_ring_advice_at_58_59_and_60",
        "bag_hover_explains_the_equipped_glove_swap_before_other_specs",
    )),
    "badge-category-recovery": ("test_forever_badge_lifecycle.BadgeLifecycleTests", (
        "current_owned_badges_retain_only_independent_catalog_changes",
        "live_category_rebind_and_pending_location_recover_without_hover",
        "baganator_badge_uses_actual_gain_tier_around_the_glyph",
        "bag_badge_uses_strongest_purpose_instead_of_the_first_gain",
        "unverified_effect_in_the_actual_storage_swap_prevents_an_upgrade_badge",
    )),
    "workspace-migrations": ("test_ui_gear_workflow.GearWorkflowTests", (
        "retired_build_tab_migrates_in_both_modes",
        "gear_guide_shows_the_journey_and_current_quest_progress",
    )),
    "guide-interactions": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "native_chrome_and_nested_comparison_returns",
        "item_details_and_endgame_back_restore_the_selected_row",
        "forever_activity_actions_follow_scroll_and_restore_overview",
        "forever_comparison_recovers_and_returns_to_the_drawn_position",
        "forever_native_selection_and_settings_wrap",
        "forever_prerequisite_card_after_waypoint_uses_pane_width",
    )),
    "guide-publications": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "banked_sword_and_exact_roll_agree_across_wishlist_details_and_scoring",
        "group_toggles_keep_ready_pages_and_skip_data_work",
        "random_drop_is_one_target_and_wishlist_keeps_its_roll",
        "activity_counts_and_sorts_share_recommendations",
        "preview_sources_and_conditional_outcomes",
        "search_can_find_future_targets_and_completed_quest_rewards",
        "restored_viewport_defers_an_exhausted_paint_to_the_next_frame",
        "saved_viewport_text_measurements_preserve_exact_cell_layout",
    )),
    "quest-and-faction-routes": ("test_forever.ForeverRuntimeTests", (
        "forever_state_quest_steps_and_explicit_waypoint",
        "shared_routes_and_faction_alternatives_reach_the_player_views",
    )),
    "guide-open-recovery": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "guide_open_timeout_error_retry_and_close",
        "guide_restarts_when_snapshot_changes_before_publication",
    )),
    "guide-ownership": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "real_open_controls_keep_the_request_through_equipment_invalidation",
        "remembered_workspace_keeps_snapshot_published_while_its_scan_yields",
        "first_open_and_bank_change_keep_the_item_under_the_pointer",
        "equipped_aegis_keeps_its_banked_partner_and_verdict_after_reload",
        "my_gear_reuses_verified_equipped_verdicts_and_bank_swaps_after_reload",
        "open_equipped_details_follow_the_selected_slot_and_finished_rating",
        "waiting_on_an_equipped_or_banked_item_retries_that_item",
        "my_gear_binds_both_level_51_outfits_with_finished_advice",
    )),
    "scoring-and-publication-effects": ("test_forever_gear_effects.GearEffectTests", (
        "four_mechanics_against_independent_values_in_both_scorers",
        "revised_rule_invalidates_its_comparison_without_rescoring_other_candidates",
    )),
    "guide-publication-work": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "guide_replacement_reserves_time_for_publication",
        "packed_entry_matches_the_original_scorer_and_responds_to_new_stats",
        "stoneslayer_proc_contributes_to_the_packed_rank_and_owned_upgrade",
    )),
    "deferred-guide-comparisons": ("test_forever_preparation.ForeverPreparationTests", (
        "personal_guide_finishes_comparisons_after_closing",
        "personal_solo_at_sixty_preserves_guide_and_tank_limits",
    )),
    "scored-guide-decisions": ("test_forever_scoring.ForeverScoringTests", (
        "guide_lead_requires_obtainable_gear_and_resolved_contenders",
        "live_swap_counts_passive_tooltip_stats_and_exact_modifiers",
        "overall_leveling_reference_keeps_tank_gear_tradeoffs",
        "python_and_lua_share_loadout_fixtures",
        "stat_rank_tiers_use_the_best_legal_score_and_inclusive_cutoffs",
    )),
    "guide-candidate-sources": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "core_route_preparation_finishes_before_showing_click_targets",
        "supported_client_uses_verified_gothic_roll_and_banked_upgrade",
        "documented_auction_house_targets_follow_the_players_market",
        "recovered_dungeon_gear_reaches_leveling_and_pre_raid_at_equip_level",
        "level_51_targets_and_exact_lookup_use_best_owned_helm",
        "empty_results_tiny_gains_and_reviewed_utility_loss",
        "dungeon_keeps_an_earlier_pick_and_hides_a_weaker_later_one",
        "shortlist_keeps_a_secondary_purpose_winner",
        "pre_raid_shortlist_compares_bonebreaker_with_the_owned_weapon",
    )),
    "item-hover-publication": ("test_forever_tooltips.ForeverTooltipTests", (
        "recommendation_section_coalesces_changes_and_ignores_duplicate_notifications",
        "tooltip_checkpoints_wait_for_room_in_the_shared_frame",
        "embedded_section_stays_inside_native_border_on_shift",
        "level_60_projection_reuses_the_hover_and_rejects_a_recycled_binding",
        "live_spec_blocks_show_full_details_and_approved_bis",
        "exact_link_stats_loading_and_projected_pool",
    )),
    "equipped-and-future-advice": ("test_forever_tooltips.ForeverTooltipTests", (
        "bag_hover_subtracts_stamina_already_equipped_and_recognizes_a_tie",
        "shield_compares_the_actual_offhand_and_names_a_weapon_setup",
        "offspec_and_future_decisions_keep_their_spec_level_and_basis",
        "my_gear_names_only_the_displaced_ring_and_names_the_uncertain_effect",
        "one_sword_shows_the_players_swap_and_its_leveling_ranges",
        "verdict_thresholds_require_net_and_role_gains",
        "activities_sort_actual_and_forecast_owned_gains",
        "higher_level_tooltips_rank_at_first_eligible_level_and_forecast_the_swap",
        "auction_forecast_includes_banked_gear_that_unlocks_at_the_same_level",
        "owned_comparison_matches_reformatted_links_without_proposing_an_extra_copy",
    )),
    "native-strength-and-accounting": ("test_forever_strength_runtime.ForeverStrengthRuntimeTests", (
        "strength_uses_unrounded_net_and_role_gain",
        "bag_action_has_strength_before_any_explanation",
        "native_unique_category_matches_different_names_without_using_id_as_limit",
        "native_event_time_counts_once_and_prevents_same_frame_dispatch",
        "dispatch_and_following_publication_share_one_frame",
        "logout_keeps_profiler_milliseconds_and_menu_percent_separate",
    )),
    "dispatch-and-score-range": ("test_forever_badge_lifecycle.BadgeLifecycleTests", (
        "visible_badge_work_shares_the_active_frame_budget",
        "saved_viewport_precedes_passive_badges_with_an_open_window",
        "oldest_visible_job_advances_while_higher_priorities_keep_arriving",
        "exact_tooltip_and_waiting_badges_share_dispatcher_work",
        "logout_keeps_three_sessions_and_counts_unobserved_rows",
    )),
    "full-purpose-contexts": ("test_forever_purposes.ForeverPurposeTests", (
        "all_140_contexts_follow_role_mechanics_after_talents_and_rating_conversion",
    )),
    "storage-rating-and-presentation": ("test_forever_acquisition_highlights.AcquisitionHighlightTests", (
        "unverified_client_keeps_a_qualified_bag_upgrade_visible",
        "baganator_redraw_retains_the_qualified_upgrade_corner",
        "baganator_pending_binding_reuses_a_verified_copy_across_host_details",
        "upgrade_badge_frames_the_full_color_spec_art",
        "bags_choose_one_off_spec_belt_and_explain_close_alternatives",
        "best_owned_belt_drives_loot_badges_tooltips_lists_and_details",
        "level_49_revenant_chest_uses_verified_passives_and_storage_comparison",
        "storage_and_guide_use_the_same_ranking_outdoors_and_in_dungeons",
    )),
    "view-retention-and-recovery": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "cancelled_within_reach_query_restarts_when_the_guide_reopens",
        "retired_home_and_settings_preserve_workspace_and_saved_gear",
        "endgame_first_page_keeps_its_hovered_click_target_during_updates",
        "forever_wishlist_and_upgrade_ranges_follow_content",
    )),
    "guide-layout-and-selected-slot": ("test_forever_guide_performance.ForeverGuidePerformanceTests", (
        "subpixel_native_layout_changes_do_not_restart_staged_rows",
        "selected_gear_slot_names_the_item_and_next_action",
    )),
    "preparation-failure-recovery": ("test_forever_preparation.ForeverPreparationTests", (
        "preparation_failure_is_terminal_and_new_inputs_recover",
    )),
    "tooltip-purpose-styles": ("test_forever_tooltip_style.ForeverTooltipStyleTests", (
        "each_purpose_gets_its_own_tint_and_uncertainty_is_neutral",
    )),
    "planner-entry-controls": ("test_ui_gear_workflow.GearWorkflowTests", (
        "find_upgrades_and_slot_picker_use_existing_filters",
        "pre_raid_planner_surfaces_reference_upgrades_at_level_60",
    )),
    "tank-armor-comparisons": ("test_forever_tank_armor.ForeverTankArmorTests", (
        "live_packed_rankings_and_threat_comparisons",
    )),
    "prepared-page-lifecycle": ("test_forever_preparation.ForeverPreparationTests", (
        "build_scoped_guide_generation_preserves_historical_advice",
        "guide_keeps_activities_visible_during_a_slot_recheck",
        "row_paint_includes_preparation_already_spent_in_the_same_frame",
        "purpose_rows_are_short_and_keep_requirements",
        "row_signatures_only_follow_the_displayed_purpose_content",
        "storage_badge_rechecks_only_legacy_conditional_positive_decisions",
        "view_writes_are_atomic_without_an_age_cutoff",
        "saved_advice_is_atomic_and_survives_past_the_former_byte_limit",
        "formatted_advice_and_wishlist_keys_advance_independently",
        "saved_guide_validates_after_initial_owned_facts",
        "endgame_views_publish_populated_content_and_recover_when_hidden",
        "endgame_item_result_keeps_the_clock_and_completed_slots",
    )),
}


def core_guide_constructor(runtime, inventory, closures):
    member = "ForeverGuide.lua"
    source = (runtime / member).read_text(encoding="utf-8").splitlines()
    start = source.index("local function coreSlots(context)")
    stop = source.index("function rating:GetPackedGuide(context)", start)
    line = source.index("    local slots = {}", start, stop) + 1
    owners = [function for function, (_, definition, name) in closures.items()
              if function[0] == member and name == "coreSlots" and definition == start + 1]
    if len(owners) != 1:
        raise ValueError("The core Guide constructor has no unique compiled owner")
    matches = [site for site in inventory if site[:2] == owners[0] and site[3:5] == (line, "BBLSTATEMENT")]
    if len(matches) != 1:
        raise ValueError("The core Guide constructor has no unique compiled entry")
    return matches[0]


def unit_guide_fixture_origin(static, covered, entry, core_constructor):
    fault = entry.get("guide_pack_fault")
    if fault is not None:
        if fault not in {"missing", "incompatible", "partial"}:
            raise ValueError("Unrecognized Guide pack fault scope")
        return f"Injected Guide pack fault ({fault})"
    if not {"GuideDataForever.lua", "GuideRanksForever.lua"} <= static and covered.get(core_constructor, 0):
        return "Unit fixture constructed core Guide rows after omitting the signed Guide pack"
    return None


def unit_coverage_context(static, site, replaced_catalog):
    if replaced_catalog:
        return "Unit fixture replaces the packaged item and use tables"
    member, prototype = site[:2]
    if member == "UI.lua" and "ForeverGearRating.lua" not in static:
        return "UI fixture omits the packaged scoring service"
    if member == "ForeverGuide.lua" and prototype == 1 and not {
            "GuideDataForever.lua", "GuideRanksForever.lua"} <= static:
        return "Guide initialization fixture omits a packaged Guide member"
    return None


def code_unit_ledgers(out, binary, runtime, inputs, modules, inventory, all_sites, remaining, cases,
                      indexed_masks, widget_masks, core_constructor):
    tests = ROOT / "tests"
    suite = files_digest(tests, (path for path in tests.rglob("*") if path.suffix in {".lua", ".py", ".json"}))
    assets = {**inputs, "runner": digest(binary), "test_inputs": suite}
    direct_widget_tests = {
        f"tests.test_forever_guide_performance.ForeverGuidePerformanceTests.test_{method}"
        for method in ("saved_comparisons_survive_reload_and_change_with_the_bank",
                       "swap_explanations_identify_encounters_caps_sets_and_uncertain_effects",
                       "equipped_aegis_keeps_its_banked_partner_and_verdict_after_reload")
    }
    for group, (class_name, names) in UNIT_CODE_CONTRACTS.items():
        name = f"unit-{group}"
        directory = out / name
        checkpoint = directory / "ledgers.json"
        methods = [f"tests.{class_name}.test_{method}" for method in names]

        def receipts():
            saved = json.loads(checkpoint.read_text(encoding="utf-8"))
            for entry in saved["traces"]:
                if not re.fullmatch(r"lua-\d+\.tsv", entry["ledger"]):
                    raise ValueError(f"Invalid contract ledger name for {name}")
                path = directory / entry["ledger"]
                if not entry["sha256"] or not path.is_file() or digest(path) != entry["sha256"]:
                    raise ValueError(f"Incomplete contract ledger {path.name}")
                yield entry, path

        if checkpoint.is_file():
            try:
                list(receipts())
            except (ValueError, KeyError, TypeError):
                checkpoint.unlink()
        record, _ = run_once(out, name, [
            sys.executable, "-m", "tests.forever_exact_unit_coverage", binary, runtime, directory, *methods,
        ], {**assets, "methods": methods}, files=(checkpoint,))
        case = {"name": name, "exit": record["exit"], "ledger_complete": False, "methods": methods, "processes": 0}
        try:
            observed = set()
            for entry, path in receipts():
                observed.add(entry["method"])
                loaded, covered = sites(path)
                static = {module for module in loaded if not module.startswith("$generated/")}
                if not static or not static <= modules or {site for site in covered if site[0] in static} != {
                    site for site in inventory if site[0] in static
                }:
                    raise ValueError(f"{path.name} inventory differs from the archived runtime")
                reason = unit_guide_fixture_origin(static, covered, entry, core_constructor)
                if reason:
                    case.setdefault("fixture_only_observations", []).append({
                        "method": entry["method"], "ledger": path.name, "ledger_sha256": entry["sha256"],
                        "observations": {reason: sum(mask.bit_count() for mask in covered.values())},
                    })
                    case["processes"] += 1
                    continue
                withheld = {}
                omitted_packs = not {"GuideDataForever.lua", "GuideRanksForever.lua"} <= static
                fixture_masks = indexed_masks if omitted_packs else {}
                direct_widget = entry["method"] in direct_widget_tests
                for site, hits in covered.items():
                    if problem := unit_coverage_context(static, site, entry.get("replaced_catalog")):
                        if hits:
                            withheld[problem] = withheld.get(problem, 0) + hits.bit_count()
                        continue
                    excluded = hits & fixture_masks.get(site, 0)
                    if excluded:
                        problem = "Unit fixture omits the signed Guide pack"
                        withheld[problem] = withheld.get(problem, 0) + excluded.bit_count()
                    injected = hits & widget_masks.get(site, 0) if direct_widget else 0
                    if injected:
                        problem = "Unit fixture directly calls a detached comparison formatter"
                        withheld[problem] = withheld.get(problem, 0) + injected.bit_count()
                        excluded |= injected
                    all_sites[site] = all_sites.get(site, 0) | (hits & ~excluded)
                if withheld:
                    case.setdefault("fixture_only_observations", []).append({
                        "method": entry["method"], "ledger": path.name, "ledger_sha256": entry["sha256"],
                        "observations": withheld,
                    })
                case["processes"] += 1
            case["ledger_complete"] = observed == set(methods)
        except (OSError, ValueError, KeyError) as exception:
            case["problem"] = str(exception)
        cases.append(case)
        remaining.remove(name)
        dump(out / "progress.json", {"pending": remaining, "recorded": cases})


def reviewed_register_guards(out, binary, runtime, inputs, order, edges, coverage, known):
    from tools.forever_register_coverage import guard_proofs

    report = {"state": "blocked", "proofs": [], "contradictions": []}
    reflection = re.compile(r"\b(?:debug|getlocal|setlocal|getupvalue|setupvalue)\b")
    for member in order:
        if reflection.search((runtime / member).read_text(encoding="utf-8")):
            report["problem"] = f"Packaged stack reflection in {member} prevents private-register proofs"
            return {}, report

    proof_dir = out / "register-guards"
    proof_dir.mkdir(exist_ok=True)
    driver = ROOT / "tests/forever_register_coverage.lua"
    fixture = ROOT / "tests/forever_register_coverage_fixture.lua"
    fixture_copy = proof_dir / fixture.name
    shutil.copyfile(fixture, fixture_copy)
    fixture_dump = proof_dir / (fixture.name + ".luac")
    fixture_sites = proof_dir / "control-sites.tsv"
    fixture_flow = proof_dir / "control-instructions.tsv"
    engine = ROOT / "tools/forever_register_coverage.py"
    key = {**inputs, "runner": digest(binary), "driver": digest(driver), "engine": digest(engine), "fixture": digest(fixture)}
    control, _ = run_once(proof_dir, "control", [binary, driver, proof_dir, proof_dir, "--control", fixture.name], key,
        extra_env={"BBL_COVERAGE_ROOT": str(proof_dir), "BBL_COVERAGE_LOG": str(fixture_sites),
                   "BBL_COVERAGE_FLOW": str(fixture_flow)}, files=(fixture_dump, fixture_sites, fixture_flow))
    if control["exit"] != 0 or not all(path.is_file() for path in (fixture_dump, fixture_sites, fixture_flow)):
        report["problem"] = "The executed register control or its compiler dump was incomplete"
        report["state"] = "failed"
        return {}, report

    control_modules, control_hits = sites(fixture_sites)
    control_edges, *_ = instruction_graph(fixture_flow, control_hits)
    control_proofs, contradictions = guard_proofs(proof_dir, control_modules, control_edges, control_hits)
    lines = fixture.read_text(encoding="utf-8").splitlines()
    markers = {label: next(index for index, line in enumerate(lines, 1) if "-- " + label in line) for label in (
        "dominated copy", "allocated table", "mutually exclusive labels", "rejected label", "nil differs from false",
        "captured through coroutine", "callee result", "unknown replacement")}
    proved = {site[3] for site in control_proofs if control_hits[site]}
    both = {site[3] for site, mask in control_hits.items() if mask == 3}
    held = {markers[label] for label in ("captured through coroutine", "callee result", "unknown replacement")}
    required = set(markers.values()) - held
    if contradictions or not required <= proved or not held <= both or held & proved:
        report.update(state="failed", problem="The independent register proof controls disagreed with the measured VM",
                      control_proofs=list(control_proofs.values()), contradictions=contradictions)
        return {}, report
    unexpected = next(site for site in control_proofs if control_hits[site] and site[3] in required)
    mutated = {**control_hits, unexpected: control_hits[unexpected] | (1 << control_proofs[unexpected]["excluded"])}
    _, negative = guard_proofs(proof_dir, control_modules, control_edges, mutated)
    if len(negative) != 1 or negative[0]["line"] != unexpected[3] or negative[0]["pc"] != unexpected[2]:
        report.update(state="failed", problem="The register proof missed the deliberate contradictory hit")
        return {}, report
    report["control"] = {"digest": control["files"], "markers": markers, "proofs": list(control_proofs.values()),
                         "deliberate_contradiction": negative[0]}

    generated = {"DataForever.lua", "GuideDataForever.lua", "GuideRanksForever.lua", "PublishedGearForever.lua"}
    members = tuple(name for name in order if name not in generated)
    dumps = tuple(proof_dir / (name + ".luac") for name in members)
    for path in dumps:
        path.parent.mkdir(exist_ok=True, parents=True)
    package_sites = proof_dir / "compile-only-sites.tsv"
    compiled, _ = run_once(proof_dir, "package", [binary, driver, runtime, proof_dir, *members], {**key, "members": members},
        extra_env={"BBL_COVERAGE_LOG": str(package_sites), "BBL_COVERAGE_FLOW": None, "BBL_COVERAGE_ROOT": str(runtime)},
        files=(*dumps, package_sites))
    if compiled["exit"] != 0 or not all(path.is_file() for path in (*dumps, package_sites)):
        report.update(state="failed", problem="The exact package register compiler did not finish")
        return {}, report
    compile_modules, compile_sites = sites(package_sites)
    if (compile_modules != set(members) or any(compile_sites.values())
            or compile_sites.keys() != {site for site in coverage if site[0] in compile_modules}):
        report.update(state="failed", problem="The compile-only register dump differs from the package inventory")
        return {}, report
    try:
        proofs, contradictions = guard_proofs(proof_dir, members, edges, coverage)
    except ValueError as error:
        report.update(state="failed", problem=str(error))
        return {}, report
    report.update(state="failed" if contradictions else "passed", compile_digests=compiled["files"], members=members,
                  other_measured_members=[name for name in order if name in generated], contradictions=contradictions,
                  proofs=list(proofs.values()))
    if contradictions:
        return {}, report
    excluded = {site: (entry["excluded"], "Compiled register flow excludes the outcome from every possible input register state. "
                       "See register-guard-proofs.json for the exact prototype, operands and control receipts.")
                for site, entry in proofs.items() if site not in known}
    report["additional_guard_outcomes"] = len(excluded)
    return excluded, report


def code(out, runtime, inputs, archive, order, lua, capture):
    binary = build(out / "runner", archive)
    verify_runner(out, binary, lua, inputs)
    exact_root = runtime.as_posix()
    build_number = inputs["client"]["build"].rsplit(".", 1)[-1]
    facet_callers = facet_route_fixtures(inputs)
    facet_source = str(facet_callers[0]) if facet_callers else "-"
    plan28_callers = facet_menu_fixture(inputs)
    plan28_source = str(plan28_callers[0]) if plan28_callers else "-"
    item_menu_callers = item_menu_fixtures(inputs)
    ammo_callers = ammo_compare_fixtures(inputs)
    search_callers = input_box_fixtures(inputs)
    search_source = str(search_callers[0]) if search_callers else "-"
    runs = [
        ("inventory", "forever_coverage_inventory.lua", [exact_root]),
        ("retribution", "replay_forever_available_now.lua", [exact_root, "Retribution"]),
        ("protection", "replay_forever_available_now.lua", [exact_root, "Protection"]),
        ("filter-transitions", "replay_forever_available_now.lua", [exact_root, "Retribution", "transitions"]),
        ("narrow-filter-strip", "replay_forever_filter_strip.lua", [exact_root]),
        ("combat-transitions", "replay_forever_available_now.lua", [exact_root, "Retribution", "combat-transitions", "0001"]),
        ("unavailable", "replay_forever_available_now.lua", [exact_root, "Retribution", "unavailable"]),
        ("no-input", "replay_forever_available_now.lua", [exact_root, "Retribution", "no-input"]),
        ("acquisition", "replay_forever_available_now.lua", [exact_root, "Retribution", "acquisition"]),
        ("hidden-items", "replay_forever_available_now.lua", [exact_root, "Retribution", "hidden-items"]),
        ("hidden-filters", "replay_forever_available_now.lua", [exact_root, *hidden_filter_arguments(inputs, "H111")]),
        ("slot-events", "replay_forever_available_now.lua", [exact_root, "Retribution", "slot-events"]),
        ("slot-picker", "replay_forever_available_now.lua", [exact_root, "Protection", "slot-picker", "P111"]),
        ("native-slot-escape", "replay_forever_available_now.lua", [exact_root, "Protection", "slot-picker-escape"]),
        ("guide-reference", GUIDE_REFERENCE.name, [exact_root, "P"]),
        ("guide-item-menu", GUIDE_ITEM_MENU.name, [exact_root, *menu_source_args(ammo_callers, 2), build_number]),
        ("guide-compare-settings", GUIDE_COMPARE_SETTINGS.name,
         [exact_root, *menu_source_args(dropdown_mouse_fixtures(inputs), 2), build_number, "OS"]),
        ("carried-variant-recovery", CARRIED_VARIANT.name, [exact_root, build_number]),
        ("comparison-display-contracts", "replay_forever_comparison_display.lua", [exact_root]),
        ("saved-record-encoding", "replay_forever_saved_record_encoding.lua", [exact_root, build_number]),
        ("facet-routes", FACET_ROUTE_DRIVER.name, [exact_root, "S111", build_number, *menu_source_args(facet_callers, 4)]),
        ("plan28-pre-raid", "replay_forever_spec_priorities.lua", [exact_root, "endgame", plan28_source, build_number]),
        ("plan28-leveling", "replay_forever_spec_priorities.lua", [exact_root, "leveling", plan28_source, build_number]),
        ("plan28-pre-raid-roster", PLAN28_BROWSE.name, [exact_root, "endgame", plan28_source, build_number, "roster"]),
        ("plan28-leveling-roster", PLAN28_BROWSE.name, [exact_root, "leveling", plan28_source, build_number, "roster"]),
        ("plan28-cold-available", "replay_forever_spec_priorities.lua",
         [exact_root, "endgame", plan28_source, build_number, "cold-available"]),
        ("plan28-cold-available-open", "replay_forever_spec_priorities.lua",
         [exact_root, "endgame", plan28_source, build_number, "cold-available-open"]),
        ("plan28-leveling-hover", PLAN28_BROWSE.name,
         [exact_root, "leveling", plan28_source, build_number, "leveling-hover"]),
        ("plan28-leveling-fallback-ties", PLAN28_BROWSE.name,
         [exact_root, "leveling", plan28_source, build_number, "fallback-ties"]),
        ("acquisition-details", "replay_forever_acquisition_details.lua", [exact_root, "X11", build_number]),
        ("guide-seller-search", GUIDE_SELLER_SEARCH.name, [exact_root, build_number, search_source]),
        ("guide-seller-geometry", GUIDE_SELLER_SEARCH.name, [exact_root, build_number, search_source, "missing-geometry"]),
        ("phase-rankings", PHASE_RANKINGS.name, [exact_root, "P14x", build_number, "direct"]),
        ("ammo-reference-menu", AMMO_COMPARE.name, [exact_root, "list", build_number, *menu_source_args(ammo_callers, 2), "control"]),
        ("my-gear-physical-slots", MY_GEAR_SLOTS.name, [exact_root, build_number]),
        ("my-gear-rank-calculation", MY_GEAR_SLOTS.name, [exact_root, build_number, "calculation"]),
        ("my-gear-slots-settings", MY_GEAR_SLOTS.name, [exact_root, build_number, "SFinger1", "direct"]),
        ("item-menu", "replay_forever_item_menu.lua", [exact_root, "Z", build_number, *menu_source_args(item_menu_callers, 3)]),
        ("diagnostics-endgame", "replay_forever_diagnostics.lua", [exact_root, "endgame", build_number]),
        ("diagnostics-leveling", "replay_forever_diagnostics.lua", [exact_root, "leveling", build_number]),
        ("diagnostics-restricted", "replay_forever_diagnostics.lua", [exact_root, "restricted", build_number]),
        ("available-presentation", "replay_forever_available_now.lua", [exact_root, "Retribution", "presentation"]),
        ("yielding-presentation", "replay_forever_available_now.lua", [exact_root, "Retribution", "yielding-presentation"]),
        ("yielding-controls", "replay_forever_available_now.lua", [exact_root, "Retribution", "yielding-controls"]),
        ("late-head", "replay_forever_available_now.lua", [exact_root, "Retribution", "late-head"]),
        ("availability-lifecycle", "replay_forever_available_now.lua",
         [exact_root, "Retribution", "availability-lifecycle", "P100", "direct", build_number]),
        ("availability-overlays", "replay_forever_available_now.lua", [exact_root, *availability_overlay_args(inputs, "CR")]),
        ("wishlist-actions", "replay_forever_available_now.lua", [exact_root, *wishlist_args(inputs, "list--")]),
        ("connected-navigation", "replay_forever_available_now.lua", [exact_root, *connected_arguments(inputs, "L00")]),
        ("search-focus", "replay_forever_available_now.lua",
         [exact_root, "Retribution", "search-focus", "S01", build_number, search_source]),
        ("search-combat", "replay_forever_available_now.lua",
         [exact_root, "Retribution", "search-combat", "S011", build_number, search_source]),
        ("settings-routes", "replay_forever_available_now.lua", [exact_root, "Retribution", "settings-routes", "SG01"]),
        ("compare-routes", "replay_forever_compare_routes.lua", [exact_root, "LRD", build_number]),
        ("compare-sort", "replay_forever_compare_routes.lua",
         [exact_root, "GA4", build_number, "sort", "walk", *menu_source_args(dropdown_mouse_fixtures(inputs), 2)]),
        ("compare-sort-expanded", "replay_forever_compare_routes.lua",
         [exact_root, "GA6", build_number, "sort", "walk", *menu_source_args(dropdown_mouse_fixtures(inputs), 2),
          "expanded-direct"]),
        ("ring-purpose-reference", "replay_forever_compare_purposes.lua",
         [exact_root, "LSARV", build_number, *menu_source_args(item_menu_callers, 2), "direct"]),
        ("viewport-routes", "replay_forever_viewport_routes.lua", [exact_root, "S1"]),
        ("activity-routes", "replay_forever_activity_routes.lua", [exact_root, "T0b", build_number]),
        ("activity-workspaces", "replay_forever_activity_workspaces.lua", [exact_root, "E1m", build_number]),
        ("cold-settings-command", "replay_forever_activity_workspaces.lua", [exact_root, "cold-settings", build_number]),
        ("packaged-libraries", "replay_forever_packaged_libraries.lua", [exact_root]),
        ("minimap-broker-api", "replay_forever_minimap_broker.lua", [exact_root]),
        ("shared-broker-upgrade", SHARED_BROKER.name, [exact_root]),
        ("minimap-cold-settings", MINIMAP_SETTINGS.name, [exact_root, "cold", build_number]),
        ("minimap-warm-settings", MINIMAP_SETTINGS.name, [exact_root, "warm", build_number]),
        ("callback-api", "replay_forever_callback_api.lua", [exact_root]),
        ("badge-probe-cancellation", "replay_forever_badge_probe_cancellation.lua", [exact_root]),
        ("launcher", "replay_forever_available_now.lua", [exact_root, *launcher_arguments("GS00")]),
        ("launcher-position", "replay_forever_available_now.lua", [exact_root, *launcher_arguments("LS10W")]),
    ]
    reported_sellers, reported_seller_fixtures = reported_seller_inputs(inputs)
    if reported_sellers:
        runs.append(("reported-sellers", REPORTED_SELLERS.name, [exact_root, *reported_sellers]))
    guide_card_callers = guide_prerequisite_fixtures(inputs)
    if guide_card_callers:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        for scenario in ("ready", "failed", "withheld", "never"):
            runs.append((f"guide-prerequisite-{scenario}", GUIDE_PREREQUISITE_CARDS.name, [exact_root, build_number, pin, scenario]))
    for name, view in (("cold-list", "By Slot"), ("cold-guide", "Gear Guide"), ("cold-my-gear", "Equipped")):
        runs.append((name, "replay_forever_preparation.lua",
                     ["60", view, "-", "-", "-", "180", build_number, "-", "default", "seed", exact_root]))
    gear_seed = out / "my-gear-restore-seed.lua"
    gear_seed_ready = False
    runs.extend((name, "replay_forever_preparation.lua", my_gear_restore_args(exact_root, build_number, gear_seed, shape))
                for name, shape in (("my-gear-restore-seed", None), ("my-gear-restored-shape", "missing-presentation")))
    for mode in ("partial", "vendor-change"):
        runs.append((f"bags-{mode}", "replay_forever_preparation.lua",
                     ["60", "Gear Guide", "-", "-", "-", "300", build_number, "-", "default", mode,
                      exact_root, "-", "bags", "-", "fixed"]))
    equipment_seed = out / "badge-equipment-seed.lua"
    equipment_modes = {"bags-chest-change", "bags-chest-after", "bags-chest-overlap"}
    equipment_ready = False
    for mode in ("seed", "chest-change", "chest-after", "chest-overlap"):
        previous, saved = ("-", str(equipment_seed)) if mode == "seed" else (str(equipment_seed), "-")
        runs.append((f"bags-{mode}", "replay_forever_preparation.lua",
                     ["60", "Gear Guide", previous, saved, "-", "300", "71309", "-", "default", mode,
                      exact_root, "-", "bags", "-", "fixed"]))
    # The Windows timing DLL is built for stock Lua and must not load in the coverage VM.
    env = {"BBL_COVERAGE_ROOT": exact_root, "BBL_REPLAY_CLOCK": None,
           "BBL_FOREVER_RUNTIME_ROOT": exact_root, "BBL_TEST_EXACT_TOC": "1"}
    for name in ("guide_ranks", "scrolling", "shortlist", "temporary_enchants"):
        runs.append((name.replace("_", "-"), f"replay_forever_{name}.lua", []))
    runs.append(("client-compatibility", "replay_forever_client_compatibility.lua", [build_number]))
    for specialization in ("fire", "holy", "combat"):
        runs.append((f"applied-weapons-{specialization}", "replay_forever_applied_weapon_stats.lua",
                     [specialization, "-", build_number]))
    for name, mode, scenario, start in PLAN28_ROUTE_CASES:
        runs.append((f"plan28-{name}-routes", PLAN28_BROWSE.name,
                     [exact_root, mode, plan28_source, build_number, scenario, start, "direct"]))
    for level in ("58", "60"):
        runs.append((f"endgame-{level}", "replay_forever_endgame.lua", [level]))
    runs.append(("quivers", "replay_forever_quivers.lua", ["", build_number]))
    for spec in ("fire", "holy", "combat"):
        runs.append((f"applied-weapon-stats-{spec}", "replay_forever_applied_weapon_stats.lua", [spec, "", build_number]))
    stat_swap_driver = out / "stat-swap-driver.lua"
    fixture = ROOT / "tests/fixtures/forever_stat_advice_swaps.json"
    stat_swap_script = ROOT / "tests/replay_forever_stat_advice.lua"
    write_text(stat_swap_driver, "local cases = " + lua_value(json.loads(fixture.read_text(encoding="utf-8")))
               + "\nassert(loadfile('tests/replay_forever_stat_advice.lua'))(cases)\n")
    runs.append(("stat-advice", stat_swap_driver, []))
    from tools.forever_item_winners import (FIXTURES, QUALIFICATIONS, SNAPSHOT, matched_outfits,
                                           published_build_review, write_replay_input)

    winners = json.loads((ROOT / FIXTURES).read_text(encoding="utf-8"))
    qualifications = json.loads((ROOT / QUALIFICATIONS).read_text(encoding="utf-8"))
    outfits = matched_outfits(json.loads((ROOT / SNAPSHOT).read_text(encoding="utf-8")),
                              published_build_review()["profiles"], winners["planner_enchants"]["spell_to_modifier"])
    winner_input, winner_observations = out / "winner-input.lua", out / "winner-observations.tsv"
    write_replay_input(winner_input, winners, qualifications, outfits, require_packed_guide=True)
    runs.append(("item-winner-branches", "replay_forever_item_winners.lua",
                 [str(winner_input), str(winner_observations), "normal"]))
    if facet_callers:
        for phase in ("score", "save"):
            for entry in ("menu", "heading"):
                runs.append((f"adaptive-sort-{entry}-{phase}", ADAPTIVE_SORT.name,
                             [exact_root, facet_source, build_number, phase, entry]))
    runs.append(("visible-artwork", "replay_forever_packaged_art.lua", [exact_root]))
    runs.append(("enhancements", "replay_forever_enhancements.lua", [exact_root, "controls"]))
    runs.append(("supply-routes", "replay_forever_enhancements.lua",
                 [exact_root, "supply-routes", "absent", build_number]))
    runs.append(("supply-aura-first", "replay_forever_enhancements.lua",
                 [exact_root, "supply-routes", "bank", build_number, "aura-first"]))
    runs.append(("raid-filters", RAID_FILTERS.name, [exact_root, "00", build_number]))
    runs.append(("workspace-navigation", "replay_forever_workspace_states.lua", [exact_root, "E11W", build_number]))
    paired = {}
    guide_phase_seed, guide_phase_key, guide_phase_env, guide_phase_receipt = saved_guide_phase_fixture(out, lua, runtime, inputs)
    guide_phase_case = "saved-guide-phase-recovery"
    runs.append((guide_phase_case, "replay_forever_preparation.lua",
                 saved_guide_phase_args(runtime, build_number, guide_phase_seed, None, "damaged")))
    if guide_phase_receipt["exit"] == 0:
        paired[guide_phase_case] = (guide_phase_env, {**guide_phase_key, "seed": digest(guide_phase_seed)})
    bank_fixtures = native_bank_fixtures(inputs)
    if bank_fixtures:
        pinned = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()
        runs.append(("native-bank-routes", "replay_forever_native_bank_routes.lua", [exact_root, str(pinned), "OFAB", build_number]))
        runs.append(("native-bank-wishlist", "replay_forever_native_bank_routes.lua",
                     [exact_root, str(pinned), "WCRAA", build_number, str(NATIVE_BANK_WISHLIST), "focused"]))
        runs.append(("native-bank-tooltip", "replay_forever_native_bank_routes.lua",
                     [exact_root, str(pinned), "stationary", build_number, str(NATIVE_BANK_TOOLTIP), "stationary-hover"]))
        runs.append(("native-bank-tooltip-settings", "replay_forever_native_bank_routes.lua",
                     [exact_root, str(pinned), "focused", build_number, str(NATIVE_BANK_TOOLTIP_SETTINGS), "stationary-hover"]))
    level_fixtures = native_level_fixtures(inputs)
    if level_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-level", NATIVE_LEVEL.name, [exact_root, pin, build_number]))
    druid_relic_fixtures = native_druid_relic_fixtures(inputs, level_fixtures)
    if druid_relic_fixtures:
        runs.append(("native-druid-relic", NATIVE_LEVEL.name, [exact_root, pin, build_number, "druid-relic"]))
    leveling_tooltip_fixtures = native_leveling_tooltip_fixtures(inputs, level_fixtures)
    if leveling_tooltip_fixtures:
        runs.extend((f"native-{mode}", NATIVE_LEVEL.name, [exact_root, pin, build_number, mode])
                    for mode in ("leveling-filters", "leveling-ranges"))
    item_event_fixtures = native_item_event_fixtures(inputs, level_fixtures)
    if item_event_fixtures:
        runs.append(("native-stationary-item-events", NATIVE_LEVEL.name, [exact_root, pin, build_number, "item-events"]))
    defense_fixtures = native_defense_fixtures(inputs)
    if defense_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-defense", NATIVE_DEFENSE.name, [exact_root, pin, build_number]))
        runs.append(("native-defense-scope", NATIVE_DEFENSE.name, [exact_root, pin, build_number, "scope"]))
        runs.append(("native-defense-irrelevant", NATIVE_DEFENSE.name, [exact_root, pin, build_number, "irrelevant"]))
        runs.append(("native-defense-workspace", NATIVE_DEFENSE.name,
                     [exact_root, pin, build_number, "workspace-model", "sUL"]))
    spellbook_fixtures = native_spellbook_fixtures(inputs)
    recipe_fixtures = native_recipe_fixtures(inputs, spellbook_fixtures)
    if spellbook_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-spellbook", NATIVE_SPELLBOOK.name, [exact_root, pin, build_number, "Lh0", "witness"]))
        runs.append(("native-spellbook-selected", NATIVE_SPELLBOOK.name,
                     [exact_root, pin, build_number, "Lh0", "selected-scroll"]))
        if recipe_fixtures:
            runs.append(("native-recipe", NATIVE_RECIPE.name, [exact_root, pin, build_number, "list"]))
            runs.append(("native-recipe-settings", NATIVE_RECIPE.name, [exact_root, pin, build_number, "settings"]))
    reputation_fixtures = native_reputation_fixtures(inputs, recipe_fixtures)
    if reputation_fixtures:
        runs.append(("native-reputation", NATIVE_RECIPE.name, [exact_root, pin, build_number, "reputation"]))
    talent_fixtures = native_talent_fixtures(inputs)
    runs.append(("native-talent-routes", NATIVE_TALENT_ROUTES.name,
                 [exact_root, *native_talent_args(talent_fixtures, "PA1", build_number, "direct")]))
    trade_fixtures = native_trade_fixtures(inputs)
    if trade_fixtures:
        runs.append(("native-trade-routes", NATIVE_TRADE_ROUTES.name,
                     [exact_root, "G1", build_number, *menu_source_args(trade_fixtures, 2), "direct"]))
    quest_fixtures = native_quest_fixtures(inputs)
    if quest_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        for mode in ("direct", "recycle", "facts"):
            runs.append((f"native-quest-{mode}", NATIVE_QUEST_ROUTES.name,
                         [exact_root, pin, build_number, "A11o", mode]))
    professions_fixtures = native_profession_fixtures(inputs)
    if professions_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-professions", NATIVE_PROFESSIONS.name, [exact_root, pin, build_number]))
        runs.append(("native-profession-tooltip", NATIVE_PROFESSIONS.name, [exact_root, pin, build_number, "tooltip"]))
        runs.append(("native-profession-settings", NATIVE_PROFESSIONS.name, [exact_root, pin, build_number, "CS1", "direct"]))
    merchant_fixtures = native_merchant_fixtures(inputs)
    if merchant_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        for mode in ("direct", "stock"):
            runs.append((f"native-merchant-{mode}", NATIVE_MERCHANT_ROUTES.name,
                         [exact_root, pin, "P1o", build_number, mode]))
    mail_fixtures = native_mail_fixtures(inputs)
    if mail_fixtures:
        for mode in ("direct", "take", "settings", "timing"):
            runs.append((f"native-mail-{mode}", NATIVE_MAIL_ROUTES.name,
                         [exact_root, "G1", build_number, *menu_source_args(mail_fixtures, 3), mode]))
    loot_fixtures = native_loot_fixtures(inputs)
    if loot_fixtures:
        runs.append(("native-loot-routes", NATIVE_LOOT_ROUTES.name,
                     [exact_root, "G1", build_number, *menu_source_args(loot_fixtures, 3)]))
    group_loot_fixtures = native_group_loot_fixtures(inputs)
    if group_loot_fixtures:
        runs.append(("native-group-loot-routes", NATIVE_GROUP_LOOT_ROUTES.name,
                     [exact_root, "G1", build_number, *menu_source_args(group_loot_fixtures, 5), "direct"]))
        runs.append(("native-group-loot-queue", NATIVE_GROUP_LOOT_ROUTES.name,
                     [exact_root, "Q1", build_number, *menu_source_args(group_loot_fixtures, 5), "queue"]))
    wishlist_compare_args, wishlist_compare_fixtures = wishlist_compare_settings_inputs(inputs)
    if wishlist_compare_args:
        runs.extend((f"wishlist-compare-{case}", WISHLIST_COMPARE_SETTINGS.name,
                     [exact_root, *wishlist_compare_args, case]) for case in ("W", "queued", "slider"))
    ring_wishlist, ring_wishlist_fixtures = wishlist_ring_inputs(inputs, out)
    if ring_wishlist:
        runs.extend((f"wishlist-ring-{control}", WISHLIST_RING.name,
                     [exact_root, "BS", *ring_wishlist, control]) for control in ("ring", "rapid", "pool"))
    wishlist_inspector = wishlist_inspector_fixtures(inputs)
    if wishlist_inspector:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.extend((f"wishlist-inspector-{scenario}", WISHLIST_INSPECTOR.name,
                     [exact_root, build_number, pin, scenario]) for scenario in ("memory", "empty"))
    ring_inspector, ring_inspector_fixtures = ring_inspector_inputs(inputs)
    if ring_inspector:
        runs.extend((f"ring-inspector-{case}", WISHLIST_INSPECTOR.name, [exact_root, *ring_inspector(scenario)])
                    for case, scenario in RING_INSPECTOR_CASES)
    history_args, history_fixtures = ring_history_inputs(inputs, out)
    if history_args:
        runs.extend((f"ring-history-{mode}", OPEN_INSPECTOR_ROUTES.name, [exact_root, *history_args(mode)])
                    for mode in RING_HISTORY_CONTROLS)
        runs.append(("ring-history-wishlist-tab-return", OPEN_INSPECTOR_ROUTES.name,
                     [exact_root, *history_args("WXSAR"), "tab-return"]))
    wishlist_storage_inputs = wishlist_storage_fixtures(inputs)
    if wishlist_storage_inputs:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("wishlist-storage-return", WISHLIST_STORAGE.name,
                     [exact_root, pin, "storage-return", build_number]))
    wishlist_sort_args, wishlist_sort_fixtures = wishlist_sort_inputs(inputs)
    if wishlist_sort_args:
        runs.append(("wishlist-sort-publications", WISHLIST_SORT.name,
                     [exact_root, *wishlist_sort_args, "W/priority/asc"]))
    sort_ownership_args, sort_ownership_fixtures = wishlist_sort_ownership_inputs(inputs)
    if sort_ownership_args:
        runs.append(("wishlist-sort-ownership", WISHLIST_SORT_OWNERSHIP.name,
                     [exact_root, *sort_ownership_args, "focused"]))
    acquisition_args, acquisition_fixtures = wishlist_acquisition_inputs(inputs, out)
    if acquisition_args:
        runs.append(("wishlist-acquisition-publications", WISHLIST_ACQUISITION.name,
                     [exact_root, *acquisition_args, "W00", WISHLIST_ACQUISITION_ROUTE]))
    auction_fixtures = native_auction_fixtures(inputs)
    if auction_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-auction-routes", NATIVE_AUCTION_ROUTES.name,
                     [exact_root, pin, build_number, "A1", "direct"]))
        runs.append(("native-auction-workspaces", NATIVE_AUCTION_ROUTES.name,
                     [exact_root, pin, build_number, "A1S", "workspaces-direct", str(AUCTION_WORKSPACES)]))
    legacy_seed = os.getenv("BBL_FOREVER_LEGACY_SHORTLIST_SEED")
    if capture and legacy_seed:
        capture_env, hashes = captured_files(capture, {
            "BBL_SESSION_CHARACTER": "character.lua", "BBL_SESSION_ACCOUNT": "account.lua",
            "BBL_SESSION_SYNDICATOR": "syndicator.lua",
        }, ".bak")
        runs.append(("legacy-shortlist-repair", "replay_forever_preparation.lua",
                     ["60", "By Slot", legacy_seed, "-", "-", "180", build_number, "-", "default",
                      "reload", exact_root, "-", "legacy-shortlist-repair"]))
        paired["legacy-shortlist-repair"] = (
            {**capture_env, "BBL_SESSION_KEEP_HISTORY": "1", "BBL_REPLAY_SAVED_FILTERS": "1"},
            {"captured_inputs": hashes, "legacy_seed": digest(Path(legacy_seed)),
             "publication_driver": digest(ROOT / "tests/replay_forever_saved_filters.lua")})
    paired_host = host_replay_inputs(runtime, inputs, "host-controls")
    if not isinstance(paired_host, dict):
        driver, fixture, base_inputs, base_env, _ = paired_host
        if defense_fixtures:
            runs.append(("baganator-defense", NATIVE_DEFENSE.name,
                         [exact_root, base_env["BBL_FOREVER_UI_SOURCE"], build_number, "transition"]))
            paired["baganator-defense"] = ({**base_env, "BBL_BAGANATOR_DEFENSE_HOST": base_env["BBL_HOST_ADDONS"]},
                {**base_inputs, "defense_callers": [digest(path) for path in defense_fixtures]})
            runs.append(("baganator-defense-workspace", NATIVE_DEFENSE.name,
                         [exact_root, base_env["BBL_FOREVER_UI_SOURCE"], build_number, "workspace-model", "sUH"]))
            base_environment, defense_inputs = paired["baganator-defense"]
            paired["baganator-defense-workspace"] = (base_environment, {**defense_inputs, "walk": digest(TRANSITION_WALK)})
        bank_driver = cached_bank_replay(out / "cached-bank-driver.lua")
        runs.append(("cached-bank-settings", bank_driver, ["settings"]))
        paired["cached-bank-settings"] = (base_env, base_inputs)
        runs.append(("cached-bank-routes", bank_driver, ["routes", "witness"]))
        paired["cached-bank-routes"] = (base_env, base_inputs)
        runs.append(("baganator-bank-events", bank_driver, ["host-events", "C1"]))
        paired["baganator-bank-events"] = (base_env, {**base_inputs, "model": digest(BAGANATOR_BANK_EVENTS)})
        skin_menu, skin_args = baganator_skin_fixtures(inputs, base_env)
        runs.append(("baganator-skin-routes", BAGANATOR_SKIN_ROUTES.name, [exact_root, *skin_args, "B10", "direct"]))
        paired["baganator-skin-routes"] = (base_env, {**base_inputs, "skin_menu": digest(skin_menu)})
        runs.append(("cached-backpack-tooltip", driver, ["check", "-", "-", "-", "60", "0"]))
        paired["cached-backpack-tooltip"] = ({**base_env, "BBL_HOVER_HOST": "baganator-cached", "BBL_HOVER_CACHE": "cold",
            "BBL_HOVER_WINDOW": "open", "BBL_REPLAY_NO_BADGE_CORNER": "1"}, {**base_inputs, "inventory": "bundled"})
        runs.append(("quivers-hosts", "replay_forever_quivers.lua", ["hosts", build_number]))
        paired["quivers-hosts"] = (base_env, base_inputs)
        for name, start in (("baganator-corners", "O00"), ("baganator-corner-settings", "L100"),
                            ("baganator-corner-settings-combat", "L1011")):
            runs.append((name, driver, ["check", "-", "-", "-", "60", "1"]))
            paired[name] = ({**base_env, "BBL_HOVER_HOST": "baganator", "BBL_HOVER_CACHE": "cached",
                             "BBL_HOVER_CONTROL": name.removesuffix("-combat"), "BBL_HOVER_CORNER_START": start},
                            {**base_inputs, "inventory": "bundled"})
        if fixture:
            def cover_host(name, host, settings, witness):
                runs.append((name, driver, ["check", str(fixture), "-", "-", "60", "1"]))
                paired[name] = ({**base_env, "BBL_HOVER_HOST": host, **settings}, {**base_inputs, **witness})
            cover_host("cold-host-tooltip", "baganator", {"BBL_HOVER_CONTROL": "pending-host-binding"}, {})
            cover_host("cold-native-tooltip", "native", {"BBL_GUID_ONLY_REPLAY": "1"}, {})
            for host in ("native", "baganator"):
                cover_host(f"{host}-tooltip-diagnostic", host,
                           {"BBL_HOVER_CONTROL": "tooltip-diagnostic", "BBL_HOVER_CACHE": "cold"}, {})
            cover_host("timed-out-native-reuse", "native", {"BBL_HOVER_IDENTITY_TIMEOUT": "1",
                "BBL_HOVER_TIMEOUT_REUSE_ORDER": "before"}, {})
            cover_host("timed-out-baganator-reuse", "baganator", {"BBL_HOVER_CONTROL": "pending-host-binding",
                "BBL_HOVER_TIMEOUT_REUSE_ORDER": "after"}, {})
            if capture:
                capture_env, hashes = captured_files(capture, {
                    "BBL_CAPTURE_ACCOUNT": "account.lua", "BBL_CAPTURE_CHARACTER": "character.lua",
                    "BBL_CAPTURE_SYNDICATOR": "syndicator.lua",
                })
                for host in ("native", "baganator"):
                    cover_host(f"dependent-ring-{host}", host, {**capture_env, "BBL_HOVER_CONTROL": "band-relevant",
                        "BBL_HOVER_RELEVANT_TIMEOUT": "1"}, {"captured_inputs": hashes})
                    cover_host(f"ring-settings-native-menu-{host}", host, {**capture_env, "BBL_HOVER_CONTROL": "band-relevant",
                        "BBL_HOVER_RELEVANT_TIMEOUT": "1", "BBL_HOVER_RELEVANT_WORKSPACE": "1",
                        "BBL_HOVER_RELEVANT_SETTINGS_ORDER": "setting-first"}, {"captured_inputs": hashes})
                    cover_host(f"unresolved-ring-compare-{host}", host,
                        {**capture_env, **UNRESOLVED_RING_COMPARE}, {"captured_inputs": hashes})
                cover_host("pending-bag-events", "baganator", {**capture_env, "BBL_HOVER_CONTROL": "band-pending-bag-event",
                    "BBL_HOVER_CACHE": "cached", "BBL_HOVER_WINDOW": "combat"}, {"captured_inputs": hashes})
                cover_host("pending-link-across-combat-exit", "baganator", {**capture_env,
                    "BBL_HOVER_CONTROL": "band-pending-data", "BBL_HOVER_CACHE": "cached",
                    "BBL_HOVER_WINDOW": "combat", "BBL_HOVER_PENDING_COMBAT_EXIT": "1"}, {"captured_inputs": hashes})
                cover_host("cached-bag-item-data", "baganator", {**capture_env, "BBL_HOVER_CONTROL": "band-pending-data",
                    "BBL_HOVER_KNOWN_HOST_ITEM": "1",
                    "BBL_HOVER_CACHE": "cached", "BBL_HOVER_WINDOW": "closed"}, {"captured_inputs": hashes})
                cover_host("pending-native-item-data", "native", {**capture_env, "BBL_HOVER_CONTROL": "band-native-pending-data",
                    "BBL_HOVER_CACHE": "cached", "BBL_HOVER_WINDOW": "closed"}, {"captured_inputs": hashes})
                cover_host("unchanged-pending-badge-redraw", "baganator", {**capture_env,
                    "BBL_HOVER_CONTROL": "band-redraw-reentrant", "BBL_HOVER_CACHE": "cached",
                    "BBL_HOVER_WINDOW": "closed", "BBL_HOVER_PENDING_REDRAW_REUSE": "1"}, {"captured_inputs": hashes})
                cover_host("baganator-guid-location-fallback", "baganator", {**capture_env,
                    "BBL_HOVER_CONTROL": "band-redraw-reentrant", "BBL_HOVER_CACHE": "cached",
                    "BBL_HOVER_WINDOW": "closed", "BBL_HOVER_GUID_LOCATION_FALLBACK": "1"}, {"captured_inputs": hashes})
    ledgers = {}
    flow = out / "instruction-successors.tsv"
    cases = []
    callback_boundary = False
    remaining = [name for name, _, _ in runs]
    remaining.extend(f"unit-{group}" for group in UNIT_CODE_CONTRACTS)
    dump(out / "progress.json", {"pending": remaining, "recorded": cases})
    for name, script, extra in runs:
        if name == guide_phase_case and guide_phase_receipt["exit"] != 0:
            cases.append({"name": name, "exit": None, "ledger_complete": False, "status": "blocked",
                          "problem": "A saved Guide phase replay requires a passing fresh seed through pinned chat"})
            remaining.remove(name)
            dump(out / "progress.json", {"pending": remaining, "recorded": cases})
            continue
        if name == "my-gear-restored-shape" and not gear_seed_ready:
            cases.append({"name": name, "exit": None, "ledger_complete": False, "status": "blocked",
                          "problem": "The packaged My Gear restore seed failed"})
            remaining.remove(name)
            dump(out / "progress.json", {"pending": remaining, "recorded": cases})
            continue
        if name in equipment_modes and not equipment_ready:
            cases.append({"name": name, "exit": None, "ledger_complete": False, "status": "blocked",
                          "problem": "The corresponding packaged equipment seed failed"})
            remaining.remove(name)
            dump(out / "progress.json", {"pending": remaining, "recorded": cases})
            continue
        probe = out / f"{name}.tsv"
        test = ROOT / "tests" / script
        key = {**inputs, "runner": digest(binary), "script": digest(test), "args": extra,
               "harness": digest(ROOT / "tests/lua_ui_harness.lua")}
        if name == "wishlist-actions":
            key["model"] = digest(WISHLIST)
            key["fixtures"] = [digest(path) for path in wishlist_fixtures(inputs)]
        elif name == "connected-navigation":
            key["model"] = digest(CONNECTED_DRIVER)
            key["fixtures"] = [digest(path) for path in connected_fixtures(inputs)]
        elif name == "settings-routes":
            key["model"] = digest(ROOT / "tests/replay_forever_settings_routes.lua")
            key["client_callers"] = [digest(path) for path in viewport_scroll_fixtures(inputs)]
            key["walk"] = digest(TRANSITION_WALK)
        elif name in {"slot-picker", "native-slot-escape"}:
            key["model"] = digest(NATIVE_SLOT_ESCAPE if name == "native-slot-escape" else ROOT / "tests/replay_forever_slot_picker.lua")
            key["native_driver"] = digest(NATIVE_ESCAPE_DRIVER)
            key["client_callers"] = [digest(path) for path in slot_menu_fixture(inputs)]
            if name == "slot-picker":
                key["walk"] = digest(TRANSITION_WALK)
        elif name == "guide-reference":
            key["fixtures"] = [digest(path) for path in guide_reference_fixtures(inputs)]
        elif name == "guide-compare-settings":
            key["fixtures"] = [digest(path) for path in guide_compare_settings_fixtures(dropdown_mouse_fixtures(inputs))]
        elif name in {"guide-item-menu", "carried-variant-recovery"}:
            fixture = ROOT / "tests/fixtures/forever_ret59_gear.lua"
            callers = (*ammo_callers, DROPDOWN_DRIVER) if name == "guide-item-menu" else carried_variant_fixtures(inputs)
            key["fixtures"] = [digest(path) for path in (*callers, fixture)]
        elif name == "acquisition-details":
            key["walk"] = digest(TRANSITION_WALK)
        elif name in {"guide-seller-search", "guide-seller-geometry"}:
            key["client_callers"] = [digest(path) for path in search_callers]
        elif name == "reported-sellers":
            key["fixtures"] = [digest(path) for path in reported_seller_fixtures]
        elif name.startswith("guide-prerequisite-"):
            key["client_callers"] = [digest(path) for path in guide_card_callers]
        elif name in {"compare-sort", "compare-sort-expanded"}:
            key["fixtures"] = [digest(path) for path in compare_sort_fixtures(inputs)]
        elif name in {"facet-routes", "item-menu", "ring-purpose-reference"}:
            callers = facet_callers if name == "facet-routes" else item_menu_callers
            key["client_callers"] = [digest(path) for path in callers]
            key["dropdown_driver"] = digest(DROPDOWN_DRIVER)
            if name == "facet-routes":
                key["items"] = digest(ROOT / "tests/fixtures/forever_ret_pre_raid_facets.lua")
                key["walk"] = digest(TRANSITION_WALK)
            elif name == "ring-purpose-reference":
                key["items"] = digest(ROOT / "tests/fixtures/forever_ret59_gear.lua")
        elif name in {"search-focus", "search-combat"}:
            key["model"] = digest(ROOT / "tests/replay_forever_search_focus.lua")
            key["client_callers"] = [digest(path) for path in search_callers]
            key["walk"] = digest(TRANSITION_WALK)
        elif name in {"slot-events", "hidden-filters"}:
            model = name.replace("-", "_")
            key["model"] = digest(ROOT / "tests" / f"replay_forever_{model}.lua")
            if model == "hidden_filters":
                key["client_callers"] = [digest(path) for path in dropdown_mouse_fixtures(inputs)]
                key["dropdown_driver"] = digest(DROPDOWN_DRIVER)
                key["walk"] = digest(TRANSITION_WALK)
        elif name in {"launcher", "launcher-position"}:
            key["model"] = digest(LAUNCHER)
            key["fixtures"] = [digest(path) for path in launcher_fixtures(inputs)]
        elif name.startswith("adaptive-sort-"):
            key["client_callers"] = [digest(path) for path in facet_callers]
            key["dropdown_driver"] = digest(DROPDOWN_DRIVER)
        elif name.startswith("plan28-"):
            key["client_callers"] = [digest(path) for path in plan28_callers]
            key["dropdown_driver"] = digest(DROPDOWN_DRIVER)
            if name.endswith("-routes"):
                key["model"] = digest(PLAN28_ROUTES)
                key["display_fixture"] = digest(PLAN28_DISPLAY)
        elif name in {"native-bank-tooltip", "native-bank-tooltip-settings"}:
            key["client_callers"] = [digest(path) for path in native_bank_tooltip_fixtures(inputs, bank_fixtures)]
            key["scenario"] = digest(NATIVE_BANK_TOOLTIP if name == "native-bank-tooltip" else NATIVE_BANK_TOOLTIP_SETTINGS)
        elif name in {"native-bank-routes", "native-bank-wishlist"}:
            key["client_callers"] = [digest(path) for path in bank_fixtures]
            if name == "native-bank-wishlist":
                key["model"] = digest(NATIVE_BANK_WISHLIST)
        elif name == "native-level":
            key["client_callers"] = [digest(path) for path in (*level_fixtures, NATIVE_BAG_BUTTONS, NATIVE_TOOLTIP_DRIVER)]
        elif name == "native-druid-relic":
            key["client_callers"] = [digest(path) for path in druid_relic_fixtures]
        elif name in {"native-leveling-filters", "native-leveling-ranges"}:
            key["client_callers"] = [digest(path) for path in leveling_tooltip_fixtures]
        elif name == "native-stationary-item-events":
            key["client_callers"] = [digest(path) for path in item_event_fixtures]
        elif name in {"native-defense", "native-defense-scope", "native-defense-irrelevant", "native-defense-workspace"}:
            key["client_callers"] = [digest(path) for path in defense_fixtures]
            if name == "native-defense-workspace":
                key["walk"] = digest(TRANSITION_WALK)
        elif name in {"native-spellbook", "native-spellbook-selected"}:
            key["client_callers"] = [digest(path) for path in (*spellbook_fixtures, NATIVE_SPELLBOOK_DRIVER)]
        elif name in {"native-recipe", "native-recipe-settings", "native-reputation"}:
            callers = reputation_fixtures if name == "native-reputation" else recipe_fixtures
            key["client_callers"] = [digest(path) for path in callers]
        elif name == "native-talent-routes":
            key["client_callers"] = [digest(path) for path in (*talent_fixtures, NATIVE_TALENT_DRIVER)]
        elif name == "native-trade-routes":
            key["client_callers"] = [digest(path) for path in trade_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        elif name == "native-loot-routes":
            key["client_callers"] = [digest(path) for path in loot_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        elif name in {"native-group-loot-routes", "native-group-loot-queue"}:
            key["client_callers"] = [digest(path) for path in group_loot_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
            if name == "native-group-loot-queue":
                key["model"] = digest(NATIVE_GROUP_LOOT_QUEUE)
        elif name.startswith("wishlist-compare-"):
            key["fixtures"] = [digest(path) for path in wishlist_compare_fixtures]
        elif name.startswith("wishlist-ring-"):
            key["fixtures"] = {path.name: digest(path) for path in ring_wishlist_fixtures}
        elif name.startswith("wishlist-inspector-"):
            key["fixtures"] = {path.name: digest(path) for path in wishlist_inspector}
        elif name.startswith("ring-inspector-"):
            key["fixtures"] = {path.name: digest(path) for path in ring_inspector_fixtures}
        elif name.startswith("ring-history-"):
            key["fixtures"] = {path.name: digest(path) for path in history_fixtures}
        elif name == "wishlist-storage-return":
            key["fixtures"] = {path.name: digest(path) for path in wishlist_storage_inputs}
        elif name == "wishlist-sort-publications":
            key["fixtures"] = {path.name: digest(path) for path in wishlist_sort_fixtures}
        elif name == "wishlist-sort-ownership":
            key["fixtures"] = {path.name: digest(path) for path in sort_ownership_fixtures}
        elif name == "wishlist-acquisition-publications":
            key["fixtures"] = {path.name: digest(path) for path in acquisition_fixtures}
        elif name in {"native-auction-routes", "native-auction-workspaces"}:
            key["client_callers"] = [digest(path) for path in auction_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
            if name == "native-auction-workspaces":
                key["model"] = digest(AUCTION_WORKSPACES)
        elif name.startswith("native-quest-"):
            fixtures = native_quest_fact_fixtures(inputs, quest_fixtures) if name == "native-quest-facts" else quest_fixtures
            key["client_callers"] = {path.name: digest(path) for path in fixtures}
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        elif name in {"native-professions", "native-profession-tooltip", "native-profession-settings"}:
            key["client_callers"] = [digest(path) for path in professions_fixtures]
            if name == "native-profession-tooltip":
                key["tooltip_fixtures"] = [digest(path) for path in (NATIVE_TOOLTIP_DRIVER, NATIVE_CRAFTED_TOOLTIP)]
            if name == "native-profession-settings":
                key["settings_routes"] = [digest(path) for path in
                    (*native_chat_fixtures(inputs), NATIVE_CHAT, NATIVE_PROFESSION_SETTINGS)]
        elif name.startswith("native-merchant-"):
            key["client_callers"] = [digest(path) for path in merchant_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        elif name.startswith("native-mail-"):
            key["client_callers"] = [digest(path) for path in mail_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        elif name in {"late-head", "availability-lifecycle"}:
            key["client_callers"] = [digest(path) for path in item_callback_fixtures(inputs)]
            if name == "availability-lifecycle":
                key["model"] = digest(AVAILABILITY_LIFECYCLE)
        elif name == "availability-overlays":
            key["fixtures"] = {path.name: digest(path) for path in (*availability_overlay_fixtures(inputs), AVAILABILITY_OVERLAYS)}
        elif name == "raid-filters":
            key["fixtures"] = {TRANSITION_WALK.name: digest(TRANSITION_WALK)}
        elif name in {"supply-routes", "supply-aura-first"}:
            key["fixtures"] = {path.name: digest(path) for path in (SUPPLY_ROUTES, TRANSITION_WALK)}
        elif name == "yielding-controls":
            key["replay"] = digest(ROOT / "tests/replay_forever_refresh_controls.lua")
        elif name == "stat-advice":
            key["replay"] = digest(stat_swap_script)
        elif name == "item-winner-branches":
            key["fixture"] = digest(winner_input)
            key["school_replay"] = digest(ROOT / "tests/replay_forever_school_presentation.lua")
        elif name.startswith("bags-"):
            key["replay"] = digest(ROOT / "tests/replay_forever_bags.lua")
            key["timing"] = digest(ROOT / "tests/forever_badge_timing.lua")
            key["fixtures"] = [digest(path) for path in BAG_WORKLOADS]
            if name in equipment_modes:
                key["seed"] = digest(equipment_seed)
        elif name in {"my-gear-physical-slots", "my-gear-slots-settings", "my-gear-rank-calculation"}:
            key["fixtures"] = [digest(path) for path in MY_GEAR_FIXTURES]
        elif name == "ammo-reference-menu":
            key["client_callers"] = [digest(path) for path in (*ammo_callers, DROPDOWN_DRIVER)]
        elif name == "my-gear-restored-shape":
            key["replay"] = digest(SAVED_GEAR_SHAPE)
            key["seed"] = digest(gear_seed)
        elif name.startswith("endgame-") or name == "compare-routes":
            key["fixtures"] = [digest(ROOT / "tests" / "fixtures" / path) for path in (
                "forever_ret59_gear.lua", "forever_level56_gear.lua")]
        replay_env = {**env, "BBL_COVERAGE_LOG": str(probe)}
        if name in paired:
            paired_environment, paired_inputs = paired[name]
            key["host"] = paired_inputs
            replay_env.update(paired_environment)
        if name == "inventory":
            replay_env["BBL_COVERAGE_FLOW"] = str(flow)
            artifacts = (probe, flow)
        elif name == "bags-seed":
            artifacts = (probe, equipment_seed)
        elif name == "my-gear-restore-seed":
            artifacts = (probe, gear_seed)
        elif name == "item-winner-branches":
            artifacts = (probe, winner_observations)
        else:
            artifacts = (probe,)
        record, output = run_once(out, name, [binary, test, *extra], key, extra_env=replay_env, files=artifacts)
        if name == "bags-seed":
            equipment_ready = record["exit"] == 0 and equipment_seed.is_file()
        if name == "my-gear-restore-seed":
            gear_seed_ready = record["exit"] == 0 and gear_seed.is_file()
        if name == "callback-api" and record["exit"] == 0:
            callback_boundary = "callback-api-arities\t1\t55\tfirst rejected\t56" in output.read_text(encoding="utf-8")
        case = {"name": name, "exit": record["exit"], "ledger_complete": False}
        if probe.is_file():
            try:
                ledgers[name] = sites(probe)
                case["ledger_complete"] = True
            except ValueError as error:
                case["problem"] = str(error)
        cases.append(case)
        remaining.remove(name)
        dump(out / "progress.json", {"pending": remaining, "recorded": cases})
    if "inventory" not in ledgers:
        return {"status": "failed", "cases": cases, "problem": "The compile-only inventory is incomplete"}
    modules, inventory = ledgers["inventory"]
    if modules != set(order) or any(inventory.values()):
        raise ValueError("Compile-only inventory disagrees with the TOC or executed a statement")
    edges, reads, closures, booleans = instruction_graph(flow, inventory)
    index_outcomes, index_review = reviewed_indexed_gear_guards(runtime, order, inventory, edges)
    legacy_leveling, leveling_review = reviewed_indexed_leveling_fallback(
        runtime, order, inventory, edges, closures, index_outcomes, index_review)
    index_masks = indexed_gear_fixture_masks(inventory, edges, closures, index_outcomes, legacy_leveling)
    detached_widgets, widget_review = reviewed_detached_widget_advice(
        runtime, order, inventory, edges, closures, index_review["ordered_lua_sha256"])
    widget_masks = {site: 1 if site[4] == "BBLSTATEMENT" else 3
                    for site in inventory if site[:3] in detached_widgets}
    all_sites = dict(inventory)
    recorded_cases = {case["name"]: case for case in cases}
    script_by_name = {name: script for name, script, _ in runs}
    for name, (executed_modules, covered) in ledgers.items():
        if name == "inventory":
            continue
        if modules != {m for m in executed_modules if not m.startswith("$generated/")}:
            raise ValueError(f"Replay {name} did not load the exact TOC")
        if inventory.keys() != {site for site in covered if not site[0].startswith("$generated/")}:
            raise ValueError(f"Replay {name} changed the static coverage denominator")
        fixture_masks, driver, reason = {}, ROOT / "tests" / script_by_name[name], ""
        if widget_masks and name == "comparison-display-contracts":
            fixture_masks = widget_masks
            reason = "The replay directly calls detached comparison formatters with supplied evidence"
        elif index_masks and name in {"cached-bank-settings", "cached-bank-routes", "baganator-bank-events"}:
            driver = out / "cached-bank-driver.lua"
            fixture_text = driver.read_text(encoding="utf-8")
            if fixture_text.count('BigBiSListData.stat_rank = {version = "forever-stat-ranks-1", equipment = {Paladin = {}},') != 1:
                raise ValueError("Review the cached bank replay's synthetic Guide dependency")
            fixture_masks = index_masks
            reason = "The cached bank replay injects a synthetic scoring table after loading the full TOC"
        withheld = 0
        for site, hits in covered.items():
            excluded = hits & fixture_masks.get(site, 0)
            withheld += excluded.bit_count()
            all_sites[site] = all_sites.get(site, 0) | (hits & ~excluded)
        if withheld:
            recorded_cases[name]["fixture_only_observations"] = [{
                "reason": reason,
                "driver_sha256": digest(driver), "ledger_sha256": digest(out / f"{name}.tsv"), "outcomes": withheld,
            }]

    core_constructor = core_guide_constructor(runtime, inventory, closures)
    code_unit_ledgers(out, binary, runtime, inputs, modules, inventory, all_sites, remaining, cases,
                      index_masks, widget_masks, core_constructor)

    fixed_outcomes = locked_forever_outcomes(runtime, order, all_sites, verified_flag_reads(edges, reads))
    fixed_outcomes.update(index_outcomes)
    dump(out / "indexed-gear-guards.json", index_review)
    dump(out / "indexed-leveling-fallback.json", leveling_review)
    constant_tests = compiler_boolean_outcomes(edges, all_sites, booleans)
    fixed_outcomes.update(constant_tests)
    broker_outcomes, broker_upgrade = reviewed_broker_upgrade_boundary(runtime, order, all_sites, edges)
    fixed_outcomes.update(broker_outcomes)
    dump(out / "shared-broker-upgrade-boundary.json", broker_upgrade)
    minimap_outcomes, minimap_library = reviewed_minimap_library_guards(runtime, order, all_sites, edges)
    fixed_outcomes.update(minimap_outcomes)
    dump(out / "minimap-library-guards.json", minimap_library)
    workspace_outcomes, renderers, workspace_review = reviewed_workspace_dispatch(runtime, order, all_sites, edges)
    fixed_outcomes.update(workspace_outcomes)
    detail_outcomes, detail_sources = reviewed_details_source_methods(
        runtime, order, all_sites, edges, closures, workspace_review["ordered_lua_sha256"])
    fixed_outcomes.update(detail_outcomes)
    dump(out / "details-source-methods.json", detail_sources)
    enhancement_outcomes, enhancement_helpers, legacy_enhancement = reviewed_legacy_enhancement_paths(
        runtime, order, all_sites, edges, workspace_review)
    fixed_outcomes.update(enhancement_outcomes)
    dump(out / "legacy-enhancement-paths.json", legacy_enhancement)
    source_outcomes, source_helpers, source_scope = reviewed_source_requirement_loop(
        out, lua, runtime, inputs, all_sites, edges, closures, legacy_enhancement)
    fixed_outcomes.update(source_outcomes)
    dump(out / "compact-source-requirements.json", source_scope)
    enhancement_consumer_outcomes, enhancement_consumer_helpers, enhancement_consumers = reviewed_legacy_enhancement_consumers(
        runtime, order, all_sites, edges, closures, legacy_enhancement)
    fixed_outcomes.update(enhancement_consumer_outcomes)
    dump(out / "legacy-enhancement-consumers.json", enhancement_consumers)
    planner_outcomes, planner_helpers, legacy_planner = reviewed_legacy_planner_paths(
        runtime, all_sites, edges, workspace_review["ordered_lua_sha256"])
    fixed_outcomes.update(planner_outcomes)
    dump(out / "legacy-planner-paths.json", legacy_planner)
    prepared_planner_outcomes, prepared_planner_body, prepared_planner = reviewed_prepared_planner_dispatch(
        runtime, order, all_sites, edges, workspace_review)
    fixed_outcomes.update(prepared_planner_outcomes)
    dump(out / "prepared-planner-paths.json", prepared_planner)
    prepared_target_outcomes, endgame_target = reviewed_endgame_prepared_target(
        runtime, order, all_sites, edges, workspace_review, index_review)
    fixed_outcomes.update(prepared_target_outcomes)
    dump(out / "endgame-prepared-target.json", endgame_target)
    compact_outcomes, compact_index = reviewed_compact_data_index(runtime, order, all_sites, edges,
        workspace_review["ordered_lua_sha256"])
    fixed_outcomes.update(compact_outcomes)
    dump(out / "compact-data-index.json", compact_index)
    layout_outcomes, phase_layout = reviewed_single_phase_layout(
        runtime, order, all_sites, edges, workspace_review["ordered_lua_sha256"])
    fixed_outcomes.update(layout_outcomes)
    dump(out / "single-phase-layout.json", phase_layout)
    guide_outcomes, guide_load_order = review_guide_load_order(runtime, order, all_sites, edges)
    fixed_outcomes.update(guide_outcomes)
    dump(out / "guide-load-order.json", guide_load_order)
    bundle_outcomes, guide_bundle = reviewed_guide_bundle_startup(
        runtime, order, all_sites, edges, workspace_review, guide_load_order)
    fixed_outcomes.update(bundle_outcomes)
    dump(out / "guide-bundle-startup.json", guide_bundle)
    gear_purpose_outcomes, gear_purpose = reviewed_guide_purpose_arguments(
        runtime, order, all_sites, edges, workspace_review["ordered_lua_sha256"])
    fixed_outcomes.update(gear_purpose_outcomes)
    dump(out / "guide-purpose-arguments.json", gear_purpose)
    register_outcomes, register_guards = reviewed_register_guards(out, binary, runtime, inputs, order, edges, all_sites, fixed_outcomes)
    fixed_outcomes.update(register_outcomes)
    dump(out / "register-guard-proofs.json", register_guards)
    unreachable = unreachable_instructions(edges, fixed_outcomes)
    comparison_outcomes, comparison_review = reviewed_comparison_arguments(
        runtime, order, all_sites, edges, unreachable, workspace_review["ordered_lua_sha256"])
    if comparison_outcomes:
        fixed_outcomes.update(comparison_outcomes)
        unreachable = unreachable_instructions(edges, fixed_outcomes)
    dump(out / "comparison-arguments.json", comparison_review)
    unreachable.update(renderers)
    unreachable.update(enhancement_helpers)
    unreachable.update(source_helpers)
    unreachable.update(enhancement_consumer_helpers)
    unreachable.update(planner_helpers)
    unreachable.update(prepared_planner_body)
    unreachable.update(legacy_leveling)
    compiler, compiler_review = reviewed_guide_compiler_method(
        runtime, order, all_sites, workspace_review["ordered_lua_sha256"])
    unreachable.update(compiler)
    locals_without_reference, local_review = reviewed_unused_locals(runtime, order, edges, closures)
    unreachable.update(locals_without_reference)
    unused_methods, method_review = reviewed_unused_runtime_methods(runtime, order, all_sites, edges, closures,
        workspace_review["ordered_lua_sha256"])
    unreachable.update(unused_methods)
    if detached_widgets and not any(entry["method"] == "SwapAdvice" for entry in method_review["methods"]):
        raise ValueError("The detached comparison formatters lost their reviewed root")
    unreachable.update(detached_widgets)
    dump(out / "detached-widget-advice.json", widget_review)
    propagate_unreachable_closures(edges, closures, unreachable)
    detached_locals, detached_local_review = reviewed_detached_local_helpers(
        runtime, all_sites, edges, closures, unreachable, local_review, workspace_review["ordered_lua_sha256"])
    unreachable.update(detached_locals)
    rank_variant_body, rank_variant_review = reviewed_compact_use_rank_variants(
        out, lua, runtime, inputs, all_sites, edges, closures, compact_index, legacy_planner)
    unreachable.update(rank_variant_body)
    dump(out / "compact-use-rank-variants.json", rank_variant_review)
    dump(out / "detached-local-helpers.json", detached_local_review)
    dump(out / "unused-local-functions.json", local_review)
    dump(out / "guide-compiler-method.json", compiler_review)
    dump(out / "unused-runtime-methods.json", method_review)
    dump(out / "workspace-dispatch.json", workspace_review)
    generated, dispatcher_proofs = review_generated_dispatchers(runtime, all_sites, callback_boundary)
    summary = {}
    ledger = ["module\tproto\tpc\tline\tkind\toutcome\thit\tproof"]
    for (module, proto, pc, line, opcode, const), hits in sorted(all_sites.items()):
        statement = opcode == "BBLSTATEMENT"
        fields = summary.setdefault(module, {k: dict(total=0, hit=0, proved_unreachable=0, unexplained=0)
           for k in ("statements", "branch_outcomes")})
        kind = fields["statements" if statement else "branch_outcomes"]
        for outcome in range(1 if statement else 2):
            proof = ""
            executed = bool(hits & (1 << outcome))
            if opcode == "BBLCONSTANT" and const != outcome:
                if executed:
                    raise ValueError("A compile-time constant produced both outcomes")
                proof = f"Lua compiler emitted a constant {const} decision"
            if (module, proto, pc) in unreachable:
                if executed:
                    raise ValueError(f"Executed a graph-excluded instruction in {module}:{line} at {proto}/{pc}")
                proof = proof or unreachable[module, proto, pc]
            if (site := (module, proto, pc, line, opcode, const)) in fixed_outcomes and fixed_outcomes[site][0] == outcome:
                proof = fixed_outcomes[site][1]
            if (site, outcome) in dispatcher_proofs:
                proof = dispatcher_proofs[site, outcome]
            kind["total"] += 1
            if executed:
                kind["hit"] += 1
            elif proof:
                kind["proved_unreachable"] += 1
            else:
                kind["unexplained"] += 1
            ledger.append(f"{module}\t{proto}\t{pc}\t{line}\t{opcode}\t{outcome}\t{int(executed)}\t{proof}")
    write_text(out / "coverage.tsv", "\n".join(ledger) + "\n")
    totals = {kind: {field: sum(m[kind][field] for m in summary.values())
                    for field in ("total", "hit", "proved_unreachable", "unexplained")}
              for kind in ("statements", "branch_outcomes")}
    dynamic = [name for name in order if "loadstring(" in (runtime / name).read_text(encoding="utf-8")]
    if (CALLBACK_HANDLER in dynamic and generated["stock_api_arities_expected"]
            and generated["generated_arities"] == generated["stock_api_arities_expected"]):
        dynamic.remove(CALLBACK_HANDLER)
    dump(out / "generated-callers.json", generated)
    failed = (any(case["exit"] or not case["ledger_complete"] for case in cases) or not callback_boundary
              or bool(method_review["counterexamples"]) or register_guards["state"] == "failed"
              or bool(generated["packaged_arities_missing"] or generated["stock_api_arities_missing"]))
    blocked = any(row["unexplained"] for row in totals.values()) or dynamic
    return {"status": "failed" if failed else "blocked" if blocked else "passed",
            "totals": totals, "modules": summary, "cases": cases, "generated_callers_pending": dynamic,
            "bundled_dispatchers": generated, "workspace_dispatch": workspace_review, "single_phase_layout": phase_layout,
            "shared_broker_upgrade_boundary": broker_upgrade,
            "minimap_library_guards": minimap_library,
            "details_source_methods": detail_sources,
            "guide_load_order": guide_load_order, "guide_compiler_method": compiler_review,
            "guide_bundle_startup": guide_bundle, "indexed_gear_guards": index_review,
            "indexed_leveling_fallback": leveling_review,
            "legacy_planner_paths": legacy_planner, "legacy_enhancement_paths": legacy_enhancement,
            "compact_source_requirements": source_scope, "legacy_enhancement_consumers": enhancement_consumers,
            "prepared_planner_paths": prepared_planner,
            "endgame_prepared_target": endgame_target,
            "compact_data_index": compact_index,
            "compact_use_rank_variants": rank_variant_review,
            "comparison_arguments": comparison_review, "guide_purpose_arguments": gear_purpose, "unused_local_functions": local_review,
            "detached_widget_advice": widget_review, "detached_local_helpers": detached_local_review,
            "unused_runtime_methods": method_review,
            "compiler_boolean_tests": len(constant_tests), "register_guard_proofs": register_guards}


def mutation_copy(runtime, out, name, module, changes):
    destination = out / name
    destination.mkdir(exist_ok=True)
    for file in runtime.rglob("*"):
        if file.is_file():
            path = destination / file.relative_to(runtime)
            path.parent.mkdir(parents=True, exist_ok=True)
            if path.exists():
                path.unlink()
            if file.relative_to(runtime).as_posix() == module:
                contents = file.read_text(encoding="utf-8")
                for before, after in changes:
                    if contents.count(before) != 1:
                        raise ValueError(f"Cannot apply {name} at its expected location")
                    contents = contents.replace(before, after)
                write_text(path, contents)
            else:
                try:
                    os.link(file, path)
                except OSError:
                    shutil.copyfile(file, path)
    return destination


def saved_guide_phase_args(runtime, build, saved=None, output=None, scenario=None):
    return ["60", "Gear Guide", str(saved) if saved else "-", str(output) if output else "-", "-", "180",
            build, "-", "default", "reload" if saved else "seed", str(runtime), "-",
            "saved-guide-phase" if scenario else "-", scenario or "-"]


def saved_guide_phase_fixture(out, lua, runtime, inputs):
    directory = out.parent / "saved-guide-phase-fixture"
    directory.mkdir(exist_ok=True)
    seed = directory / "settled-guide-cache.lua"
    callers = native_chat_fixtures(inputs)
    if not callers:
        return seed, {}, {}, {"exit": None, "problem": "Missing pinned chat Enter caller"}
    driver = ROOT / "tests/replay_forever_preparation.lua"
    scenario = ROOT / "tests/replay_forever_saved_guide_phase.lua"
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    args = saved_guide_phase_args(runtime, build, output=seed)
    key = {**inputs, "driver": digest(driver), "scenario": digest(scenario), "stock_lua": digest(Path(lua)),
           "client_callers": [digest(path) for path in (*callers, NATIVE_CHAT)]}
    env = {"BBL_REPLAY_NATIVE_CHAT": "1"}
    record, _ = run_once(directory, "seed", [lua, driver, *args], {**key, "args": args},
                         extra_env=env, files=(seed,))
    return seed, key, env, record


def saved_guide_phase_controls(out, lua, runtime, inputs):
    seed, key, env, receipt = saved_guide_phase_fixture(out, lua, runtime, inputs)
    results = [{"case": "saved-guide-phase-seed", "exit": receipt["exit"], "detected_as_expected": receipt["exit"] == 0}]
    driver = ROOT / "tests/replay_forever_preparation.lua"
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    rebuilt = out / "rebuilt-guide-cache.lua"
    failure = "The damaged persisted phase reached the Guide context constructor"
    previous = mutation_copy(runtime, out, "allow-unknown-saved-guide-phase", "ForeverGuide.lua", [(
        'and type(node[4]) == "string" and addon.phaseDisplay[node[4]] and type(node[5]) == "number" then',
        'and type(node[4]) == "string" and type(node[5]) == "number" then',
    )])
    rebuild_passed = False
    for name, target, source, output, scenario, fault in (
        ("saved-guide-phase-intact", runtime, seed, None, "intact", None),
        ("saved-guide-phase-recovery", runtime, seed, rebuilt, "damaged", None),
        ("saved-guide-phase-fresh-reload", runtime, rebuilt, None, "rebuilt", None),
        ("allow-unknown-saved-guide-phase", previous, seed, None, "damaged", failure),
    ):
        if receipt["exit"] != 0 or (source == rebuilt and not rebuild_passed):
            results.append({"case": name, "exit": None, "status": "blocked", "detected_as_expected": False,
                            "problem": receipt.get("problem", "The prerequisite saved Guide page failed")})
            continue
        args = saved_guide_phase_args(target, build, source, output, scenario)
        case_key = {**key, "args": args, "seed": digest(source), "runtime": digest(target / "ForeverGuide.lua"), "fault": fault}
        record, log = run_once(out, name, [lua, driver, *args], case_key, extra_env=env, files=(output,) if output else ())
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
        if output:
            rebuild_passed = detected
    return results


def launcher_reload_controls(out, lua, runtime, inputs):
    driver = ROOT / "tests/replay_forever_launcher_reload.lua"
    harness = ROOT / "tests/lua_ui_harness.lua"
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    key = {**inputs, "driver": digest(driver), "harness": digest(harness)}
    results = []
    seeds = {}
    for side in ("east", "west"):
        for visibility in ("shown", "hidden"):
            name = f"launcher-{side}-{visibility}"
            seed = out / f"{name}-saved.lua"
            args = [build, side, visibility]
            seed_run, seed_log = run_once(out, f"{name}-seed", [lua, driver, runtime, "seed", seed, *args],
                                         {**key, "args": args}, files=(seed,))
            seeded = (seed_run["exit"] == 0 and seed.is_file()
                      and f"launcher-saved\t{side}\t{visibility}" in seed_log.read_text())
            results.append({"case": f"{name}-seed", "exit": seed_run["exit"], "detected_as_expected": seeded})
            if not seeded:
                results.append({"case": f"{name}-reload", "exit": None, "detected_as_expected": False,
                                "status": "blocked", "reason": "The corresponding seed failed"})
                continue
            seed_hash = digest(seed)
            seeds[side, visibility] = seed, seed_hash
            reload_run, reload_log = run_once(out, f"{name}-reload", [lua, driver, runtime, "reload", seed, *args],
                                             {**key, "args": args, "seed": seed_hash})
            restored = (reload_run["exit"] == 0
                        and f"launcher-restored\t{side}\t{visibility}" in reload_log.read_text())
            results.append({"case": f"{name}-reload", "exit": reload_run["exit"], "detected_as_expected": restored,
                            "seed_sha256": seed_hash})

    fault_name = "launcher-reset-saved-angle"
    if ("west", "hidden") not in seeds:
        results.append({"case": fault_name, "exit": None, "detected_as_expected": False,
                        "status": "blocked", "reason": "The west hidden seed failed"})
        return results
    seed, seed_hash = seeds["west", "hidden"]
    mutated = mutation_copy(runtime, out, fault_name, "Config.lua", [(
        "    minimap.angle = nil\n",
        "    minimap.angle = nil\n    minimap.minimapPos = 0\n",
    )])
    fault, log = run_once(out, fault_name, [lua, driver, mutated, "reload", seed, build, "west", "hidden"],
                         {**key, "seed": seed_hash, "mutated_config": digest(mutated / "Config.lua")})
    detected = fault["exit"] != 0 and "The first launcher draw lost its saved position" in log.read_text()
    results.append({"case": fault_name, "exit": fault["exit"], "detected_as_expected": detected, "seed_sha256": seed_hash})
    return results


def native_defense_budget_controls(out, lua, runtime, evidence, pin, build, seed):
    conservative = '            if job and inputs.defense ~= "unavailable" then\n                request.phase = "score"'
    borrowed = '            if job then\n                request.phase = "score"'
    fault = mutation_copy(runtime, out, "extend-provisional-defense-work", "ForeverGuide.lua", [(conservative, borrowed)])
    reusable = out / "native-defense-solo-result.lua"
    expected_failure = "Restricted Defense work borrowed fresh comparison time"
    plans = (
        ("native-defense-restricted-allowance", runtime, "restricted", seed, None, None),
        ("native-defense-cold-solo-allowance", runtime, "cold", seed, reusable, None),
        ("native-defense-reuse-solo-allowance", runtime, "reuse", reusable, None, None),
        ("extend-provisional-defense-work", fault, "restricted", seed, None, expected_failure),
    )
    columns = ("mode", "kind", "purpose", "question", "resumes", "resumes_with_headroom", "extended_resumes",
               "nested_resumes", "nested_extended_resumes", "allowance_ms", "whole_peak_ms", "ordinary_peak_ms",
               "extended_score_ms", "extended_write_ms", "durable")
    cases = []
    ready = {seed} if seed else set()
    for name, package, mode, source, saved, failure in plans:
        if source not in ready:
            cases.append({"case": name, "exit": None, "detected_as_expected": False,
                          "status": "blocked by failed Defense seed"})
            continue
        key = {**evidence, "seed": digest(source), "budget_driver": digest(NATIVE_DEFENSE_BUDGET),
               "budget_mode": mode, "runtime_guide": digest(package / "ForeverGuide.lua"), "fault": failure}
        args = [lua, NATIVE_DEFENSE, package, pin, build, "reload", source, mode]
        if saved:
            args.append(saved)
        record, output = run_once(out, name, args, key, files=(saved,) if saved else (),
                                  extra_env={"BBL_DEFENSE_BUDGET_REAL": None})
        log = output.read_text(encoding="utf-8")
        requests = [dict(zip(columns, row.split("\t")[1:], strict=True)) for row in log.splitlines()
                    if row.startswith("defense-budget-request\t")]
        detected = (record["exit"] != 0 and failure in log if failure else
                    record["exit"] == 0 and "defense-budget-result\t" in log)
        saved_hash = None
        if saved and detected and saved.is_file():
            ready.add(saved)
            saved_hash = digest(saved)
        elif saved:
            detected = False
        cases.append({"case": name, "exit": record["exit"], "detected_as_expected": detected,
                      "requests": requests, "input_sha256": key["seed"], "saved_sha256": saved_hash,
                      "build": build, "log": str(output)})
    return cases


DEFENSE_RECOVERY_DELAY = "Complete saved Defense advice missed its first eligible draw or disappeared"


def delay_defense_recovery(out, runtime):
    return mutation_copy(runtime, out, "delay-saved-defense-advice", "Tooltip.lua", [(
        "            publishHover(addon, tooltip, state, settings, state.defenseRecovering)",
        """\
            if state.defenseRecovering then
                local normal, expanded = state.normalAdvice, state.expandedAdvice
                previewDefenseAdvice(addon, tooltip, state, info, data, settings, player, "Updating Defense comparison…")
                publishHover(addon, tooltip, state, settings, true)
                state.normalAdvice, state.expandedAdvice = normal, expanded
                C_Timer.After(.001, function()
                    if current() then
                        addon.Widgets:ClearTooltipSection(tooltip)
                        state.defenseRecovering = true
                        publishHover(addon, tooltip, state, settings, true)
                        state.defenseRecovering = nil
                    end
                end)
            else publishHover(addon, tooltip, state, settings) end""",
    )])


def defense_recovery_publication(log):
    observed = re.search(r"^defense-saved-recovery\t(\d+)\t(native|baganator)\t(\d+)\t(\d+)\t(\d+)\t(\d+)$",
                         log, re.MULTILINE)
    if observed:
        return {"build": observed[1], "host": observed[2], "validation_frame": int(observed[3]),
                "advice_frame": int(observed[4]), "draw_frame": int(observed[5]), "repeat_scores": int(observed[6])}


def native_defense_controls(out, lua, runtime, inputs, fixtures, build):
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    seed = out / "native-defense-seed.lua"
    evidence = {**inputs, "driver": digest(NATIVE_DEFENSE), "client_callers": [digest(path) for path in fixtures]}
    record, _ = run_once(out, "native-defense-seed", [lua, NATIVE_DEFENSE, runtime, pin, build, "seed", seed],
                         evidence, files=(seed,))
    seeded = record["exit"] == 0 and seed.is_file()
    seed_hash = digest(seed) if seeded else None
    results = [{"case": "native-defense-seed", "exit": record["exit"], "detected_as_expected": seeded,
                "seed_sha256": seed_hash}]
    reloads = (("native-defense-reload", runtime, None),
               ("native-defense-delay-saved-advice", delay_defense_recovery(out, runtime), DEFENSE_RECOVERY_DELAY))
    for name, package, failure in reloads:
        if not seeded:
            results.append({"case": name, "exit": None, "detected_as_expected": False, "status": "blocked by failed seed"})
            continue
        record, output = run_once(out, name, [lua, NATIVE_DEFENSE, package, pin, build, "reload", seed],
                                  {**evidence, "seed": seed_hash, "tooltip": digest(package / "Tooltip.lua"), "fault": failure})
        trace = output.read_text(encoding="utf-8")
        publication = defense_recovery_publication(trace)
        detected = record["exit"] != 0 and failure in trace if failure else record["exit"] == 0 and bool(publication)
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected,
                        "seed_sha256": seed_hash, "recovery_publication": publication})
    modeled = mutation_copy(runtime, out, "modeled-defense-when-unreadable", "ForeverGearRating.lua", [(
        '        if unavailable then\n'
        '            -- Permanent contributions can still prove that a particular\n'
        '            -- comparison is independent of the unreadable live total.\n'
        '            return nil, nil, reference, permanentDefense(context, gear, evaluated, prefix)\n'
        '        end\n', "",
    )])
    live_during_score = mutation_copy(runtime, out, "use-changing-defense-during-comparison", "ForeverGuide.lua", [(
        "        self.sharedComparisonThread, self.sharedComparisonDefense = request.thread, request.defense or ownerDefense",
        "        self.sharedComparisonThread = request.thread",
    )])
    every_spec = mutation_copy(runtime, out, "invalidate-every-spec-on-defense", "UI.lua", [(
        '    if not rating or not rating:UsesLiveDefenseReference(BigBiSList:GetTooltipPlayerContext()) then return "" end',
        '    if not rating then return "" end',
    )])
    for name, target, mode, fault in (
        ("modeled-defense-when-unreadable", modeled, "transition",
         "The tooltip or badge displayed a definitive answer while Defense was unreadable: restricted-from-440"),
        ("native-defense-scope", runtime, "scope", None),
        ("use-changing-defense-during-comparison", live_during_score, "scope",
         "A resumed comparison used Defense from outside its exact input scope"),
        ("native-defense-irrelevant", runtime, "irrelevant", None),
        ("invalidate-every-spec-on-defense", every_spec, "irrelevant",
         "Changing unrelated Defense invalidated the standing Retribution advice"),
    ):
        runtime_inputs = {member: digest(target / member) for member in ("ForeverGuide.lua", "ForeverGearRating.lua", "UI.lua")}
        record, output = run_once(out, name, [lua, NATIVE_DEFENSE, target, pin, build, mode],
                                  {**evidence, "mode": mode, "fault": fault, "runtime": runtime_inputs})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    results.extend(native_defense_budget_controls(out, lua, runtime, evidence, pin, build, seed if seeded else None))
    results.append(defense_workspace_close_control(out, lua, runtime, evidence, pin, build))
    return results


def native_recipe_controls(out, lua, runtime, inputs, fixtures, build):
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    legacy = mutation_copy(runtime, out, "use-recipe-compatibility-only", "UI.lua", [
        ("    if BigBiSList.isForever and C_SpellBook and C_SpellBook.IsSpellKnown then", "    if false then"),
    ])
    empty = mutation_copy(runtime, out, "publish-unfinished-catalog", "ForeverBrowse.lua", [
        ('    if searchState == "pending" and published and published.catalog and published.search == search',
         '    if false and searchState == "pending" and published and published.catalog and published.search == search'),
    ])
    headings = mutation_copy(runtime, out, "add-nonmatching-search-headings", "UI.lua", [
        ('                if slot then section.compareSlot, section.openComparison = slot, true end',
         '                section.compareSlot, section.openComparison = "Head", true'),
    ])
    details_start = "    local versions = self.domainVersions or {}\n    local calculationKey ="
    late = mutation_copy(runtime, out, "delay-learned-recipe-draw", "UI.lua", [(details_start, """\
    if itemId == 249442 and self.details:IsVisible() and C_SpellBook.IsSpellKnown(1249006)
        and not self.recipeDelayFinished then
        local frame = GetTime()
        if self.recipeDelayFrame == nil then
            self.recipeDelayFrame = frame
            C_Timer.After(.001, function()
                if self.selectedItemId == itemId and self:IsInspectorVisible() then
                    self:RefreshDetails(self.selectedItemId, self.selectedItemData, self.selectedItemMode)
                end
            end)
        end
        if self.recipeDelayFrame == frame then return end
        self.recipeDelayFinished = true
    end
""" + details_start)])
    requirement = '    if prerequisitesText and prerequisitesText ~= "" then'
    tools = mutation_copy(runtime, out, "hide-recipe-tool-and-reagents", "UI.lua", [(requirement, r"""    if detailItemId == 249442 and prerequisitesText
        and prerequisitesText:find("Available now - Known recipe: Libram of Invocation", 1, true) then
        prerequisitesText = prerequisitesText:gsub("\nRequirements %- Carry a Runed Silver Rod[^\n]*", "")
    end
""" + requirement)])
    late_fault = "The first eligible visible Libram Details draw did not show the learned recipe"
    tools_fault = "The Libram Details lost the independent Runed Silver Rod and reagents requirement"
    simulations = (
        ("native-recipe", runtime, "list", None),
        ("native-recipe-settings", runtime, "settings", None),
        ("use-recipe-compatibility-only", legacy, "list", "The learned recipe never updated"),
        ("publish-unfinished-catalog", empty, "list", "The same search lost its selected Libram"),
        ("add-nonmatching-search-headings", headings, "list", "The exact Libram search added unrelated slot headings"),
        ("delay-learned-recipe-list", late, "list", late_fault),
        ("delay-learned-recipe-settings", late, "settings", late_fault),
        ("hide-recipe-tools-list", tools, "list", tools_fault),
        ("hide-recipe-tools-settings", tools, "settings", tools_fault),
    )
    common = {**inputs, "driver": digest(NATIVE_RECIPE), "pinned_callers": [digest(path) for path in fixtures]}
    results = []
    for name, package, mode, fault in simulations:
        key = {**common, "mode": mode, "fault": fault,
               "runtime": {member: digest(package / member) for member in ("UI.lua", "ForeverBrowse.lua")}}
        record, output = run_once(out, name, [lua, NATIVE_RECIPE, package, pin, build, mode], key)
        trace = output.read_text(encoding="utf-8")
        draw = re.search(r"^recipe-first-learned\t(\d+)$", trace, re.MULTILINE)
        first_learned = int(draw[1]) if draw else None
        if fault is None:
            detected = record["exit"] == 0 and first_learned == 1
        else:
            detected = record["exit"] != 0 and fault in trace and (fault != late_fault or first_learned == 2)
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected,
                        "first_learned_draw": first_learned})
    return results


def native_reputation_controls(out, lua, runtime, inputs, fixtures, build):
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    legacy = mutation_copy(runtime, out, "use-legacy-reputation-only", "UI.lua", [
        ("    if BigBiSList.isForever and api and api.GetNumFactions and api.GetFactionDataByIndex then",
         "    if false then"),
    ])
    field = '            if field.key == "recipe_source" or field.key == "recipe_cost" or field.key == "recipe_reputation" then'
    omitted = mutation_copy(runtime, out, "hide-refreshed-recipe-vendor-gate", "DetailsSources.lua", [(field, """\
            local standings = self.currentAccess and self.currentAccess.reputations
            if field.key == "recipe_reputation" and data.item_id == 249442
                and standings and standings["azeroth commerce authority"] == 5 then field = {} end
""" + field)])
    key = {**inputs, "driver": digest(NATIVE_RECIPE), "pinned_callers": [digest(path) for path in fixtures]}
    lost_standing = "The addon missed the reputation standing shown by the pinned client"
    lost_display = "The Libram Details lost Alynsia's Friendly requirement during friendly"
    phases = {"neutral", "duplicate", "withheld", "friendly", "hidden-neutral", "unavailable", "compare-return"}
    results = []
    for name, package, fault in (
        ("native-reputation", runtime, None),
        ("use-legacy-reputation-only", legacy, lost_standing),
        ("hide-refreshed-recipe-vendor-gate", omitted, lost_display),
    ):
        command = [lua, NATIVE_RECIPE, package, pin, build, "reputation"]
        members = {member: digest(package / member) for member in ("UI.lua", "DetailsSources.lua")}
        record, output = run_once(out, name, command, {**key, "runtime": members, "fault": fault})
        trace = output.read_text(encoding="utf-8")
        observed = Counter(re.findall(r"^vendor-publication\t([^\t]+)\t", trace, re.MULTILINE))
        visited_source = "vendor-controls\t249494\t256732\t72" in trace
        if fault is None:
            complete = f"native-reputation\t{build}\t4\t5\tunavailable\t3\t" in trace
            detected = record["exit"] == 0 and visited_source and complete and observed.keys() == phases and observed["withheld"] >= 8
        else:
            evaluator_intact = fault != lost_display or "vendor-evaluator\tfriendly\tready" in trace
            detected = record["exit"] != 0 and visited_source and fault in trace and evaluator_intact
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected,
                        "vendor_controls": visited_source, "vendor_publications": dict(observed)})
    return results


def ring_walk_publication_controls(out, lua, runtime, inputs, fixtures, build):
    driver = ROOT / "tests" / "replay_forever_compare_purposes.lua"
    states, actions = ["LS", "LSAR"], ("compare", "list")
    base = out / "ring-walk-source"
    base.mkdir(exist_ok=True)
    dependencies = (*fixtures, DROPDOWN_DRIVER, ROOT / "tests/fixtures/forever_ret59_gear.lua", TRANSITION_WALK)
    signature = {**inputs, "driver": digest(driver), "callers_and_model": [digest(path) for path in dependencies]}

    def arguments(start):
        return [start, build, *menu_source_args(fixtures, 2), "walk-control"]

    original = {
        start: run_once(base, start, [lua, driver, runtime, *arguments(start)], {**signature, "origin": start})
        for start in states
    }
    cases = (
        ("ring-walk-publications", "", "", ""),
        ("ring-walk-missing-first", "publication\tLS\tcompare\tfirst\tLSAR\tLSAR\t1\n", "",
         "lacks a matching first publication"),
        ("ring-walk-wrong-settled", "publication\tLS\tcompare\tsettled\tLSAR\tLSAR\t1\n",
         "publication\tLS\tcompare\tsettled\tLS\tLS\t1\n", "Settled display disagrees with walk destination LSAR"),
    )
    results = []
    for name, before, after, fault in cases:
        directory = out / name
        if any(record["exit"] for record, _ in original.values()):
            results.append({"case": name, "exit": 1, "detected_as_expected": False, "problem": "Native source replay failed"})
            continue

        def replay(directory, receipt, start, _arguments, _key):
            record, raw = original[start]
            transcript = raw.read_text(encoding="utf-8")
            if fault and start == "LS":
                if transcript.count(before) != 1:
                    raise ValueError(f"The pinned ring walk control {name} does not target one publication")
                transcript = transcript.replace(before, after, 1)
            log = directory / f"{receipt}.log"
            write_text(log, transcript)
            return record, log

        report = transition_ledger(directory, lua, runtime, signature, driver, states, actions, arguments,
                                   publications_required=True, replay=replay, walk_pairs=True)
        remaining = json.loads((directory / "outstanding.json").read_text(encoding="utf-8"))
        if fault:
            detected = (not report["complete"] and report["invalid_source_logs"] == 1
                        and report["ordered_pairs_checked"] == report["direct_checked"] == 2
                        and remaining["pairs"] == [["LS", "LS"], ["LS", "LSAR"]]
                        and fault in remaining["invalid_source_logs"].get("LS", {}).get("reason", ""))
        else:
            detected = report["complete"] and report["ordered_pairs_checked"] == report["direct_checked"] == 4
        results.append({"case": name, "exit": 0 if report["complete"] else 1, "detected_as_expected": detected,
                        "report": report, "source_logs": {start: digest(log) for start, (_, log) in original.items()}})
    return results


def native_slot_escape_controls(out, lua, runtime, inputs):
    callers = slot_menu_fixture(inputs)
    if not callers:
        return [{"case": name, "exit": None, "detected_as_expected": False, "blocked": "Pinned native Escape sources are missing"}
                for name in ("native-slot-escape", "register-shared-slot-escape", "lose-native-slot-escape")]
    placement = '    overlay:Hide()\n    self.slotPickerOverlay = overlay\n'
    registered = mutation_copy(runtime, out, "register-shared-slot-escape", "UI.lua", [(
        placement,
        '    if BigBiSList.isForever then\n'
        '        RegisterGameMenuEscHandler(GameMenuEscPriority.Menu, function()\n'
        '            if not overlay:IsVisible() then return end\n'
        '            self:SetSlotPickerOpen(false)\n'
        '            return true\n'
        '        end)\n'
        '    end\n' + placement,
    )])
    lost = mutation_copy(runtime, out, "lose-native-slot-escape", "UI.lua", [(
        "    if overlay.menuStyle and not overlay.menu and not self:OpenSlotPickerMenu(overlay) then\n",
        "    if false then\n",
    )])
    driver = ROOT / "tests/replay_forever_available_now.lua"
    key = {**inputs, "driver": digest(driver), "model": digest(NATIVE_SLOT_ESCAPE),
           "native_driver": digest(NATIVE_ESCAPE_DRIVER), "client_callers": [digest(path) for path in callers]}
    cases = []
    for name, target, fault in (
        ("native-slot-escape", runtime, None),
        ("register-shared-slot-escape", registered, "Opening the slot picker changed Blizzard's shared Escape dispatcher"),
        ("lose-native-slot-escape", lost, "The first Escape did not dismiss only the picker while a cast was active"),
    ):
        record, output = run_once(out, name, [lua, driver, target.as_posix(), "Protection", "slot-picker-escape"],
                                  {**key, "runtime": digest(target / "UI.lua"), "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        cases.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    return cases


def guide_reference_controls(out, lua, runtime, inputs):
    expected = "The Guide displayed the other equipped ring"
    wrong = mutation_copy(runtime, out, "guide-first-ring-reference", "UI.lua", [(
        "        self.levelingSlotReference = {slotKey = data.slotKey, character = BigBiSList:GetCharacterDB()}\n",
        "        self.levelingSlotReference = {slotKey = data.slotKey == \"Finger1\" and \"Finger0\" or data.slotKey, character = BigBiSList:GetCharacterDB()}\n",
    )])
    key = {**inputs, "driver": digest(GUIDE_REFERENCE), "fixtures": [digest(path) for path in guide_reference_fixtures(inputs)]}
    controls = []
    for name, target, fault in (("guide-reference", runtime, None), ("guide-first-ring-reference", wrong, expected)):
        record, output = run_once(out, name, [lua, GUIDE_REFERENCE, target, "G"],
                                  {**key, "fault": fault, "runtime_ui": digest(target / "UI.lua")})
        passed = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        controls.append({"case": name, "exit": record["exit"], "detected_as_expected": passed})
    return controls


def wishlist_storage_controls(out, lua, runtime, inputs):
    fixtures = wishlist_storage_fixtures(inputs)
    if not fixtures:
        return []
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    stale = mutation_copy(runtime, out, "show-stale-wishlist-storage", "UI.lua", [(
        '        if navigationChanged or talentsChanged or wishlistOwnershipChanged then\n',
        '        if navigationChanged or talentsChanged then\n',
    )])
    delayed = mutation_copy(runtime, out, "delay-unchanged-wishlist-return", "UI.lua", [(
        '    self:ScheduleRefresh(nil, "settings-return")\n',
        '    C_Timer.After(1 / 40, function() self:ScheduleRefresh(nil, "settings-return") end)\n',
    )])
    missing_progress = mutation_copy(runtime, out, "lose-wishlist-list-progress", "UI.lua", [(
        '            self.resultCountText:SetText("Finishing display")\n',
        '            self.resultCountText:SetText("")\n',
    )])
    key = {**inputs, "driver": digest(WISHLIST_STORAGE), "fixtures": [digest(path) for path in fixtures]}
    cases = (
        ("wishlist-storage-return", "storage-return", runtime, None),
        ("show-stale-wishlist-storage", "storage-return", stale, "A confirmed inventory change returned a stale Wishlist draw"),
        ("delay-unchanged-wishlist-return", "storage-return", delayed, "Ta10/back produced a wrong first display: pending"),
        ("wishlist-list-progress", "storage-list-handoff", runtime, None),
        ("lose-wishlist-list-progress", "storage-list-handoff", missing_progress,
         "Ma1/list produced a wrong first display: L/Item,Wowhead,For you,Where to go,Owned/ expected L/"),
    )
    results = []
    for label, route, target, expected in cases:
        args = [pin, route, build]
        receipt, log = run_once(out, label, [lua, WISHLIST_STORAGE, target, *args],
                                {**key, "args": args, "fault": expected, "runtime_ui": digest(target / "UI.lua")})
        passed = receipt["exit"] == 0 if not expected else receipt["exit"] != 0 and expected in log.read_text(encoding="utf-8")
        results.append({"case": label, "exit": receipt["exit"], "detected_as_expected": passed})
    return results


def auction_workspace_controls(out, lua, runtime, inputs, pin, build, callers):
    delayed = mutation_copy(runtime, out, "delay-auction-settings", "Core.lua", [(
        "            BigBiSList.UI:OpenSettings()\n",
        "            C_Timer.After(1/40, function() BigBiSList.UI:OpenSettings() end)\n",
    )])
    args = [pin, build, "A1L", "workspaces-direct", str(AUCTION_WORKSPACES)]
    key = {**inputs, "script": digest(NATIVE_AUCTION_ROUTES), "model": digest(AUCTION_WORKSPACES),
           "fixtures": [digest(path) for path in (*callers, NATIVE_TOOLTIP_DRIVER)], "args": args}
    cases = (("auction-settings-first-draw", runtime, None),
             ("delay-auction-settings", delayed, "A1L/settings first draw showed the wrong workspace"))
    results = []
    for label, target, error in cases:
        receipt, log = run_once(out, label, [lua, NATIVE_AUCTION_ROUTES, target, *args],
                                {**key, "fault": error, "runtime_core": digest(target / "Core.lua")})
        passed = receipt["exit"] == 0 if not error else receipt["exit"] != 0 and error in log.read_text(encoding="utf-8")
        results.append({"case": label, "exit": receipt["exit"], "detected_as_expected": passed})
    return results


def guide_menu_and_carried_variant_controls(out, lua, runtime, inputs):
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    menu_callers = ammo_compare_fixtures(inputs)
    variant_callers = carried_variant_fixtures(inputs)
    gear = ROOT / "tests/fixtures/forever_ret59_gear.lua"
    wrong_roll = mutation_copy(runtime, out, "claim-unresolved-roll", "UI.lua", [(
        "if not variantId and itemLink and BigBiSList.ForeverGearRating and not BigBiSList.ForeverGearRating:IsUnresolvedVariant(itemId) then",
        "if not variantId and itemLink and BigBiSList.ForeverGearRating then",
    )])
    cases = [
        ("carried-variant-recovery", CARRIED_VARIANT, runtime, [build], variant_callers, None),
        ("claim-unresolved-roll", CARRIED_VARIANT, wrong_roll, [build], variant_callers,
         "An unresolved roll became an owned exact variant"),
    ]
    if menu_callers:
        no_compare = mutation_copy(runtime, out, "omit-guide-compare", "UI.lua", [(
            '            and (mode ~= "leveling" or BigBiSList.ForeverGearRating) then\n',
            '            and mode ~= "leveling" then\n',
        )])
        arguments = [*menu_source_args(menu_callers, 2), build]
        cases.extend((("guide-item-menu", GUIDE_ITEM_MENU, runtime, arguments, (*menu_callers, DROPDOWN_DRIVER), None),
                      ("omit-guide-compare", GUIDE_ITEM_MENU, no_compare, arguments, (*menu_callers, DROPDOWN_DRIVER),
                       "The pinned leveling row menu omitted Compare slot")))
    results = []
    for name, driver, target, args, callers, failure in cases:
        key = {**inputs, "driver": digest(driver), "args": args, "fault": failure, "runtime_ui": digest(target / "UI.lua"),
               "fixtures": [digest(path) for path in (*callers, gear, ROOT / "tests/lua_ui_harness.lua")]}
        record, log = run_once(out, name, [lua, driver, target, *args], key)
        observed = record["exit"] == 0 if not failure else record["exit"] != 0 and failure in log.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": observed})
    return results


def wishlist_controls(out, lua, runtime, inputs):
    script = ROOT / "tests/replay_forever_available_now.lua"
    wishlist = wishlist_args(inputs, "list--")
    stale_star = mutation_copy(runtime, out, "stale-wishlist-star", "UI.lua", [(
        "    if wishlistItemId then self:RefreshVisibleWishlistItem(wishlistItemId) end\n", "",
    )])
    missing_browse = mutation_copy(runtime, out, "lost-wishlist-browse", "UI.lua", [(
        'if tab == "Wishlist" then actions[#actions+1] = { "Browse items",',
        'if tab == "Wishlist" then actions[#actions+1] = { "Discarded action",',
    )])
    stale_settings_star = mutation_copy(runtime, out, "stale-settings-wishlist-star", "UI.lua", [(
        "button:IsShown() and self:IsCurrentRenderFrame(frame, retained)",
        "button:IsVisible() and self:IsCurrentRenderFrame(frame)",
    )])
    stale_settings_membership = mutation_copy(runtime, out, "stale-settings-wishlist-membership", "UI.lua", [(
        '    if retained and self.settingsReturnTab == "Wishlist" then self.contentPanel:Hide() end\n', "",
    )])
    probes = (
        ("wishlist-actions", runtime, wishlist, None),
        ("stale-wishlist-star", stale_star, wishlist, "The visible Wishlist star stayed stale after the action"),
        ("lost-wishlist-browse", missing_browse, wishlist, "The empty Wishlist lost its message or Browse items control"),
        ("settings-wishlist-star", runtime, [*wishlist, "settings-star"], None),
        ("settings-wishlist-known-empty", runtime, [*wishlist, "settings-empty"], None),
        ("settings-wishlist-membership", runtime, [*wishlist, "settings-membership"], None),
        ("stale-settings-wishlist-star", stale_settings_star, [*wishlist, "settings-star"],
         "The visible Wishlist star disagreed with the saved item"),
        ("stale-settings-wishlist-membership", stale_settings_membership, [*wishlist, "settings-membership"],
         "The populated table was missing from wishlist"),
    )
    key = {**inputs, "driver": digest(script), "model": digest(WISHLIST),
           "fixtures": [digest(path) for path in wishlist_fixtures(inputs)]}
    results = []
    for name, target, arguments, fault in probes:
        record, output = run_once(out, name, [lua, script, target, *arguments],
                                  {**key, "args": arguments, "fault": fault, "runtime_ui": digest(target / "UI.lua")})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    return results


def guide_seller_search_controls(out, lua, runtime, inputs, callers, build):
    search_source = str(callers[0]) if callers else "-"
    stale = mutation_copy(runtime, out, "leave-retired-guide-details", "UI.lua", [(
        "    self:ClearSelectedRow()\n    if BigBiSList.isForever and self:IsInspectorVisible() then\n"
        "        self:RefreshDetails()\n    end\nend\n\nfunction UI:RenderListModel(model)",
        "    self:ClearSelectedRow()\nend\n\nfunction UI:RenderListModel(model)",
    )])
    late = mutation_copy(runtime, out, "leave-retired-guide-details-without-geometry", "UI.lua", [(
        "        if BigBiSList.isForever and not itemId and self.detailsWidgetUse and self.detailsWidgetUse.identity then\n"
        "            self:BeginDetailsRender()\n        end\n",
        "",
    )])
    failure = "A retired Guide selection left its item, sellers or Compare visible"
    results = []
    for name, target, geometry, fault in (
        ("guide-seller-search", runtime, "normal", None),
        ("guide-seller-geometry", runtime, "missing-geometry", None),
        ("leave-retired-guide-details", stale, "normal", failure),
        ("leave-retired-guide-details-without-geometry", late, "missing-geometry", failure),
    ):
        args = [build, search_source, geometry]
        key = {**inputs, "driver": digest(GUIDE_SELLER_SEARCH), "args": args, "fault": fault,
               "client_callers": [digest(path) for path in callers], "ui": digest(target / "UI.lua")}
        record, output = run_once(out, name, [lua, GUIDE_SELLER_SEARCH, target, *args], key)
        seen = output.read_text(encoding="utf-8")
        if fault is None:
            matched = {line.rsplit("\t", 1)[-1] for line in seen.splitlines()
                       if line.startswith("seller-search-first-matching\t")}
            passed = record["exit"] == 0 and matched == {"2529", "empty"}
        else:
            passed = record["exit"] != 0 and fault in seen
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": passed})
    return results


def reported_seller_controls(out, lua, runtime, inputs, args, fixtures):
    omitted = mutation_copy(runtime, out, "hide-reported-seller-cost", "DetailsSources.lua", [(
        '            routeText:SetText(entry.text or "")\n',
        '            local display = entry.text or ""\n'
        '            if sectionKey:match(":reported%-sellers$") then\n'
        '                display = display:gsub("\\nCost: Unavailable in committed source data", "")\n'
        '            end\n'
        '            routeText:SetText(display)\n',
    )])
    key = {**inputs, "driver": digest(REPORTED_SELLERS), "args": args,
           "fixtures": [digest(path) for path in fixtures]}
    result = []
    for name, target in (("reported-sellers", runtime), ("hide-reported-seller-cost", omitted)):
        record, output = run_once(out, name, [lua, REPORTED_SELLERS, target, *args],
                                  {**key, "source_routes": digest(target / "DetailsSources.lua")})
        log = output.read_text(encoding="utf-8")
        if target == runtime:
            detected = record["exit"] == 0 and "reported-sellers-pass\t27" in log
        else:
            first_draw = [line.split("\t") for line in log.splitlines()
                          if line.startswith("reported-display\t226969\texpandSellers\tfirst\t")]
            missing_line = r"\nCost: Unavailable in committed source data"
            detected = (record["exit"] not in (0, 124) and "Wrong reported seller publication in expandSellers" in log
                        and len(first_draw) == 1 and missing_line in first_draw[0][-2]
                        and first_draw[0][-2].replace(missing_line, "") == first_draw[0][-1])
        result.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    return result


def wishlist_compare_settings_inputs(inputs):
    dropdown = dropdown_mouse_fixtures(inputs)
    scroll = viewport_scroll_fixtures(inputs)
    chat = native_chat_fixtures(inputs)
    if len(dropdown) != 2 or len(scroll) != 3 or len(chat) != 4:
        return (), ()
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    arguments = (build, pin, *map(str, dropdown))
    fixtures = (*dropdown, *scroll, *chat, DROPDOWN_DRIVER, NATIVE_CHAT, TRANSITION_WALK,
                ROOT / "tests/fixtures/forever_ret59_gear.lua")
    return arguments, fixtures


def wishlist_compare_settings_controls(out, lua, runtime, inputs):
    arguments, fixtures = wishlist_compare_settings_inputs(inputs)
    if not arguments:
        return []
    lost_focus = mutation_copy(runtime, out, "consume-hidden-wishlist-focus", "ComparisonUI.lua", [(
        "    local comparisonVisible = self:ApplySlotComparisonLayout() and not state.detailsOpen\n"
        "    if comparisonVisible and state.compact and state.focusKey and not state.focusApplied then",
        "    self:ApplySlotComparisonLayout()\n"
        "    if state.compact and state.focusKey and not state.focusApplied then",
    )])
    lost_scroll = mutation_copy(runtime, out, "discard-wishlist-comparison-scroll", "ComparisonUI.lua", [(
        "    -- Settings can temporarily enlarge the hidden viewport and clamp its native scroll.\n"
        "    local offset = math.min(state.scroll or 0, self.comparisonScroll:GetVerticalScrollRange())\n"
        "    if offset ~= self.comparisonScroll:GetVerticalScroll() then self.comparisonScroll:SetVerticalScroll(offset) end\n",
        "",
    )])
    results = []
    for name, target, route, expected, fault in (
        ("queued-wishlist-comparison", runtime, "queued", "queued-wishlist-comparison\tpass", None),
        ("consume-hidden-wishlist-focus", lost_focus, "queued", None, "consumed its ready focus under Settings"),
        ("manual-wishlist-comparison-scroll", runtime, "slider", "manual-wishlist-comparison-scroll\tpass", None),
        ("discard-wishlist-comparison-scroll", lost_scroll, "slider", None, "lost its viewport on the visible draw"),
    ):
        driver_args = (*arguments, route)
        key = {**inputs, "driver": digest(WISHLIST_COMPARE_SETTINGS), "fixtures": [digest(path) for path in fixtures],
               "args": driver_args, "comparison": digest(target / "ComparisonUI.lua"), "fault": fault}
        record, log = run_once(out, name, [lua, WISHLIST_COMPARE_SETTINGS, target, *driver_args], key)
        output = log.read_text(encoding="utf-8")
        detected = (record["exit"] == 0 and expected in output if fault is None
                    else record["exit"] not in (0, 124) and fault in output)
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    return results


WISHLIST_ACQUISITION_ROUTE = (
    "drawer,source,crafted,settings,back,otherTab,otherTab,zone,clearZone,outside,"
    "removeCrafted,zone,stratholme,otherTab,otherTab,clearAll"
)


def wishlist_acquisition_inputs(inputs, out):
    facet = facet_route_fixtures(inputs)
    chat = native_chat_fixtures(inputs)
    appearance = pinned_ui_fixture(inputs, "Blizzard_APIDocumentationGenerated/ItemDocumentation.lua")
    if not facet or not chat or not appearance:
        return (), ()
    routes = out / "wishlist-acquisition-routes.tsv"
    write_text(routes, wishlist_acquisition.model_text())
    pin = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    fixtures = (*facet, *chat, *appearance, DROPDOWN_DRIVER, NATIVE_CHAT, TRANSITION_WALK, routes,
                Path(wishlist_acquisition.__file__), ROOT / "tests/fixtures/forever_ret59_gear.lua",
                ROOT / "data/canonical/forever/items.json", ROOT / "data/canonical/forever/published_gear.json")
    return (str(pin), build, str(routes)), fixtures


def wishlist_acquisition_controls(out, lua, runtime, inputs):
    arguments, fixtures = wishlist_acquisition_inputs(inputs, out)
    if not arguments:
        return [{"case": "wishlist-acquisition-publications", "exit": None, "detected_as_expected": False}]
    hide = '        self.contentListLayer:Hide()\n        if self.emptyLabel:IsShown() then\n'
    delayed = mutation_copy(runtime, out, "one-stale-wishlist-facet-draw", "UI.lua", [(
        hide, '        C_Timer.After(1 / 40, function() self.contentListLayer:Hide() end)\n'
              '        if self.emptyLabel:IsShown() then\n',
    )])
    stale = mutation_copy(runtime, out, "wishlist-stale-rows-under-progress", "UI.lua", [(
        hide, '        if self.emptyLabel:IsShown() then\n',
    )])
    failed = mutation_copy(runtime, out, "failed-wishlist-facet-request", "UI.lua", [(
        'function UI:BuildWishlistModel(selection, filters, target, request)\n',
        'function UI:BuildWishlistModel(selection, filters, target, request)\n'
        '    if filters.sourceTypes and filters.sourceTypes.crafted then error("Controlled Wishlist request failure") end\n',
    )])
    craft = "drawer,source,crafted"
    assertion = "Finishing display exposed rows from the previous filter"
    cases = (
        ("wishlist-acquisition-publications", runtime, WISHLIST_ACQUISITION_ROUTE, (), None),
        ("wishlist-clear-selected-source", runtime, craft + ",clearSource", (), None),
        ("one-stale-wishlist-facet-draw", delayed, craft, (), assertion),
        ("wishlist-stale-rows-under-progress", stale, craft, (), assertion),
        ("wishlist-facet-failure-and-recovery", failed, craft + ",clearSource", ("failed-request",), None),
    )
    results = []
    for name, target, route, mode, fault in cases:
        key = {**inputs, "driver": digest(WISHLIST_ACQUISITION), "harness": digest(ROOT / "tests/lua_ui_harness.lua"),
               "fixtures": {path.name: digest(path) for path in fixtures}, "fault": fault,
               "ui": digest(target / "UI.lua"), "route": route, "mode": mode}
        record, log = run_once(out, name, [lua, WISHLIST_ACQUISITION, target, *arguments, "W00", route, *mode], key)
        transcript = log.read_text(encoding="utf-8")
        detected = record["exit"] == 0 if fault is None else record["exit"] not in (0, 124) and fault in transcript
        case = {"case": name, "exit": record["exit"], "detected_as_expected": detected}
        if detected and not fault and not mode:
            try:
                wishlist_acquisition.check_publications(transcript.splitlines())
            except ValueError as error:
                case["detected_as_expected"], case["publication_error"] = False, str(error)
        results.append(case)
    return results


def wishlist_sort_inputs(inputs):
    dropdown, chat = dropdown_mouse_fixtures(inputs), native_chat_fixtures(inputs)
    if len(dropdown) != 2 or len(chat) != 4:
        return (), ()
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    fixtures = (*dropdown, *chat, DROPDOWN_DRIVER, NATIVE_CHAT, TRANSITION_WALK,
                ROOT / "tests/fixtures/forever_ret59_gear.lua", ROOT / "tests/fixtures/forever_level56_gear.lua")
    return (pin, build), fixtures


def wishlist_sort_ownership_inputs(inputs):
    storage_fixtures, chat = wishlist_storage_fixtures(inputs), native_chat_fixtures(inputs)
    native_files = {"ContainerDocumentation.lua", "ContainerFrame.lua", "ContainerFrame.xml",
                    "UIDropDownMenu.lua", "EventImplementation.lua"}
    if len(chat) != 4 or not native_files <= {path.name for path in storage_fixtures}:
        return (), ()
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    return (pin, build), (*storage_fixtures, *chat, NATIVE_CHAT)


def wishlist_sort_controls(out, lua, runtime, inputs):
    arguments, fixtures = wishlist_sort_inputs(inputs)
    if not arguments:
        return []
    reverse = mutation_copy(runtime, out, "reverse-wishlist-item-sort", "UI.lua", [(
        "        local bValue = self:GetDisplaySortValue(b, sortKey, mode, target)\n"
        "        if aValue ~= bValue then\n            if direction == \"desc\" then\n                return aValue > bValue",
        "        local bValue = self:GetDisplaySortValue(b, sortKey, mode, target)\n"
        "        if aValue ~= bValue then\n            if direction == \"desc\" then\n"
        "                if mode == \"wishlist\" and sortKey == \"item\" then return aValue < bValue end\n"
        "                return aValue > bValue",
    )])
    stale = mutation_copy(runtime, out, "leave-wishlist-order-pending", "UI.lua", [(
        "    if sortKey == \"__asc\" or sortKey == \"__desc\" then\n"
        "        state.sortDirection = sortKey:sub(3)\n"
        "        self:RefreshListChoice(\"sort\", \"presentation\"); return\n    end",
        "    if sortKey == \"__asc\" or sortKey == \"__desc\" then\n"
        "        state.sortDirection = sortKey:sub(3)\n"
        "        C_Timer.After(0.05, function() self:RefreshListChoice(\"sort\", \"presentation\") end); return\n    end",
    )])
    results = []
    for name, target, origin, fault in (
        ("wishlist-sort-publications", runtime, "W/priority/asc", None),
        ("reverse-wishlist-item-sort", reverse, "M/item/asc", "Wishlist sorted rows disagree with the chosen order: W/item/desc"),
        ("leave-wishlist-order-pending", stale, "M/priority/asc", "Wishlist sorted rows disagree with the chosen order: W/priority/desc"),
    ):
        driver_args = (*arguments, origin)
        key = {**inputs, "driver": digest(WISHLIST_SORT), "fixtures": [digest(path) for path in fixtures],
               "args": driver_args, "runtime_ui": digest(target / "UI.lua"), "fault": fault}
        record, log = run_once(out, name, [lua, WISHLIST_SORT, target, *driver_args], key)
        output = log.read_text(encoding="utf-8")
        ok = (record["exit"] == 0 and f"model\tpair\t{origin}\t" in output if fault is None
              else record["exit"] not in (0, 124) and fault in output)
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": ok})
    return results


def wishlist_sort_ownership_controls(out, lua, runtime, inputs):
    arguments, fixtures = wishlist_sort_ownership_inputs(inputs)
    if not arguments:
        return []
    stale = mutation_copy(runtime, out, "stale-ownership-sorted-return", "UI.lua", [(
        "        if navigationChanged or talentsChanged or wishlistOwnershipChanged then\n",
        "        if navigationChanged or talentsChanged then\n",
    )])
    unsorted = mutation_copy(runtime, out, "discard-wishlist-ownership-sort", "UI.lua", [(
        'return order[self:GetRowOwnershipState(row) or "missing"] or 0',
        'return mode == "wishlist" and 0 or order[self:GetRowOwnershipState(row) or "missing"] or 0',
    )])
    cases = (
        ("wishlist-sort-ownership", runtime, None, "Native Wishlist ownership and sort controls passed"),
        ("stale-ownership-sorted-return", stale, "S/O/a/0/1/back first",
         "got W/O/a/18718:Missing,22253:Missing,22334:Bags"),
        ("discard-wishlist-ownership-sort", unsorted, "W/O/a/0/0/take",
         "got W/O/a/22334:Bags,18718:Missing,22253:Missing"),
    )
    key = {**inputs, "driver": digest(WISHLIST_SORT_OWNERSHIP),
           "fixtures": {path.name: digest(path) for path in fixtures}}
    results = []
    for name, target, fault, witness in cases:
        receipt, log = run_once(out, name, [lua, WISHLIST_SORT_OWNERSHIP, target, *arguments, "focused"],
                                {**key, "runtime_ui": digest(target / "UI.lua"), "fault": fault})
        trace = log.read_text(encoding="utf-8")
        detected = (witness in trace and (receipt["exit"] == 0 if fault is None else
                    receipt["exit"] not in (0, 124) and fault in trace))
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": detected})
    return results


def wishlist_inspector_fixtures(inputs):
    scroll, chat = viewport_scroll_fixtures(inputs), native_chat_fixtures(inputs)
    if len(scroll) != 3 or len(chat) != 4:
        return ()
    return (*scroll, *chat, NATIVE_CHAT, ROOT / "tests/fixtures/forever_ret59_gear.lua")


def ring_inspector_inputs(inputs):
    inspector = wishlist_inspector_fixtures(inputs)
    callers = facet_route_fixtures(inputs)
    if not inspector or len(callers) != 4:
        return None, ()
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    dropdown, mouse, menu_xml, mouse_event = map(str, callers)

    def arguments(scenario):
        history, reference, purpose, scope, search = scenario
        return [build, pin, history, dropdown, mouse, reference, purpose, scope, search, menu_xml, mouse_event]

    return arguments, (*inspector, *callers, DROPDOWN_DRIVER, RING_INSPECTOR_BRIDGE, ROOT / "tests/lua_ui_harness.lua")


def ring_inspector_controls(out, lua, runtime, inputs):
    build_args, fixtures = ring_inspector_inputs(inputs)
    if build_args is None:
        return [{"case": "ring-inspector", "exit": None, "detected_as_expected": False,
                 "blocked": "Pinned menu, chat and Details scroll sources are missing"}]
    forget = mutation_copy(runtime, out, "forget-deferred-ring-inspector", "UI.lua", [(
        "            self.deferredEndgameSelection = { contextKey = contextKey,\n"
        "                selectedRowKey = navigation.selectedRowKey, detailsScroll = navigation.detailsScroll }\n",
        "            self.deferredEndgameSelection = nil\n",
    )])
    premature_empty = mutation_copy(runtime, out, "show-false-empty-ring-search", "ForeverBrowse.lua", [(
        '            local message = searchNotice or available and (status or "No available upgrades match your filters.")\n',
        '            local message = searchState == "pending" and "No matching equipment."\n'
        '                or searchNotice or available and (status or "No available upgrades match your filters.")\n',
    )])
    repaint = mutation_copy(runtime, out, "repaint-departed-ring-comparison", "ComparisonUI.lua", [(
        "    if leavingWorkspace then return true end\n", "",
    )])
    cases = [(f"ring-inspector-{name}", runtime, args, None) for name, args in RING_INSPECTOR_CASES]
    scenarios = dict(RING_INSPECTOR_CASES)
    cases.extend((
        ("forget-deferred-ring-inspector", forget, scenarios["previous-purpose"],
         "restore remembered Survival Details 1 drew a selected Band row without the remembered Details and Compare"),
        ("show-false-empty-ring-search", premature_empty, scenarios["pending-search"],
         "claimed terminal empty results while catalog search was pending"),
        ("repaint-departed-ring-comparison", repaint, scenarios["previous-purpose"],
         "Unchanged remembered By Slot inputs repeated scoring"),
    ))
    key = {**inputs, "driver": digest(WISHLIST_INSPECTOR), "fixtures": {path.name: digest(path) for path in fixtures}}
    results = []
    for name, target, scenario, fault in cases:
        args = build_args(scenario)
        runtime_files = [digest(target / member) for member in ("UI.lua", "ForeverBrowse.lua", "ComparisonUI.lua")]
        receipt, output = run_once(out, name, [lua, WISHLIST_INSPECTOR, target, *args],
                                   {**key, "args": args, "fault": fault, "runtime": runtime_files})
        witnessed = output.read_text(encoding="utf-8")
        detected = (receipt["exit"] == 0 and "bridge-pass\t" in witnessed if fault is None else
                    receipt["exit"] not in (0, 124) and fault in witnessed)
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": detected})
    return results


def ring_history_inputs(inputs, directory):
    inspector = wishlist_inspector_fixtures(inputs)
    menu = facet_route_fixtures(inputs)
    if not inspector or len(menu) != 4:
        return None, ()
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    pin = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()
    routes = directory / "remembered-ring-routes.tsv"
    write_text(routes, ring_history.model_text())

    def arguments(mode):
        return [build, pin.as_posix(), "remembered-purposes", routes.as_posix(), mode, *map(str, menu[:2])]

    return arguments, (*inspector, *menu, DROPDOWN_DRIVER, TRANSITION_WALK, routes, Path(ring_history.__file__))


def ring_history_controls(out, lua, runtime, inputs):
    arguments, fixtures = ring_history_inputs(inputs, out)
    if not arguments:
        return [{"case": "ring-history-return", "exit": None, "detected_as_expected": False,
                 "blocked": "Pinned dropdown, chat and scroll sources are missing"}]
    reset = mutation_copy(runtime, out, "forget-remembered-ring-purpose", "ComparisonUI.lua", [(
        "        self.pendingNavigation = {restore = true}\n",
        "        self.pendingNavigation = nil\n",
    )])
    stale = mutation_copy(runtime, out, "repaint-previous-ring-purpose", "ComparisonUI.lua", [(
        "        self.contentListLayer:Hide()\n",
        "",
    )])
    cases = [(f"ring-history-{mode}", runtime, mode, None) for mode in RING_HISTORY_CONTROLS]
    cases.extend((
        ("forget-remembered-ring-purpose", reset, "return", "The selected workspace row had no corresponding visible Details for BDS"),
        ("repaint-previous-ring-purpose", stale, "delayed", "Ring Compare Back displayed the earlier purpose table"),
    ))
    key = {**inputs, "driver": digest(OPEN_INSPECTOR_ROUTES),
           "fixtures": {path.name: digest(path) for path in fixtures}}
    results = []
    for name, target, mode, fault in cases:
        record, output = run_once(out, name, [lua, OPEN_INSPECTOR_ROUTES, target, *arguments(mode)],
                                  {**key, "mode": mode, "fault": fault, "comparison": digest(target / "ComparisonUI.lua")})
        lines = output.read_text(encoding="utf-8").splitlines()
        first = "BDS-pending" if mode == "delayed" else "BDS"
        witness = f"ring-purpose-return\t{mode}\t{first}\tBDS\t0"
        confirmed = (record["exit"] == 0 and witness in lines if fault is None else
                     record["exit"] not in (0, 124) and any(fault in line for line in lines))
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": confirmed})
    obsolete = mutation_copy(runtime, out, "obsolete-wishlist-header-on-return", "UI.lua", [(
        '        local changingList = self.lastWorkspaceTab == "By Slot" and tabName == "Wishlist"\n',
        '        local changingList = false\n',
    )])
    switches = [
        (f"ring-wishlist-{mode}-{origin}", runtime, origin, mode, False)
        for origin in RING_WISHLIST_RETURN_ORIGINS
        for mode in ("tab-return", "held-tab-return")
    ]
    switches.extend((
        ("ring-wishlist-warm-tab-return", runtime, "WXSAR", "warm-tab-return", False),
        ("obsolete-wishlist-header-on-return", obsolete, "WXSAR", "held-tab-return", True),
    ))
    for name, target, origin, mode, fault in switches:
        record, output = run_once(out, name, [lua, OPEN_INSPECTOR_ROUTES, target, *arguments(origin), mode],
                                  {**key, "mode": mode, "origin": origin, "fault": fault, "ui": digest(target / "UI.lua")})
        lines = output.read_text(encoding="utf-8").splitlines()
        destination = "WD" + origin[2]
        first = destination + "-pending" if mode == "held-tab-return" else destination
        witness = f"ring-wishlist-tab-return\t{origin}\t{mode}\t{first}\t{destination}"
        confirmed = (record["exit"] == 0 and witness in lines if not fault else
                     record["exit"] not in (0, 124) and any("The selected workspace drew an obsolete header" in line for line in lines))
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": confirmed})
    return results


def wishlist_inspector_controls(out, lua, runtime, inputs):
    fixtures = wishlist_inspector_fixtures(inputs)
    if not fixtures:
        return [{"case": "wishlist-inspector", "exit": None, "detected_as_expected": False,
                 "blocked": "Pinned chat and Details scroll sources are missing"}]
    delayed = mutation_copy(runtime, out, "wishlist-inspector-delayed-details", "UI.lua", [(
        "            if prepared and self.selectedItemId and self:IsInspectorVisible() then\n"
        "                -- A staged list can publish after the workspace refresh has finished.\n"
        "                self:RefreshDetails(self.selectedItemId, self.selectedItemData, self.selectedItemMode)\n"
        "            end\n", "",
    )])
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    cases = (
        ("wishlist-inspector-remembered", runtime, "memory", None),
        ("wishlist-inspector-empty", runtime, "empty", None),
        ("wishlist-inspector-delayed-details", delayed, "memory", "switch to By Slot 1 drew a selected Band row"),
    )
    results = []
    key = {**inputs, "driver": digest(WISHLIST_INSPECTOR), "fixtures": {path.name: digest(path) for path in fixtures}}
    for name, target, scenario, fault in cases:
        receipt, log = run_once(out, name, [lua, WISHLIST_INSPECTOR, target, build, pin, scenario],
                                {**key, "scenario": scenario, "fault": fault, "ui": digest(target / "UI.lua")})
        lines = log.read_text(encoding="utf-8").splitlines()
        completed = any(line.startswith(f"result\t{scenario}\t{build}\t")
                        and line.endswith("\tloadout scores\t0") for line in lines)
        passed = (receipt["exit"] == 0 and completed if fault is None else
                  receipt["exit"] not in (0, 124) and any(fault in line for line in lines))
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": passed})
    return results


def wishlist_ring_inputs(inputs, directory):
    dropdown, chat = dropdown_mouse_fixtures(inputs), native_chat_fixtures(inputs)
    if len(dropdown) != 2 or len(chat) != 4:
        return (), ()
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    pin = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()
    model = directory / "wishlist-ring-routes.tsv"
    write_text(model, wishlist_ring.model_text())
    fixtures = (*dropdown, *chat, DROPDOWN_DRIVER, NATIVE_CHAT, TRANSITION_WALK, model,
                ROOT / "tests/fixtures/forever_ret59_gear.lua", ROOT / "tools/forever_wishlist_ring_model.py")
    return (build, str(pin), *map(str, dropdown), str(model)), fixtures


def wishlist_ring_controls(out, lua, runtime, inputs):
    arguments, fixtures = wishlist_ring_inputs(inputs, out)
    if not arguments:
        return []
    stale = mutation_copy(runtime, out, "wishlist-ring-outgoing-table", "UI.lua", [(
        '            self.contentListLayer:Hide()\n'
        '            self:SetStickyHeaderMode(tabName == "By Slot" and "phase" or "wishlist")',
        '            self:SetStickyHeaderMode(tabName == "By Slot" and "phase" or "wishlist")',
    )])
    stranded = mutation_copy(runtime, out, "wishlist-ring-stranded-table", "UI.lua", [(
        'or not self.contentListLayer:IsShown() then\n        self:RenderListModel(model)',
        'then\n        self:RenderListModel(model)',
    )])
    empty_baseline = mutation_copy(runtime, out, "wishlist-ring-cleared-baseline", "ComparisonUI.lua", [(
        "                if not keepEquipped then state.contexts = {} end\n",
        "                state.contexts = {}\n",
    )])
    cases = [(f"wishlist-ring-{control}", runtime, control, None) for control in ("ring", "warm", "rapid", "pool")]
    cases.extend((
        ("wishlist-ring-outgoing-table", stale, "ring", "WT/list frame displayed BT-stale instead of BT"),
        ("wishlist-ring-stranded-table", stranded, "rapid", "The unchanged Wishlist did not return after its target was cancelled"),
        ("wishlist-ring-cleared-baseline", empty_baseline, "pool", "The compact Ring Compare controls displayed the wrong worn pair"),
    ))
    key = {**inputs, "fixtures": {path.name: digest(path) for path in fixtures},
           "driver": digest(WISHLIST_RING)}
    results = []
    for name, target, control, fault in cases:
        receipt, log = run_once(out, name, [lua, WISHLIST_RING, target, "BS", *arguments, control],
                                {**key, "control": control, "ui": digest(target / "UI.lua"),
                                 "compare": digest(target / "ComparisonUI.lua"), "fault": fault})
        lines = log.read_text(encoding="utf-8").splitlines()
        if fault is None:
            ok = receipt["exit"] == 0 and f"Pinned Wishlist Ring control passed\t{control}" in lines
            if ok:
                wishlist_ring.check_publications(lines)
        else:
            ok = receipt["exit"] not in (0, 124) and any(fault in line for line in lines)
        results.append({"case": name, "exit": receipt["exit"], "detected_as_expected": ok})
    return results


def guide_compare_settings_fixtures(callers):
    return (*callers, DROPDOWN_DRIVER, TRANSITION_WALK, ROOT / "tests/fixtures/forever_ret59_gear.lua",
            ROOT / "tests/fixtures/forever_level56_gear.lua")


def guide_compare_settings_controls(out, lua, runtime, inputs, build, callers):
    changed_scope = mutation_copy(runtime, out, "lose-guide-owned-scope-on-settings-return", "UI.lua", [(
        "    self.settingsSelection = nil\n    if BigBiSList.isForever and not self:IsSlotComparisonOpen() then",
        "    self.settingsSelection = nil\n    if self.slotComparison and not self.slotComparison.compact then\n"
        "        self.slotComparison.ownership = 'all'\n    end\n"
        "    if BigBiSList.isForever and not self:IsSlotComparisonOpen() then",
    )])
    delayed_scope = mutation_copy(runtime, out, "delay-guide-owned-scope-draw", "ComparisonUI.lua", [(
        "    state.ownership = scope\n    if state.compact then self:RefreshComparisonPool(true) else self:RebuildComparisonEntries() end",
        "    state.ownership = scope\n    if not state.compact then\n"
        "        C_Timer.After(1 / 60 + 0.001, function()\n"
        "            self:RebuildComparisonEntries(); self:LayoutSlotComparison()\n"
        "        end)\n        return true\n    end\n"
        "    self:RefreshComparisonPool(true)",
    )])
    fixtures = [digest(path) for path in guide_compare_settings_fixtures(callers)]
    results = []
    for name, target, origin, fault in (
        ("guide-compare-settings", runtime, "OS", None),
        ("lose-guide-owned-scope-on-settings-return", changed_scope, "OS", "state wanted O and drew A"),
        ("delay-guide-owned-scope-draw", delayed_scope, "AM", "caption showed the obsolete ownership scope"),
    ):
        args = [*menu_source_args(callers, 2), build, origin]
        key = {**inputs, "driver": digest(GUIDE_COMPARE_SETTINGS), "fixtures": fixtures, "args": args, "fault": fault,
               "ui": digest(target / "UI.lua"), "comparison": digest(target / "ComparisonUI.lua")}
        record, output = run_once(out, name, [lua, GUIDE_COMPARE_SETTINGS, target, *args], key)
        detected = record["exit"] == 0 if fault is None else record["exit"] not in (0, 124) and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected, "pinned_client": bool(callers)})
    return results


def plan28_controls(out, lua, runtime, inputs):
    driver = PLAN28_BROWSE
    callers = facet_menu_fixture(inputs)
    pinned = str(callers[0]) if callers else "-"
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    filtered_ring_walk = ("ordered-routes", "S101")
    leveling_hover = ("leveling-hover",)
    pick_loop = "        for _, row in ipairs(picks) do chosen[#chosen + 1] = row end\n"
    cases = [
        ("plan28-pre-raid", runtime, "endgame", (), None),
        ("plan28-leveling", runtime, "leveling", (), None),
        ("plan28-pre-raid-roster", runtime, "endgame", ("roster",), None),
        ("plan28-leveling-roster", runtime, "leveling", ("roster",), None),
        ("plan28-pre-raid-idle", runtime, "endgame", ("idle",), None),
        ("plan28-leveling-idle", runtime, "leveling", ("idle",), None),
        ("plan28-cold-available", runtime, "endgame", ("cold-available",), None),
        ("plan28-cold-available-open", runtime, "endgame", ("cold-available-open",), None),
        ("plan28-leveling-hover", runtime, "leveling", leveling_hover, None),
        ("plan28-leveling-fallback-ties", runtime, "leveling", ("fallback-ties",), None),
        ("plan28-filtered-rings-control", runtime, "endgame", filtered_ring_walk, None),
    ]
    for name, before, after, scenario, failure in (
        ("plan28-missing-priority",
         "        cell.stats:SetText(priorityText(row.panel))",
         '        cell.stats:SetText(selection.spec == "Fury" and "Crit" or priorityText(row.panel))',
         ("roster",), "Missing leading priority Weapon Skill 305"),
        ("plan28-score-on-cache-miss",
         '                            bucket.items[row.item_id] = true\n'
         '                            if row.published_pick then',
         '                            bucket.items[row.item_id] = true\n'
         '                            rating:GetGuideTargetVerdict(row, context, addon:GetTooltipPlayerContext(), owned)\n'
         '                            if row.published_pick then',
         (), "comparison requests"),
        ("plan28-duplicate-dungeon-slot",
         "            if not group.slots[distinctSlot] then\n",
         "            if distinctSlot then\n",
         (), "Dungeon counted a slot more than once"),
        ("plan28-lost-set-condition",
         pick_loop,
         "        for _, row in ipairs(picks) do\n"
         '            if row.name == "Soulforge Spaulders" then row.published_pick.condition = nil end\n'
         "            chosen[#chosen + 1] = row\n"
         "        end\n",
         (), "Top 3 lost Soulforge's authored set condition"),
        ("plan28-remove-first-ring",
         pick_loop,
         "        for index, row in ipairs(picks) do\n"
         '            if slot ~= "Ring" or index ~= 1 or not (filters.slots and filters.slots.Rings) then\n'
         "                chosen[#chosen + 1] = row\n"
         "            end\n"
         "        end\n",
         filtered_ring_walk, "expected Ring/19325 at position 1, got Ring/272409"),
    ):
        mutated = mutation_copy(runtime, out, name, "ForeverBrowse.lua", [(before, after)])
        cases.append((name, mutated, "endgame", scenario, failure))
    name = "plan28-leveling-hover-missing-reference"
    mutated = mutation_copy(runtime, out, name, "UI.lua", [(
        "            tooltip:AddLine(widgets:GearAdviceText(view), 0.83, 0.85, 0.88, false)\n", "",
    )])
    cases.append((name, mutated, "leveling", leveling_hover, "Leveling hover omitted the guide pick"))
    name = "plan28-stop-at-filtered-fallback-tie"
    mutated = mutation_copy(runtime, out, name, "ForeverBrowse.lua", [(
        "                        if rank and #rows == 3 then cutoff = rank end\n",
        "                        if #rows == 3 and not rank then break end\n"
        "                        if rank and #rows == 3 then cutoff = rank end\n",
    )])
    cases.append((name, mutated, "leveling", ("fallback-ties",), "A filtered fallback hid the next eligible tied pick"))
    results = []
    for name, target, mode, scenario, failure in cases:
        arguments = [mode, pinned, build, *scenario]
        key = {**inputs, "driver": digest(driver), "dropdown_driver": digest(DROPDOWN_DRIVER), "arguments": arguments,
               "client_callers": [digest(path) for path in callers], "fault": failure,
               "browse": digest(target / "ForeverBrowse.lua")}
        if scenario == filtered_ring_walk:
            key.update(model=digest(PLAN28_ROUTES), display_fixture=digest(PLAN28_DISPLAY), walk=digest(TRANSITION_WALK))
        if scenario == leveling_hover:
            key["ui"] = digest(target / "UI.lua")
        record, output = run_once(out, name, [lua, driver, target.as_posix(), *arguments], key)
        detected = record["exit"] == 0 if failure is None else record["exit"] != 0 and failure in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    for mode, scenario, label in (
        ("leveling", "top-three", "leveling-top-three"),
        ("endgame", "top-three", "pre-raid-top-three"),
        ("endgame", "dungeons", "dungeons"),
        ("endgame", "row-advice", "row-advice"),
        ("leveling", "leveling-row-advice", "leveling-row-advice"),
        ("endgame", "available", "available"),
    ):
        saved = out / f"plan28-{label}.lua"
        arguments = [mode, pinned, build]
        key = {**inputs, "driver": digest(driver), "dropdown_driver": digest(DROPDOWN_DRIVER),
               "client_callers": [digest(path) for path in callers], "arguments": arguments}
        save_case, reload_case = f"plan28-save-{label}", f"plan28-reload-{label}"
        record, _ = run_once(out, save_case,
                             [lua, driver, runtime, *arguments, f"save-{scenario}", saved], key, files=(saved,))
        results.append({"case": save_case, "exit": record["exit"], "detected_as_expected": record["exit"] == 0})
        if record["exit"] == 0:
            reload_key = {**key, "saved": digest(saved)}
            reload, _ = run_once(out, reload_case, [lua, driver, runtime, *arguments, f"reload-{scenario}", saved],
                                 reload_key)
            results.append({"case": reload_case, "exit": reload["exit"], "detected_as_expected": reload["exit"] == 0})
            if scenario == "leveling-row-advice":
                name = "plan28-leveling-hover-drops-saved-swap"
                mutated = mutation_copy(runtime, out, name, "UI.lua", [(
                    "            widgets:AddPurposeRows(tooltip, view.swap, view, expanded)\n"
                    '        end\n    elseif mode == "comparison"',
                    "            widgets:AddPurposeRows(tooltip, mode ~= \"leveling\" and view.swap or nil, view, expanded)\n"
                    '        end\n    elseif mode == "comparison"',
                )])
                fault = "First saved Leveling hover hid the completed Leveling comparison"
                run, log = run_once(out, name, [lua, driver, mutated, *arguments, f"reload-{scenario}", saved],
                                    {**reload_key, "ui": digest(mutated / "UI.lua"), "fault": fault})
                results.append({"case": name, "exit": run["exit"],
                                "detected_as_expected": run["exit"] not in (0, 124) and fault in log.read_text(encoding="utf-8")})
    return results


def player_controls(out, lua, runtime, inputs):
    script = ROOT / "tests" / "replay_forever_available_now.lua"
    probes = [(spec.lower(), runtime, [spec], None) for spec in ("Retribution", "Protection")]
    probes.extend((case, runtime, ["Retribution", case], None)
                  for case in ("pending-single", "pending-all", "unavailable", "no-input", "acquisition", "hidden-items", "slot-events",
                               "presentation", "yielding-presentation", "yielding-controls", "late-head"))
    shared_scope = mutation_copy(runtime, out, "planner-overwrites-shortlist-scope", "ForeverBrowse.lua", [(
        '                progress.title = "Preparing guide picks"\n',
        '                progress.title = "Preparing guide picks"\n'
        '                if next(request.changedFacts) then scoped.shortlist = nil end\n',
    )])
    probes.append(("planner-overwrites-shortlist-scope", shared_scope, ["Retribution", "late-head"],
                   "A late Head item event replaced the curated shortlist"))
    ignored_display = mutation_copy(runtime, out, "stale-hidden-item-display", "UI.lua", [(
        '    if changesBrowseDisplay then self:MarkBrowseDisplayChanged() end\n', '',
    )])
    probes.append(("hidden-items-fault", ignored_display, ["Retribution", "hidden-items"],
                   "Restoring an item in Settings left the gear table filtered"))
    hidden_filters = hidden_filter_arguments(inputs, "L000")
    suppressed_restore = mutation_copy(runtime, out, "stale-hidden-settings-panel", "UI.lua", [(
        '    if changesBrowseDisplay then self:MarkBrowseDisplayChanged() end\n'
        '    self:Invalidate("query", reason)\n',
        '    if changesBrowseDisplay and self.settingsSelection then return end\n'
        '    if changesBrowseDisplay then self:MarkBrowseDisplayChanged() end\n'
        '    self:Invalidate("query", reason)\n',
    )])
    probes.extend((("hidden-filters-control", runtime, hidden_filters, None),
                   ("hidden-filters-fault", suppressed_restore, hidden_filter_arguments(inputs, "H011"),
                    "Hidden Items kept the previous Restore control")))
    late_undo = mutation_copy(runtime, out, "late-hidden-item-undo", "UI.lua", [(
        '    if action.changesBrowseDisplay and self:IsPreparedBisList() then\n'
        '        self:RefreshListChoice("undo")\n'
        '        return true\n'
        '    end\n', "",
    )])
    probes.append(("hidden-filters-late-undo", late_undo, hidden_filter_arguments(inputs, "L011"),
                   "Hidden Items and Available now published different By Slot rows or columns"))
    head_callers = input_box_fixtures(inputs)
    head_client_code = str(head_callers[0]) if head_callers else "-"
    head_build = inputs["client"]["build"].rsplit(".", 1)[-1]
    search = ["Retribution", "search-focus", "L00", head_build, head_client_code]
    search_combat = ["Retribution", "search-combat", "S011", head_build, head_client_code]
    stale_search = mutation_copy(runtime, out, "stale-search-timer", "UI.lua", [(
        "        if serial == self.searchSerial and view == self:GetViewKey() and filters == self:GetFilters() then",
        "        if view == self:GetViewKey() and filters == self:GetFilters() then",
    )])
    probes.extend((("search-focus", runtime, search, None),
                   ("search-combat", runtime, search_combat, None),
                   ("stale-search-timer", stale_search, search, "An earlier search timer committed a superseded draft"),
                   ("stale-combat-search-timer", stale_search, search_combat, "An earlier search timer committed a superseded draft")))
    legacy_settings_command = mutation_copy(runtime, out, "legacy-settings-command", "Core.lua", [(
        '        if BigBiSList.isForever then\n            BigBiSList.UI:OpenSettings()\n        else\n'
        '            BigBiSList:SetSelection(nil, nil, nil, "Settings")\n        end\n',
        '        BigBiSList:SetSelection(nil, nil, nil, "Settings")\n',
    )])
    late_launcher_settings = mutation_copy(runtime, out, "late-launcher-settings-frame", "Minimap.lua", [(
        "    if BigBiSList.UI then BigBiSList.UI:OpenSettings() end\n",
        "    if BigBiSList.UI then C_Timer.After(1 / 40, function() BigBiSList.UI:OpenSettings() end) end\n",
    )])
    launcher = launcher_arguments("LW11")
    probes.extend((("launcher-settings-command", runtime, launcher, None),
                   ("legacy-settings-command", legacy_settings_command, launcher,
                    "LW11/settings-command first draw expected LS11, saw LW11"),
                   ("late-launcher-settings-frame", late_launcher_settings, launcher,
                    "LW11/right first draw expected LS11, saw LW11")))
    displaced_launcher = mutation_copy(runtime, out, "stranded-launcher-position", "lib/LibDBIcon-1.0/LibDBIcon-1.0.lua", [(
        "\t\t\tself.db.minimapPos = pos\n",
        "\t\t\tif pos ~= 180 then self.db.minimapPos = pos end\n",
    )])
    lost_launcher_tooltip = mutation_copy(runtime, out, "missing-launcher-settings-tooltip", "Minimap.lua", [(
        '            tooltip:AddLine("Right-click: settings", 0.86, 0.86, 0.86)\n', "",
    )])
    launcher_position = launcher_arguments("LW11W")
    probes.extend((("launcher-position", runtime, launcher_position, None),
                   ("stranded-launcher-position", displaced_launcher, launcher_position,
                    "The saved launcher position did not follow the visible anchor"),
                   ("missing-launcher-settings-tooltip", lost_launcher_tooltip, launcher_position,
                    "The visible launcher hover omitted an available control: Right-click: settings")))
    for name, before, after, expected in [
        ("headerless", '        model.columnMode, model.resultText = "phase", status',
         '        model.columnMode, model.resultText = not availability and "phase" or nil, status',
         "Available now replaced the gear table when the same request completed"),
        ("membership", "if (not available or available[identity]) and relevant",
         "if relevant", "Available now published the wrong item membership"),
    ]:
        target = mutation_copy(runtime, out, name, "ForeverBrowse.lua", [(before, after)])
        probes.append((name, target, ["Retribution"], expected))
    lost_terminal_status = mutation_copy(runtime, out, "lost-availability-terminal-status", "ForeverBrowse.lua", [(
        '            status = "Availability could not be checked."',
        '            status = "Checking available upgrades…"',
    )])
    lifecycle_arguments = ["Retribution", "availability-lifecycle", "P100", "direct",
                           inputs["client"]["build"].rsplit(".", 1)[-1]]
    probes.extend((("availability-lifecycle", runtime, lifecycle_arguments, None),
                   ("lost-availability-terminal-status", lost_terminal_status, lifecycle_arguments,
                    "Availability lifecycle did not publish its expected state: F100")))
    lost_overlay_completion = mutation_copy(runtime, out, "lost-availability-after-compare", "UI.lua", [(
        "            self.slotComparison.originNeedsRefresh = true\n", "",
    )])
    unguarded_return = mutation_copy(runtime, out, "first-stale-availability-frame", "ComparisonUI.lua", [(
        "        self.contentListLayer:Hide()\n", "",
    )])
    for state in ("CR", "CF"):
        arguments = availability_overlay_args(inputs, state)
        delayed = availability_overlay_args(inputs, state, "delayed-back")
        stale = f"{state}/back showed stale availability on the first draw"
        probes.extend(((f"availability-compare-return-{state}", runtime, arguments, None),
                       (f"lost-availability-after-compare-{state}", lost_overlay_completion, arguments, stale),
                       (f"availability-compare-delayed-return-{state}", runtime, delayed, None),
                       (f"first-stale-availability-frame-{state}", unguarded_return, delayed, stale)))
    results = launcher_reload_controls(out, lua, runtime, inputs)
    results.extend(native_slot_escape_controls(out, lua, runtime, inputs))
    results.extend(guide_reference_controls(out, lua, runtime, inputs))
    results.extend(saved_guide_phase_controls(out, lua, runtime, inputs))
    results.extend(guide_menu_and_carried_variant_controls(out, lua, runtime, inputs))
    results.extend(wishlist_controls(out, lua, runtime, inputs))
    results.extend(wishlist_storage_controls(out, lua, runtime, inputs))
    item_fixtures = item_callback_fixtures(inputs)
    for name, target, arguments, expected in probes:
        key = {**inputs, "args": arguments, "fault": expected, "driver": digest(script)}
        if len(arguments) > 1 and arguments[1] in {"search-focus", "search-combat"}:
            key["model"] = digest(ROOT / "tests/replay_forever_search_focus.lua")
            key["client_callers"] = {path.name: digest(path) for path in head_callers}
            key["walk"] = digest(TRANSITION_WALK)
        elif len(arguments) > 1 and arguments[1] == "launcher":
            key["model"] = digest(LAUNCHER)
            key["fixtures"] = [digest(path) for path in launcher_fixtures(inputs)]
        elif len(arguments) > 1 and arguments[1] in {"slot-events", "hidden-filters"}:
            model = arguments[1].replace("-", "_")
            key["model"] = digest(ROOT / "tests" / f"replay_forever_{model}.lua")
            if model == "hidden_filters":
                key["client_callers"] = [digest(path) for path in dropdown_mouse_fixtures(inputs)]
                key["dropdown_driver"] = digest(DROPDOWN_DRIVER)
                key["walk"] = digest(TRANSITION_WALK)
        if name == "yielding-controls":
            key["replay"] = digest(ROOT / "tests/replay_forever_refresh_controls.lua")
        if len(arguments) > 1 and arguments[1] in {"late-head", "availability-lifecycle"}:
            key["client_callers"] = {path.name: digest(path) for path in item_fixtures}
        if arguments == lifecycle_arguments:
            key["model"] = digest(AVAILABILITY_LIFECYCLE)
        if len(arguments) > 1 and arguments[1] == "availability-overlays":
            key["fixtures"] = {path.name: digest(path) for path in (*availability_overlay_fixtures(inputs), AVAILABILITY_OVERLAYS)}
        record, output = run_once(out, name, [lua, script, target.as_posix(), *arguments], key)
        confirmed = record["exit"] == 0 if expected is None else record["exit"] != 0 and expected in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": confirmed})
    head_driver = ROOT / "tests" / "replay_forever_endgame.lua"
    results.extend(guide_seller_search_controls(out, lua, runtime, inputs, head_callers, head_build))
    results.extend(guide_compare_settings_controls(out, lua, runtime, inputs, head_build, dropdown_mouse_fixtures(inputs)))
    results.extend(wishlist_compare_settings_controls(out, lua, runtime, inputs))
    results.extend(wishlist_sort_controls(out, lua, runtime, inputs))
    results.extend(wishlist_acquisition_controls(out, lua, runtime, inputs))
    results.extend(wishlist_sort_ownership_controls(out, lua, runtime, inputs))
    results.extend(wishlist_ring_controls(out, lua, runtime, inputs))
    results.extend(wishlist_inspector_controls(out, lua, runtime, inputs))
    results.extend(ring_inspector_controls(out, lua, runtime, inputs))
    results.extend(ring_history_controls(out, lua, runtime, inputs))
    missing_head_compare = mutation_copy(runtime, out, "lost-empty-head-compare", "UI.lua", [(
        SELECTED_SLOT_HEADERS,
        '        if shortlist and trim(filters.search) == "" then',
    )])
    for level in ("58", "60"):
        for name, target, fault in (
            ("empty-head-compare", runtime, None),
            ("lost-empty-head-compare", missing_head_compare,
             "An empty Head search publication lost its available Compare control"),
        ):
            key = {**inputs, "driver": digest(head_driver), "level": level, "fault": fault,
                   "client_callers": {path.name: digest(path) for path in head_callers}, "ui": digest(target / "UI.lua")}
            record, output = run_once(out, f"{name}-{level}",
                [lua, head_driver, level, "filtered-compare", head_client_code, head_build], key,
                extra_env={"BBL_FOREVER_RUNTIME_ROOT": target.as_posix(), "BBL_TEST_EXACT_TOC": "1"})
            seen = output.read_text(encoding="utf-8")
            detected = record["exit"] == 0 and "empty-head-compare\t" in seen if fault is None else record["exit"] != 0 and fault in seen
            results.append({"case": f"{name}-{level}", "exit": record["exit"], "detected_as_expected": detected,
                            "pinned_search": bool(head_callers)})
    driver = ROOT / "tests" / "replay_forever_packaged_art.lua"
    artwork = ROOT / "tests" / "replay_forever_visible_rows.lua"
    expected = "Stranded artwork for item 226969"
    stranded = mutation_copy(runtime, out, "stranded-icon", "UI.lua", [(
        "        local completed, problem = pcall(self.CompleteItemPresentation,",
        "        if itemId == 226969 then return end\n        local completed, problem = pcall(self.CompleteItemPresentation,",
    )])
    for name, target, fault in (("visible-artwork", runtime, None), ("stranded-icon", stranded, expected)):
        command = [lua, driver, target.as_posix()]
        record, output = run_once(out, name, command, {**inputs, "driver": digest(driver), "fixture": digest(artwork), "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    driver = ROOT / "tests" / "replay_forever_filter_strip.lua"
    stale_chips = mutation_copy(runtime, out, "stale-filter-chip", "UI.lua", [(
        "    for index, chipFrame in pairs(frame.chipButtons) do",
        "    for index, chipFrame in ipairs(frame.chipButtons) do",
    )])
    for name, target, fault in (("narrow-filter-strip", runtime, None),
                                ("stale-filter-chip", stale_chips, "An inactive filter stayed visible")):
        record, output = run_once(out, name, [lua, driver, target.as_posix()],
                                  {**inputs, "driver": digest(driver), "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    fixed_direction = mutation_copy(runtime, out, "stuck-compare-sort", "ComparisonUI.lua", [(
        'if state.sort == key then state.sortDirection = state.sortDirection == "asc" and "desc" or "asc"',
        'if state.sort == key then state.sortDirection = "asc"',
    )])
    delayed_sort = mutation_copy(runtime, out, "late-compare-sort", "ComparisonUI.lua", [(
        '    if state.sort == key then state.sortDirection = state.sortDirection == "asc" and "desc" or "asc"',
        '    if key == "item" and state.sort == key and state.sortDirection == "asc" and not self.replaySortDeferred then\n'
        '        C_Timer.After(0, function()\n'
        '            C_Timer.After(0, function()\n'
        '                self.replaySortDeferred = true\n'
        '                self:SetComparisonSort(key)\n'
        '                self.replaySortDeferred = nil\n'
        '            end)\n'
        '        end)\n'
        '        return true\n'
        '    end\n'
        '    if state.sort == key then state.sortDirection = state.sortDirection == "asc" and "desc" or "asc"',
    )])
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    menu_fixtures = facet_menu_fixture(inputs)
    facet_source = str(menu_fixtures[0]) if menu_fixtures else "-"
    if menu_fixtures:
        missed_sort = mutation_copy(runtime, out, "missed-active-sort-input", "UI.lua", [(
            '    if rating then\n        rating:NotePlayerInput()\n        rating.inputAt = GetTime()\n    end\n',
            '    if rating then rating.inputAt = GetTime() end\n',
        ), (
            'function UI:SetViewSort(sortKey)\n    local rating = BigBiSList.ForeverGearRating\n'
            '    if rating then rating:NotePlayerInput() end\n',
            'function UI:SetViewSort(sortKey)\n',
        )])
        for phase in ("score", "save"):
            for entry in ("menu", "heading"):
                for label, target, fault in (
                    ("adaptive-sort", runtime, None),
                    ("missed-active-sort-input", missed_sort,
                     "The comparison spent extended time after a list sort choice"),
                ):
                    name = f"{label}-{entry}-{phase}"
                    args = [facet_source, build, phase, entry]
                    key = {**inputs, "driver": digest(ADAPTIVE_SORT), "dropdown_driver": digest(DROPDOWN_DRIVER),
                           "client_callers": [digest(path) for path in menu_fixtures], "args": args,
                           "fault": fault, "ui": digest(target / "UI.lua")}
                    record, output = run_once(out, name, [lua, ADAPTIVE_SORT, target, *args], key)
                    detected = record["exit"] == 0 if not fault else record["exit"] != 0 and fault in output.read_text()
                    results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    results.extend(facet_publication_controls(out, lua, runtime, inputs, build, facet_route_fixtures(inputs)))
    results.extend(native_hide_first_draw_controls(out, lua, runtime, inputs, build, item_menu_fixtures(inputs)))
    results.extend(adaptive_hidden_input_controls(out, lua, runtime, inputs, build, dropdown_mouse_fixtures(inputs)))
    results.extend(connected_publication_controls(out, lua, runtime, inputs))
    reported_sellers, reported_seller_fixtures = reported_seller_inputs(inputs)
    if reported_sellers:
        results.extend(reported_seller_controls(out, lua, runtime, inputs, reported_sellers, reported_seller_fixtures))
    driver = ROOT / "tests" / "replay_forever_acquisition_details.lua"
    shared_disclosure = mutation_copy(runtime, out, "shared-acquisition-disclosure", "DetailsSources.lua", [(
        "    local expanded = self:IsDetailsSectionExpanded(sectionKey, defaultExpanded)\n",
        "    local expanded = self:IsDetailsSectionExpanded(sectionKey, defaultExpanded)\n"
        '        or self:IsDetailsSectionExpanded("item:12640:other-routes", defaultExpanded)\n',
    )])
    reset_disclosure = mutation_copy(runtime, out, "drop-acquisition-disclosure-in-settings", "UI.lua", [(
        "function UI:ReturnFromSettings()\n",
        "function UI:ReturnFromSettings()\n    self.expandedSellerSections = nil\n",
    )])
    for name, target, fault, arguments in (
        ("acquisition-details-control", runtime, None, ["X11", build]),
        ("shared-acquisition-disclosure", shared_disclosure, "Other routes leaked across item details or were lost on return",
         ["X11", build]),
        ("settings-acquisition-disclosure", runtime, None, ["A00", build, "settings-disclosure"]),
        ("drop-acquisition-disclosure-in-settings", reset_disclosure, "Other routes leaked across item details or were lost on return",
         ["A00", build, "settings-disclosure"]),
    ):
        record, output = run_once(out, name, [lua, driver, target.as_posix(), *arguments],
                                  {**inputs, "driver": digest(driver), "fault": fault, "args": arguments,
                                   "walk": digest(TRANSITION_WALK)})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    crossed_slots = mutation_copy(runtime, out, "crossed-my-gear-ring-slot", "UI.lua", [(
        "                self.gearSlotKey = data.slotKey\n",
        '                self.gearSlotKey = data.slotKey == "Finger1" and "Finger0" or data.slotKey\n',
    )])
    shared_calculation = mutation_copy(runtime, out, "shared-my-gear-rank-calculation", "UI.lua", [(
        "function UI:IsDetailsSectionExpanded(sectionKey, defaultExpanded)\n",
        'function UI:IsDetailsSectionExpanded(sectionKey, defaultExpanded)\n'
        '    if sectionKey:match("^calculation:") then sectionKey = "calculation:22223" end\n',
    )])
    toggle_disclosure = (
        "            UI.expandedSellerSections = UI.expandedSellerSections or {}\n"
        "            UI.expandedSellerSections[selfBlock.sectionKey] = not UI:IsDetailsSectionExpanded(selfBlock.sectionKey, selfBlock.defaultExpanded)\n"
    )
    delay_calculation = mutation_copy(runtime, out, "late-my-gear-rank-calculation", "UI.lua", [(
        toggle_disclosure,
        '            if selfBlock.sectionKey == "calculation:22223" then\n'
        '                C_Timer.After(0, function()\n'
        '                    UI.expandedSellerSections = UI.expandedSellerSections or {}\n'
        '                    UI.expandedSellerSections["calculation:22223"] = true\n'
        '                    UI.detailsRenderSignature = nil\n'
        '                    UI:RefreshDetails(UI.selectedItemId, UI.selectedItemData, UI.selectedItemMode)\n'
        '                end)\n'
        '                return\n'
        '            end\n' + toggle_disclosure,
    )])
    for name, target, args, fault in (
        ("my-gear-physical-slots", runtime, [build], None),
        ("crossed-my-gear-ring-slot", crossed_slots, [build], "My Gear showed another slot's summary for Finger1"),
        ("my-gear-rank-calculation", runtime, [build, "calculation"], None),
        ("shared-my-gear-rank-calculation", shared_calculation, [build, "calculation"],
         "Rank calculation disclosure appeared on the wrong draw for Neck"),
        ("late-my-gear-rank-calculation", delay_calculation, [build, "calculation"],
         "Rank calculation disclosure appeared on the wrong draw for Head"),
    ):
        key = {**inputs, "driver": digest(MY_GEAR_SLOTS), "args": args, "fault": fault,
               "fixtures": [digest(path) for path in MY_GEAR_FIXTURES]}
        record, output = run_once(out, name, [lua, MY_GEAR_SLOTS, target.as_posix(), *args], key)
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    normalization = "            for _, row in ipairs(saved.rows) do row.usesGearRating = true end\n"
    old_layout = mutation_copy(runtime, out, "legacy-my-gear-restore", "UI.lua", [
        (normalization, ""),
        ("    if BigBiSList.isForever then\n        local name = button.itemName\n",
         "    if data.usesGearRating then\n        local name = button.itemName\n"),
    ])
    old_summary = mutation_copy(runtime, out, "legacy-my-gear-summary", "UI.lua", [(normalization, "")])
    gear_seed = out / "my-gear-restore-seed.lua"
    preparation = ROOT / "tests/replay_forever_preparation.lua"
    identity = {**inputs, "driver": digest(preparation), "shape": digest(SAVED_GEAR_SHAPE)}
    record, _ = run_once(out, "my-gear-restore-seed",
                         [lua, preparation, *my_gear_restore_args(runtime.as_posix(), build, gear_seed)],
                         identity, files=(gear_seed,))
    gear_seed_ready = record["exit"] == 0 and gear_seed.is_file()
    results.append({"case": "my-gear-restore-seed", "exit": record["exit"], "detected_as_expected": gear_seed_ready})
    for name, target, shape, fault in (
        ("my-gear-intact-restore", runtime, "intact", None),
        ("my-gear-missing-presentation", runtime, "missing-presentation", None),
        ("legacy-my-gear-restore", old_layout, "missing-presentation", "An exact saved Head row entered the legacy equipment layout"),
        ("legacy-my-gear-summary", old_summary, "missing-presentation", "An exact saved Head row lost its personal gear summary"),
    ):
        if not gear_seed_ready:
            results.append({"case": name, "exit": None, "detected_as_expected": False, "blocked": "My Gear restore seed failed"})
            continue
        args = my_gear_restore_args(target.as_posix(), build, gear_seed, shape)
        record, output = run_once(out, name, [lua, preparation, *args],
                                  {**identity, "args": args, "seed": digest(gear_seed), "fault": fault})
        observed = output.read_text(encoding="utf-8")
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in observed
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    ammo_callers = ammo_compare_fixtures(inputs)
    stale_ammo_reference = mutation_copy(runtime, out, "stale-ammo-reference", "UI.lua", [(
        'data.reference_context or ((comparison.statRank or comparison.phase == "raid-1") and data)',
        'data.reference_context or data',
    )])
    unexpected_phase_page = mutation_copy(runtime, out, "unexpected-ammo-phase-page", "ComparisonUI.lua", [(
        "    local visible, pages = {}, 1\n",
        "    local visible, pages = {}, 2\n",
    )])
    for name, target, fault in (
        ("ammo-reference-menu", runtime, None),
        ("stale-ammo-reference", stale_ammo_reference, "Ammo Compare ignored the selected reference on the first eligible display"),
        ("unexpected-ammo-phase-page", unexpected_phase_page, "Ammo Compare exposed a phase pager for its single Pre-Raid column"),
    ):
        args = ["list", build, *menu_source_args(ammo_callers, 2), "control"]
        key = {**inputs, "driver": digest(AMMO_COMPARE), "args": args, "fault": fault,
               "client_callers": [digest(path) for path in (*ammo_callers, DROPDOWN_DRIVER)]}
        record, output = run_once(out, name, [lua, AMMO_COMPARE, target.as_posix(), *args], key)
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    missing_live_marker = mutation_copy(runtime, out, "missing-live-phase-marker", "UI.lua", [(
        '            mark:SetSize(cellWidth - 2, 2); mark:SetColorTexture(0.3, 0.75, 1, 0.9); mark:Show()',
        '            mark:SetSize(cellWidth - 2, 2); mark:SetColorTexture(0.3, 0.75, 1, 0.9); mark:Hide()',
    )])
    stale_rank_target = mutation_copy(runtime, out, "stale-phase-ranking-target", "UI.lua", [(
        '    for _, target in pairs(block.matrixTargets or {}) do target:Hide() end\n', '',
    )])
    for name, target, mode, fault in (
        ("phase-rankings-cold", runtime, "cold", None),
        ("phase-rankings-reused", runtime, "direct", None),
        ("missing-live-phase-marker", missing_live_marker, "direct", "Phase rankings published the wrong set of markers"),
        ("stale-phase-ranking-target", stale_rank_target, "direct", "Phase rankings left a stale rank hover target"),
    ):
        args = [target.as_posix(), "P14x", build, mode]
        key = {**inputs, "driver": digest(PHASE_RANKINGS), "args": args, "runtime": digest(target / "UI.lua"), "fault": fault}
        record, output = run_once(out, name, [lua, PHASE_RANKINGS, *args], key)
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    driver = ROOT / "tests" / "replay_forever_item_menu.lua"
    menu_fixtures = item_menu_fixtures(inputs)
    wrong_menu_item = mutation_copy(runtime, out, "wrong-item-menu-wishlist-target", "UI.lua", [(
        '        add(saved and "Remove from Wishlist" or "Add to Wishlist", function()\n'
        '            self:ToggleWishlist(data)\n',
        '        add(saved and "Remove from Wishlist" or "Add to Wishlist", function()\n'
        '            self:ToggleWishlist({item_id = 250599})\n',
    )])
    for name, target, fault in (("native-item-menu", runtime, None),
                                ("wrong-item-menu-wishlist-target", wrong_menu_item, "Native item menu changed the wrong item")):
        key = {**inputs, "driver": digest(driver), "fault": fault, "dropdown_driver": digest(DROPDOWN_DRIVER),
               "client_callers": {path.name: digest(path) for path in menu_fixtures}}
        record, output = run_once(out, name, [lua, driver, target.as_posix(), "Z", build, *menu_source_args(menu_fixtures, 3)], key)
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    driver = ROOT / "tests" / "replay_forever_compare_purposes.lua"
    stuck_reference = mutation_copy(runtime, out, "stuck-native-ring-reference", "ComparisonUI.lua", [(
        '        end, function(value) self:SetComparisonReference(value) end)',
        '        end, function() end)',
    )])
    for name, target, fault in (("native-ring-reference", runtime, None),
                                ("stuck-native-ring-reference", stuck_reference, "LSARV/second showed LSAR on first draw")):
        args = [lua, driver, target.as_posix(), "LSARV", build, *menu_source_args(menu_fixtures, 2), "direct"]
        record, output = run_once(out, name, args, {**inputs, "driver": digest(driver), "fault": fault,
            "dropdown_driver": digest(DROPDOWN_DRIVER), "fixture": digest(ROOT / "tests/fixtures/forever_ret59_gear.lua"),
            "client_callers": {path.name: digest(path) for path in menu_fixtures[:2]}})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    results.extend(ring_walk_publication_controls(out, lua, runtime, inputs, menu_fixtures[:2], build))
    driver = ROOT / "tests" / "replay_forever_diagnostics.lua"
    unguarded_swap = mutation_copy(runtime, out, "unknown-stats-in-swap-check", "ForeverScoring.lua", [(
        '    return type(facts.stats) == "table" and dependsOnUnmodeledCombat(state, facts, target, slot)\n',
        '    return dependsOnUnmodeledCombat(state, facts, target, slot)\n',
    )])
    for mode, target, fault in (("endgame", runtime, None), ("leveling", runtime, None), ("restricted", runtime, None),
                                ("endgame", unguarded_swap, "attempt to index field 'stats' (a boolean value)")):
        name = "unknown-stats-in-swap-check" if fault else f"diagnostics-{mode}"
        record, output = run_once(out, name, [lua, driver, target.as_posix(), mode, build],
                                  {**inputs, "driver": digest(driver), "mode": mode, "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    driver = ROOT / "tests" / "replay_forever_compare_routes.lua"
    sort_args = ["LR5", build, "sort", "walk", *menu_source_args(dropdown_mouse_fixtures(inputs), 2)]
    sort_inputs = [digest(path) for path in compare_sort_fixtures(inputs)]
    stale_sort = "LR5/itemName first painted LR5 instead of LR6"
    for name, target, fault in (("compare-sort-control", runtime, None),
                                ("stuck-compare-sort", fixed_direction, stale_sort),
                                ("late-compare-sort", delayed_sort, stale_sort)):
        record, output = run_once(out, name, [lua, driver, target.as_posix(), *sort_args],
                                  {**inputs, "driver": digest(driver), "args": sort_args, "fixtures": sort_inputs,
                                   "comparison": digest(target / "ComparisonUI.lua"), "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})

    source_order = mutation_copy(runtime, out, "wrong-compare-source-order", "ComparisonUI.lua", [(
        '                av,bv = string.lower(ad.location_label or ad.source_summary or ad.source_label or ""), '
        'string.lower(bd.location_label or bd.source_summary or bd.source_label or "")',
        '                av,bv = string.lower(itemName(a)), string.lower(itemName(b))',
    )])
    ignored_owned_heading = mutation_copy(runtime, out, "ignore-compare-owned-heading", "ComparisonUI.lua", [(
        '            button:SetScript("OnClick", function(selfButton) UI:SetComparisonSort(selfButton.sortKey) end)',
        '            button:SetScript("OnClick", function(selfButton)\n'
        '                if selfButton.sortKey ~= "owned" then UI:SetComparisonSort(selfButton.sortKey) end\n'
        '            end)',
    )])
    carried_sort_args = ["GA6", build, "sort", "walk", *menu_source_args(dropdown_mouse_fixtures(inputs), 2),
                         "expanded-direct"]
    for name, target, fault in (
        ("compare-sort-expanded", runtime, None),
        ("wrong-compare-source-order", source_order, "The first visible Head row did not follow Source order"),
        ("ignore-compare-owned-heading", ignored_owned_heading, "GA6/ownedHeading first painted GA6 instead of GA9"),
    ):
        record, output = run_once(out, name, [lua, driver, target.as_posix(), *carried_sort_args],
                                  {**inputs, "driver": digest(driver), "args": carried_sort_args, "fixtures": sort_inputs,
                                   "comparison": digest(target / "ComparisonUI.lua"), "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    driver = ROOT / "tests" / "replay_forever_viewport_routes.lua"
    reset_saved_scroll = mutation_copy(runtime, out, "forget-viewport-scroll", "UI.lua", [(
        'BigBiSList:GetCharacterDB().preparedViewport = {context = context, scroll = scroll:GetVerticalScroll()}',
        'BigBiSList:GetCharacterDB().preparedViewport = {context = context, scroll = 0}',
    )])
    for name, target, fault in (("viewport-navigation", runtime, None),
                                ("forget-viewport-scroll", reset_saved_scroll, "Closing By Slot did not save the current viewport")):
        record, output = run_once(out, name, [lua, driver, target.as_posix(), "L1"],
                                  {**inputs, "driver": digest(driver), "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    scroll_fixtures = viewport_scroll_fixtures(inputs)
    results.extend(settings_publication_controls(out, lua, runtime, inputs, scroll_fixtures))
    if scroll_fixtures:
        late_scroll = mutation_copy(runtime, out, "stale-first-viewport", "UI.lua", [(
            "function UI:ShowPublishedWorkspace()\n",
            """function UI:ShowPublishedWorkspace()
    if self.contentScroll and self:GetViewKey() == "bisList" and not self.testLateViewport then
        local offset = self.contentScroll:GetVerticalScroll()
        if offset >= 500 then
            self.testLateViewport = true
            self.contentScroll:SetVerticalScroll(0)
            C_Timer.After(.025, function() self.contentScroll:SetVerticalScroll(offset) end)
        end
    end
""")])
        pin = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()
        viewport_fixtures = {path.name: digest(path) for path in (*scroll_fixtures, TRANSITION_WALK)}
        for name, target, fault in (
            ("pinned-viewport-navigation", runtime, None),
            ("stale-first-viewport", late_scroll, "By Slot scroll returned to 0.0 instead of 512.0"),
            ("lost-pinned-viewport", reset_saved_scroll, "Closing By Slot did not save the current viewport"),
        ):
            key = {**inputs, "driver": digest(driver), "fixtures": viewport_fixtures,
                   "fault": fault, "ui": digest(target / "UI.lua")}
            record, output = run_once(out, name, [lua, driver, target, "L1", pin, build], key)
            detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    driver = ROOT / "tests" / "replay_forever_activity_routes.lua"
    forgotten_activity = mutation_copy(runtime, out, "forget-dormant-activity", "UI.lua", [(
        '    if key == "groupBy" and self.ResetGuidePublication then self:ResetGuidePublication() end\n',
        '    if key == "groupBy" and self.ResetGuidePublication then self:ResetGuidePublication() end\n'
        '    if key == "groupBy" and value == "slot" then self.levelingActivity = nil end\n',
    )])
    for name, target, fault in (("activity-navigation", runtime, None),
                                ("forget-dormant-activity", forgotten_activity, "G1m/bySlot reached G0n instead of G0m")):
        record, output = run_once(out, name, [lua, driver, target.as_posix(), "G1m", build],
                                  {**inputs, "driver": digest(driver), "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    driver = ROOT / "tests" / "replay_forever_activity_workspaces.lua"
    lost_route = mutation_copy(runtime, out, "forget-activity-between-modes", "UI.lua", [(
        'function UI:SetContentMode(mode)\n    self:BeginNavigationChange("content-mode")',
        'function UI:SetContentMode(mode)\n    self.levelingActivity = nil\n    self:BeginNavigationChange("content-mode")',
    )])
    for name, target, start, fault in (
        ("activity-workspaces", runtime, "G0m", None),
        ("forget-activity-between-modes", lost_route, "G0m", "G0m/endgame reached E0n instead of E0m"),
        ("cold-settings-command", runtime, "cold-settings", None),
        ("legacy-cold-settings-command", legacy_settings_command, "cold-settings", "The config command did not open cold Settings"),
    ):
        record, output = run_once(out, name, [lua, driver, target.as_posix(), start, build],
                                  {**inputs, "driver": digest(driver), "fault": fault})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    results.extend(shared_broker_controls(out, lua, runtime, inputs))
    results.extend(minimap_library_controls(out, lua, runtime, inputs))
    results.extend(guide_prerequisite_card_controls(out, lua, runtime, inputs, build))
    results.extend(minimap_settings_controls(out, lua, runtime, inputs, build))
    bank_fixtures = native_bank_fixtures(inputs)
    if bank_fixtures:
        driver = ROOT / "tests" / "replay_forever_native_bank_routes.lua"
        pinned = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()
        old_interaction = mutation_copy(runtime, out, "generic-banker-only", "UI.lua", [(
            "interaction ~= interactions.Banker and interaction ~= interactions.CharacterBanker",
            "interaction ~= interactions.Banker",
        )])
        missing_slot_notice = mutation_copy(runtime, out, "lose-personal-bank-slot-event", "UI.lua", [(
            '    registerEventSafe("PLAYERBANKSLOTS_CHANGED")\n', "",
        )])
        witnesses = {path.name: digest(path) for path in bank_fixtures}
        for name, target, start, fault in (
            ("native-character-bank", runtime, "character-only", None),
            ("native-account-bank", runtime, "account", None),
            ("generic-banker-only", old_interaction, "character-only",
             "The CharacterBanker panel opened without a personal storage scope"),
            ("native-bank-notifications", runtime, "ORAA", None),
            ("lose-personal-bank-slot-event", missing_slot_notice, "ORAA", "ORAA/bankSlot reached ORBA instead of ORBB"),
        ):
            record, output = run_once(out, name, [lua, driver, target.as_posix(), pinned, start, build],
                                      {**inputs, "driver": digest(driver), "client_callers": witnesses, "fault": fault})
            detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
        results.extend(native_bank_wishlist_controls(out, lua, runtime, inputs, bank_fixtures, pinned, build))
        tooltip_callers = native_bank_tooltip_fixtures(inputs, bank_fixtures)
        results.extend(native_bank_tooltip_controls(out, lua, runtime, inputs, tooltip_callers, pinned, build))
        results.extend(native_bank_tooltip_settings_controls(out, lua, runtime, inputs, tooltip_callers, pinned, build))
    level_fixtures = native_level_fixtures(inputs)
    if level_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        early_level = mutation_copy(runtime, out, "level-before-native-application", "Core.lua", [(
            'local playerLevelEvent = BigBiSList.isForever and "PLAYER_LEVEL_CHANGED" or "PLAYER_LEVEL_UP"',
            'local playerLevelEvent = "PLAYER_LEVEL_UP"',
        ), (
            'if BigBiSList.isForever then\n    frame:RegisterEvent("PLAYER_LEVEL_CHANGED")\n'
            'else\n    frame:RegisterEvent("PLAYER_LEVEL_UP")\nend',
            'frame:RegisterEvent("PLAYER_LEVEL_UP")',
        )])
        dependencies = [digest(path) for path in (*level_fixtures, NATIVE_BAG_BUTTONS, NATIVE_TOOLTIP_DRIVER)]
        for name, target, fault in (
            ("native-level-change", runtime, None),
            ("level-before-native-application", early_level, "The Forever tooltip context stayed at the pre-level-up level"),
        ):
            key = {**inputs, "driver": digest(NATIVE_LEVEL), "fixtures": dependencies, "fault": fault,
                   "core": digest(target / "Core.lua")}
            record, output = run_once(out, name, [lua, NATIVE_LEVEL, target, pin, build], key)
            detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    item_event_fixtures = native_item_event_fixtures(inputs, level_fixtures)
    if item_event_fixtures:
        results.extend(native_item_event_controls(out, lua, runtime, inputs, item_event_fixtures, pin, build))
    druid_relic_fixtures = native_druid_relic_fixtures(inputs, level_fixtures)
    if druid_relic_fixtures:
        missing_leveling_smoke = mutation_copy(runtime, out, "skip-druid-leveling-smoke", "Core.lua", [(
            '        timeSmokeStep("leveling rows", function()\n'
            '            return self:GetLevelingRows(selection.class, selection.spec, filters.level, filters)\n'
            '        end)\n', '',
        )])
        for name, target, fault in (
            ("native-druid-relic", runtime, None),
            ("skip-druid-leveling-smoke", missing_leveling_smoke, "The public smoke command skipped the leveling work"),
        ):
            key = {**inputs, "driver": digest(NATIVE_LEVEL), "fixtures": [digest(path) for path in druid_relic_fixtures],
                   "core": digest(target / "Core.lua"), "fault": fault}
            record, output = run_once(out, name, [lua, NATIVE_LEVEL, target, pin, build, "druid-relic"], key)
            log = output.read_text(encoding="utf-8")
            verified = (record["exit"] == 0 and "native-druid-relic-smoke\tpass" in log if fault is None
                        else record["exit"] not in (0, 124) and fault in log)
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": verified})
    leveling_tooltip_fixtures = native_leveling_tooltip_fixtures(inputs, level_fixtures)
    if leveling_tooltip_fixtures:
        results.extend(native_leveling_tooltip_controls(out, lua, runtime, inputs, leveling_tooltip_fixtures, pin, build))
    defense_fixtures = native_defense_fixtures(inputs)
    if defense_fixtures:
        results.extend(native_defense_controls(out, lua, runtime, inputs, defense_fixtures, build))
    spellbook_fixtures = native_spellbook_fixtures(inputs)
    if spellbook_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        dropped = mutation_copy(runtime, out, "drop-spellbook-event", "UI.lua", [
            ('    registerEventSafe("SPELLS_CHANGED")\n', ""),
        ])
        duplicate = mutation_copy(runtime, out, "repeat-spellbook-invalidation", "UI.lua", [
            ("and self.ForeverScoring:PlayerTalentsChanged() then",
             "and (self.ForeverScoring:PlayerTalentsChanged() or true) then"),
        ])
        stale_return = mutation_copy(runtime, out, "reveal-previous-talent-rank", "UI.lua", [
            ("        if navigationChanged or talentsChanged or wishlistOwnershipChanged then",
             "        if navigationChanged or wishlistOwnershipChanged then"),
        ])
        failure = "A native spell notification invalidated the wrong talent rank"
        probes = (
            ("native-spellbook-rank", runtime, "Lh0", "witness", None),
            ("drop-spellbook-event", dropped, "Lh0", "witness", failure),
            ("repeat-spellbook-invalidation", duplicate, "Lh0", "witness", failure),
            ("native-spellbook-scroll", runtime, "Lh0", "scroll", None),
            ("reveal-previous-talent-rank", stale_return, "Lh0", "scroll", "Ah10/back published Lh0"),
            ("native-spellbook-selected-scroll", runtime, "Lh0", "selected-scroll", None),
            ("reveal-previous-talent-rank-selected", stale_return, "Lh0", "selected-scroll", "Ah10/back published Lh0"),
        )
        for name, package, origin, mode, expected in probes:
            key = {**inputs, "driver": digest(NATIVE_SPELLBOOK),
                   "client_callers": [digest(path) for path in (*spellbook_fixtures, NATIVE_SPELLBOOK_DRIVER)],
                   "runtime_ui": digest(package / "UI.lua"), "fault": expected, "origin": origin, "mode": mode}
            command = [lua, NATIVE_SPELLBOOK, package, pin, build, origin, mode]
            record, output = run_once(out, name, command, key)
            detected = record["exit"] == 0 if expected is None else record["exit"] != 0 and expected in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    recipe_fixtures = native_recipe_fixtures(inputs, spellbook_fixtures)
    if recipe_fixtures:
        results.extend(native_recipe_controls(out, lua, runtime, inputs, recipe_fixtures, build))
    reputation_fixtures = native_reputation_fixtures(inputs, recipe_fixtures)
    if reputation_fixtures:
        results.extend(native_reputation_controls(out, lua, runtime, inputs, reputation_fixtures, build))
    talent_fixtures = native_talent_fixtures(inputs)
    visible_obsolete = mutation_copy(runtime, out, "reveal-old-settings-workspace", "UI.lua", [(
        '            self.contentPanel:Hide()\n            self.resultCountText:SetText("")',
        '            self.resultCountText:SetText("")',
    )])
    lost_points_event = mutation_copy(runtime, out, "lose-character-points-event", "Core.lua", [(
        'pcall(frame.RegisterEvent, frame, "CHARACTER_POINTS_CHANGED")\n', "",
    )])
    missed_change = "A changed native profile did not invalidate exactly once"
    talent_controls = [
        ("talent-settings-return", runtime, None),
        ("reveal-old-settings-workspace", visible_obsolete, "Wrong workspace visible during PA1/back"),
        ("lose-character-points-event", lost_points_event, missed_change),
    ]
    if talent_fixtures:
        for event, name in (("ACTIVE_COMBAT_CONFIG_CHANGED", "lose-active-combat-config"),
                            ("TRAIT_CONFIG_UPDATED", "lose-trait-config")):
            missing_config = mutation_copy(runtime, out, name, "Core.lua", [(
                f'    pcall(frame.RegisterEvent, frame, "{event}")\n', "",
            )])
            talent_controls.append((name, missing_config, missed_change))
    for name, target, fault in talent_controls:
        arguments = native_talent_args(talent_fixtures, "PA1", build, "direct")
        record, output = run_once(out, name, [lua, NATIVE_TALENT_ROUTES, target.as_posix(), *arguments],
                                  {**inputs, "args": arguments, "driver": digest(NATIVE_TALENT_ROUTES), "fault": fault,
                                   "client_callers": [digest(path) for path in (*talent_fixtures, NATIVE_TALENT_DRIVER)],
                                   "runtime": {path: digest(target / path) for path in ("UI.lua", "Core.lua")}})
        detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    trade_fixtures = native_trade_fixtures(inputs)
    if trade_fixtures:
        unbound_trade = mutation_copy(runtime, out, "lose-trade-update-hook", "AcquisitionHighlights.lua", [(
            '    hookGlobal("TradeFrame_UpdateTargetItem", onUpdated("trade", "tradeEnchant"))\n', "",
        )])
        missing_advice = mutation_copy(runtime, out, "ignore-native-trade-tooltip", "Tooltip.lua", [(
            '    if info and readable(info.append) then return end',
            '    if info and (readable(info.append) or readable(info.getterName) == "GetTradeTargetItem") then return end',
        )])
        arguments = ["G1", build, *menu_source_args(trade_fixtures, 2), "direct"]
        for name, target, fault in (
            ("native-trade-offer", runtime, None),
            ("lose-trade-update-hook", unbound_trade, "has the wrong trade upgrade badge visibility"),
            ("ignore-native-trade-tooltip", missing_advice, "did not publish the expected trade upgrade advice"),
        ):
            key = {**inputs, "driver": digest(NATIVE_TRADE_ROUTES), "tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER),
                   "fixtures": {path.name: digest(path) for path in trade_fixtures}, "args": arguments,
                   "runtime": {path: digest(target / path) for path in ("AcquisitionHighlights.lua", "Tooltip.lua")},
                   "fault": fault}
            record, output = run_once(out, name, [lua, NATIVE_TRADE_ROUTES, target.as_posix(), *arguments], key)
            detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    quest_fixtures = native_quest_fixtures(inputs)
    if quest_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        stale_panel = mutation_copy(runtime, out, "keep-recycled-quest-tooltip", "AcquisitionHighlights.lua", [(
            '            if kind == "quest" then addon:InvalidateOfferTooltip(entry) end\n', "",
        )])
        stale_reward = mutation_copy(runtime, out, "keep-updated-quest-tooltip", "AcquisitionHighlights.lua", [(
            '                or mark and mark.sellValue then\n                addon:InvalidateOfferTooltip(entry)\n',
            '                or mark and mark.sellValue then\n',
        )])
        arguments = [pin, build, "A11o", "recycle"]
        for name, target, failure in (
            ("native-quest-recycle", runtime, None),
            ("keep-recycled-quest-tooltip", stale_panel, "The recycled native quest row retained the retired reward advice"),
            ("keep-updated-quest-tooltip", stale_reward, "The updated native quest row retained the retired reward advice"),
        ):
            key = {**inputs, "driver": digest(NATIVE_QUEST_ROUTES), "tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER),
                   "fixtures": [digest(path) for path in quest_fixtures], "args": arguments, "fault": failure,
                   "runtime": {path: digest(target / path) for path in ("AcquisitionHighlights.lua", "Tooltip.lua")}}
            record, output = run_once(out, name, [lua, NATIVE_QUEST_ROUTES, target, *arguments], key)
            detected = record["exit"] == 0 if failure is None else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
        stale_details = mutation_copy(runtime, out, "keep-quest-details-in-progress", "UI.lua", [(
            "        tostring(versions.details or 0), tostring(self.questRevision or 0),\n",
            "        tostring(versions.details or 0),\n",
        )])
        no_quest_log = mutation_copy(runtime, out, "lose-quest-log-update", "UI.lua", [(
            '        registerEventSafe("QUEST_LOG_UPDATE")\n', "",
        )])
        no_quest_reply = mutation_copy(runtime, out, "lose-quest-reward-reply", "AcquisitionHighlights.lua", [(
            '"QUEST_ITEM_UPDATE", "QUEST_FINISHED", "QUEST_DATA_LOAD_RESULT",',
            '"QUEST_ITEM_UPDATE", "QUEST_FINISHED",',
        )])
        arguments = [pin, build, "A11o", "facts"]
        fact_inputs = {path.name: digest(path) for path in native_quest_fact_fixtures(inputs, quest_fixtures)}
        for name, target, failure in (
            ("native-quest-log-facts", runtime, None),
            ("keep-quest-details-in-progress", stale_details, "Quest Details did not publish Completed for In Dreams"),
            ("lose-quest-log-update", no_quest_log, "A changed quest log did not invalidate its original Details"),
            ("lose-quest-reward-reply", no_quest_reply, "The matching quest result did not prepare Mark of Fordring"),
        ):
            key = {**inputs, "driver": digest(NATIVE_QUEST_ROUTES), "tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER),
                   "fixtures": fact_inputs, "args": arguments, "fault": failure,
                   "runtime": {path: digest(target / path) for path in ("UI.lua", "DetailsSources.lua", "AcquisitionHighlights.lua")}}
            record, output = run_once(out, name, [lua, NATIVE_QUEST_ROUTES, target, *arguments], key)
            detected = record["exit"] == 0 if failure is None else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    merchant_fixtures = native_merchant_fixtures(inputs)
    if merchant_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        sold_out = mutation_copy(runtime, out, "lose-sold-out-comparison", "AcquisitionHighlights.lua", [(
            '        local currency = info and read(info.currencyID, "number")\n',
            '        if info and read(info.numAvailable, "number") == 0 then return end\n'
            '        local currency = info and read(info.currencyID, "number")\n',
        )])
        missing_update = mutation_copy(runtime, out, "lose-merchant-update-hook", "AcquisitionHighlights.lua", [(
            '    hookGlobal("MerchantFrame_Update", onUpdated("vendor"))\n', "",
        )])
        for name, target, mode, failure in (
            ("native-merchant-stock", runtime, "stock", None),
            ("native-merchant-pages", runtime, "direct", None),
            ("lose-sold-out-comparison", sold_out, "stock", "P1c/soldOut first expected"),
            ("lose-merchant-update-hook", missing_update, "direct", "P1o/next first expected"),
        ):
            args = [pin, "P1o", build, mode]
            key = {**inputs, "driver": digest(NATIVE_MERCHANT_ROUTES), "tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER),
                   "fixtures": [digest(path) for path in merchant_fixtures], "args": args, "fault": failure,
                   "runtime": digest(target / "AcquisitionHighlights.lua")}
            record, output = run_once(out, name, [lua, NATIVE_MERCHANT_ROUTES, target, *args], key)
            detected = record["exit"] == 0 if not failure else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    mail_fixtures = native_mail_fixtures(inputs)
    if mail_fixtures:
        uncharged_mail = mutation_copy(runtime, out, "unaccounted-mail-update", "AcquisitionHighlights.lua", [(
            '    hooksecurefunc(panel, method, function(...) return runTimed("acquisition panel update", updated, ...) end)',
            '    hooksecurefunc(panel, method, updated)',
        )])
        missing_mail_advice = mutation_copy(runtime, out, "ignore-native-mail-tooltip", "Tooltip.lua", [(
            '    if info and readable(info.append) then return end',
            '    if info and (readable(info.append) or readable(info.getterName) == "GetInboxItem") then return end',
        )])
        for mode, target, fault in (
            ("take", runtime, None),
            ("settings", runtime, None),
            ("timing", runtime, None),
            ("timing", uncharged_mail, "The native mail update callback escaped whole-addon frame accounting"),
            ("cold", missing_mail_advice, "showed the wrong mail advice"),
        ):
            name = target.name if fault else f"native-mail-{mode}"
            arguments = ["G1", build, *menu_source_args(mail_fixtures, 3), mode]
            key = {**inputs, "driver": digest(NATIVE_MAIL_ROUTES), "tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER),
                   "fixtures": {path.name: digest(path) for path in mail_fixtures}, "args": arguments,
                   "runtime": {path: digest(target / path) for path in ("AcquisitionHighlights.lua", "Tooltip.lua")},
                   "fault": fault}
            record, output = run_once(out, name, [lua, NATIVE_MAIL_ROUTES, target.as_posix(), *arguments], key)
            detected = record["exit"] == 0 if fault is None else record["exit"] != 0 and fault in output.read_text(encoding="utf-8")
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    loot_fixtures = native_loot_fixtures(inputs)
    if loot_fixtures:
        stale_loot_badge = mutation_copy(runtime, out, "ignore-changed-loot-binding", "AcquisitionHighlights.lua", [(
            '            clearKind("loot", true, slot)\n',
            '            if event == "LOOT_SLOT_CLEARED" then clearKind("loot", true, slot) end\n',
        )])
        missing_loot_advice = mutation_copy(runtime, out, "ignore-native-loot-tooltip", "Tooltip.lua", [(
            '    if info and readable(info.append) then return end',
            '    if info and (readable(info.append) or readable(info.getterName) == "GetLootItem") then return end',
        )])
        arguments = ["G1", build, *menu_source_args(loot_fixtures, 3)]
        for name, target, failure in (
            ("native-loot-routes", runtime, None),
            ("ignore-changed-loot-binding", stale_loot_badge, "did not clear the replaced loot badge"),
            ("ignore-native-loot-tooltip", missing_loot_advice, "showed the wrong loot advice"),
        ):
            key = {**inputs, "driver": digest(NATIVE_LOOT_ROUTES), "tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER),
                   "fixtures": {path.name: digest(path) for path in loot_fixtures}, "args": arguments,
                   "runtime": {path: digest(target / path) for path in ("AcquisitionHighlights.lua", "Tooltip.lua")},
                   "fault": failure}
            record, output = run_once(out, name, [lua, NATIVE_LOOT_ROUTES, target, *arguments], key)
            detected = record["exit"] == 0 if not failure else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    group_loot_fixtures = native_group_loot_fixtures(inputs)
    if group_loot_fixtures:
        stale_roll_badge = mutation_copy(runtime, out, "keep-recycled-roll-mark", "AcquisitionHighlights.lua", [(
            'local function clearMark(row, forget, quiet)\n',
            'local function clearMark(row, forget, quiet)\n'
            '    if marks[row] and marks[row].entry.kind == "roll" then return end\n',
        )])
        missing_roll_link = mutation_copy(runtime, out, "ignore-roll-tooltip-link", "AcquisitionHighlights.lua", [(
            '            if not itemIdFromLink(link) then\n'
            '                link, itemId = getInfoLink(call(C_TooltipInfo and C_TooltipInfo.GetLootRollItem, id))',
            '            if link and not itemIdFromLink(link) then\n'
            '                link, itemId = getInfoLink(call(C_TooltipInfo and C_TooltipInfo.GetLootRollItem, id))',
        )])
        missing_roll_advice = mutation_copy(runtime, out, "ignore-native-roll-tooltip", "Tooltip.lua", [(
            '    if info and readable(info.append) then return end',
            '    if info and (readable(info.append) or readable(info.getterName) == "GetLootRollItem") then return end',
        )])
        arguments = ["G1", build, *menu_source_args(group_loot_fixtures, 5), "direct"]
        for name, target, failure in (
            ("native-group-loot-routes", runtime, None),
            ("keep-recycled-roll-mark", stale_roll_badge, "A recycled group loot card retained its old badge"),
            ("ignore-roll-tooltip-link", missing_roll_link, "showed the wrong roll badge"),
            ("ignore-native-roll-tooltip", missing_roll_advice, "showed the wrong roll advice"),
        ):
            key = {**inputs, "driver": digest(NATIVE_GROUP_LOOT_ROUTES), "tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER),
                   "fixtures": [digest(path) for path in group_loot_fixtures], "args": arguments,
                   "runtime": {path: digest(target / path) for path in ("AcquisitionHighlights.lua", "Tooltip.lua")},
                   "fault": failure}
            record, output = run_once(out, name, [lua, NATIVE_GROUP_LOOT_ROUTES, target, *arguments], key)
            detected = record["exit"] == 0 if not failure else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
        arguments = ["Q1", build, *menu_source_args(group_loot_fixtures, 5), "queue"]
        for name, target, failure in (
            ("native-group-loot-queue", runtime, None),
            ("keep-dequeued-roll-mark", stale_roll_badge, "cancelFront immediate expected Mark of Fordring|false|"),
        ):
            key = {**inputs, "driver": digest(NATIVE_GROUP_LOOT_ROUTES), "model": digest(NATIVE_GROUP_LOOT_QUEUE),
                   "tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER), "fixtures": [digest(path) for path in group_loot_fixtures],
                   "args": arguments, "runtime": digest(target / "AcquisitionHighlights.lua"), "fault": failure}
            record, output = run_once(out, name, [lua, NATIVE_GROUP_LOOT_ROUTES, target, *arguments], key)
            detected = record["exit"] == 0 if not failure else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    auction_fixtures = native_auction_fixtures(inputs)
    if auction_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        hide_owned = mutation_copy(runtime, out, "hide-owned-auction-badge", "AcquisitionHighlights.lua", [(
            '        if id and id > 0 then\n            local key = read(data.itemKey, "table")',
            '        if id and id > 0 and not read(data.containsOwnerItem, "boolean") then\n'
            '            local key = read(data.itemKey, "table")',
        )])
        omit_bids = mutation_copy(runtime, out, "omit-native-auction-bids", "AcquisitionHighlights.lua", [(
            '"ITEM_SEARCH_RESULTS_ADDED", "BIDS_UPDATED",',
            '"ITEM_SEARCH_RESULTS_ADDED",',
        )])
        arguments = [pin, build, "A1", "direct"]
        for name, target, failure in (
            ("native-auction-routes", runtime, None),
            ("hide-owned-auction-badge", hide_owned, "The self-owned Lionheart Helm has no correct badge"),
            ("omit-native-auction-bids", omit_bids, "The addon did not receive BIDS_UPDATED"),
        ):
            key = {**inputs, "driver": digest(NATIVE_AUCTION_ROUTES), "tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER),
                   "fixtures": [digest(path) for path in auction_fixtures], "args": arguments,
                   "runtime": digest(target / "AcquisitionHighlights.lua"), "fault": failure}
            record, output = run_once(out, name, [lua, NATIVE_AUCTION_ROUTES, target, *arguments], key)
            detected = record["exit"] == 0 if not failure else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
        results.extend(auction_workspace_controls(out, lua, runtime, inputs, pin, build, auction_fixtures))
        results.extend(auction_pair_controls(out, lua, runtime, inputs, pin, build, auction_fixtures, hide_owned))
        results.extend(auction_tab_controls(out, lua, runtime, inputs, pin, build, auction_fixtures))
    professions_fixtures = native_profession_fixtures(inputs)
    if professions_fixtures:
        missing_show = mutation_copy(runtime, out, "lose-trade-skill-show", "AcquisitionHighlights.lua", [(
            '"TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE",', '"TRADE_SKILL_CLOSE",',
        )])
        stale_output = mutation_copy(runtime, out, "lose-crafting-output-hook", "AcquisitionHighlights.lua", [(
            '    hookPanelUpdate(craftingForm(), "UpdateOutputItem", "crafting", "crafting")\n', "",
        )])
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        arguments = [pin, build]
        for name, target, failure in (
            ("native-professions", runtime, None),
            ("lose-trade-skill-show", missing_show, "open omitted the Lionheart Helm crafting badge"),
            ("lose-crafting-output-hook", stale_output, "withheld left a visible stale crafting badge"),
        ):
            key = {**inputs, "driver": digest(NATIVE_PROFESSIONS), "args": arguments, "fault": failure,
                   "fixtures": [digest(path) for path in professions_fixtures],
                   "runtime": digest(target / "AcquisitionHighlights.lua")}
            record, output = run_once(out, name, [lua, NATIVE_PROFESSIONS, target, *arguments], key)
            detected = record["exit"] == 0 if failure is None else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
        missing_crafted_advice = mutation_copy(runtime, out, "ignore-crafted-output-tooltip", "Tooltip.lua", [(
            "    if info and readable(info.append) then return end",
            '    if info and (readable(info.append) or readable(info.getterName) == "GetRecipeResultItem") then return end',
        )])
        arguments = [pin, build, "tooltip"]
        tooltip_sources = [digest(path) for path in (*professions_fixtures, NATIVE_TOOLTIP_DRIVER, NATIVE_CRAFTED_TOOLTIP)]
        for name, target, failure in (
            ("native-profession-tooltip", runtime, None),
            ("ignore-crafted-output-tooltip", missing_crafted_advice, "first omitted the native Lionheart Helm upgrade advice"),
        ):
            key = {**inputs, "driver": digest(NATIVE_PROFESSIONS), "args": arguments, "fault": failure,
                   "fixtures": tooltip_sources, "runtime": digest(target / "Tooltip.lua")}
            record, output = run_once(out, name, [lua, NATIVE_PROFESSIONS, target, *arguments], key)
            detected = record["exit"] == 0 if failure is None else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
        delayed_setting = mutation_copy(runtime, out, "delay-crafting-settings", "UI.lua", [(
            "                highlights:SettingsChanged(key)\n",
            "                if key == \"crafting\" then C_Timer.After(.1, function() highlights:SettingsChanged(key) end)\n"
            "                else highlights:SettingsChanged(key) end\n",
        )])
        missing_child_show = mutation_copy(runtime, out, "ignore-crafting-show-callback", "AcquisitionHighlights.lua", [(
            "    local function onShow()\n        if observer then observer:Open(frame, kind); observer:Schedule() end",
            "    local function onShow()\n        if kind == \"crafting\" then return end\n"
            "        if observer then observer:Open(frame, kind); observer:Schedule() end",
        )])
        settings_routes = [digest(path) for path in
                           (*professions_fixtures, *native_chat_fixtures(inputs), NATIVE_CHAT, NATIVE_PROFESSION_SETTINGS)]
        for name, target, origin, failure in (
            ("native-profession-settings", runtime, "CS1", None),
            ("delay-crafting-settings", delayed_setting, "CS1", "CS1/toggle first showed a crafting badge inconsistent"),
            ("ignore-crafting-show-callback", missing_child_show, "BS1", "BS1/craft first showed a crafting badge inconsistent"),
        ):
            arguments = [pin, build, origin, "direct"]
            key = {**inputs, "driver": digest(NATIVE_PROFESSIONS), "args": arguments, "fault": failure,
                   "fixtures": settings_routes,
                   "runtime": [digest(target / path) for path in ("UI.lua", "AcquisitionHighlights.lua")]}
            record, output = run_once(out, name, [lua, NATIVE_PROFESSIONS, target, *arguments], key)
            detected = record["exit"] == 0 if failure is None else record["exit"] != 0 and failure in output.read_text()
            results.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    results.extend(plan28_controls(out, lua, runtime, inputs))
    return {"status": "passed" if all(case["detected_as_expected"] for case in results) else "failed", "cases": results,
            "pinned_native_auction_controls": "recorded" if auction_fixtures else "skipped",
            "pinned_guide_item_menu_controls": "recorded" if ammo_compare_fixtures(inputs) else "skipped",
            "pinned_carried_variant_reference": "recorded" if carried_variant_fixtures(inputs) else "skipped",
            "pinned_native_profession_controls": "recorded" if professions_fixtures else "skipped",
            "pinned_native_group_loot_controls": "recorded" if group_loot_fixtures else "skipped",
            "pinned_native_trade_controls": "recorded" if trade_fixtures else "skipped",
            "pinned_native_loot_controls": "recorded" if loot_fixtures else "skipped",
            "pinned_native_mail_controls": "recorded" if mail_fixtures else "skipped",
            "pinned_native_merchant_controls": "recorded" if merchant_fixtures else "skipped",
            "pinned_native_quest_controls": "recorded" if quest_fixtures else "skipped",
            "pinned_native_defense_controls": "recorded" if defense_fixtures else "skipped",
            "pinned_native_leveling_tooltip_controls": "recorded" if leveling_tooltip_fixtures else "skipped",
            "pinned_native_spellbook_controls": "recorded" if spellbook_fixtures else "skipped",
            "pinned_native_recipe_controls": "recorded" if recipe_fixtures else "skipped",
            "pinned_native_reputation_controls": "recorded" if reputation_fixtures else "skipped",
            "pinned_adaptive_sort_controls": "recorded" if menu_fixtures else "skipped",
            "pinned_native_bank_controls": "recorded" if bank_fixtures else "skipped",
            "pinned_native_talent_controls": "recorded" if talent_fixtures else "contract",
            "pinned_guide_seller_search": "recorded" if head_callers else "contract",
            "pinned_reported_seller_controls": "recorded" if reported_sellers else "skipped",
            "pinned_head_item_callback": "recorded" if item_fixtures else "skipped"}


def wishlist_storage_display(destination):
    pane, relevance, owned = destination[:3]
    settings = {"S": "Settings/Back to BiS List", "T": "Settings/Back to Wishlist"}
    if pane in settings:
        return settings[pane]
    if pane == "L":
        ids = (19325, 272409, 10795, 22339, 22433, 11669, 17045, 272408, 13098)
        return "L/Item,Wowhead,For you,Where to go,Owned/" + ",".join(f"{item}:Missing" for item in ids)
    choices = {"a": ("All saved items", (18718, 22334, 22253)),
               "s": ("Selected spec", (18718,)),
               "c": ("Any Paladin spec", (18718, 22334))}
    text, ids = choices[relevance]
    if owned == "1":
        ids = sorted(ids, key=lambda item: item == 22334)
    rows = ",".join(f"{item}:{'Bags' if item == 22334 and owned == '1' else 'Missing'}" for item in ids)
    return f"{pane}/Item,Recommendation,Where to go,Owned/{text}/{rows}"


def wishlist_storage_transitions(out, lua, runtime, inputs, build, fixtures):
    pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
    return transition_ledger(out, lua, runtime, inputs, WISHLIST_STORAGE, WISHLIST_STORAGE_STATES,
                             WISHLIST_STORAGE_ACTIONS, lambda start: [pin, start, build], fixtures=fixtures,
                             publications_required=True, walk_pairs=True, settled_display=wishlist_storage_display)


def wishlist_compare_settings_transitions(out, lua, runtime, inputs, arguments, fixtures):
    destinations = {state: {action: edges.get(action) for action in WISHLIST_COMPARE_SETTINGS_ACTIONS}
                    for state, edges in WISHLIST_COMPARE_SETTINGS_EDGES.items()}
    return transition_ledger(out, lua, runtime, inputs, WISHLIST_COMPARE_SETTINGS, tuple(destinations),
                             WISHLIST_COMPARE_SETTINGS_ACTIONS, lambda start: [*arguments, start], fixtures=fixtures,
                             publications_required=True, walk_pairs=True, direct_publications_required=True,
                             destinations=destinations)


def wishlist_sort_destinations():
    """The native chooser, headings and Settings overlay operate on one saved sort."""
    destinations = {}
    defaults = dict.fromkeys(WISHLIST_SORT_ORDERS, "asc") | {"owned": "desc", "best_upgrade": "desc"}
    for sort in WISHLIST_SORT_ORDERS:
        for direction in ("asc", "desc"):
            opposite = "desc" if direction == "asc" else "asc"
            current, menu, settings = (f"{pane}/{sort}/{direction}" for pane in "WMS")
            headings = {action: f"W/{key}/{opposite if sort == key else defaults[key]}"
                        for action, key in WISHLIST_SORT_HEADINGS.items()}
            choices = {key: f"W/{key}/{direction if sort == key else defaults[key]}" for key in WISHLIST_SORT_ORDERS}
            blank = dict.fromkeys(WISHLIST_SORT_ACTIONS)
            destinations[current] = blank | headings | {"menu": menu, "settings": settings}
            destinations[menu] = blank | headings | choices | {"menu": current, "settings": settings,
                                                               "dismiss": current, "direction": f"W/{sort}/{opposite}"}
            destinations[settings] = blank | {"back": current, "settings": settings}
    return destinations


def wishlist_sorted_display(destination):
    pane, sort, direction = destination.split("/")
    if pane == "S":
        return f"Settings/Back to Wishlist/{sort}/{direction}"
    return f"{destination}:{WISHLIST_SORT_ORDERS[sort][direction]}"


def wishlist_sort_transitions(out, lua, runtime, inputs, arguments, fixtures):
    destinations = wishlist_sort_destinations()
    return transition_ledger(out, lua, runtime, inputs, WISHLIST_SORT, tuple(destinations), WISHLIST_SORT_ACTIONS,
                             lambda start: [*arguments, start], fixtures=fixtures, publications_required=True,
                             walk_pairs=True, direct_publications_required=True, destinations=destinations,
                             settled_display=wishlist_sorted_display)


WISHLIST_SORT_OWNERSHIP_ACTIONS = ("menu", "dismiss", "item", "owned", "direction", "settings", "back",
                                  "take", "remove", "duplicate")


def wishlist_sort_ownership_destinations():
    destinations = {}
    for pane, sort, direction, owned in product("WMS", "IO", "ad", "01"):
        for dirty in ("01" if pane == "S" else "0"):
            state = f"{pane}/{sort}/{direction}/{owned}/{dirty}"
            edges = dict.fromkeys(WISHLIST_SORT_OWNERSHIP_ACTIONS)
            edges["settings"] = f"S/{sort}/{direction}/{owned}/{dirty}"
            edges["duplicate"] = state
            if pane == "S":
                edges["back"] = f"W/{sort}/{direction}/{owned}/0"
            else:
                opposite = "W" if pane == "M" else "M"
                edges["menu"] = f"{opposite}/{sort}/{direction}/{owned}/0"
            if pane == "M":
                edges["dismiss"] = f"W/{sort}/{direction}/{owned}/0"
                edges["direction"] = f"W/{sort}/{'d' if direction == 'a' else 'a'}/{owned}/0"
                edges["item"] = f"W/I/{direction if sort == 'I' else 'a'}/{owned}/0"
                edges["owned"] = f"W/O/{direction if sort == 'O' else 'd'}/{owned}/0"
            verb, next_owned = ("take", "1") if owned == "0" else ("remove", "0")
            edges[verb] = f"{pane}/{sort}/{direction}/{next_owned}/{int(pane == 'S')}"
            destinations[state] = edges
    return destinations


def wishlist_sorted_ownership_display(destination):
    pane, sort, direction, owned, _ = destination.split("/")
    if pane == "S":
        return f"Settings/Back to Wishlist/{sort}/{direction}"
    order = {
        ("I", "d", "0"): (22253, 18718, 22334),
        ("I", "d", "1"): (22253, 18718, 22334),
        ("O", "a", "1"): (18718, 22253, 22334),
    }.get((sort, direction, owned), (22334, 18718, 22253))
    rows = ",".join(f"{item}:{'Bags' if item == 22334 and owned == '1' else 'Missing'}" for item in order)
    return f"{pane}/{sort}/{direction}/{rows}"


def verify_wishlist_sort_ownership_publications(lines, destinations):
    published = False
    for number, line in enumerate(lines, 1):
        fields = line.rstrip("\r\n").split("\t")
        if fields[0] in ("direct-start", "walk-start"):
            published = False
        if fields[0] != "publication":
            continue
        _, source, action, phase, _, actual, *_ = fields
        target = destinations[source][action]
        wanted = wishlist_sorted_ownership_display(target or source)
        if actual == wanted:
            published = True
            continue
        if published or target is None or phase == "settled":
            raise ValueError(f"A stale Wishlist publication followed the result at line {number}")
        pane, _, _, _, dirty = source.split("/")
        retained = None
        if pane == "S" and action == "back" and dirty == "1":
            retained = "loading"
        elif pane != "S" and action in ("take", "remove"):
            retained = wishlist_sorted_ownership_display(source)
        elif action in ("item", "owned", "direction"):
            _, order, direction, _, _ = target.split("/")
            old_rows = wishlist_sorted_ownership_display(source).split("/", 3)[3]
            retained = f"W/{order}/{direction}/{old_rows}"
        if retained != actual:
            raise ValueError(f"The Wishlist sort and ownership model rejected the publication at line {number}")


def wishlist_sort_ownership_transitions(out, lua, runtime, inputs, arguments, fixtures):
    destinations = wishlist_sort_ownership_destinations()

    def replay(directory, name, origin, driver_args, key):
        record, log = run_once(directory, name, [lua, WISHLIST_SORT_OWNERSHIP, runtime, *driver_args], key)
        if record["exit"] == 0:
            try:
                with log.open(encoding="utf-8") as trace:
                    verify_wishlist_sort_ownership_publications(trace, destinations)
            except (ValueError, KeyError) as exc:
                dump(directory / f"{name}-publication-error.json", {"origin": origin, "reason": str(exc), "log": log.name})
                return {**record, "exit": 2}, log
        return record, log

    return transition_ledger(out, lua, runtime, inputs, WISHLIST_SORT_OWNERSHIP, tuple(destinations),
                             WISHLIST_SORT_OWNERSHIP_ACTIONS, lambda start: [*arguments, start],
                             fixtures=fixtures, replay=replay, publications_required=True, walk_pairs=True,
                             direct_publications_required=True, destinations=destinations,
                             settled_display=wishlist_sorted_ownership_display)


def guide_compare_settings_transitions(out, lua, runtime, inputs, build, callers):
    destinations = {state: {action: edges.get(action) for action in GUIDE_COMPARE_SETTINGS_ACTIONS}
                    for state, edges in GUIDE_COMPARE_SETTINGS_EDGES.items()}
    return transition_ledger(out, lua, runtime, inputs, GUIDE_COMPARE_SETTINGS, tuple(destinations),
                             GUIDE_COMPARE_SETTINGS_ACTIONS, lambda start: [*menu_source_args(callers, 2), build, start],
                             fixtures=guide_compare_settings_fixtures(callers), publications_required=True, walk_pairs=True,
                             direct_publications_required=True, destinations=destinations)


def guide_seller_search_transitions(out, lua, runtime, inputs, build, callers):
    destinations = {state: dict(zip(GUIDE_SELLER_ACTIONS, choices, strict=True))
                    for state, choices in GUIDE_SELLER_DESTINATIONS.items()}
    return transition_ledger(out, lua, runtime, inputs, GUIDE_SELLER_SEARCH, tuple(destinations), GUIDE_SELLER_ACTIONS,
                             lambda start: [build, str(callers[0]), "walk", start],
                             fixtures=(*callers, TRANSITION_WALK), publications_required=True, walk_pairs=True,
                             destinations=destinations)


def auction_workspace_transitions(out, lua, runtime, inputs, pin, build, callers):
    states = tuple(native + pane for native in NATIVE_AUCTION_STATES for pane in "WLSH")
    actions = ("panel", "settings", "return", *NATIVE_AUCTION_ACTIONS)
    return transition_ledger(out, lua, runtime, inputs, NATIVE_AUCTION_ROUTES, states, actions,
                             lambda start: [pin, build, start, "workspaces", str(AUCTION_WORKSPACES)],
                             model=AUCTION_WORKSPACES, fixtures=(*callers, NATIVE_TOOLTIP_DRIVER, TRANSITION_WALK),
                             publications_required=True, walk_pairs=True)


def auction_pair_model(out):
    from tools import forever_native_auction_pairs as model

    out.mkdir(exist_ok=True)
    path = out / "auction-paired-model.tsv"
    write_text(path, model.model_text())
    return model, path


def verify_auction_pair_publications(lines, model):
    for number, line in enumerate(lines, 1):
        fields = line.rstrip("\r\n").split("\t")
        if fields[0] != "publication":
            continue
        if len(fields) not in {6, 7} or fields[1] not in model.ROUTES or fields[2] not in model.ACTIONS:
            raise ValueError(f"Malformed auction publication at line {number}")
        _, start, action, stage, expected, observed, *_ = fields
        wanted = model.display(model.ROUTES[start][action] or start)
        if stage not in {"first", "intervening", "settled"} or expected != wanted or observed != wanted:
            raise ValueError(f"Auction publication disagrees with its independent display at line {number}")


def auction_pair_inputs(inputs, pin, callers, model_file):
    relative = {Path(path).relative_to(pin).as_posix(): digest(path) for path in callers}
    return {**inputs, "auction_callers": relative, "auction_paired_driver": digest(NATIVE_AUCTION_PAIRS),
            "auction_paired_model": digest(model_file), "native_tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER)}


def auction_pair_transitions(out, lua, runtime, inputs, pin, build, callers):
    model, path = auction_pair_model(out)
    evidence = auction_pair_inputs(inputs, pin, callers, path)
    args = lambda start: [pin, build, start, "paired-walk", str(NATIVE_AUCTION_PAIRS), str(path)]
    return transition_ledger(out, lua, runtime, evidence, NATIVE_AUCTION_ROUTES, model.STATES, model.ACTIONS, args,
                             model=path, fixtures=(TRANSITION_WALK, NATIVE_TOOLTIP_DRIVER), publications_required=True,
                             walk_pairs=True, settled_display=model.display, destinations=model.ROUTES,
                             direct_publications_required=True,
                             validate_publications=lambda lines: verify_auction_pair_publications(lines, model))


def auction_pair_controls(out, lua, runtime, inputs, pin, build, callers, owned):
    _, model = auction_pair_model(out)
    skip_second = mutation_copy(runtime, out, "skip-second-native-auction", "AcquisitionHighlights.lua", [(
        '    visitScroll(box, only, function(row)\n        local data = shown(row) and read(row.rowData, "table")',
        '    local inspected = 0\n    visitScroll(box, only, function(row)\n        inspected = inspected + 1\n'
        '        local data = shown(row) and read(row.rowData, "table")\n'
        '        if inspected > 1 and data and read(data.containsOwnerItem, "boolean") == false then return end',
    )])
    args = [pin, build, "S/O2", "paired-direct", str(NATIVE_AUCTION_PAIRS), str(model)]
    key = {**auction_pair_inputs(inputs, pin, callers, model), "script": digest(NATIVE_AUCTION_ROUTES), "args": args}
    outcomes = []
    for label, target, fault in (
        ("native-auction-two-rows", runtime, None),
        ("skip-second-native-auction", skip_second,
         "S/O2 available first expected S/A2/11/Tess and observed S/A2/10/Tess"),
        ("hide-owned-second-auction", owned, "L/P owned first expected L/O0/11/- and observed L/O0/10/-"),
    ):
        record, log = run_once(out, label, [lua, NATIVE_AUCTION_ROUTES, target, *args],
                               {**key, "fault": fault, "runtime": digest(target / "AcquisitionHighlights.lua")})
        detected = record["exit"] == 0 if not fault else record["exit"] != 0 and fault in log.read_text(encoding="utf-8")
        outcomes.append({"case": label, "exit": record["exit"], "detected_as_expected": detected})
    return outcomes


def auction_tab_model(out, *, counts=False):
    from tools import forever_native_auction_tabs as model

    if counts:
        model = model.Listings
    out.mkdir(exist_ok=True)
    path = out / ("native-auction-counts.tsv" if counts else "native-auction-tab-model.tsv")
    write_text(path, model.model_text())
    return model, path


def auction_tab_inputs(inputs, pin, callers, path):
    files = native_auction_tab_fixtures(inputs, callers)
    return {**inputs, "auction_callers": {source.relative_to(pin).as_posix(): digest(source) for source in files},
            "auction_tab_driver": digest(NATIVE_AUCTION_TABS), "auction_tab_model": digest(path),
            "native_tooltip_driver": digest(NATIVE_TOOLTIP_DRIVER)}


def auction_tab_transitions(out, lua, runtime, inputs, pin, build, callers, *, counts=False):
    model, path = auction_tab_model(out, counts=counts)
    evidence = auction_tab_inputs(inputs, pin, callers, path)
    args = lambda origin: [pin, build, origin, "auction-tabs-walk", str(NATIVE_AUCTION_TABS), str(path)]
    return transition_ledger(out, lua, runtime, evidence, NATIVE_AUCTION_ROUTES, model.STATES, model.ACTIONS, args,
                             model=path, fixtures=(TRANSITION_WALK, NATIVE_TOOLTIP_DRIVER), publications_required=True,
                             walk_pairs=True, settled_display=model.display, destinations=model.ROUTES,
                             direct_publications_required=True,
                             validate_publications=lambda lines: verify_auction_pair_publications(lines, model))


def auction_tab_controls(out, lua, runtime, inputs, pin, build, callers):
    _, path = auction_tab_model(out)
    fixture = NATIVE_AUCTION_ROUTES.read_text(encoding="utf-8")
    run_tab = "    return dofile(assert(arg[6]))({\n        harness = H, ui = ui, addon = addon, house = root,"
    faults = (
        ("keep-former-buy-tab", run_tab,
         '    local showAuctions = modeTabs.Auctions:GetScript("OnClick")\n'
         '    modeTabs.Auctions:SetScript("OnClick", function(button)\n'
         '        if not buy:IsVisible() then showAuctions(button) end\n'
         '    end)\n' + run_tab, "L/L22", "L/L22/auctions first expected"),
        ("keep-hidden-auctions-subscribed", '    frames:SetScript("OnHide", frames.OnHide)\n',
         '    frames:SetScript("OnHide", noop)\n', "S/S2", "Native Auction House event reached the wrong receiver"),
    )
    scenarios = [("native-auction-tabs-direct", NATIVE_AUCTION_ROUTES, "S/L22", None)]
    for name, anchor, replacement, origin, failure in faults:
        if fixture.count(anchor) != 1:
            raise ValueError(f"The native Auction House fixture anchor changed for {name}")
        variant = out / f"{name}.lua"
        write_text(variant, fixture.replace(anchor, replacement))
        scenarios.append((name, variant, origin, failure))
    result = []
    _, counts_path = auction_tab_model(out, counts=True)
    stale = out / "auction-ignore-empty.lua"
    anchor = "frames.SetDataProviderIndexRange = function(_, count) range = count end"
    if fixture.count(anchor) != 1:
        raise ValueError("Missing native auction count receiver")
    write_text(stale, fixture.replace(anchor, anchor.replace("range = count", "if count > 0 then range = count end")))
    scenarios = [(*row, path) for row in scenarios] + [
        ("native-auction-counts-direct", NATIVE_AUCTION_ROUTES, "L/A121", None, counts_path),
        ("auction-ignore-empty", stale, "L/A121", "L/A121/ownedEmpty first expected", counts_path),
    ]
    for name, driver, origin, failure, model_path in scenarios:
        evidence = auction_tab_inputs(inputs, pin, callers, model_path)
        args = [pin, build, origin, "auction-tabs-direct", str(NATIVE_AUCTION_TABS), str(model_path)]
        key = {**evidence, "native_fixture_driver": digest(driver), "origin": origin, "fault": failure}
        record, log = run_once(out, name, [lua, driver, runtime, *args], key)
        detected = record["exit"] == 0 if not failure else record["exit"] != 0 and failure in log.read_text(encoding="utf-8")
        result.append({"case": name, "exit": record["exit"], "detected_as_expected": detected})
    return result


def verify_direct_publications(lines, origin, outcomes, settled_display=str):
    active, seen_controls = None, set()
    observed = 0
    for number, line in enumerate(lines, 1):
        fields = line.rstrip("\r\n").split("\t")
        if fields[0] == "walk-start" or fields[:2] == ["model", "pair"]:
            if active or seen_controls != outcomes.keys():
                raise ValueError(f"Ordered walk started before direct evidence finished at line {number}")
            return observed
        if fields[0] == "direct-start":
            if len(fields) != 4 or active or fields[1] != origin or fields[2] not in outcomes or fields[2] in seen_controls:
                raise ValueError(f"Unexpected direct execution at line {number}")
            if fields[3] != str(len(seen_controls) + 1):
                raise ValueError(f"Unmatched direct execution number at line {number}")
            action = fields[2]
            active = {"action": action, "expected": outcomes[action] or "unavailable", "stage": "started"}
        elif fields[0] == "publication":
            if not active or len(fields) != 6 or fields[1:3] != [origin, active["action"]]:
                raise ValueError(f"Unbound direct publication at line {number}")
            stage, want, actual = fields[3:]
            allowed = want.removeprefix("one of ").split("|") if want.startswith("one of ") else [want]
            if actual not in allowed:
                raise ValueError(f"Incorrect direct publication at line {number}")
            if stage == "immediate" and active["stage"] == "started":
                pass
            elif stage == "workspace" and active["stage"] in {"started", "first"}:
                pass
            elif stage == "first" and active["stage"] == "started":
                active["stage"] = "first"
            elif stage == "intervening" and active["stage"] == "first":
                pass
            elif stage == "settled" and active["stage"] == "first":
                destination = outcomes[active["action"]] or origin
                if actual != settled_display(destination):
                    raise ValueError(f"Direct settled display disagrees with {destination} at line {number}")
                active["stage"] = "settled"
            else:
                raise ValueError(f"Missing or out-of-order direct first or settled draw at line {number}")
            observed += 1
        elif fields[:2] == ["model", "direct"]:
            if not active or active["stage"] != "settled":
                raise ValueError(f"Direct execution lacks a matching first or settled draw at line {number}")
            action, expected = active["action"], active["expected"]
            if fields[2:] != [origin, action, expected, outcomes[action] or origin]:
                raise ValueError(f"Direct destination disagrees with the independent model at line {number}")
            seen_controls.add(action)
            active = None
    raise ValueError("The direct evidence ended before the first ordered pair")


def transition_ledger(out, lua, runtime, inputs, script, states, actions, args, model=None, fixtures=(),
                      publications_required=False, replay=None, walk_pairs=False, settled_display=None, destinations=None,
                      direct_publications_required=False, validate_publications=None):
    if direct_publications_required and destinations is None:
        raise ValueError("Strict direct publications require an independent destination table")
    out.mkdir(exist_ok=True)
    by_source = actions if isinstance(actions, dict) else dict.fromkeys(states, actions)
    if destinations is not None and (destinations.keys() != by_source.keys() or any(
            outcomes.keys() != set(by_source[state]) or any(goal is not None and goal not in by_source
                                                          for goal in outcomes.values())
            for state, outcomes in destinations.items())):
        raise ValueError("The independent destination table does not match the model")
    all_direct = {(source, action) for source in states for action in by_source[source]}
    all_pairs = {(source, destination) for source in states for destination in states}
    direct, pairs, published, runs = {}, {}, [], {}
    observations, publication_sources, reused_sources = [], set(), set()
    walked_steps = 0
    invalid_paths, invalid_replays = {}, {}
    # Keep case-only state names distinct on case-insensitive file systems.
    checkpoint_names = {state: f"from-{state.encode().hex()}" for state in states}
    progress_path = out / "outstanding.json"
    invalidated = set()
    if progress_path.is_file():
        try:
            previous = json.loads(progress_path.read_text(encoding="utf-8"))
            source_replays = previous["source_replays"]
            invalidated = set(previous.get("pending_invalidated_origins", ()))
            invalidated.update(state for state in previous.get("invalid_source_logs", ()) if source_replays.get(state) == 0)
            invalidated.update(state for state in previous.get("publication_sources", ()) if source_replays.get(state) == 0)
        except (ValueError, KeyError, TypeError, AttributeError):
            invalidated = set()
    invalidated.intersection_update(states)

    def checkpoint(aggregate=False):
        if aggregate:
            dump(out / "transitions.json", published)
            dump(out / "publications.json", observations)
        dump(progress_path, {
            "source_replays": {source: runs.get(source, "pending") for source in states},
            "source_receipts": {source: f"{name}.json" for source, name in checkpoint_names.items()},
            "checkpoint_reuses": [source for source in states if source in reused_sources],
            "pending_invalidated_origins": sorted(invalidated),
            "aggregate_ready": aggregate,
            "direct": sorted(all_direct - direct.keys()),
            "pairs": sorted((all_pairs - pairs.keys()) | invalid_paths.keys()),
            "invalid_path_steps": list(invalid_paths.values()),
            "invalid_source_logs": invalid_replays,
            "publication_sources": sorted(set(states) - publication_sources) if publications_required else [],
        })
    checkpoint()
    for start in states:
        name = checkpoint_names[start]
        if start in invalidated:
            receipt = out / f"{name}.json"
            if receipt.is_file():
                log = out / f"{name}.log"
                log_key = digest(log)[:16] if log.is_file() else "missing-log"
                archive = out / "invalidated" / name / f"{digest(receipt)[:16]}-{log_key}"
                archive.mkdir(parents=True, exist_ok=True)
                if log.is_file():
                    shutil.copyfile(log, archive / log.name)
                receipt.replace(archive / receipt.name)
        driver_args = args(start)
        key = {**inputs, "driver": digest(script), "state": start, "states": states,
               "actions": list(by_source[start]), "args": driver_args,
               "harness": digest(ROOT / "tests/lua_ui_harness.lua")}
        if destinations is not None:
            key["destinations"] = destinations
        if direct_publications_required:
            key["direct_publications_required"] = True
        if model is not None:
            key["model"] = digest(model)
        if fixtures:
            key["fixtures"] = {path.name: digest(path) for path in fixtures}
        if replay is None:
            record, output = run_once(out, name, [lua, script, runtime.as_posix(), *driver_args], key)
        else:
            record, output = replay(out, name, start, driver_args, key)
        runs[start] = record["exit"]
        if record["exit"] != 0:
            invalidated.discard(start)
            checkpoint()
            continue
        if direct_publications_required or validate_publications:
            try:
                if direct_publications_required:
                    with output.open(encoding="utf-8") as log:
                        verify_direct_publications(log, start, destinations[start], settled_display or str)
                if validate_publications:
                    with output.open(encoding="utf-8") as log:
                        validate_publications(log)
            except ValueError as error:
                invalid_replays[start] = {"reason": str(error), "log": output.name}
                invalidated.discard(start)
                checkpoint()
                continue
        # Each source log is its resumable publication record. Only rebuild
        # the collection-wide files once, after checking the legal edges.
        source_direct, source_pairs = {}, {}
        source_transitions, source_observations = [], []
        walked, walk_state, active_step = [], start, None
        with output.open(encoding="utf-8") as log:
            for line_number, line in enumerate(log, 1):
                if not line.startswith(("model\t", "publication\t", "walk-start\t", "walk\t")):
                    continue
                fields = line.rstrip("\r\n").split("\t")
                try:
                    kind = fields[0]
                    if kind == "walk-start":
                        if len(fields) != 5:
                            raise ValueError("Incorrect number of walk start fields")
                        _, origin, source, action, token = fields
                        if (not walk_pairs or active_step is not None or origin != start or source != walk_state
                                or token != str(len(walked) + 1) or action not in by_source[source]):
                            raise ValueError("Unexpected walk start")
                        active_step = {"source": source, "action": action, "token": token, "first": False, "settled": None}
                        continue
                    if len(fields) != (7 if kind == "publication" and active_step else 6):
                        raise ValueError("Incorrect number of replay fields")
                    if kind == "publication":
                        _, source, action, phase, expected, seen = fields[:6]
                        allowed = expected.removeprefix("one of ").split("|") if expected.startswith("one of ") else [expected]
                        if action not in by_source.get(source, ()) or phase not in {
                                "immediate", "first", "intervening", "workspace", "settled"} or seen not in allowed:
                            raise ValueError("Unexpected publication")
                        observation = {"replay_start": start, "state": source, "action": action,
                                       "phase": phase, "expected": expected, "observed": seen}
                        if active_step:
                            if (source, action, fields[6]) != (active_step["source"], active_step["action"], active_step["token"]):
                                raise ValueError("Publication belongs to a different walk execution")
                            if active_step["settled"] is not None or phase == "first" and active_step["first"]:
                                raise ValueError("Unexpected publication order in walk step")
                            observation["walk_step"] = int(fields[6])
                            if phase == "first":
                                active_step["first"] = True
                            elif phase == "settled":
                                active_step["settled"] = seen
                        source_observations.append(observation)
                        continue
                    if kind == "walk":
                        _, origin, source, action, expected, seen = fields
                        if (not active_step or origin != start or source != active_step["source"]
                                or action != active_step["action"] or expected not in by_source or expected != seen):
                            raise ValueError("Walk step does not match its recorded action")
                        if destinations is not None and destinations[source][action] != expected:
                            raise ValueError("Walk action disagrees with the independent destination table")
                        if not active_step["first"]:
                            raise ValueError("Walk step lacks a matching first publication")
                        if active_step["settled"] is None:
                            raise ValueError("Walk step lacks a matching settled publication")
                        expected_display = settled_display(expected) if settled_display else expected
                        if active_step["settled"] != expected_display:
                            raise ValueError(f"Settled display disagrees with walk destination {expected}: "
                                             f"expected {expected_display}, observed {active_step['settled']}")
                        walked.append(action)
                        walk_state, active_step = seen, None
                        continue
                    if active_step:
                        raise ValueError("Walk step has no completion record before the model record")
                    _, kind, source, sequence, expected, seen = fields
                    steps = sequence.split(",") if sequence else []
                    if kind == "direct":
                        ledger, edge = source_direct, (source, sequence)
                        legal = edge in all_direct and (expected in by_source or expected == "unavailable")
                        if legal and destinations is not None and (destinations[source][sequence] or "unavailable") != expected:
                            raise ValueError("Direct action disagrees with the independent destination table")
                    else:
                        ledger, edge = source_pairs, (source, expected)
                        legal = kind == "pair" and edge in all_pairs
                        if walk_pairs and (steps != walked or seen != walk_state):
                            raise ValueError("Ordered pair does not match the executed walk prefix")
                    if (not legal or source != start or edge in ledger
                            or seen != (source if expected == "unavailable" else expected)):
                        raise ValueError("Unexpected transition")
                    ledger[edge] = (expected, seen)
                    source_transitions.append({"kind": kind, "start": source, "actions": steps,
                                               "expected": expected, "observed": seen})
                except ValueError as exc:
                    invalid_replays[start] = {"reason": str(exc), "log": output.name, "line": line_number, "record": fields}
                    break
            else:
                if active_step:
                    invalid_replays[start] = {"reason": "Walk step has no completion record at end of log",
                                              "log": output.name, "line": line_number, "record": active_step}
                else:
                    direct.update(source_direct)
                    pairs.update(source_pairs)
                    published.extend(source_transitions)
                    walked_steps += len(walked)
                    if source_observations:
                        publication_sources.add(start)
                        observations.extend(source_observations)
        invalidated.discard(start)
        if (record.get("checkpoint_reused") and start not in invalid_replays
                and (not publications_required or start in publication_sources)):
            reused_sources.add(start)
        checkpoint()
    for case in published:
        if case["kind"] != "pair":
            continue
        source, destination = case["start"], case["expected"]
        current = source
        for action in case["actions"]:
            edge = direct.get((current, action))
            if not edge or edge[0] == "unavailable":
                invalid_paths[source, destination] = {"start": source, "target": destination, "state": current,
                                                     "action": action, "reason": "No verified legal direct edge"}
                break
            current = edge[1]
        else:
            if current != destination:
                invalid_paths[source, destination] = {"start": source, "target": destination, "state": current,
                                                     "reason": "Direct edges reached a different final state"}
    checkpoint(aggregate=True)
    publication_sources_complete = not publications_required or publication_sources == set(states)
    return {"complete": not any(runs.values()) and all_direct == direct.keys() and all_pairs == pairs.keys()
            and not invalid_paths and not invalid_replays and publication_sources_complete,
            "invalid_source_logs": len(invalid_replays), "publication_sources_complete": publication_sources_complete,
            "states": len(states), "direct_checked": len(direct), "direct_total": len(all_direct),
            "checkpoint_reuses": len(reused_sources),
            "ordered_pairs_recorded": len(pairs), "ordered_pairs_checked": len(pairs) - len(invalid_paths),
            "ordered_pairs_total": len(all_pairs), "invalid_ordered_pairs": len(invalid_paths),
            "publications_checked": len(observations), "continuous_walk_steps": walked_steps}


def availability_settled_display(destination):
    phase, available, _, _ = destination
    if available == "1":
        if phase == "R":
            return f"{destination}:18718/1 result"
        status = "Checking available upgrades…" if phase == "P" else "Availability could not be checked."
    else:
        status = "2 results"
    return f"{destination}:18718,22334/{status}"


def availability_overlay_settled_display(destination):
    pane, phase = destination
    if pane == "L":
        observed = availability_settled_display(f"{phase}100").split(":", 1)[1]
    else:
        observed = {"C": "Head/18718", "S": "Back to BiS List", "T": "Back to comparison"}[pane]
    return f"{destination}:{observed}"


def corner_settings_settled_display(destination):
    winner = "first" if destination[2] == "1" else "big_bis_list" if destination[1] == "1" else "last"
    return f"{destination}:{winner}"


def storage_settings_settled_display(destination):
    pane, enabled, hovered, available = destination
    tooltip = "hidden" if hovered == "0" else "ready" if enabled == "1" else "native"
    if pane == "L":
        # Frozen ordered item and slot fingerprints for the Protection replay.
        rows = "1/2133171318/1899203562" if available == "1" else "146/675286009/686481317"
        return f"{destination}:{tooltip}/{rows}"
    if pane == "W":
        return f"{destination}:{tooltip}/wishlist/empty-with-browse"
    return f"{destination}:{tooltip}"


def plan28_transition_models(out, lua, runtime, inputs, callers):
    pinned = str(callers[0]) if callers else "-"
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    models = {}
    for name, mode, scenario, _ in PLAN28_ROUTE_CASES:
        case = f"plan28-{name}-routes"
        if scenario == "ordered-modes":
            states = [f"{pane}{flags:02b}" for pane in "EL" for flags in range(4)]
            actions = PLAN28_MODE_ACTIONS
        else:
            panes = "SDR" if mode == "endgame" else "S"
            states = [f"{pane}{flags:03b}" for pane in panes for flags in range(8)]
            actions = PLAN28_ROUTE_ACTIONS + (PLAN28_DUNGEON_ACTIONS if mode == "endgame" else ())
        models[case] = transition_ledger(
            out / case, lua, runtime, inputs, PLAN28_BROWSE, states, actions,
            lambda start: [mode, pinned, build, scenario, start], model=PLAN28_ROUTES,
            fixtures=(*callers, DROPDOWN_DRIVER, PLAN28_DISPLAY, TRANSITION_WALK), publications_required=True, walk_pairs=True)
    return models


def reviewed_event_owner_exclusions(runtime, code, inputs, declarations, registered, delivered):
    """Use the exact code receipt to exclude a guarded fallback subscription."""
    owner = "Core.lua", "PLAYER_LEVEL_UP"
    if owner in registered or owner in delivered or ("Core.lua", "PLAYER_LEVEL_CHANGED") not in delivered:
        return {}
    core = runtime / owner[0]
    source = core.read_text(encoding="utf-8")
    route = ('if BigBiSList.isForever then\n'
             '    frame:RegisterEvent("PLAYER_LEVEL_CHANGED")\n'
             'else\n'
             '    frame:RegisterEvent("PLAYER_LEVEL_UP")\n'
             'end')
    if source.count(route) != 1:
        return {}
    guard = source[:source.index(route)].count("\n") + 1
    line = guard + 3
    if {(member, site, event) for member, site, event in declarations if (member, event) == owner} != {
            (owner[0], line, owner[1])}:
        return {}
    report, ledger = code / "report.json", code / "coverage.tsv"
    if not report.is_file() or not ledger.is_file():
        return {}
    if json.loads(report.read_text(encoding="utf-8")).get("inputs") != inputs:
        return {}
    with ledger.open(newline="", encoding="utf-8") as rows:
        sites = [row for row in DictReader(rows, delimiter="\t") if row["module"] == owner[0]
                 and row["line"] in (str(guard), str(line))]
    flag_proofs = [row for row in sites if row["line"] == str(guard) and row["kind"] == "TEST"
                   and row["hit"] == "0" and "fix isForever to true" in row["proof"]]
    fallback = [row for row in sites if row["line"] == str(line) and row["kind"] == "BBLSTATEMENT"]
    if len(flag_proofs) != 1 or not fallback or any(row["hit"] != "0" or not row["proof"] for row in fallback):
        return {}
    return {owner: {"source_sha256": digest(core), "code_ledger_sha256": digest(ledger), "declaration_line": line,
                    "guard": flag_proofs[0], "fallback_statements": fallback,
                    "observed_replacement": ["Core.lua", "PLAYER_LEVEL_CHANGED"]}}


def ui_surface_inventory(out, lua, runtime, inputs):
    out.mkdir(exist_ok=True)
    observer = ROOT / "tests/observe_forever_surfaces.lua"
    order = {safe_path(line) for raw in (runtime / TOC).read_text(encoding="utf-8").splitlines()
             if (line := raw.strip()) and not line.startswith("#")}
    observed, unregistered, delivered, frame_scripts = set(), set(), set(), set()
    script_calls, host_registrations, host_delivery = set(), set(), set()
    failures = []
    item_menu_callers = item_menu_fixtures(inputs)
    ammo_callers = ammo_compare_fixtures(inputs)
    runs = [
        ("connected", "replay_forever_available_now.lua", connected_arguments(inputs, "L00")),
        ("wishlist", "replay_forever_available_now.lua", wishlist_args(inputs, "wishlist-u")),
        ("workspace", "replay_forever_workspace_states.lua", ["E11W", inputs["client"]["build"].rsplit(".", 1)[-1]]),
        ("no-input", "replay_forever_available_now.lua", ["Retribution", "no-input"]),
        ("slot-events", "replay_forever_available_now.lua", ["Retribution", "slot-events"]),
        ("late-head", "replay_forever_available_now.lua", ["Retribution", "late-head"]),
        ("availability-lifecycle", "replay_forever_available_now.lua",
         ["Retribution", "availability-lifecycle", "P100", "direct", inputs["client"]["build"].rsplit(".", 1)[-1]]),
        ("availability-overlays", "replay_forever_available_now.lua", availability_overlay_args(inputs, "CR")),
        ("hidden-filters", "replay_forever_available_now.lua", hidden_filter_arguments(inputs, "H111")),
        ("combat-transitions", "replay_forever_available_now.lua", ["Retribution", "combat-transitions", "0001"]),
        ("compare-routes", "replay_forever_compare_routes.lua",
         ["LRD", inputs["client"]["build"].rsplit(".", 1)[-1]]),
        ("ring-purpose-reference", "replay_forever_compare_purposes.lua",
         ["LSARV", inputs["client"]["build"].rsplit(".", 1)[-1], *menu_source_args(item_menu_callers, 2), "direct"]),
    ]
    runs.append(("launcher", "replay_forever_available_now.lua", launcher_arguments("GS00")))
    runs.append(("launcher-position", "replay_forever_available_now.lua", launcher_arguments("LW11W")))
    runs.append(("activity-workspaces", "replay_forever_activity_workspaces.lua",
                 ["E1m", inputs["client"]["build"].rsplit(".", 1)[-1]]))
    search_callers = input_box_fixtures(inputs)
    search_source = str(search_callers[0]) if search_callers else "-"
    runs.append(("search-focus", "replay_forever_available_now.lua",
                 ["Retribution", "search-focus", "L10", inputs["client"]["build"].rsplit(".", 1)[-1], search_source]))
    runs.append(("settings-routes", "replay_forever_available_now.lua", ["Retribution", "settings-routes", "ST01"]))
    runs.append(("slot-picker", "replay_forever_available_now.lua", ["Protection", "slot-picker", "P111"]))
    runs.append(("native-slot-escape", "replay_forever_available_now.lua", ["Protection", "slot-picker-escape"]))
    runs.append(("guide-reference", GUIDE_REFERENCE.name, ["P"]))
    facet_callers = facet_route_fixtures(inputs)
    runs.append(("facet-routes", FACET_ROUTE_DRIVER.name,
                 ["S111", inputs["client"]["build"].rsplit(".", 1)[-1], *menu_source_args(facet_callers, 4)]))
    plan28_callers = facet_menu_fixture(inputs)
    plan28_source = str(plan28_callers[0]) if plan28_callers else "-"
    for mode in ("endgame", "leveling"):
        runs.append((f"plan28-{mode}", "replay_forever_spec_priorities.lua",
                     [mode, plan28_source, inputs["client"]["build"].rsplit(".", 1)[-1]]))
    for case in ("cold-available", "cold-available-open"):
        runs.append((f"plan28-{case}", PLAN28_BROWSE.name,
                     ["endgame", plan28_source, inputs["client"]["build"].rsplit(".", 1)[-1], case]))
    runs.append(("plan28-leveling-hover", PLAN28_BROWSE.name,
                 ["leveling", plan28_source, inputs["client"]["build"].rsplit(".", 1)[-1], "leveling-hover"]))
    runs.append(("plan28-leveling-fallback-ties", PLAN28_BROWSE.name,
                 ["leveling", plan28_source, inputs["client"]["build"].rsplit(".", 1)[-1], "fallback-ties"]))
    for name, mode, scenario, start in PLAN28_ROUTE_CASES:
        runs.append((f"plan28-{name}-routes", PLAN28_BROWSE.name,
                     [mode, plan28_source, inputs["client"]["build"].rsplit(".", 1)[-1], scenario, start, "direct"]))
    runs.append(("acquisition-details", "replay_forever_acquisition_details.lua",
                 ["X11", inputs["client"]["build"].rsplit(".", 1)[-1]]))
    runs.append(("phase-rankings", PHASE_RANKINGS.name,
                 ["P14x", inputs["client"]["build"].rsplit(".", 1)[-1], "direct"]))
    runs.append(("my-gear-physical-slots", MY_GEAR_SLOTS.name, [inputs["client"]["build"].rsplit(".", 1)[-1]]))
    runs.append(("ammo-reference-menu", AMMO_COMPARE.name,
                 ["list", inputs["client"]["build"].rsplit(".", 1)[-1], *menu_source_args(ammo_callers, 2), "control"]))
    runs.append(("my-gear-rank-calculation", MY_GEAR_SLOTS.name, [inputs["client"]["build"].rsplit(".", 1)[-1], "calculation"]))
    runs.append(("item-menu", "replay_forever_item_menu.lua",
                 ["Z", inputs["client"]["build"].rsplit(".", 1)[-1], *menu_source_args(item_menu_callers, 3)]))
    runs.append(("diagnostics-logout", "replay_forever_diagnostics.lua",
                 ["endgame", inputs["client"]["build"].rsplit(".", 1)[-1]]))
    bank_fixtures = native_bank_fixtures(inputs)
    if bank_fixtures:
        pinned = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()
        runs.append(("native-bank-routes", "replay_forever_native_bank_routes.lua",
                     [str(pinned), "OFAB", inputs["client"]["build"].rsplit(".", 1)[-1]]))
    host = host_replay_inputs(runtime, inputs, "host-controls")
    host_pending = isinstance(host, dict)
    replay_inputs = {}
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    level_fixtures = native_level_fixtures(inputs)
    if level_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-level", NATIVE_LEVEL.name, [pin, build]))
    item_event_fixtures = native_item_event_fixtures(inputs, level_fixtures)
    if item_event_fixtures:
        runs.append(("native-stationary-item-events", NATIVE_LEVEL.name, [pin, build, "item-events"]))
    defense_fixtures = native_defense_fixtures(inputs)
    if defense_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-defense", NATIVE_DEFENSE.name, [pin, build]))
    spellbook_fixtures = native_spellbook_fixtures(inputs)
    if spellbook_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-spellbook", NATIVE_SPELLBOOK.name, [pin, build, "Lh0", "witness"]))
    recipe_fixtures = native_recipe_fixtures(inputs, spellbook_fixtures)
    if recipe_fixtures:
        runs.append(("native-recipe", NATIVE_RECIPE.name, [pin, build, "settings"]))
    reputation_fixtures = native_reputation_fixtures(inputs, recipe_fixtures)
    if reputation_fixtures:
        runs.append(("native-reputation", NATIVE_RECIPE.name, [pin, build, "reputation"]))
    talent_fixtures = native_talent_fixtures(inputs)
    runs.append(("native-talent-routes", NATIVE_TALENT_ROUTES.name,
                 native_talent_args(talent_fixtures, "PA1", build, "direct")))
    trade_fixtures = native_trade_fixtures(inputs)
    if trade_fixtures:
        runs.append(("native-trade-routes", NATIVE_TRADE_ROUTES.name,
                     ["G1", build, *menu_source_args(trade_fixtures, 2), "direct"]))
    quest_fixtures = native_quest_fixtures(inputs)
    if quest_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-quest-routes", NATIVE_QUEST_ROUTES.name, [pin, build, "A11o", "direct"]))
        runs.append(("native-quest-facts", NATIVE_QUEST_ROUTES.name, [pin, build, "A11o", "facts"]))
    professions_fixtures = native_profession_fixtures(inputs)
    if professions_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-professions", NATIVE_PROFESSIONS.name, [pin, build]))
        runs.append(("native-profession-tooltip", NATIVE_PROFESSIONS.name, [pin, build, "tooltip"]))
    merchant_fixtures = native_merchant_fixtures(inputs)
    if merchant_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-merchant-routes", NATIVE_MERCHANT_ROUTES.name, [pin, "P1o", build, "direct"]))
    mail_fixtures = native_mail_fixtures(inputs)
    if mail_fixtures:
        runs.append(("native-mail-routes", NATIVE_MAIL_ROUTES.name,
                     ["G1", build, *menu_source_args(mail_fixtures, 3), "direct"]))
    loot_fixtures = native_loot_fixtures(inputs)
    if loot_fixtures:
        runs.append(("native-loot-routes", NATIVE_LOOT_ROUTES.name, ["G1", build, *menu_source_args(loot_fixtures, 3)]))
    group_loot_fixtures = native_group_loot_fixtures(inputs)
    if group_loot_fixtures:
        runs.append(("native-group-loot-routes", NATIVE_GROUP_LOOT_ROUTES.name,
                     ["G1", build, *menu_source_args(group_loot_fixtures, 5), "direct"]))
        runs.append(("native-group-loot-queue", NATIVE_GROUP_LOOT_ROUTES.name,
                     ["Q1", build, *menu_source_args(group_loot_fixtures, 5), "queue"]))
    auction_fixtures = native_auction_fixtures(inputs)
    if auction_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        runs.append(("native-auction-routes", NATIVE_AUCTION_ROUTES.name, [pin, build, "A1", "direct"]))
    for specialization in ("fire", "holy", "combat"):
        name = f"applied-weapons-{specialization}"
        runs.append((name, "replay_forever_applied_weapon_stats.lua", [specialization, "-", build]))
        replay_inputs[name] = ({}, {"BBL_FOREVER_RUNTIME_ROOT": runtime.as_posix(), "BBL_TEST_EXACT_TOC": "1"})
    if not host_pending:
        driver, fixture, evidence, environment, _ = host
        bank_driver = cached_bank_replay(out / "cached-bank-driver.lua")
        runs.append(("baganator-bank-events", bank_driver, ["host-events", "C1"]))
        replay_inputs["baganator-bank-events"] = ({**evidence, "model": digest(BAGANATOR_BANK_EVENTS)}, environment)
        skin_menu, skin_args = baganator_skin_fixtures(inputs, environment)
        runs.append(("baganator-skin-routes", BAGANATOR_SKIN_ROUTES.name,
                     [runtime.as_posix(), *skin_args, "B10", "direct"]))
        replay_inputs["baganator-skin-routes"] = ({**evidence, "skin_menu": digest(skin_menu)}, environment)
        for host_name in ("native", "baganator"):
            name = f"{host_name}-identity"
            runs.append((name, driver.name, ["check", str(fixture) if fixture else "-", "-", "-", "60", "1"]))
            replay_inputs[name] = (evidence, {
                **environment, "BBL_HOVER_HOST": host_name, "BBL_GUID_ONLY_REPLAY": "1",
            })
        for name, start in (("baganator-corners", "O00"), ("baganator-corner-settings", "L100"),
                            ("baganator-corner-settings-combat", "L1011")):
            runs.append((name, driver.name, ["check", "-", "-", "-", "60", "1"]))
            replay_inputs[name] = ({**evidence, "inventory": "bundled"}, {
                **environment, "BBL_HOVER_HOST": "baganator", "BBL_HOVER_CACHE": "cached",
                "BBL_HOVER_CONTROL": name.removesuffix("-combat"), "BBL_HOVER_CORNER_START": start,
            })
        if fixture:
            for host_name in ("native", "baganator"):
                name = f"{host_name}-tooltip-diagnostic"
                runs.append((name, driver.name, ["check", str(fixture), "-", "-", "60", "1"]))
                replay_inputs[name] = (evidence, {**environment, "BBL_HOVER_HOST": host_name,
                                                   "BBL_HOVER_CONTROL": "tooltip-diagnostic", "BBL_HOVER_CACHE": "cold"})
            for host_name, window, cache in (("native", "combat", "invalidated"), ("baganator", "open", "cold"),
                                             ("baganator-cached", "closed", "cached")):
                name = f"{host_name}-lifecycle"
                runs.append((name, driver.name, ["check", str(fixture), "-", "-", "60", "1"]))
                witness = {"host": host_name, "window": window, "cache": cache}
                replay_inputs[name] = ({**evidence, **witness}, {
                    **environment, "BBL_HOVER_HOST": host_name, "BBL_HOVER_WINDOW": window, "BBL_HOVER_CACHE": cache,
                })
    for name, driver, arguments in runs:
        script = ROOT / "tests" / driver
        trace = out / (name + "-sites.tsv")
        key = {**inputs, "driver": digest(script), "observer": digest(observer),
               "harness": digest(ROOT / "tests/lua_ui_harness.lua"), "arguments": arguments}
        if name == "settings-routes":
            key["client_callers"] = [digest(path) for path in viewport_scroll_fixtures(inputs)]
            key["walk"] = digest(TRANSITION_WALK)
        if name in {"slot-picker", "native-slot-escape"}:
            key["native_driver"] = digest(NATIVE_ESCAPE_DRIVER)
            key["client_callers"] = [digest(path) for path in slot_menu_fixture(inputs)]
        if name == "native-slot-escape":
            key["model"] = digest(NATIVE_SLOT_ESCAPE)
        if name == "guide-reference":
            key["fixtures"] = [digest(path) for path in guide_reference_fixtures(inputs)]
        if name == "slot-picker":
            key["walk"] = digest(TRANSITION_WALK)
        if name in {"facet-routes", "item-menu", "ring-purpose-reference"}:
            callers = facet_callers if name == "facet-routes" else item_menu_callers
            key["client_callers"] = [digest(path) for path in callers]
            key["dropdown_driver"] = digest(DROPDOWN_DRIVER)
            if name == "facet-routes":
                key["items"] = digest(ROOT / "tests/fixtures/forever_ret_pre_raid_facets.lua")
                key["walk"] = digest(TRANSITION_WALK)
        if name.startswith("plan28-"):
            key["client_callers"] = [digest(path) for path in plan28_callers]
            key["dropdown_driver"] = digest(DROPDOWN_DRIVER)
            if name.endswith("-routes"):
                key["model"] = digest(PLAN28_ROUTES)
                key["display_fixture"] = digest(PLAN28_DISPLAY)
        if name == "native-bank-routes":
            key["client_callers"] = [digest(path) for path in bank_fixtures]
        if name == "native-level":
            key["client_callers"] = [digest(path) for path in (*level_fixtures, NATIVE_BAG_BUTTONS, NATIVE_TOOLTIP_DRIVER)]
        if name == "native-stationary-item-events":
            key["client_callers"] = [digest(path) for path in item_event_fixtures]
        if name == "native-defense":
            key["client_callers"] = [digest(path) for path in defense_fixtures]
        if name == "native-spellbook":
            key["client_callers"] = [digest(path) for path in (*spellbook_fixtures, NATIVE_SPELLBOOK_DRIVER)]
        if name in {"native-recipe", "native-reputation"}:
            callers = reputation_fixtures if name == "native-reputation" else recipe_fixtures
            key["client_callers"] = [digest(path) for path in callers]
        if name == "native-talent-routes":
            key["client_callers"] = [digest(path) for path in (*talent_fixtures, NATIVE_TALENT_DRIVER)]
        if name == "native-trade-routes":
            key["client_callers"] = [digest(path) for path in trade_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        if name == "native-loot-routes":
            key["client_callers"] = [digest(path) for path in loot_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        if name in {"native-group-loot-routes", "native-group-loot-queue"}:
            key["client_callers"] = [digest(path) for path in group_loot_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
            if name == "native-group-loot-queue":
                key["model"] = digest(NATIVE_GROUP_LOOT_QUEUE)
        if name == "native-auction-routes":
            key["client_callers"] = [digest(path) for path in auction_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        if name in {"native-quest-routes", "native-quest-facts"}:
            fixtures = native_quest_fact_fixtures(inputs, quest_fixtures) if name == "native-quest-facts" else quest_fixtures
            key["client_callers"] = {path.name: digest(path) for path in fixtures}
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        if name in {"native-professions", "native-profession-tooltip"}:
            key["client_callers"] = [digest(path) for path in professions_fixtures]
            if name == "native-profession-tooltip":
                key["tooltip_fixtures"] = [digest(path) for path in (NATIVE_TOOLTIP_DRIVER, NATIVE_CRAFTED_TOOLTIP)]
        if name == "native-merchant-routes":
            key["client_callers"] = [digest(path) for path in merchant_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        if name == "native-mail-routes":
            key["client_callers"] = [digest(path) for path in mail_fixtures]
            key["tooltip_driver"] = digest(NATIVE_TOOLTIP_DRIVER)
        if name in {"late-head", "availability-lifecycle"}:
            key["client_callers"] = [digest(path) for path in item_callback_fixtures(inputs)]
        if name == "availability-lifecycle":
            key["model"] = digest(AVAILABILITY_LIFECYCLE)
        if name == "availability-overlays":
            key["fixtures"] = {path.name: digest(path) for path in (*availability_overlay_fixtures(inputs), AVAILABILITY_OVERLAYS)}
        if name == "search-focus":
            key["client_callers"] = [digest(path) for path in search_callers]
            key["walk"] = digest(TRANSITION_WALK)
        if name in {"slot-events", "search-focus", "settings-routes", "slot-picker", "hidden-filters"}:
            model = name.replace("-", "_")
            key["model"] = digest(ROOT / "tests" / f"replay_forever_{model}.lua")
        if name == "hidden-filters":
            key["client_callers"] = [digest(path) for path in dropdown_mouse_fixtures(inputs)]
            key["dropdown_driver"] = digest(DROPDOWN_DRIVER)
            key["walk"] = digest(TRANSITION_WALK)
        if name == "connected":
            key["model"] = digest(CONNECTED_DRIVER)
            key["fixtures"] = [digest(path) for path in connected_fixtures(inputs)]
        if name in {"launcher", "launcher-position"}:
            key["model"] = digest(LAUNCHER)
            key["fixtures"] = [digest(path) for path in launcher_fixtures(inputs)]
        if name == "wishlist":
            key["model"] = digest(WISHLIST)
            key["fixtures"] = [digest(path) for path in wishlist_fixtures(inputs)]
        if name == "acquisition-details":
            key["walk"] = digest(TRANSITION_WALK)
        if name == "ammo-reference-menu":
            key["client_callers"] = [digest(path) for path in (*ammo_callers, DROPDOWN_DRIVER)]
        if name in {"my-gear-physical-slots", "my-gear-rank-calculation"}:
            key["fixtures"] = [digest(path) for path in MY_GEAR_FIXTURES]
        setup = replay_inputs.get(name)
        if setup:
            key["environment_inputs"], environment = setup
        else:
            arguments = [runtime.as_posix(), *arguments]
            environment = None
        record, _ = run_once(out, name, [lua, observer, script, runtime.as_posix(), trace, *arguments],
                             key, extra_env=environment, files=(trace,))
        if record["exit"]:
            failures.append({"name": name, "exit": record["exit"]})
        if trace.is_file():
            with trace.open(newline="", encoding="utf-8") as rows:
                for row in DictReader(rows, delimiter="\t"):
                    kind, key, member = (row[field] for field in ("kind", "key", "member"))
                    if member not in order:
                        raise ValueError(f"The UI witness traced a member outside the TOC: {member}")
                    site = member, int(row["line"]), key, row["frame"]
                    if kind in ("RegisterEvent", "RegisterUnitEvent"):
                        observed.add(site)
                    elif kind == "UnregisterEvent":
                        unregistered.add(site)
                    elif kind == "event-delivered":
                        delivered.add(site)
                    elif kind in ("SetScript", "HookScript"):
                        frame_scripts.add((member, int(row["line"]), kind, key))
                    elif kind == "script-invoked":
                        script_calls.add(site)
                    elif kind == "host-registered":
                        host_registrations.add(site)
                    elif kind == "host-delivered":
                        host_delivery.add(site)
    events, bindings = set(), set()
    for member in order:
        source = (runtime / member).read_text(encoding="utf-8")
        for number, line in enumerate(source.splitlines(), 1):
            if line.lstrip().startswith("--"):
                continue
            for event in re.findall(r'(?:[.:]Register(?:Unit)?Event[,(](?:\s*\w+,)?|\bregisterEventSafe\()\s*"([A-Z_]+)"', line):
                events.add((member, number, event))
            for kind, hook in re.findall(r':(SetScript|HookScript)\(\s*"(On\w+)"', line):
                bindings.add((member, number, kind, hook))
        if member == "AcquisitionHighlights.lua":
            match = re.search(r'for _, event in ipairs\(\{([^}]+)\}\) do\s*pcall\(frame.RegisterEvent, frame, event\)', source)
            if not match:
                raise ValueError("Review acquisition event declarations")
            for offset, line in enumerate(match[1].splitlines(), source[:match.start(1)].count("\n") + 1):
                for event in re.findall(r'"([A-Z_]+)"', line):
                    events.add((member, offset, event))
    event_names = {event for _, _, event in events}
    registered_names = {event for _, _, event, _ in observed}
    delivered_names = {event for _, _, event, _ in delivered}
    declared_owners = {(member, event) for member, _, event in events}
    delivered_owners = {(member, event) for member, _, event, _ in delivered}
    registered_owners = {(member, event) for member, _, event, _ in observed}
    excluded = reviewed_event_owner_exclusions(runtime, out.parent.parent / "code", inputs,
                                                events, registered_owners, delivered_owners)
    unexplained_owners = declared_owners - delivered_owners - excluded.keys()
    host_undelivered = host_registrations - host_delivery
    dump(out / "inventory.json", {
        "registered_sites": sorted(observed), "delivered_handlers": sorted(delivered),
        "unregistered_sites": sorted(unregistered),
        "declarations": sorted(events), "frame_hook_declarations": sorted(bindings),
        "observed_frame_hooks": sorted(frame_scripts),
        "invoked_frame_scripts": sorted(script_calls),
        "registered_host_callbacks": sorted(host_registrations), "delivered_host_callbacks": sorted(host_delivery),
        "host_callbacks_without_delivery": sorted(host_undelivered),
        "host_paths_pending": host_pending,
        "static_names_without_observed_delivery": sorted(event_names - delivered_names),
        "source_owners_without_observed_delivery": sorted(declared_owners - delivered_owners),
        "proved_unreachable_event_owners": [{"owner": owner, **proof} for owner, proof in sorted(excluded.items())],
        "source_owners_with_unexplained_delivery": sorted(unexplained_owners),
        "registrations_without_static_declaration": sorted(registered_names - event_names),
        "failures": failures,
    })
    return {"recorded": not failures, "declared_event_sites": len(events), "declared_event_names": len(event_names),
            "registered_event_names": len(registered_names), "delivered_event_names": len(delivered_names),
            "declared_event_owners": len(declared_owners), "declared_event_owners_without_delivery": len(declared_owners - delivered_owners),
            "proved_unreachable_event_owners": len(excluded), "event_owners_with_unexplained_delivery": len(unexplained_owners),
            "observed_frame_hook_sites": len(frame_scripts), "invoked_frame_script_sites": len(script_calls),
            "registered_host_callback_sites": len(host_registrations), "delivered_host_callback_sites": len(host_delivery),
            "host_callback_sites_without_delivery": len(host_undelivered),
            "host_paths_pending": host_pending}


def defense_ledger(out, lua, runtime, inputs, pin, build, fixtures, *, workspace=False, environment=None, replay=None):
    mode = "workspace-model" if workspace else "model"
    states = DEFENSE_WORKSPACE_STATES if workspace else NATIVE_DEFENSE_STATES
    actions = DEFENSE_WORKSPACE_ACTIONS if workspace else NATIVE_DEFENSE_ACTIONS
    model = defense_publications.destinations(NATIVE_DEFENSE_STATES, NATIVE_DEFENSE_ACTIONS, "clsx" if workspace else "")
    replay_env = {"BBL_BAGANATOR_DEFENSE_HOST": None, **(environment or {})}

    def run(directory, receipt, _start, arguments, key):
        return run_once(directory, receipt, [lua, NATIVE_DEFENSE, runtime, *arguments], key, extra_env=replay_env)

    return transition_ledger(out, lua, runtime, inputs, NATIVE_DEFENSE, states, actions,
                             lambda start: [pin, build, mode, start], fixtures=(*fixtures, TRANSITION_WALK),
                             publications_required=True, replay=replay or run, walk_pairs=True, destinations=model,
                             direct_publications_required=True,
                             validate_publications=lambda log: defense_publications.verify_publications(log, model, workspace))


def defense_walk_publication_controls(out, model_dir, model, lua, runtime, inputs, pin, build, fixtures):
    out.mkdir(exist_ok=True)
    faults = {
        "defense-walk-missing-first": "lacks a matching first publication",
        "defense-walk-wrong-settled": "Settled display disagrees with walk destination H",
        "defense-walk-wrong-first": "Defense verdict disagrees with the independent frame rule",
    }
    if not model["complete"]:
        return [{"case": name, "exit": None, "detected_as_expected": False,
                 "problem": "The complete five-state Defense source walkthrough is required"} for name in faults]
    sources = {}
    for start in NATIVE_DEFENSE_STATES:
        stem = f"from-{start.encode().hex()}"
        record = json.loads((model_dir / f"{stem}.json").read_text(encoding="utf-8"))
        original = model_dir / f"{stem}.log"
        if record["exit"] != 0 or record["output"] != digest(original):
            raise ValueError(f"The verified Defense source receipt changed for {start}")
        sources[start] = record, original

    results = []
    for name, reason in faults.items():
        directory = out / name
        def replay(folder, receipt, start, _arguments, _key):
            record, original = sources[start]
            lines = original.read_text(encoding="utf-8").splitlines(keepends=True)
            if start == "L":
                begin = next(number for number, line in enumerate(lines) if line.startswith("walk-start\tL\tL\tapply440\t"))
                step = lines[begin].split()[-1]
                first = next(number for number in range(begin + 1, len(lines))
                             if lines[number].startswith("publication\tL\tapply440\tfirst\t"))
                settled = next(number for number in range(first + 1, len(lines))
                               if lines[number] == f"publication\tL\tapply440\tsettled\tH\tH\t{step}\n")
                if not lines[first].rstrip().endswith(f"\t{step}"):
                    raise ValueError("The Defense fault did not select the expected execution")
                if name == "defense-walk-missing-first":
                    lines.pop(first)
                elif name == "defense-walk-wrong-settled":
                    lines[settled] = f"publication\tL\tapply440\tsettled\tL\tL\t{step}\n"
                else:
                    lines[first] = f"publication\tL\tapply440\tfirst\tbest\tbest\t{step}\n"
            log = folder / f"{receipt}.log"
            write_text(log, "".join(lines))
            return record, log

        report = defense_ledger(directory, lua, runtime, inputs, pin, build, fixtures, replay=replay)
        progress = json.loads((directory / "outstanding.json").read_text(encoding="utf-8"))
        other_origins = len(NATIVE_DEFENSE_STATES) - 1
        detected = (not report["complete"] and report["invalid_source_logs"] == 1
                    and report["direct_checked"] == other_origins * len(NATIVE_DEFENSE_ACTIONS)
                    and report["ordered_pairs_recorded"] == other_origins * len(NATIVE_DEFENSE_STATES)
                    and reason in progress["invalid_source_logs"].get("L", {}).get("reason", ""))
        results.append({"case": name, "exit": 1 if detected else 0, "detected_as_expected": detected, "report": report,
                        "source_logs": {start: record["output"] for start, (record, _) in sources.items()}})
    return results


def defense_workspace_close_control(out, lua, runtime, evidence, pin, build, environment=None):
    fault = mutation_copy(runtime, out, "discard-closed-defense-settings", "UI.lua", [
        ("function UI:Close()\n", "function UI:Close()\n    self.settingsSelection = nil\n"),
    ])
    origin = "sUH" if environment else "sUL"
    name = "discard-closed-defense-settings"
    reason = f"Wrong publication during {origin}/window at workspace: got c, expected x"
    record, output = run_once(out, name, [lua, NATIVE_DEFENSE, fault, pin, build, "workspace-model", origin],
                              {**evidence, "origin": origin, "fault": reason, "runtime_ui": digest(fault / "UI.lua")},
                              extra_env=environment)
    detected = record["exit"] != 0 and reason in output.read_text(encoding="utf-8")
    return {"case": name, "exit": record["exit"], "detected_as_expected": detected}


def workspace_destinations(state, actions):
    mode, endgame, leveling, overlay = state
    stored = mode + endgame + leveling
    visible = {"open-settings": stored + "S"}
    if overlay == "S":
        visible["back-to-workspace"] = stored + "W"
    else:
        visible.update(endgame="E" + state[1:], leveling="L" + state[1:])
        tabs = ("by-slot", "my-gear", "enhancements", "wishlist") if mode == "E" else ("gear-guide", "my-gear", "wishlist")
        for index, tab in enumerate(tabs, 1):
            visible[tab] = f"E{index}{leveling}W" if mode == "E" else f"L{endgame}{index}W"
    return {action: visible.get(action) for action in actions}


def native_bank_destination(state, action):
    view, status, physical, saved = state
    if view == "C" and action in {"hover", "bankSlot"}:
        return None
    if action in {"open", "openCharacter", "openNotice"}:
        view = "O"
    elif action in {"close", "closeCharacter", "closeNotice"}:
        view = "C"
    elif action == "fail":
        status = "F"
    elif action == "recover":
        status = "R"
    elif action == "primary" or (action == "bankSlot" and physical == "B"):
        physical = "A"
    elif action in {"alternate", "bankSlot"}:
        physical = "B"
    return view + status + physical + (physical if view + status == "OR" else saved)


def native_bank_wishlist_routes(state):
    pane, visibility, read, physical, saved = state[:5]
    dirty = state[5:]

    def bank(where, status, slot):
        history = slot if where == "O" and status == "R" else saved
        changed = "1" if pane == "T" and (dirty == "1" or history != saved) else dirty
        return pane + where + status + slot + history + changed

    available = {"settings": "T" + state[1:] + "0" if pane == "W" else state, "duplicate": state}
    if pane == "T":
        available["back"] = "W" + state[1:5]
    if visibility == "C":
        available["openBank"] = bank("O", read, physical)
    else:
        other = "B" if physical == "A" else "A"
        available.update(closeBank=bank("C", read, physical), changeSlot=bank("O", read, other))
        action, status = ("restrict", "F") if read == "R" else ("recover", "R")
        available[action] = bank("O", status, physical)
    return {action: available.get(action) for action in NATIVE_BANK_WISHLIST_ACTIONS}


def native_bank_wishlist_display(state):
    bank = state[1]
    if state.startswith("T"):
        return f"{bank}/Settings/Back to Wishlist"
    ownership = "In bank · Last visit" if state[4] == "A" else "Missing"
    return f"{bank}/Wishlist/Item,Recommendation,Where to go,Owned/{ownership}"


def native_bank_wishlist_transitions(out, lua, runtime, inputs, pin, build, fixtures):
    driver = ROOT / "tests/replay_forever_native_bank_routes.lua"
    return transition_ledger(
        out, lua, runtime, inputs, driver, NATIVE_BANK_WISHLIST_STATES, NATIVE_BANK_WISHLIST_ACTIONS,
        lambda state: [str(pin), state, build, str(NATIVE_BANK_WISHLIST)], model=NATIVE_BANK_WISHLIST,
        fixtures=(*fixtures, TRANSITION_WALK), publications_required=True, walk_pairs=True,
        settled_display=native_bank_wishlist_display, direct_publications_required=True,
        destinations={state: native_bank_wishlist_routes(state) for state in NATIVE_BANK_WISHLIST_STATES},
    )


def native_bank_tooltip_settings_destinations(state):
    pane, toggle, hover, item = state
    destinations = {
        "settings": f"T{toggle}L{item}", "unrelated": state,
        "replace": state[:3] + ("A" if item == "B" else "B"),
        "back": f"W{toggle}L{item}" if pane == "T" else None,
        "toggle": f"T{1 - int(toggle)}L{item}" if pane == "T" else None,
        "hover": f"{pane}{toggle}H{item}" if hover == "L" else None,
        "leave": f"{pane}{toggle}L{item}" if hover == "H" else None,
    }
    return destinations


def native_bank_tooltip_settings_display(state):
    pane, toggle, hover, item = state
    section = toggle if pane == "T" else "-"
    tooltip = item + ("advice" if toggle == "1" else "native") if hover == "H" else "-"
    return f"{pane}{section}/{tooltip}"


def native_bank_tooltip_settings_transitions(out, lua, runtime, inputs, pin, build, fixtures):
    driver = ROOT / "tests/replay_forever_native_bank_routes.lua"
    states = NATIVE_BANK_TOOLTIP_SETTINGS_STATES
    return transition_ledger(
        out, lua, runtime, inputs, driver, states, NATIVE_BANK_TOOLTIP_SETTINGS_ACTIONS,
        lambda state: [str(pin), state, build, str(NATIVE_BANK_TOOLTIP_SETTINGS), "stationary-hover"],
        model=NATIVE_BANK_TOOLTIP_SETTINGS, fixtures=(*fixtures, TRANSITION_WALK),
        publications_required=True, walk_pairs=True, direct_publications_required=True,
        settled_display=native_bank_tooltip_settings_display,
        destinations={state: native_bank_tooltip_settings_destinations(state) for state in states},
    )


def hidden_filter_arguments(inputs, state):
    return ["Retribution", "hidden-filters", state, *menu_source_args(dropdown_mouse_fixtures(inputs), 2)]


def hidden_filter_destinations(state):
    pane, filtered, hidden, undo = state
    flags = state[1:]
    available = {"settings": "H" + flags, "matchingFact": state, "otherFact": state}
    if pane == "L":
        available["available"] = f"L{1 - int(filtered)}{hidden}{undo}"
        if filtered == "1":
            available["clear"] = "L0" + flags[1:]
        elif hidden == "0":
            available["hide"] = "L011"
    else:
        available["back"] = "L" + flags
        if hidden == "1":
            available["restore"] = f"H{filtered}01"
    if undo == "1":
        available.update(undo=f"{pane}{filtered}{1 - int(hidden)}0", expire=state[:3] + "0")
    return {action: available.get(action) for action in HIDDEN_FILTER_ACTIONS}


def hidden_filter_transitions(out, lua, runtime, inputs):
    return transition_ledger(
        out, lua, runtime, inputs, ROOT / "tests/replay_forever_available_now.lua",
        HIDDEN_FILTER_STATES, HIDDEN_FILTER_ACTIONS, lambda state: hidden_filter_arguments(inputs, state),
        model=HIDDEN_FILTERS, fixtures=(*dropdown_mouse_fixtures(inputs), DROPDOWN_DRIVER, TRANSITION_WALK),
        publications_required=True, walk_pairs=True, direct_publications_required=True,
        destinations={state: hidden_filter_destinations(state) for state in HIDDEN_FILTER_STATES},
    )


def settings_route_destinations(state):
    pane, section, enabled, scroll = state
    available = {"settings": "S" + state[1:]}
    if pane == "S":
        available["back"] = f"W{section}{enabled}0"
        if not (section == "G" and scroll == "1"):
            available.update({action: f"S{key}{enabled}0" for action, key in SETTINGS_SECTIONS.items()})
        if section == "T":
            available["toggle"] = f"ST{1 - int(enabled)}{scroll}"
        if section in "GT":
            available.update(bottom=f"S{section}{enabled}1", top=f"S{section}{enabled}0")
    return {action: available.get(action) for action in SETTINGS_ROUTE_ACTIONS}


def settings_publication_transitions(out, lua, runtime, inputs, fixtures):
    return transition_ledger(
        out, lua, runtime, inputs, ROOT / "tests/replay_forever_available_now.lua",
        SETTINGS_ROUTE_STATES, SETTINGS_ROUTE_ACTIONS, lambda state: ["Retribution", "settings-routes", state],
        model=SETTINGS_ROUTES, fixtures=(*fixtures, TRANSITION_WALK),
        publications_required=True, walk_pairs=True, direct_publications_required=True,
        destinations={state: settings_route_destinations(state) for state in SETTINGS_ROUTE_STATES},
    )


def facet_route_destinations(state):
    pane, crafted, dungeon, zone = state
    flags = state[1:]
    chip_pane = "C" if pane == "C" else "D"
    destinations = {"drawer": ("D" if pane == "C" else "C") + flags}
    if pane != "C":
        destinations.update(source=("D" if pane == "S" else "S") + flags,
                            zone=("D" if pane == "Z" else "Z") + flags, drawerClear="C000")
    if pane in "SZ":
        destinations["outside"] = "D" + flags
    if pane == "S":
        destinations.update(crafted=f"S{1 - int(crafted)}{dungeon}{zone}",
                            dungeon=f"S{crafted}{1 - int(dungeon)}{zone}", clearSource=f"S00{zone}")
    elif pane == "Z":
        destinations.update(spire=f"Z{crafted}{dungeon}{1 - int(zone)}", clearZone=f"Z{crafted}{dungeon}0")
    if crafted == "1":
        destinations["removeCrafted"] = f"{chip_pane}0{dungeon}{zone}"
    if dungeon == "1":
        destinations["removeDungeon"] = f"{chip_pane}{crafted}0{zone}"
    if zone == "1":
        destinations["removeZone"] = f"{chip_pane}{crafted}{dungeon}0"
    if flags != "000":
        destinations["clearAll"] = "C000"
    return {action: destinations.get(action) for action in FACET_ROUTE_ACTIONS}


def facet_publication_transitions(out, lua, runtime, inputs, build, callers):
    return transition_ledger(
        out, lua, runtime, inputs, FACET_ROUTE_DRIVER, FACET_ROUTE_STATES, FACET_ROUTE_ACTIONS,
        lambda state: [state, build, *menu_source_args(callers, 4)], publications_required=True,
        fixtures=(*callers, DROPDOWN_DRIVER, TRANSITION_WALK, ROOT / "tests/fixtures/forever_ret_pre_raid_facets.lua"),
        walk_pairs=True, direct_publications_required=True,
        destinations={state: facet_route_destinations(state) for state in FACET_ROUTE_STATES},
    )


def connected_destinations(state):
    panel, filtered, saved = state
    flags = state[1:]
    result = {}
    if panel == "L":
        result = {action: target + flags for action, target in dict(wishlist="W", gear="G", leveling="D", settings="S",
                                                                    inspect="I", compare="C", focus="F").items()}
        result.update(available=f"L{1 - int(filtered)}{saved}", star=f"L{filtered}{1 - int(saved)}")
    elif panel == "W":
        result.update(list="L" + flags, gear="G" + flags, settings="T" + flags)
        if saved == "1":
            result.update(star="W" + filtered + "0", inspect="Y" + flags, compare="M" + flags)
    elif panel == "Y":
        result.update(back="W" + flags, compare="Z" + flags)
    elif panel == "M":
        result["back"] = "W" + flags
    elif panel == "Z":
        result["back"] = "Y" + flags
    elif panel == "G":
        result.update(list="L" + flags, wishlist="W" + flags)
    elif panel == "D":
        result["endgame"] = "L" + flags
    elif panel == "I":
        result.update(back="L" + flags, compare="X" + flags, star=f"I{filtered}{1 - int(saved)}")
    elif panel == "X":
        result["back"] = "I" + flags
    elif panel in ("S", "T"):
        result.update(dict.fromkeys(CONNECTED_SECTIONS, state), back=("W" if panel == "T" else "L") + flags)
    else:
        result["back"] = "L" + flags
    return {action: result.get(action) for action in CONNECTED_ACTIONS[panel]}


def verify_connected_sections(lines):
    """Check every displayed section against clicks, including re-entry from the other workspace."""
    remembered = "appearance"
    pending = None
    for number, line in enumerate(lines, 1):
        fields = line.rstrip("\r\n").split("\t")
        if pending:
            if fields != ["connected-section", pending, remembered]:
                raise ValueError(f"Missing or stale Settings section for {pending} at line {number}")
            pending = None
        elif fields[0] == "connected-section":
            raise ValueError(f"Unbound Settings section at line {number}")
        elif fields[0] == "publication":
            if len(fields) not in (6, 7):
                raise ValueError(f"Malformed connected publication at line {number}")
            action, actual = fields[2], fields[5]
            if action in CONNECTED_SECTIONS:
                remembered = CONNECTED_SECTIONS[action]
            if actual.startswith(("S", "T")):
                pending = actual
    if pending:
        raise ValueError(f"Missing final Settings section for {pending}")


def connected_states():
    return {f"{panel}{filtered}{saved}": actions for panel, actions in CONNECTED_ACTIONS.items()
            for filtered in range(2) for saved in range(2) if saved or panel not in ("Y", "M", "Z")}


def connected_transitions(out, lua, runtime, inputs):
    states = connected_states()
    return transition_ledger(out, lua, runtime, inputs, ROOT / "tests/replay_forever_available_now.lua", tuple(states),
                             states, lambda state: connected_arguments(inputs, state), model=CONNECTED_DRIVER,
                             fixtures=connected_fixtures(inputs), publications_required=True, walk_pairs=True,
                             direct_publications_required=True, destinations={state: connected_destinations(state) for state in states},
                             validate_publications=verify_connected_sections)


def launcher_destinations(state, actions):
    tab, pane, opened, icon = state[:4]
    position = state[4:]
    toggle_window = f"{tab}{pane}{1 - int(opened)}{icon}{position}"
    settings = f"{tab}S1{icon}{position}"
    available = {"slash": toggle_window, "settings-command": settings, "config-command": settings}
    if icon == "1":
        available.update(left=toggle_window, right=settings)
        if position:
            available.update(dragEast=state[:4] + "E", dragWest=state[:4] + "W", hover=state)
    if opened == "1":
        available["settings"] = settings
        if pane == "S":
            available.update(back=f"{tab}W1{icon}{position}", icon=state[:3] + str(1 - int(icon)) + position)
        else:
            available.update(list="L" + state[1:], gear="G" + state[1:])
    return {action: available.get(action) for action in actions}


def launcher_transitions(out, lua, runtime, inputs, *, position):
    states = LAUNCHER_POSITION_STATES if position else LAUNCHER_STATES
    actions = LAUNCHER_POSITION_ACTIONS if position else LAUNCHER_ACTIONS
    destinations = {state: launcher_destinations(state, actions) for state in states}
    return transition_ledger(out, lua, runtime, inputs, ROOT / "tests/replay_forever_available_now.lua", states, actions,
                             launcher_arguments, model=LAUNCHER, fixtures=launcher_fixtures(inputs),
                             publications_required=True, walk_pairs=True, destinations=destinations,
                             direct_publications_required=True)


def search_destinations(state, actions):
    panel, committed, draft = state[:3]
    combat = state[3:]
    available = {"settings": "S" + state[1:], "wait": state if panel == "S" else panel + draft + draft + combat}
    if combat:
        available["enterCombat" if combat == "0" else "leaveCombat"] = state[:3] + ("1" if combat == "0" else "0")
    if panel == "F":
        available.update(blur="L" + state[1:], enter="L" + draft + draft + combat, escape="L00" + combat)
        available["typeMatch" if draft == "0" else "typeEmpty"] = state[:2] + ("1" if draft == "0" else "0") + combat
    if panel == "L":
        available["focus"] = "F" + state[1:]
    if panel == "S":
        available["back"] = "L" + state[1:]
    if panel == "F" or (panel == "L" and draft == "1"):
        available["clear"] = "L00" + combat
    return {action: available.get(action) for action in actions}


def search_transition_ledger(out, lua, runtime, inputs, build, callers, *, combat):
    script = ROOT / "tests/replay_forever_available_now.lua"
    model = ROOT / "tests/replay_forever_search_focus.lua"
    source = str(callers[0]) if callers else "-"
    case = "search-combat" if combat else "search-focus"
    actions = ("focus", "blur", "typeMatch", "typeEmpty", "enter", "escape", "clear", "settings", "back", "wait")
    if combat:
        actions += ("enterCombat", "leaveCombat")
    combat_states = ("0", "1") if combat else ("",)
    states = tuple(panel + committed + draft + combat_state for panel in "FLS" for committed in "01"
                   for draft in "01" for combat_state in combat_states)
    destinations = {state: search_destinations(state, actions) for state in states}
    return transition_ledger(out, lua, runtime, inputs, script, states, actions,
                             lambda state: ["Retribution", case, state, build, source], model=model,
                             fixtures=(*callers, TRANSITION_WALK), publications_required=True,
                             walk_pairs=True, direct_publications_required=True, destinations=destinations)


SUPPLY_ROUTES = ROOT / "tests/forever_supply_routes.lua"


RAID_FILTERS = ROOT / "tests/replay_forever_raid_filters.lua"


def raid_filter_transitions(out, lua, runtime, inputs):
    destinations = {"00": {"new": "10", "top": "01"}, "01": {"new": "11", "top": "00"},
                    "10": {"new": "00", "top": "11"}, "11": {"new": "01", "top": "10"}}
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    return transition_ledger(
        out, lua, runtime, inputs, RAID_FILTERS, tuple(destinations), ("new", "top"),
        lambda state: [state, build], fixtures=(TRANSITION_WALK,), publications_required=True,
        walk_pairs=True, destinations=destinations, direct_publications_required=True)


def supply_transitions(out, lua, runtime, inputs, *, reverse=False):
    displays = {"absent": "Missing", "active": "Active", "restricted": "Unconfirmed", "bank": "In bank"}
    actions = {"remove": "absent", "apply": "active", "restrict": "restricted", "deposit": "bank"}
    destinations = {state: {**actions, "duplicate": state} for state in displays}
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    return transition_ledger(
        out, lua, runtime, inputs, ROOT / "tests/replay_forever_enhancements.lua",
        tuple(displays), tuple(destinations["absent"]),
        lambda start: ["supply-routes", start, build] + (["aura-first"] if reverse else []),
        fixtures=(SUPPLY_ROUTES, TRANSITION_WALK), publications_required=True, walk_pairs=True,
        destinations=destinations, direct_publications_required=True, settled_display=displays.get)


def transitions(out, lua, runtime, inputs):
    tests = ROOT / "tests"
    build = inputs["client"]["build"].rsplit(".", 1)[-1]
    guide_search_callers = input_box_fixtures(inputs)
    guide_search = guide_seller_search_transitions(
        out / "guide-seller-search", lua, runtime, inputs, build, guide_search_callers) if guide_search_callers else None
    guide_compare_callers = dropdown_mouse_fixtures(inputs)
    guide_compare = guide_compare_settings_transitions(out / "guide-compare-settings", lua, runtime, inputs, build, guide_compare_callers)
    filters = transition_ledger(
        out / "by-slot", lua, runtime, inputs, tests / "replay_forever_available_now.lua",
        [f"{number:03b}" for number in range(8)], ("available", "drawer", "worse", "clearWorse", "clearAll"),
        lambda start: ["Retribution", "transitions", start])
    callback_fixtures = item_callback_fixtures(inputs)
    lifecycle = transition_ledger(
        out / "availability-lifecycle", lua, runtime, inputs, tests / "replay_forever_available_now.lua",
        [f"{phase}{flags:03b}" for phase in "PRF" for flags in range(8)], AVAILABILITY_ACTIONS,
        lambda start: ["Retribution", "availability-lifecycle", start, "walk", build],
        model=AVAILABILITY_LIFECYCLE, fixtures=(*callback_fixtures, TRANSITION_WALK),
        publications_required=True, walk_pairs=True, settled_display=availability_settled_display)
    overlays = transition_ledger(
        out / "availability-overlays", lua, runtime, inputs, tests / "replay_forever_available_now.lua",
        tuple(AVAILABILITY_OVERLAY_ACTIONS), AVAILABILITY_OVERLAY_ACTIONS,
        lambda start: availability_overlay_args(inputs, start, "walk"), model=AVAILABILITY_OVERLAYS,
        fixtures=(*availability_overlay_fixtures(inputs), TRANSITION_WALK),
        publications_required=True, walk_pairs=True, settled_display=availability_overlay_settled_display)
    filter_strip = transition_ledger(
        out / "filter-strip", lua, runtime, inputs, tests / "replay_forever_filter_strip.lua",
        [f"{width}{query}{available}" for width in "NW" for query in "01" for available in "01"],
        ("narrow", "wide", "search", "removeSearch", "toggleAvailable", "removeAvailable", "clearAll"),
        lambda start: [start])
    combat = transition_ledger(
        out / "combat", lua, runtime, inputs, tests / "replay_forever_available_now.lua",
        [f"{number:04b}" for number in range(16)],
        ("available", "drawer", "worse", "clearWorse", "clearAll", "enterCombat", "leaveCombat"),
        lambda start: ["Retribution", "combat-transitions", start])
    workspace_states = [f"{mode}{endgame}{leveling}{settings}" for mode in "EL"
                        for endgame in "1234" for leveling in "123" for settings in "WS"]
    workspace_actions = ("endgame", "leveling", "by-slot", "gear-guide", "my-gear", "enhancements", "wishlist", "open-settings", "back-to-workspace")
    workspace = transition_ledger(
        out / "workspace", lua, runtime, inputs, tests / "replay_forever_workspace_states.lua",
        workspace_states, workspace_actions, lambda start: [start, build], fixtures=(TRANSITION_WALK,),
        publications_required=True, walk_pairs=True, direct_publications_required=True,
        destinations={state: workspace_destinations(state, workspace_actions) for state in workspace_states})
    viewport_fixtures = viewport_scroll_fixtures(inputs)
    viewport_args = [str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()), build] if viewport_fixtures else []
    viewport = transition_ledger(
        out / "viewport-routes", lua, runtime, inputs, tests / "replay_forever_viewport_routes.lua",
        [f"{pane}{offset}" for pane in "LWSTlwst" for offset in "01"],
        ("slash", "list", "wishlist", "settings", "back", "top", "down"), lambda start: [start, *viewport_args],
        fixtures=(*viewport_fixtures, TRANSITION_WALK) if viewport_fixtures else (),
        publications_required=bool(viewport_fixtures), walk_pairs=bool(viewport_fixtures))
    activity = transition_ledger(
        out / "activity-routes", lua, runtime, inputs, tests / "replay_forever_activity_routes.lua",
        [f"{pane}{group}{selected}" for pane in "GWST" for group in "01" for selected in "nmb"],
        ("guide", "wishlist", "settings", "return", "bySlot", "byActivity", "maraudon", "depths", "overview"),
        lambda start: [start, build])
    activity_workspaces = transition_ledger(
        out / "activity-workspaces", lua, runtime, inputs, tests / "replay_forever_activity_workspaces.lua",
        [f"{page}{filter_flag}{route}" for page in "EGST" for filter_flag in "01" for route in "nmb"],
        ("endgame", "leveling", "settings", "back", "available", "maraudon", "depths", "overview", "guide"),
        lambda start: [start, build], publications_required=True)
    wishlist = transition_ledger(
        out / "wishlist", lua, runtime, inputs, tests / "replay_forever_available_now.lua",
        WISHLIST_STATES, WISHLIST_ACTIONS, lambda start: wishlist_args(inputs, start),
        model=WISHLIST, fixtures=wishlist_fixtures(inputs), publications_required=True, walk_pairs=True)
    hidden_filters = hidden_filter_transitions(out / "hidden-filters", lua, runtime, inputs)
    connected = connected_transitions(out / "connected", lua, runtime, inputs)
    compare = transition_ledger(
        out / "compare", lua, runtime, inputs, tests / "replay_forever_compare_routes.lua",
        [f"{origin}{scope}" for origin in "LG" for scope in ("", "R", "O", "A", "RD", "AD")],
        ("list", "gear", "compare", "recommended", "owned", "all", "details", "back"),
        lambda start: [start, build],
        fixtures=tuple(tests / "fixtures" / path for path in ("forever_ret59_gear.lua", "forever_level56_gear.lua")))
    compare_sort = transition_ledger(
        out / "compare-sort", lua, runtime, inputs, tests / "replay_forever_compare_routes.lua",
        ["L", "G"] + [f"{origin}{scope}{order}" for origin in "LG" for scope in "ROA" for order in "123456"],
        HEAD_COMPARE_SORT_ACTIONS,
        lambda start: [start, build, "sort", "walk", *menu_source_args(dropdown_mouse_fixtures(inputs), 2)],
        fixtures=compare_sort_fixtures(inputs), publications_required=True, walk_pairs=True)
    compare_sort_expanded = transition_ledger(
        out / "compare-sort-expanded", lua, runtime, inputs, tests / "replay_forever_compare_routes.lua",
        ["L", "G"] + [f"{origin}{scope}{order}" for origin in "LG" for scope in "ROA" for order in "1234567890"],
        HEAD_COMPARE_OWNED_SORT_ACTIONS,
        lambda start: [start, build, "sort", "walk", *menu_source_args(dropdown_mouse_fixtures(inputs), 2), "expanded"],
        fixtures=compare_sort_fixtures(inputs), publications_required=True, walk_pairs=True)
    ring_fixtures = dropdown_mouse_fixtures(inputs)
    ring_states = [f"{origin}{purpose}" for origin in "LG" for purpose in "ST"]
    ring_states.extend(f"{origin}{purpose}{reference}{scope}{menu}" for origin in "LG" for purpose in "ST"
                       for reference in "AB" for scope in "ROA" for menu in ("", "V", "P", "F"))
    ring_purposes = transition_ledger(
        out / "ring-purpose-reference", lua, runtime, inputs, tests / "replay_forever_compare_purposes.lua",
        ring_states, RING_MENU_ACTIONS, lambda start: [start, build, *menu_source_args(ring_fixtures, 2)],
        publications_required=True, walk_pairs=True,
        fixtures=(*ring_fixtures, DROPDOWN_DRIVER, tests / "fixtures/forever_ret59_gear.lua", TRANSITION_WALK))
    launcher = launcher_transitions(out / "launcher", lua, runtime, inputs, position=False)
    launcher_position = launcher_transitions(out / "launcher-position", lua, runtime, inputs, position=True)
    search_focus = search_transition_ledger(out / "search-focus", lua, runtime, inputs, build,
                                            guide_search_callers, combat=False)
    search_combat = search_transition_ledger(out / "search-combat", lua, runtime, inputs, build,
                                             guide_search_callers, combat=True)
    settings = settings_publication_transitions(out / "settings-routes", lua, runtime, inputs, viewport_fixtures)
    slot_picker = transition_ledger(
        out / "slot-picker", lua, runtime, inputs, tests / "replay_forever_available_now.lua",
        [f"{page}{head}{ring}{available}" for page in "LPG" for head in "01" for ring in "01" for available in "01"],
        ("picker", "head", "ring", "all", "available", "gear", "list", "inside", "outside", "escape"),
        lambda start: ["Protection", "slot-picker", start], model=tests / "replay_forever_slot_picker.lua",
        fixtures=(*slot_menu_fixture(inputs), NATIVE_ESCAPE_DRIVER, TRANSITION_WALK), publications_required=True, walk_pairs=True)
    guide_reference = transition_ledger(
        out / "guide-reference", lua, runtime, inputs, GUIDE_REFERENCE, tuple(GUIDE_REFERENCE_ACTIONS), GUIDE_REFERENCE_ACTIONS,
        lambda start: [start], fixtures=guide_reference_fixtures(inputs), publications_required=True, walk_pairs=True)
    facet_fixtures = facet_route_fixtures(inputs)
    facet_routes = facet_publication_transitions(out / "facet-routes", lua, runtime, inputs, build, facet_fixtures)
    acquisition_details = transition_ledger(
        out / "acquisition-details", lua, runtime, inputs, tests / "replay_forever_acquisition_details.lua",
        ACQUISITION_DETAIL_STATES, ACQUISITION_DETAIL_ACTIONS, lambda start: [start, build],
        publications_required=True, walk_pairs=True, fixtures=(TRANSITION_WALK,))
    phase_rankings = transition_ledger(
        out / "phase-rankings", lua, runtime, inputs, PHASE_RANKINGS, PHASE_RANKING_STATES, PHASE_RANKING_ACTIONS,
        lambda start: [start, build], publications_required=True, walk_pairs=True, fixtures=(TRANSITION_WALK,))
    my_gear = transition_ledger(
        out / "my-gear-slots", lua, runtime, inputs, MY_GEAR_SLOTS, MY_GEAR_STATES, MY_GEAR_ACTIONS,
        lambda start: [build, start], publications_required=True, walk_pairs=True,
        fixtures=(*MY_GEAR_FIXTURES, TRANSITION_WALK,))
    menu_fixtures = item_menu_fixtures(inputs)
    ammo_callers = ammo_compare_fixtures(inputs)
    ammo = transition_ledger(
        out / "ammo-reference-menu", lua, runtime, inputs, AMMO_COMPARE, AMMO_COMPARE_STATES, AMMO_COMPARE_ACTIONS,
        lambda start: [start, build, *menu_source_args(ammo_callers, 2)], publications_required=True, walk_pairs=True,
        fixtures=(*ammo_callers, DROPDOWN_DRIVER, TRANSITION_WALK))
    item_menu = transition_ledger(
        out / "item-menu", lua, runtime, inputs, tests / "replay_forever_item_menu.lua",
        list(ITEM_MENU_STATES), ITEM_MENU_ACTIONS, lambda start: [start, build, *menu_source_args(menu_fixtures, 3)],
        fixtures=(*menu_fixtures, DROPDOWN_DRIVER), publications_required=True)
    talent_fixtures = native_talent_fixtures(inputs)
    talent_routes = transition_ledger(
        out / "native-talent-routes", lua, runtime, inputs, NATIVE_TALENT_ROUTES,
        NATIVE_TALENT_STATES, NATIVE_TALENT_ACTIONS + (NATIVE_TALENT_CONFIGURATION if talent_fixtures else ()),
        lambda start: native_talent_args(talent_fixtures, start, build),
        fixtures=(*talent_fixtures, NATIVE_TALENT_DRIVER), publications_required=True)
    models = {"by-slot": filters, "availability-lifecycle": lifecycle, "availability-overlays": overlays,
              "supply-routes": supply_transitions(out / "supply-routes", lua, runtime, inputs),
              "supply-aura-first": supply_transitions(out / "supply-aura-first", lua, runtime, inputs, reverse=True),
              "raid-filters": raid_filter_transitions(out / "raid-filters", lua, runtime, inputs),
              "filter-strip": filter_strip,
              "native-talent-routes": talent_routes,
              "combat": combat, "workspace": workspace,
              "viewport-routes": viewport, "activity-routes": activity, "activity-workspaces": activity_workspaces,
              "wishlist": wishlist, "hidden-filters": hidden_filters,
              "connected": connected, "compare": compare, "compare-sort": compare_sort,
              "compare-sort-expanded": compare_sort_expanded, "ring-purpose-reference": ring_purposes,
              "launcher": launcher,
              "launcher-position": launcher_position,
              "search-focus": search_focus,
              "settings-routes": settings, "slot-picker": slot_picker, "guide-reference": guide_reference, "search-combat": search_combat,
              "facet-routes": facet_routes, "acquisition-details": acquisition_details, "phase-rankings": phase_rankings,
              "item-menu": item_menu, "my-gear-slots": my_gear, "ammo-reference-menu": ammo}
    if guide_search is not None:
        models["guide-seller-search"] = guide_search
    models["guide-compare-settings"] = guide_compare
    bank_fixtures = native_bank_fixtures(inputs)
    bank_status = "skipped"
    if bank_fixtures:
        pinned = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()
        bank_states = [f"{page}{readable}{physical}{saved}" for page in "OC" for readable in "RF"
                       for physical in "AB" for saved in "AB" if page != "O" or readable != "R" or physical == saved]
        bank_actions = ("open", "close", "openCharacter", "closeCharacter", "alternate", "primary", "fail", "recover",
                        "tabs", "merchant", "hover", "openNotice", "closeNotice", "bankSlot", "containerNotice")
        bank_model = transition_ledger(
            out / "native-bank-routes", lua, runtime, inputs, tests / "replay_forever_native_bank_routes.lua",
            bank_states, bank_actions, lambda start: [str(pinned), start, build], fixtures=(*bank_fixtures, TRANSITION_WALK),
            publications_required=True, walk_pairs=True, direct_publications_required=True,
            destinations={state: {action: native_bank_destination(state, action) for action in bank_actions} for state in bank_states})
        wishlist_bank = native_bank_wishlist_transitions(
            out / "native-bank-wishlist", lua, runtime, inputs, pinned, build, bank_fixtures)
        tooltip_fixtures = native_bank_tooltip_fixtures(inputs, bank_fixtures)
        bank_tooltip_settings = native_bank_tooltip_settings_transitions(
            out / "native-bank-tooltip-settings", lua, runtime, inputs, pinned, build, tooltip_fixtures)
        models["native-bank-routes"] = bank_model
        models["native-bank-wishlist"] = wishlist_bank
        models["native-bank-tooltip-settings"] = bank_tooltip_settings
        bank_status = "passed" if all(model["complete"] for model in (bank_model, wishlist_bank, bank_tooltip_settings)) else "failed"
    defense_fixtures = native_defense_fixtures(inputs)
    defense_status = "skipped"
    if defense_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        defense_path = out / "native-defense"
        defense = defense_ledger(defense_path, lua, runtime, inputs, pin, build, defense_fixtures)
        controls = defense_walk_publication_controls(out / "native-defense-publication-controls", defense_path, defense,
                                                    lua, runtime, inputs, pin, build, defense_fixtures)
        defense["publication_controls"] = controls
        defense["complete"] = defense["complete"] and all(case["detected_as_expected"] for case in controls)
        models["native-defense"] = defense
        workspace = defense_ledger(out / "native-defense-workspace", lua, runtime, inputs, pin, build, defense_fixtures,
                                   workspace=True)
        models["native-defense-workspace"] = workspace
        defense_status = "passed" if defense["complete"] and workspace["complete"] else "failed"
    spellbook_fixtures = native_spellbook_fixtures(inputs)
    spellbook_status = "skipped"
    if spellbook_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        book_inputs = {**inputs, "client_callers": [digest(path) for path in spellbook_fixtures]}
        spellbook = transition_ledger(
            out / "native-spellbook", lua, runtime, book_inputs, NATIVE_SPELLBOOK,
            NATIVE_SPELLBOOK_STATES, NATIVE_SPELLBOOK_ACTIONS, lambda start: [pin, build, start],
            model=NATIVE_SPELLBOOK_DRIVER, publications_required=True)
        models["native-spellbook"] = spellbook
        spellbook_status = "passed" if spellbook["complete"] else "failed"
    trade_fixtures = native_trade_fixtures(inputs)
    trade_status = "skipped"
    if trade_fixtures:
        trade_model = transition_ledger(
            out / "native-trade-routes", lua, runtime, inputs, NATIVE_TRADE_ROUTES,
            NATIVE_TRADE_STATES, NATIVE_TRADE_ACTIONS, lambda start: [start, build, *menu_source_args(trade_fixtures, 2)],
            fixtures=(*trade_fixtures, NATIVE_TOOLTIP_DRIVER), publications_required=True)
        models["native-trade-routes"] = trade_model
        trade_status = "passed" if trade_model["complete"] else "failed"
    quest_fixtures = native_quest_fixtures(inputs)
    quest_status = "skipped"
    if quest_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        quest_model = transition_ledger(
            out / "native-quest-routes", lua, runtime, inputs, NATIVE_QUEST_ROUTES,
            NATIVE_QUEST_STATES, NATIVE_QUEST_ACTIONS, lambda start: [pin, build, start],
            fixtures=(*quest_fixtures, NATIVE_TOOLTIP_DRIVER), publications_required=True)
        models["native-quest-routes"] = quest_model
        quest_status = "passed" if quest_model["complete"] else "failed"
    profession_status = "skipped"
    professions_fixtures = native_profession_fixtures(inputs)
    if professions_fixtures:
        pin = Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve()
        callers = (*professions_fixtures, *native_chat_fixtures(inputs))
        profession_inputs = {**inputs, "profession_callers": {path.relative_to(pin).as_posix(): digest(path) for path in callers}}
        profession = transition_ledger(out / "native-profession-settings", lua, runtime, profession_inputs, NATIVE_PROFESSIONS,
            NATIVE_PROFESSION_STATES, NATIVE_PROFESSION_ACTIONS, lambda start: [str(pin), build, start],
            model=NATIVE_PROFESSION_SETTINGS, fixtures=(NATIVE_CHAT, TRANSITION_WALK), publications_required=True, walk_pairs=True)
        models["native-profession-settings"] = profession
        profession_status = "passed" if profession["complete"] else "failed"
    merchant_fixtures = native_merchant_fixtures(inputs)
    merchant_status = "skipped"
    if merchant_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        merchant_model = transition_ledger(
            out / "native-merchant-routes", lua, runtime, inputs, NATIVE_MERCHANT_ROUTES,
            NATIVE_MERCHANT_STATES, NATIVE_MERCHANT_ACTIONS, lambda start: [pin, start, build],
            fixtures=(*merchant_fixtures, NATIVE_TOOLTIP_DRIVER), publications_required=True)
        models["native-merchant-routes"] = merchant_model
        merchant_status = "passed" if merchant_model["complete"] else "failed"
    mail_fixtures = native_mail_fixtures(inputs)
    mail_status = "skipped"
    if mail_fixtures:
        mail_model = transition_ledger(
            out / "native-mail-routes", lua, runtime, inputs, NATIVE_MAIL_ROUTES,
            NATIVE_MAIL_STATES, NATIVE_MAIL_ACTIONS, lambda start: [start, build, *menu_source_args(mail_fixtures, 3)],
            fixtures=(*mail_fixtures, NATIVE_TOOLTIP_DRIVER), publications_required=True)
        models["native-mail-routes"] = mail_model
        mail_status = "passed" if mail_model["complete"] else "failed"
    loot_fixtures = native_loot_fixtures(inputs)
    loot_status = "skipped"
    if loot_fixtures:
        loot_model = transition_ledger(
            out / "native-loot-routes", lua, runtime, inputs, NATIVE_LOOT_ROUTES,
            NATIVE_LOOT_STATES, NATIVE_LOOT_ACTIONS, lambda start: [start, build, *menu_source_args(loot_fixtures, 3)],
            fixtures=(*loot_fixtures, NATIVE_TOOLTIP_DRIVER), publications_required=True)
        models["native-loot-routes"] = loot_model
        loot_status = "passed" if loot_model["complete"] else "failed"
    group_loot_fixtures = native_group_loot_fixtures(inputs)
    group_loot_status = "skipped"
    if group_loot_fixtures:
        evidence = {**inputs, "group_loot_callers": [digest(path) for path in group_loot_fixtures]}
        group_loot_model = transition_ledger(
            out / "native-group-loot-routes", lua, runtime, evidence, NATIVE_GROUP_LOOT_ROUTES,
            NATIVE_GROUP_LOOT_STATES, NATIVE_GROUP_LOOT_ACTIONS,
            lambda start: [start, build, *menu_source_args(group_loot_fixtures, 5)],
            fixtures=(NATIVE_TOOLTIP_DRIVER,), publications_required=True)
        group_loot_queue = transition_ledger(
            out / "native-group-loot-queue", lua, runtime, evidence, NATIVE_GROUP_LOOT_ROUTES,
            NATIVE_GROUP_LOOT_QUEUE_STATES, NATIVE_GROUP_LOOT_QUEUE_ACTIONS,
            lambda start: [start, build, *menu_source_args(group_loot_fixtures, 5), "queue"],
            model=NATIVE_GROUP_LOOT_QUEUE, fixtures=(NATIVE_TOOLTIP_DRIVER,), publications_required=True)
        models["native-group-loot-routes"] = group_loot_model
        models["native-group-loot-queue"] = group_loot_queue
        group_loot_status = "passed" if group_loot_model["complete"] and group_loot_queue["complete"] else "failed"
    auction_fixtures = native_auction_fixtures(inputs)
    auction_status = "skipped"
    if auction_fixtures:
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        auction = transition_ledger(
            out / "native-auction-routes", lua, runtime, inputs, NATIVE_AUCTION_ROUTES,
            NATIVE_AUCTION_STATES, NATIVE_AUCTION_ACTIONS, lambda start: [pin, build, start],
            fixtures=(*auction_fixtures, NATIVE_TOOLTIP_DRIVER, TRANSITION_WALK),
            publications_required=True, walk_pairs=True)
        workspace = auction_workspace_transitions(out / "native-auction-workspaces", lua, runtime, inputs,
                                                  pin, build, auction_fixtures)
        models["native-auction-routes"] = auction
        models["native-auction-workspaces"] = workspace
        paired = auction_pair_transitions(out / "native-auction-paired-listings", lua, runtime, inputs,
                                         pin, build, auction_fixtures)
        models["native-auction-paired-listings"] = paired
        tabs = auction_tab_transitions(out / "native-auction-tabs", lua, runtime, inputs, pin, build, auction_fixtures)
        models["native-auction-tabs"] = tabs
        counts = auction_tab_transitions(out / "native-auction-counts", lua, runtime, inputs, pin, build,
                                         auction_fixtures, counts=True)
        models["native-auction-counts"] = counts
        auction_status = "passed" if all(result["complete"] for result in (auction, workspace, paired, tabs, counts)) else "failed"
    wishlist_storage_inputs = wishlist_storage_fixtures(inputs)
    if wishlist_storage_inputs:
        models["wishlist-storage"] = wishlist_storage_transitions(
            out / "wishlist-storage", lua, runtime, inputs, build, wishlist_storage_inputs)
    wishlist_compare_args, wishlist_compare_fixtures = wishlist_compare_settings_inputs(inputs)
    if wishlist_compare_args:
        models["wishlist-compare-settings"] = wishlist_compare_settings_transitions(
            out / "wishlist-compare-settings", lua, runtime, inputs, wishlist_compare_args, wishlist_compare_fixtures)
    wishlist_sort_args, wishlist_sort_fixtures = wishlist_sort_inputs(inputs)
    if wishlist_sort_args:
        models["wishlist-sort-publications"] = wishlist_sort_transitions(
            out / "wishlist-sort-publications", lua, runtime, inputs, wishlist_sort_args, wishlist_sort_fixtures)
    sort_ownership_args, sort_ownership_fixtures = wishlist_sort_ownership_inputs(inputs)
    if sort_ownership_args:
        models["wishlist-sort-ownership"] = wishlist_sort_ownership_transitions(
            out / "wishlist-sort-ownership", lua, runtime, inputs, sort_ownership_args, sort_ownership_fixtures)
    ring_wishlist, ring_wishlist_fixtures = wishlist_ring_inputs(inputs, out)
    if ring_wishlist:
        models["wishlist-ring-routes"] = transition_ledger(
            out / "wishlist-ring-routes", lua, runtime, inputs, WISHLIST_RING, wishlist_ring.STATES,
            {state: tuple(routes) for state, routes in wishlist_ring.ROUTES.items()},
            lambda start: [start, *ring_wishlist], model=ring_wishlist_fixtures[-2],
            fixtures=ring_wishlist_fixtures, publications_required=True, walk_pairs=True,
            destinations=wishlist_ring.ROUTES, direct_publications_required=True,
            validate_publications=wishlist_ring.check_publications,
        )
    inspector_fixtures = wishlist_inspector_fixtures(inputs)
    if inspector_fixtures:
        scope = out / "open-inspector-routes"
        scope.mkdir(exist_ok=True)
        routes = scope / "routes.tsv"
        write_text(routes, open_inspector.model_text())
        pin = str(Path(os.environ["BBL_FOREVER_UI_SOURCE"]).resolve())
        models["open-inspector-routes"] = transition_ledger(
            scope, lua, runtime, inputs, OPEN_INSPECTOR_ROUTES, open_inspector.STATES,
            open_inspector.ACTIONS, lambda start: [build, pin, "memory", str(routes), start],
            model=Path(open_inspector.__file__), fixtures=(*inspector_fixtures, TRANSITION_WALK, routes),
            publications_required=True, walk_pairs=True, destinations=open_inspector.DESTINATIONS,
            direct_publications_required=True, validate_publications=open_inspector.check_publications,
        )
    scope = out / "remembered-ring-purposes"
    scope.mkdir(exist_ok=True)
    history_args, history_fixtures = ring_history_inputs(inputs, scope)
    if history_args:
        models["remembered-ring-purposes"] = transition_ledger(
            scope, lua, runtime, inputs, OPEN_INSPECTOR_ROUTES, ring_history.STATES, ring_history.ACTIONS, history_args,
            model=Path(ring_history.__file__), fixtures=history_fixtures, publications_required=True, walk_pairs=True,
            destinations=ring_history.DESTINATIONS, direct_publications_required=True,
            validate_publications=ring_history.check_publications,
        )
    scope = out / "wishlist-acquisition-facets"
    scope.mkdir(exist_ok=True)
    acquisition_args, acquisition_fixtures = wishlist_acquisition_inputs(inputs, scope)
    if acquisition_args:
        models["wishlist-acquisition-facets"] = transition_ledger(
            scope, lua, runtime, inputs, WISHLIST_ACQUISITION, wishlist_acquisition.STATES,
            wishlist_acquisition.ACTIONS, lambda start: [*acquisition_args, start],
            model=Path(wishlist_acquisition.__file__), fixtures=acquisition_fixtures,
            publications_required=True, walk_pairs=True, destinations=wishlist_acquisition.ROUTES,
            direct_publications_required=True, settled_display=wishlist_acquisition.display,
            validate_publications=wishlist_acquisition.check_publications,
        )
    inventory = ui_surface_inventory(out / "input-surfaces", lua, runtime, inputs)
    models.update(plan28_transition_models(out, lua, runtime, inputs, facet_menu_fixture(inputs)))
    complete = all(model["complete"] for model in models.values()) and inventory["recorded"]
    open_obligations = PENDING_UI + (() if bank_fixtures else ("Pinned native bank routes require the client source fixture",))
    if not viewport_fixtures:
        open_obligations += ("Pinned list and Settings viewport routes require the client ScrollFrame source fixtures",)
    if not wishlist_sort_args:
        open_obligations += ("Wishlist sort routes require pinned dropdown and chat callers",)
    if not sort_ownership_args:
        open_obligations += ("Wishlist sort and ownership routes require pinned Dropdown, Chat and Bag callers",)
    if not wishlist_storage_inputs:
        open_obligations += ("Pinned Wishlist inventory routes require the client source fixtures",)
    if not wishlist_compare_args:
        open_obligations += ("Pinned Wishlist Compare and Settings routes require the client source fixtures",)
    if not ring_wishlist:
        open_obligations += ("Pinned Wishlist Ring Compare routes require the client source fixtures",)
    if not inspector_fixtures:
        open_obligations += ("Pinned native chat and scrolling fixtures are required for the open-inspector routes",)
    if not history_args:
        open_obligations += ("Pinned menu, chat and scroll fixtures are required for remembered Ring Compare purposes",)
    if not acquisition_args:
        open_obligations += ("Pinned menu, chat and item appearance fixtures are required for Wishlist acquisition facets",)
    open_obligations += ("Open-inspector switches across other persisted histories, owned scopes and incomplete facts need connected evidence",)
    if inventory["event_owners_with_unexplained_delivery"]:
        open_obligations += ("Declared event owners have neither observed delivery nor an exact-package exclusion",)
    if inventory["host_paths_pending"] or inventory["host_callback_sites_without_delivery"]:
        open_obligations += ("Native or Baganator callback delivery evidence is outstanding",)
    if not facet_fixtures:
        open_obligations += ("Pinned source and zone menu routes require the client source fixture",)
    if not guide_search_callers:
        open_obligations += ("Pinned Guide seller search routes require the client source fixtures",)
    if not menu_fixtures:
        open_obligations += ("Pinned context-menu routes require the client source fixtures",)
    if not ring_fixtures:
        open_obligations += ("Pinned Ring Compare menu routes require the client source fixtures",)
    if not talent_fixtures:
        open_obligations += ("Pinned Paper Doll talent routes require the client source fixtures",)
    if not defense_fixtures:
        open_obligations += ("Pinned native Defense routes require the client source fixtures",)
    if not spellbook_fixtures:
        open_obligations += ("Pinned native SpellBook routes require the client source fixtures",)
    if not native_reputation_fixtures(inputs, native_recipe_fixtures(inputs, spellbook_fixtures)):
        open_obligations += ("Pinned native reputation events require the client source fixtures",)
    if not trade_fixtures:
        open_obligations += ("Pinned native trade routes require the client source fixtures",)
    if not mail_fixtures:
        open_obligations += ("Pinned native mail routes require the client source fixtures",)
    if not merchant_fixtures:
        open_obligations += ("Pinned native merchant routes require the client source fixture",)
    if not quest_fixtures:
        open_obligations += ("Pinned native quest reward routes require the client source fixture",)
    if not loot_fixtures:
        open_obligations += ("Pinned native loot routes require the client source fixtures",)
    if not group_loot_fixtures:
        open_obligations += ("Pinned native group loot routes require the client source fixture",)
    if not auction_fixtures:
        open_obligations += ("Pinned native auction routes require the client source fixtures",)
    status = ("blocked" if open_obligations else "passed") if complete else "failed"
    return {"status": status, "models": models, "input_surfaces": inventory, "open_obligations": open_obligations,
            "native_talent_callers": "pinned" if talent_fixtures else "contract",
            "pinned_native_defense_routes": defense_status, "pinned_native_spellbook_routes": spellbook_status,
            "pinned_native_auction_routes": auction_status,
            "pinned_native_trade_routes": trade_status,
            "pinned_native_loot_routes": loot_status,
            "pinned_native_group_loot_routes": group_loot_status,
            "pinned_native_mail_routes": mail_status, "pinned_native_merchant_routes": merchant_status,
            "pinned_native_quest_routes": quest_status, "pinned_native_profession_routes": profession_status,
            "pinned_native_bank_routes": bank_status, "facet_menu_caller": "pinned" if facet_fixtures else "contract",
            "availability_item_callback": "pinned" if callback_fixtures else "contract",
            "ring_menu_callers": "pinned" if ring_fixtures else "contract",
            "guide_seller_search_callers": "pinned" if guide_search_callers else "skipped",
            "search_focus_callers": "pinned" if guide_search_callers else "contract",
            "guide_compare_settings_callers": "pinned" if guide_compare_callers else "contract",
            "item_menu_callers": "pinned" if menu_fixtures else "contract"}


def captured_files(capture, keys, suffix=""):
    receipt = json.loads((capture / "capture.json").read_text(encoding="utf-8"))
    saved = {file["label"]: file["sha256"] for file in receipt["files"] if file["captured"]}
    env, fixtures = {}, {}
    for variable, name in keys.items():
        label = name + suffix
        path = capture / label
        checksum = digest(path)
        if saved.get(label) != checksum:
            raise ValueError(f"{label} differs from the private capture receipt")
        env[variable], fixtures[label] = str(path), checksum
    return env, fixtures


def missing_captured_workflows():
    return {"status": "skipped" if os.getenv("GITHUB_ACTIONS") == "true" else "blocked",
            "open_obligations": ["The two private December 7 saves and their matching inventory have not been supplied."]}


def inherited_prepared_seed(case, name, inputs, captured_inputs, field):
    configured = os.getenv("BBL_FOREVER_INSTALLED_PREPARED_BASELINE")
    if not configured:
        return None
    manifest = json.loads(Path(configured).read_text(encoding="utf-8"))
    delivery_path = Path(manifest["delivery"]).resolve(strict=True)
    if digest(delivery_path) != manifest["delivery_sha256"]:
        raise ValueError("The prepared baseline installation receipt changed")
    delivery = json.loads(delivery_path.read_text(encoding="utf-8"))
    entry = manifest["cases"][case]
    receipt_path = Path(entry["receipt"]).resolve(strict=True)
    if digest(receipt_path) != entry["sha256"]:
        raise ValueError(f"The archived {case} replay receipt changed")
    receipt = json.loads(receipt_path.read_text(encoding="utf-8"))
    prior = receipt["inputs"]
    seed = receipt_path.with_name(name)
    # Only these historical Paladin fixtures have reviewed cross-build inputs.
    # The installed release and its original save remain the independent oracle.
    prior_client = prior["client"]
    same_client = prior_client == inputs["client"]
    if not same_client:
        if (prior_client != {"branch": "forever", "build": "1.60.1.71346",
                             "commit": "733304ddcbc8d5253be566457fd2e95f59985d76"}
                or inputs["client"] not in (
                    {"branch": "forever", "build": "1.60.1.71427", "commit": "28a0b3411eda620d36866662e04400b8d27cdd2f"},
                    {"branch": "forever", "build": "1.60.1.71619", "commit": "2b3f09328bec9bc7ccc08aa3a15090d0307d86ac"})):
            raise ValueError("No reviewed cross-build comparison fixture")
        proofs = [json.loads((ROOT / f"data/raw/client/forever/runtime-compatibility-{build}.json").read_text())
                  for build in (71346, inputs["client"]["build"].rsplit(".", 1)[1])]
        if inputs["client"]["build"] == "1.60.1.71619":
            # The sole additional operation is Shaman efficiency. All 288
            # changed gear records are level-60 items outside these saves.
            from tools.forever import digest as facts_digest
            if case not in {"retribution-seed", "protection-seed", "intact-band-seed",
                            "native-open-60-cold-candidate", "baganator-open-60-cold-candidate"}:
                raise ValueError("No reviewed Paladin fixture for 71619")
            updates = proofs[1]["client_item_updates"]
            if facts_digest(updates) != "558e41abf8f07e5d2ad88c70302a1bb19e51652fbebbf1884b8b1f401c05c124":
                raise ValueError("Recheck the 71619 equipment changes against the prepared saves")
            history = seed.read_bytes()
            changed = updates.keys() - proofs[0]["client_item_updates"].keys()
            if (any(b"item:" + key.encode() in history for key in changed)
                    or b"Shadow Oil" in history or b"Frost Oil" in history):
                raise ValueError("The prepared save uses a changed 71619 item")
            proofs[1]["client_item_updates"] = {k: updates.get(k) for k in proofs[0]["client_item_updates"]}
            extra = proofs[1]["tuning"]["operations"].pop()
            if (extra["profiles"], extra["entry"], extra["effect"]) != (["Shaman/Restoration"], 129389, 0):
                raise ValueError("Recheck the 71619 tuning scope")
        for field_name in ("profile_traits", "shared_mechanics_digest", "roll_scope_digest", "tuning", "client_item_updates"):
            if proofs[0][field_name] != proofs[1][field_name]:
                raise ValueError(f"Prepared replay inputs differ for {field_name}")
    if (receipt["exit"] != 0 or prior["commit"] != delivery["source_commit"]
            or prior["package"] != delivery["archive_sha256"]
            or prior[field] != captured_inputs or digest(seed) != receipt["files"][name]):
        raise ValueError(f"The archived {case} save does not match the installed package and captured inputs")
    provenance = {"commit": prior["commit"], "package": prior["package"], "seed": receipt["files"][name],
                  "replay_receipt": entry["sha256"], "delivery_receipt": manifest["delivery_sha256"]}
    provenance["source_client"] = prior_client
    return seed, provenance


# These are the original sources of the two sealed format-11 fixtures.
# A new candidate publication must never change this table.
ARCHIVE_WRITERS = {
    "71309": "817839b41c70b2a0cd31d588b50abdc89733219b",
    "71346": "25fcd6f9e22a30ffc3ae629af90e4760759cf16c",
}


def verify_replay_writer(out, name, lua, seed, provenance, previous):
    writer = ARCHIVE_WRITERS.get(previous)
    if not writer or provenance.get("commit", writer) != writer or digest(seed) != provenance["seed"]:
        raise ValueError("Unrecognized historical writer or altered prepared seed")
    driver = ROOT / "tests/replay_forever_history_writer.lua"
    # The checked-out candidate, previously installed runtime and archived
    # writer may all have different catalogs. Load the writer's own TOC.
    with tempfile.TemporaryDirectory(dir=out) as staging:
        root = Path(staging)
        toc = git("cat-file", "blob", f"{writer}:{TOC}")
        (root / TOC).write_bytes(toc)
        for line in toc.decode("utf-8-sig").splitlines():
            member = PurePosixPath(line.strip().replace("\\", "/"))
            if member.suffix != ".lua":
                continue
            if member.is_absolute() or ".." in member.parts or ":" in str(member):
                raise ValueError("Invalid historical runtime member")
            target = root / member
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(git("cat-file", "blob", f"{writer}:{member}"))
        proof = {"writer": writer, "client_build": previous, "driver": digest(driver),
                 "harness": digest(ROOT / "tests/lua_ui_harness.lua"), "seed": provenance["seed"]}
        record, log = run_once(out, name+"-writer", [lua, driver, root, seed, previous], proof)
    if record["exit"] or f"validated\t{previous}\t11\t" not in log.read_text(encoding="utf-8"):
        raise ValueError("The original writer did not recognize the archived generation")
    return {**proof, "output": record["output"]}


def repopulated_fixture(out, lua, runtime, inputs, seed, provenance, build):
    """Retain the verified historical oracle across the one-time format reset."""
    driver = ROOT / "tests/replay_forever_repopulate.lua"
    name = seed.stem + "-repopulated"
    target = out / (name + ".lua")
    key = {**inputs, "archive_source": provenance, "fixture_driver": digest(driver), "replay_build": build}
    previous = provenance.get("source_client", {}).get("build", build).rsplit(".", 1)[-1]
    key["verified_writer"] = verify_replay_writer(out, name, lua, seed, provenance, previous)
    receipt, log = run_once(out, name, [lua, driver, runtime, seed, target, build, previous], key, files=(target,))
    if receipt["exit"] or "legacy reset and fixture repopulation passed" not in log.read_text(encoding="utf-8"):
        raise ValueError(f"Failed to repopulate the verified {seed.name} replay fixture")
    disposition = log.read_text(encoding="utf-8").strip().split()[-1]
    if disposition not in {"different-generation", "matching-generation"}:
        raise ValueError("Missing importer disposition")
    return target, {**provenance, "repopulated": digest(target), "fixture_driver": digest(driver),
                    "reset_log": receipt["output"], "generation": disposition, "verified_writer": key["verified_writer"]}


def exercise_history_change(out, name, lua, driver, package, seed, build, key, env):
    """Rebuild changed inputs in an observed process before testing a warm read."""
    target = out / (name + "-updated.lua")
    ledger = out / (name + "-transition.csv")
    receipt, log = run_once(out, name + "-transition",
                            [lua, driver, "60", "By Slot", seed, target, ledger, "180",
                             build, "-", "default", "history-change", package],
                            {**key, "prior": digest(seed)}, extra_env=env, files=(target, ledger))
    if receipt["exit"] or "changed_history_old_views=0 changed_history_new_views=ready" not in log.read_text(encoding="utf-8"):
        raise ValueError(f"Archived transition did not reject and rebuild the old views in {name}")
    return target, {"transition": receipt["output"], "transition_ledger": digest(ledger),
                    "transition_log": str(log), "updated": digest(target)}


def captured_preparation(out, lua, runtime, inputs, capture, spec, suffix):
    out.mkdir(exist_ok=True)
    driver = ROOT / "tests" / "replay_forever_preparation.lua"
    checks = ROOT / "tests" / "replay_forever_saved_filters.lua"
    keys = {"BBL_SESSION_CHARACTER": "character.lua", "BBL_SESSION_ACCOUNT": "account.lua",
            "BBL_SESSION_SYNDICATOR": "syndicator.lua"}
    env, fixtures = captured_files(capture, keys, suffix)
    env |= {"BBL_SESSION_KEEP_HISTORY": "1", "BBL_REPLAY_SAVED_FILTERS": "1"}
    evidence = {**inputs, "spec": spec, "fixtures": fixtures, "driver": digest(driver), "checks": digest(checks)}
    build_number = inputs["client"]["build"].rsplit(".", 1)[-1]
    seed = out / f"{spec.lower()}-prepared-save.lua"
    case = [lua, driver, "60", "By Slot"]
    common = ["-", "180", build_number, "-", "default"]
    seed_result, _ = run_once(out, spec.lower() + "-seed", [*case, "-", seed, *common, "seed", runtime.as_posix()],
                              evidence, extra_env=env, files=(seed,))
    installed = inherited_prepared_seed(spec.lower() + "-seed", seed.name, inputs, fixtures, "fixtures")
    if installed:
        seed, provenance = repopulated_fixture(out, lua, runtime, inputs, *installed, build_number)
        evidence["prepared_baseline"] = provenance
        if provenance["generation"] == "different-generation":
            seed, transition = exercise_history_change(out, spec.lower(), lua, driver, runtime, seed, build_number, evidence, env)
            evidence["history_change"] = transition
    return seed_result, seed, case, common, env, evidence


# Ordered item and slot identities from the prior verified, time-matched
# replay. The candidate cannot establish its own expected filter membership.
CAPTURE_PUBLICATION_REFERENCE = "4d9b5e731281230e5708298fb41ea2c5bccd7882"
EMPTY_ITEMS = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
PROTECTION_FILTERED = "888b711c08b334839912ebd2f582ea1907d7a52a9bf57f3b3d223279cfca7ed6"
CAPTURE_PUBLICATIONS = {
    "Retribution": {
        "unchanged reload": (0, EMPTY_ITEMS),
        "clear one": (0, EMPTY_ITEMS),
        "clear all": (163, "a61e3ce21607c8bc334a9339064f2e196a4c1a4efbb0c9bf54ac892cc77d479f"),
    },
    "Protection": {
        "unchanged reload": (1, PROTECTION_FILTERED),
        "clear one": (1, PROTECTION_FILTERED),
        "clear all": (159, "4b1be86f8a2b0935f32574d78d3db40d1d074d494f18d34dfd208853291ef7f1"),
    },
}


def captured_publications(log, spec, *, shortlist_repair=False, source=None, archived=False):
    ranks = None if archived else captured_table.published(spec, source)
    expected = CAPTURE_PUBLICATIONS[spec]
    pending_phase = "pending shortlist repair"
    if shortlist_repair:
        # This first table matches the last pending table in the verified
        # cold 466e2af2 replay, before its availability filter settled.
        expected = {pending_phase: (14, "95d383582f13f8f609c9db666712242f123fa98a62ebcd2ea6e2e5449bf57af3"), **expected}
    records = []
    for line in log.splitlines():
        if not line.startswith("captured-publication\t"):
            continue
        _, observed_spec, phase, settled, count, items, _ = line.split("\t")
        if shortlist_repair and phase == "unchanged reload" and settled == "false":
            phase = pending_phase
        key = hashlib.sha256(items.encode()).hexdigest()
        comparable, issue = items, None
        try:
            if int(count) != (items.count(",") + 1 if items else 0):
                raise ValueError("Membership disagrees with row count")
            if not archived and phase == "clear all":
                comparable = captured_table.historical_membership(spec, items, ranks)
            elif not archived and spec == "Protection" and phase in ("clear one", "unchanged reload"):
                # Both are Threat gains in this fixed inventory. The drape
                # adds 3 spell power and 18 AP. Preserve the verified ring too.
                if not items.startswith("280045:Back,"):
                    raise ValueError("Recovered drape missing from the filtered results")
                comparable = items.split(",", 1)[1]
        except ValueError as exc:
            issue = str(exc)
        seen = (comparable.count(",") + 1 if comparable else 0), hashlib.sha256(comparable.encode()).hexdigest()
        records.append({"phase": phase, "count": int(count), "membership_sha256": key, "issue": issue,
                        "match": observed_spec == spec and (settled == "true") == (phase != pending_phase)
                        and issue is None and expected.get(phase) == seen})
    order = list(dict.fromkeys(row["phase"] for row in records))
    result = {"reference": CAPTURE_PUBLICATION_REFERENCE, "expected": expected, "observed": records,
              "passed": order == list(expected) and all(row["match"] for row in records)}
    if shortlist_repair:
        result["pending_reference"] = "466e2af23648ab016923e316b5e431b2630e3aae"
    return result


def legacy_shortlist_capture(out, case, common, runtime, env, evidence, seed):
    repaired = out / "retribution-repaired-shortlist.lua"
    repair, log = run_once(out, "retribution-legacy-shortlist-repair",
        [*case, seed, repaired, *common, "reload", runtime.as_posix(), "-", "legacy-shortlist-repair"],
        {**evidence, "legacy_seed": digest(seed)}, extra_env=env, files=(repaired,))
    migration = captured_publications(log.read_text(encoding="utf-8"), "Retribution", shortlist_repair=True)
    result = {"migration": migration, "migration_exit": repair["exit"], "passed": False}
    if not repair["exit"]:
        reload, log = run_once(out, "retribution-repaired-shortlist-reload",
            [*case, repaired, "-", *common, "reload", runtime.as_posix()],
            {**evidence, "repaired_seed": digest(repaired)}, extra_env=env)
        output = log.read_text(encoding="utf-8")
        unchanged = captured_publications(output, "Retribution")
        zero = "matched_reload observed_exact_scores=false\tscores=0" in output
        result.update({"reload": unchanged, "reload_exit": reload["exit"], "unchanged_zero_scoring": zero,
                       "passed": migration["passed"] and not reload["exit"] and unchanged["passed"] and zero})
    return result


def captured_workflows(out, lua, runtime, inputs, capture):
    if capture is None:
        return missing_captured_workflows()
    results = []
    for spec, suffix in (("Retribution", ".bak"), ("Protection", "")):
        seed_result, seed, case, common, env, evidence = captured_preparation(out, lua, runtime, inputs, capture, spec, suffix)
        name = spec.lower()
        env["BBL_SAVED_VIEWPORT_REPORT_ONLY"] = "1"
        if seed_result["exit"]:
            results.append({"spec": spec, "seed_exit": seed_result["exit"], "reload": "blocked by seed"})
            continue
        observer = ROOT / "tests/replay_forever_captured_visible_columns.lua"
        visible_case = [case[0], observer, *case[2:]]
        visible_evidence = {**evidence, "observer": digest(observer), "seed": digest(seed)}
        reload, output = run_once(out, name + "-reload", [*visible_case, seed, "-", *common, "reload", runtime.as_posix()],
                                  visible_evidence, extra_env=env)
        measured = output.read_text(encoding="utf-8")
        result = {"spec": spec, "seed_exit": 0, "reload_exit": reload["exit"],
                  "unchanged_zero_scoring": "matched_reload observed_exact_scores=false\tscores=0" in measured,
                  "clear_controls_passed": f"captured-filters pass\t{spec}\t" in measured,
                  "publications": captured_publications(measured, spec),
                  "visible_cells": captured_table.verify(measured, spec)}
        if spec == "Retribution" and not reload["exit"]:
            result_key = {**evidence, "seed": digest(seed)}
            cycle, cycle_log = run_once(out, "retribution-protection-cycle",
                [*case, seed, "-", *common, "reload", runtime.as_posix(), "-", "session-cycle"],
                result_key, extra_env=env)
            result["spec_cycle"] = {"exit": cycle["exit"], "unchanged_return_zero_scoring":
                                    "scores_after_restoring_original_spec=0" in cycle_log.read_text(encoding="utf-8")}
            uncached = mutation_copy(runtime, out, "ignore-saved-opportunities", "ForeverGuide.lua", [
                ('function rating:ReadSavedOpportunity(context, item, key, missing, shared, link)\n',
                 'function rating:ReadSavedOpportunity(context, item, key, missing, shared, link)\n    if key then return end\n'),
            ])
            duplicate = mutation_copy(uncached, out, "duplicate-scoring", "ForeverBrowse.lua", [(
                "                    if not next(request.dirtySlots) then return restored end\n",
                "                    if not next(request.dirtySlots) then\n"
                "                        local rows = restored.readPreparedField and restored:readPreparedField('rows', checkpoint) or restored.rows\n"
                "                        for index = 1, math.min(#rows, 4) do\n"
                "                            rating:GetGuideTargetVerdict(rows[index], context, addon:GetTooltipPlayerContext(), owned)\n"
                "                        end\n"
                "                        return restored\n"
                "                    end\n",
            )])
            duplicate_run, duplicate_log = run_once(out, "duplicate-scoring-reload",
                [*case, seed, "-", *common, "reload", duplicate.as_posix()], result_key, extra_env=env)
            contents = duplicate_log.read_text(encoding="utf-8")
            calls = re.search(r"candidate_scans=\d+ score_calls=(\d+)", contents)
            result["duplicate_scoring"] = {"exit": duplicate_run["exit"], "score_calls": int(calls[1]) if calls else None,
                "detected": bool(duplicate_run["exit"] and calls and int(calls[1]) > 0
                                 and "A validated result repeated preparation work" in contents)}
            legacy_seed = os.getenv("BBL_FOREVER_LEGACY_SHORTLIST_SEED")
            if legacy_seed:
                result["legacy_shortlist_repair"] = legacy_shortlist_capture(
                    out, case, common, runtime, env, evidence, Path(legacy_seed).resolve())
        if spec == "Protection" and not reload["exit"]:
            result["first_draw_mutations"] = {}
            for field, line, reason in (
                ("icon", "local texture = staticItemNumber(C_Item.GetItemIconByID, item)",
                 "omitted or replaced available artwork"),
                ("rarity", "local quality = needsQuality and staticItemNumber(C_Item.GetItemQualityByID, item)",
                 "omitted its available rarity"),
            ):
                fault_name = f"first-draw-missing-{field}"
                variable = "texture" if field == "icon" else "quality"
                variant = mutation_copy(runtime, out, fault_name, "Widgets.lua", [(line, f"local {variable}")])
                fault, fault_log = run_once(out, fault_name,
                    [*case, seed, "-", *common, "reload", variant.as_posix()],
                    {**evidence, "seed": digest(seed), "removed": field}, extra_env=env)
                result["first_draw_mutations"][field] = {
                    "exit": fault["exit"], "detected": bool(fault["exit"] and reason in fault_log.read_text(encoding="utf-8"))}
            binding = "    local function bindCell(key, text, color, lineLimit)\n        local column = layout[key]\n"
            wrong = mutation_copy(runtime, out, "wrong-nonempty-guide-rank", "UI.lua", [(
                binding, binding + '        if mode == "phase" and key == "stat_rank" then text = "Wrong Guide grade" end\n',
            )])
            receipt, log = run_once(out, "wrong-nonempty-guide-rank",
                [*visible_case, seed, "-", *common, "reload", wrong.as_posix()],
                {**visible_evidence, "wrong": "guide rank"}, extra_env=env)
            broken = log.read_text(encoding="utf-8")
            observed = captured_table.verify(broken, spec)
            result["first_draw_mutations"]["guide rank"] = {
                "exit": receipt["exit"], "visible_cells": observed,
                "detected": receipt["exit"] == 0 and "Wrong Guide grade" in broken and not observed["passed"]
                            and captured_publications(broken, spec)["passed"],
            }
        results.append(result)
    success = all(case.get("reload_exit") == 0 and case["unchanged_zero_scoring"] and case["clear_controls_passed"]
                  and case["publications"]["passed"] and case["visible_cells"]["passed"] for case in results)
    ret = results[0]
    cycle = ret.get("spec_cycle", {})
    success = success and cycle.get("exit") == 0 and cycle.get("unchanged_return_zero_scoring") is True
    success = success and ret.get("duplicate_scoring", {}).get("detected") is True
    success = success and ret.get("legacy_shortlist_repair", {}).get("passed", True)
    art = results[1].get("first_draw_mutations", {})
    success = success and set(art) == {"icon", "rarity", "guide rank"} and all(case["detected"] for case in art.values())
    return {"status": "passed" if success else "failed", "cases": results}


def installed_viewport_delay(installed, candidate, fps):
    """Allow a one-frame miss beyond the later of the target and the installed display."""
    old_frames = round(installed["useful_ms"] * fps / 1000)
    new_frames = round(candidate["useful_ms"] * fps / 1000)
    target_frames = fps // 10
    return {"installed_frames": old_frames, "candidate_frames": new_frames, "target_frames": target_frames,
            "delta_frames": new_frames - old_frames, "stalled": new_frames > max(target_frames, old_frames) + 1}


def inspected_viewport_installation(receipt, inspection):
    """A client patch can leave a verified installation in place between releases."""
    files = receipt["files"]
    inventory = hashlib.sha256(json.dumps(files, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
    player = inspection["player_access"]
    if (inspection.get("matches_verified_install") is not True
            or inspection["prior_source_commit"] != receipt["source_commit"]
            or inspection["files"] != files or inspection["file_count"] != len(files)
            or inspection["target"] != receipt["target"] or not player["sid"]
            or player != receipt["player_access"] or player["inventory_sha256"] != inventory
            or any(inspection[field] for field in ("extra_files", "missing_files", "mismatched_files"))):
        raise ValueError("Live viewport inspection differs from the verified ordinary-player installation")
    return inspection["client_build"]


def inherited_viewport_seed(out, lua, package, inputs, seed, build, *, installed):
    """Use each verified package's own cache format for the same populated history."""
    guide = (package / "ForeverGuide.lua").read_text(encoding="utf-8")
    versions = re.findall(r"^local CACHE_VERSION = (\d+)$", guide, re.MULTILINE)
    if installed and versions == ["11"]:
        return seed, None
    if versions != ["12"]:
        raise ValueError("Unreviewed cache format for the inherited viewport fixture")
    # Plan 32 resets version 11 once. Re-encode the archived oracle through
    # the measured package in its own process, never through the other build.
    return repopulated_fixture(out, lua, package, inputs, seed, {"seed": digest(seed)}, build)


def inherited_viewport_performance(out, lua, runtime, inputs):
    """Replay the inherited save on the verified installation and the candidate."""
    configured = os.getenv("BBL_FOREVER_INHERITED_VIEWPORT_FIXTURE")
    if not configured:
        return {"status": "blocked", "reason": "The inherited By Slot save and its matched inputs are required"}
    fixture = json.loads(Path(configured).read_text(encoding="utf-8"))
    roles = ("save", "character", "account", "syndicator")
    paths = {role: Path(fixture[role]["path"]).resolve(strict=True) for role in roles}
    hashes = {role: digest(path) for role, path in paths.items()}
    if hashes != {role: fixture[role]["sha256"] for role in roles}:
        raise ValueError("An inherited viewport input differs from its archived digest")
    if hashes["save"] != "e04d130d3b352cb012d9148702114a1540d50474d7aa39143816ee4b0b79054d":
        raise ValueError("The inherited viewport check requires the archived Plan 26 By Slot save")

    installed = fixture.get("installed")
    if not installed:
        return {"status": "blocked", "reason": "The verified installed archive and receipt are required"}
    receipt_path = Path(installed["receipt"]).resolve(strict=True)
    receipt = json.loads(receipt_path.read_text(encoding="utf-8"))
    build = inputs["client"]["build"]
    client_build = receipt["client_build"]
    inspection_digest = None
    if installed.get("inspection"):
        inspection_path = Path(installed["inspection"]).resolve(strict=True)
        inspection_digest = digest(inspection_path)
        client_build = inspected_viewport_installation(receipt, json.loads(inspection_path.read_bytes()))
    active_builds = {row["Version"] for row in client_build["forever_rows"]
                     if row["Active"] == "1" and row["Product"] == "wowf"}
    player = receipt["player_access"]
    commit = receipt["source_commit"]
    if (receipt["action"] != "install" or not re.fullmatch(r"[0-9a-f]{40}", commit)
            or active_builds != {build} or not player["standard_user"] or player["toc"] != TOC
            or any(receipt[field] for field in ("extra_files", "missing_files", "mismatched_files"))):
        raise ValueError("The installed viewport baseline needs a verified ordinary-player receipt for the live build")
    installed_out = out / "inherited-installation"
    installed_out.mkdir(exist_ok=True)
    baseline, archive = verified_package(installed_out, commit, Path(installed["archive"]).resolve(strict=True))
    if (archive["archive_sha256"] != receipt["package"]["sha256"]
            or receipt["file_count"] != player["file_count"] or receipt["file_count"] != len(archive["members"])
            or archive["members"] != {name: row["sha256"] for name, row in receipt["files"].items()}):
        raise ValueError("The replay archive differs from the verified ordinary-player installation")

    # Both archives use the client that produced these saved inputs. The
    # active client build and the tested addon archive are verified above.
    replay_client = {"build": "1.60.1.71309", "commit": "e52e9b10ac9a55e7e3a7956f407da0872bf8a922"}
    client_source = Path(fixture["client_source"]).resolve(strict=True)
    chat_sources = native_chat_fixtures({"client": replay_client}, client_source)
    chat_root = client_source / "Interface/AddOns/Blizzard_ChatFrameBase"
    callers = {path.relative_to(chat_root).as_posix(): digest(path) for path in chat_sources}
    numeric_build = replay_client["build"].rsplit(".", 1)[1]
    driver = ROOT / "tests/replay_forever_preparation.lua"
    diagnostic = ("BBL_EXPECT_", "BBL_REPLAY_", "BBL_MEASURE_", "BBL_TRACE_", "BBL_REQUIRE_", "BBL_SESSION_")
    env = dict.fromkeys(name for name in os.environ if name.startswith(diagnostic))
    env.update(BBL_FOREVER_UI_SOURCE=str(client_source), BBL_REPLAY_NATIVE_CHAT="1",
               BBL_REMEMBER_SCROLL="1", BBL_SAVED_VIEWPORT_REPORT_ONLY="1")
    env.update({f"BBL_SESSION_{role.upper()}": str(paths[role]) for role in roles if role != "save"})
    evidence = {key: value for key, value in inputs.items() if key not in {"commit", "package"}}
    evidence.update(replay_client=replay_client, client_callers=callers, fixtures=hashes, driver=digest(driver), fps=60,
                    live_inspection_sha256=inspection_digest,
                    native_chat_driver=digest(NATIVE_CHAT))
    episodes = {}
    metrics = {
        "viewport_ms": r"\bvalidated_cached_viewport_ms=([0-9.]+)",
        "useful_ms": r"\bfirst_useful_viewport_ms=([0-9.]+)",
        "shell_ms": r"\bshell_render_ms=([0-9.]+)",
        "timed_peak_ms": r"^addon_p95_ms=\S+ peak_ms=([0-9.]+)",
        "open_ms": r"^open_frame_addon_ms=([0-9.]+)",
        "rows": r"^completed_rows=(\d+)", "scroll": r"^remembered_scroll_offset=(\d+)",
        "repeat_scores": r"\brepeated_exact_comparisons=(\d+)",
    }
    for role, package, name, sha in (("installed", baseline, commit, archive["archive_sha256"]),
                                     ("candidate", runtime, inputs["commit"], inputs["package"])):
        ledger = out / f"inherited-{role}.csv"
        key = {**evidence, "measured_commit": name, "measured_archive": sha}
        seed, prepared = inherited_viewport_seed(
            installed_out if role == "installed" else out, lua, package,
            {**inputs, "commit": name, "package": sha}, paths["save"], numeric_build, installed=role == "installed")
        if prepared:
            key["prepared_baseline"] = prepared
            evidence["installed_prepared_baseline" if role == "installed" else "prepared_baseline"] = prepared
            if prepared["generation"] == "different-generation":
                seed, change = exercise_history_change(out, "inherited-" + role, lua, driver, package, seed,
                                                       numeric_build, key, env)
                key["history_change"] = change
                evidence[role + "_history_change"] = change
        result, log = run_once(out, f"inherited-{role}",
                               [lua, driver, "60", "By Slot", seed, "-", ledger, "180",
                                numeric_build, "-", "default", "reload", package], key,
                               extra_env=env, files=(ledger,))
        text = log.read_text(encoding="utf-8")
        matches = {field: re.search(pattern, text, re.MULTILINE) for field, pattern in metrics.items()}
        values = {field: float(match[1]) if match else None for field, match in matches.items()}
        frames = 0
        if ledger.is_file():
            with ledger.open(newline="", encoding="utf-8") as stream:
                frames = sum(1 for row in DictReader(stream) if row.get("fps") == str(evidence["fps"]))
        complete = ("entry_control=native-chat-enter\n" in text and frames > 0 and result["exit"] != 124 and
                    all(value is not None for value in values.values()))
        peaks = [value for field, value in values.items() if field in {"timed_peak_ms", "open_ms"} and value is not None]
        episodes[role] = {**values, "exit": result["exit"], "peak_ms": max(peaks, default=None),
                          "complete": complete, "frames": frames, "commit": name, "archive": sha,
                          "log": str(log), "log_sha256": result["output"], "frame_ledger": str(ledger),
                          "frame_sha256": result["files"].get(ledger.name)}
    older, newer = episodes["installed"], episodes["candidate"]
    complete = older["complete"] and newer["complete"]
    matches_save = (complete and older["exit"] == newer["exit"] == 0
                    and older["rows"] == newer["rows"] and older["scroll"] == newer["scroll"])
    comparison = installed_viewport_delay(older, newer, evidence["fps"]) if matches_save else None
    failed = (any(row["exit"] not in (0, 124) for row in episodes.values()) or complete and
              (not matches_save or comparison["stalled"] or newer["repeat_scores"] != 0
               or newer["viewport_ms"] > 100 or newer["peak_ms"] > 2))
    status = "failed" if failed else "passed" if complete else "blocked"
    historical = fixture.get("historical_comparison")
    if historical:
        historical_path = Path(historical["path"])
        historical = {**historical, "verified": historical_path.is_file() and digest(historical_path) == historical["sha256"]}
    return {"status": status, "episodes": episodes, "complete": complete, "installed_comparison": comparison,
            "matches_saved_viewport": matches_save if complete else None,
            "installation_receipt_sha256": digest(receipt_path), "historical_comparison": historical, "inputs": evidence}


def saved_viewport_performance(out, lua, runtime, inputs, capture):
    if capture is None:
        return missing_captured_workflows()
    slot_apis = ("split", "container-info")
    cases = []
    for spec, suffix in (("Retribution", ".bak"), ("Protection", "")):
        seed_result, seed, case, common, env, evidence = captured_preparation(
            out.parent / "captures", lua, runtime, inputs, capture, spec, suffix)
        if seed_result["exit"]:
            cases.extend({"spec": spec, "fps": 60, "slot_api": slot_api, "seed_exit": seed_result["exit"],
                          "status": "blocked"} for slot_api in slot_apis)
            continue
        env["BBL_SAVED_VIEWPORT_REPORT_ONLY"] = "1"
        env["BBL_MEASURE_SAVED_VIEWPORT_ONLY"] = "1"
        seed_digest = digest(seed)
        for slot_api in slot_apis:
            name = f"{spec.lower()}-saved-viewport-{slot_api}"
            ledger = out / (name + ".csv")
            reload_args = [*case, seed, "-", ledger, *common[1:], "reload", runtime.as_posix()]
            replay_env = {**env, "BBL_REPLAY_CONTAINER_ITEM_INFO": "1" if slot_api == "container-info" else None}
            run, output = run_once(out, name, reload_args,
                                   {**evidence, "seed": seed_digest, "viewport_only": True, "slot_api": slot_api},
                                   extra_env=replay_env, files=(ledger,))
            log = output.read_text(encoding="utf-8")
            view = re.search(r"\bvalidated_cached_viewport_ms=([0-9.]+)", log)
            start = re.search(r"^open_frame_addon_ms=([0-9.]+)", log, re.MULTILINE)
            active = []
            if ledger.is_file():
                with ledger.open(newline="", encoding="utf-8") as stream:
                    active = [float(row["addon_ms"]) for row in DictReader(stream) if row["addon_active"] == "1"]
            measured_frames = len(active)
            if start:
                active.insert(0, float(start[1]))
            viewport = float(view[1]) if view else None
            peak = max(active, default=None)
            overruns = sum(ms > 2.000001 for ms in active)
            passed = (run["exit"] == 0 and f"bag_slot_api={slot_api}\n" in log and viewport is not None
                      and viewport <= 100 and peak is not None and not overruns)
            cases.append({"spec": spec, "fps": 60, "slot_api": slot_api, "exit": run["exit"], "viewport_ms": viewport,
                          "peak_ms": peak, "active_frames": len(active), "over_budget_frames": overruns,
                          "measured_frames": measured_frames, "matched_slot_api": f"bag_slot_api={slot_api}\n" in log,
                          "log": str(output),
                          "status": "passed" if passed else "failed"})
    inherited = inherited_viewport_performance(out, lua, runtime, inputs)
    statuses = {inherited["status"], *(case["status"] for case in cases)}
    status = "failed" if "failed" in statuses else "blocked" if "blocked" in statuses else "passed"
    return {"status": status, "cases": cases, "inherited": inherited}


def files_digest(root: Path, paths) -> str:
    manifest = {path.relative_to(root).as_posix(): digest(path) for path in sorted(paths)}
    return hashlib.sha256(json.dumps(manifest, sort_keys=True).encode()).hexdigest()


def host_replay_inputs(runtime, inputs, check):
    required = ["BBL_HOST_ADDONS", "BBL_FOREVER_UI_SOURCE"]
    if check in {"hosts", "adaptive"} or os.getenv("BBL_FOREVER_HOST_FIXTURE"):
        required.append("BBL_FOREVER_HOST_FIXTURE")
    missing = [variable for variable in required if not os.getenv(variable)]
    if missing:
        return {"status": "skipped" if os.getenv("GITHUB_ACTIONS") == "true" else "blocked",
                "open_obligations": [f"Private host performance inputs missing: {', '.join(missing)}"]}
    locations = [Path(os.environ[variable]).resolve(strict=True) for variable in required]
    host_root, ui_source = locations[:2]
    fixture = locations[2] if len(locations) == 3 else None
    hosts = {"Baganator": "870", "Syndicator": "293"}
    for host, version in hosts.items():
        toc = (host_root / host / f"{host}.toc").read_text(encoding="utf-8-sig")
        if not re.search(rf"^## Version:\s*{version}[ \t]*$", toc, re.MULTILINE):
            raise ValueError(f"Expected {host} {version}")
    if (ui_source / "version.txt").read_text().strip() != inputs["client"]["build"]:
        raise ValueError("The pinned Blizzard fixture does not match the client build")
    driver = ROOT / "tests" / "replay_forever_idle.lua"
    suite = ROOT / "tests"
    client_addons = ui_source / "Interface/AddOns"
    sources = {path for directory in ("Blizzard_SharedXMLGame/Tooltip", "Blizzard_UIPanels_Game/Mainline",
                                      "Blizzard_ProjectConstants/Camelot", "Blizzard_ItemButton/Mainline",
                                      "Blizzard_GameTooltip/Mainline")
               for path in (client_addons / directory).rglob("*") if path.suffix in {".lua", ".xml"}}
    sources.update(client_addons / path for path in (
        "Blizzard_ObjectAPI/Mainline/ItemLocation.lua", "Blizzard_ObjectAPI/Mainline/Item.lua",
        "Blizzard_ObjectAPI/Mainline/AsyncCallbackSystem.lua", "Blizzard_APIDocumentationGenerated/InputDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/SystemDocumentation.lua", "Blizzard_APIDocumentationGenerated/ItemDocumentation.lua",
        "Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua",
        "Blizzard_NewPlayerExperience/Blizzard_TutorialWatchers.lua",
    ))
    sources.update(dropdown_mouse_fixtures(inputs))
    evidence = {
        **inputs, "host_sources": files_digest(host_root, (
            file for host in hosts for file in (host_root / host).rglob("*") if file.is_file())),
        "blizzard_sources": files_digest(ui_source, sources),
        "fixture": files_digest(fixture, (path for path in fixture.iterdir() if path.is_file())) if fixture else "bundled test inventory",
        "replays": files_digest(suite, suite.glob("*.lua")),
    }
    env = {"BBL_FOREVER_EXACT_HOST_PACKAGE": runtime.as_posix(),
           "BBL_HOST_ADDONS": str(host_root), "BBL_FOREVER_UI_SOURCE": str(ui_source),
           "BBL_REPLAY_BUILD": inputs["client"]["build"].rsplit(".", 1)[-1]}
    if check in {"hosts", "adaptive"}:
        # Qualification selects its own driver, workload and capture. A local
        # diagnostic can change any of these, including the collector itself.
        diagnostic_env = dict.fromkeys(name for name in os.environ if name.startswith(("BBL_HOVER_", "BBL_ADAPTIVE_")))
        diagnostic_env.update(dict.fromkeys(("BBL_REPLAY_SUITE", "BBL_REPLAY_NO_BADGE_CORNER", "BBL_GUID_ONLY_REPLAY",
                                            "BBL_NATIVE_REPLAY", "BBL_CAPTURE_ACCOUNT", "BBL_CAPTURE_CHARACTER",
                                            "BBL_CAPTURE_SYNDICATOR")))
        env = {**diagnostic_env, **env}
        evidence["timing_environment"] = "stock replay with gate-selected inputs"
    return driver, fixture, evidence, env, hosts


def baganator_skin_fixtures(inputs, host_environment):
    menu, = pinned_ui_fixture(inputs, "Blizzard_Menu/MenuUtil.lua")
    return menu, [host_environment["BBL_HOST_ADDONS"], menu.as_posix(), host_environment["BBL_REPLAY_BUILD"]]


def storage_settings_transitions(log):
    states = {"00", "01", "10", "11"}
    direct, pairs = {}, {}
    for line in log.splitlines():
        fields = line.split("\t")
        if fields[0] not in {"storage-settings-direct", "storage-settings-pair"}:
            continue
        kind, surface, start, sequence, expected, observed = fields
        if surface not in {"bags", "bank"} or start not in states or expected not in states or observed != expected:
            raise ValueError(f"Invalid storage Settings transition {line}")
        if kind == "storage-settings-direct":
            key = (start, sequence)
            if key in direct or sequence not in {"bags", "bank"}:
                raise ValueError(f"Invalid direct storage Settings transition {line}")
            index = int(sequence == "bank")
            target = start[:index] + ("0" if start[index] == "1" else "1") + start[index + 1:]
            if expected != target:
                raise ValueError(f"Wrong storage Settings toggle destination {line}")
            direct[key] = {"kind": "direct", "start": start, "actions": [sequence], "expected": target, "observed": observed}
        else:
            key = (start, expected)
            if key in pairs:
                raise ValueError(f"Duplicate storage Settings path {line}")
            pairs[key] = {"kind": "pair", "start": start, "actions": sequence.split(",") if sequence else [],
                          "expected": expected, "observed": observed}
    return {"complete": len(direct) == 8 and len(pairs) == 16,
            "direct_checked": len(direct), "direct_total": 8, "ordered_pairs_checked": len(pairs),
            "ordered_pairs_total": 16, "records": [*direct.values(), *pairs.values()]}


def tooltip_settings_transitions(log):
    states = ("00", "01", "10", "11")
    actions = ("toggle", "hover", "leave", "otherFact", "enableAndLeave")

    def destination(source, action):
        enabled, hover = source
        if action == "toggle":
            return ("0" if enabled == "1" else "1") + hover
        if action == "hover" and hover == "0":
            return enabled + "1"
        if action == "leave" and hover == "1":
            return enabled + "0"
        if action == "otherFact":
            return source
        if action == "enableAndLeave" and source == "01":
            return "10"

    direct, pairs = {}, {}
    for line in log.splitlines():
        if not line.startswith("tooltip-settings\t"):
            continue
        _, kind, start, sequence, expected, observed = line.split("\t")
        if start not in states:
            raise ValueError(f"Invalid tooltip Settings start {line}")
        route = sequence.split(",") if sequence else []
        if kind == "direct" and sequence in actions and (start, sequence) not in direct:
            target = destination(start, sequence)
            if expected != (target or "unavailable") or observed != (target or start):
                raise ValueError(f"Invalid tooltip Settings transition {line}")
            direct[start, sequence] = expected
        elif kind == "pair" and expected in states and (start, expected) not in pairs:
            target = start
            for action in route:
                target = destination(target, action)
                if target is None:
                    raise ValueError(f"Unavailable control in tooltip Settings route {line}")
            if target != expected or observed != expected:
                raise ValueError(f"Invalid tooltip Settings route {line}")
            pairs[start, expected] = route
        else:
            raise ValueError(f"Duplicate or unknown tooltip Settings obligation {line}")
    missing_direct = sorted({(start, action) for start in states for action in actions} - direct.keys())
    missing_pairs = sorted({(start, target) for start in states for target in states} - pairs.keys())
    return {"complete": not (missing_direct or missing_pairs), "states": len(states),
            "direct_checked": len(direct), "direct_total": len(states) * len(actions),
            "ordered_pairs_checked": len(pairs), "ordered_pairs_total": len(states) ** 2,
            "outstanding_actions": missing_direct, "outstanding_pairs": missing_pairs}


RING_SETTINGS_ORDERS = ("fact-first", "setting-first")
UNRESOLVED_RING_COMPARE = {
    "BBL_HOVER_CONTROL": "band-relevant", "BBL_HOVER_RELEVANT_TIMEOUT": "1",
    "BBL_HOVER_RELEVANT_WORKSPACE": "1", "BBL_HOVER_UNRESOLVED_RING_COMPARE": "1",
}


def ring_settings_order(log, order):
    expected = {
        "settings": ("failed", "failed", ()), "tooltips": ("failed", "failed", ()),
        "disable": ("failed", "native", ("failed",)), "unrelated": ("native", "native", ()),
    }
    if order == "fact-first":
        expected.update({"matching": ("native", "native", ()),
                         "enable": ("native", "settled", ("native", "pending"))})
    else:
        expected.update({"enable": ("native", "failed", ("native",)),
                         "matching": ("failed", "settled", ("failed", "pending"))})
    for action in ("settings-back", "select-ring", "compare", "threat", "owned", "compare-settings"):
        expected[action] = ("settled", "settled", ())
    expected.update({"compare-tooltip-off": ("settled", "native", ("settled",)),
                     "same-band-while-off": ("native", "native", ()),
                     "compare-tooltip-on": ("native", "settled", ("native",)),
                     "return-comparison": ("settled", "settled", ())})
    for action in ("survival", "magni-reference", "signet-reference", "return-threat", "compare-back"):
        expected[action] = ("settled", "settled", ())
    required = [action for action in expected if action not in {"threat", "owned"}]
    records = {}
    for line in log.splitlines():
        if not line.startswith("ring-settings-order\t"):
            continue
        _, seen_order, action, source, target, states = line.split("\t")
        if action not in expected:
            raise ValueError(f"Unexpected action in the {order} ring Settings route: {action}")
        before, after, intermediate = expected[action]
        observed = states.split(",")
        publications = iter((*intermediate, after))
        if (seen_order != order or action in records or (source, target) != (before, after)
                or observed[-1] != after or not all(stage in publications for stage in observed)):
            raise ValueError(f"Invalid ring Settings transition {line}")
        records[action] = {"action": action, "start": source, "expected": target, "publications": observed}
    missing = [action for action in required if action not in records]
    if list(records) != [action for action in expected if action in records]:
        raise ValueError(f"Unexpected action order in the {order} ring Settings route")
    complete = not missing and "ring-settings-order-passed\t" in log
    return {"complete": complete, "records": list(records.values()), "outstanding_actions": missing}


def cached_bank_replay(bank_driver):
    from tests.test_forever_acquisition_highlights import FIXTURE

    before = 'local ui = H.load("forever")'
    if FIXTURE.count(before) != 1:
        raise ValueError("Review the cached-bank driver's acquisition startup")
    setup_bank = FIXTURE.replace(before, """local mode, save = arg[1], arg[2]
if mode == "reload" then BigBiSListCharDB = dofile(save) end
local ui = H.loadForeverPackage(assert(os.getenv("BBL_FOREVER_EXACT_HOST_PACKAGE")))
BigBiSList:EnsureDatabase()""")
    write_text(bank_driver, setup_bank + r"""
local native = dofile("tests/forever_native_tooltip.lua")(H)
local checkFirstDraw = dofile("tests/replay_forever_cached_bank_restore.lua")(H, addon, native, mode, save)
dofile("tests/replay_forever_category.lua")(H, highlights, ui, assert(os.getenv("BBL_HOST_ADDONS")),
    {bankControl = checkFirstDraw, bankHostStart = mode == "host-events" and save})
assert(#H.errors == 0, table.concat(H.errors, "\n"))
""")
    return bank_driver


def cached_bank_route_matrix(out, lua, runtime, evidence, env, driver):
    states = [f"{page}{flags:02b}" for page in "LGlg" for flags in range(4)]
    actions = ("open", "close", "list", "gear", "hover", "leave", "confirm", "withhold", "matchingFact", "otherFact",
               "confirmThenWithhold")

    def replay(directory, receipt, _, arguments, key):
        return run_once(directory, receipt, [lua, driver, *arguments], key, extra_env=env)

    return transition_ledger(out, lua, runtime, evidence, driver, states, actions, lambda start: ["routes", start],
                             model=ROOT / "tests/replay_forever_cached_bank_routes.lua",
                             publications_required=True, replay=replay)


def category_badge_cases(out, lua, runtime, evidence, env):
    from tests.test_forever_acquisition_highlights import FIXTURE

    setup = 'local ui = H.load("forever")'
    if FIXTURE.count(setup) != 1:
        raise ValueError("Review the cached category driver's acquisition startup")
    driver = out / "cached-category-driver.lua"
    write_text(driver, FIXTURE.replace(setup, '''local mode, save = arg[1], arg[2]
if mode ~= "seed" then BigBiSListCharDB = dofile(save) end
local ui = H.load("forever", true)''') + r'''
debugprofilestop = function() return os.clock() * 1000 end
dofile("tests/replay_forever_category_restore.lua")(H, addon, assert(os.getenv("BBL_HOST_ADDONS")),
    mode, save, arg[3] == "situational")
assert(#H.errors == 0, table.concat(H.errors, "\n"))
''')
    fixture = ROOT / "tests/replay_forever_category_restore.lua"
    key = {**evidence, "category_driver": digest(driver), "category_fixture": digest(fixture), "clock": "stock Lua os.clock"}
    variant = mutation_copy(runtime, out, "category-defer-saved-draw", "AcquisitionHighlights.lua", [(
        "    local job = highlights.inputJob\n    if not job or badgeInputs or rating.dispatching",
        "    local job = nil\n    if not job or badgeInputs or rating.dispatching",
    )])
    repeated_alias = mutation_copy(runtime, out, "category-repeat-saved-alias-read", "ForeverGuide.lua", [(
        "        local aliases = directBadgeCopies[store]",
        "        local aliases",
    )])
    cases = []
    for scenario in ("ordinary", "situational"):
        save = out / f"category-{scenario}-advice.lua"
        timings = [("seed", runtime, None, False), ("visible", runtime, None, False), ("after", runtime, None, False),
                   ("visible", variant, "saved winner missed host draw", False)]
        if scenario == "situational":
            timings.extend((("after", runtime, None, True),
                            ("after", repeated_alias, "Saved situational use missed the host draw", True)))
        seeded = False
        for mode, package, reason, bounded_alias in timings:
            name = f"category-{scenario}-{mode}" + ("-bounded-alias" if bounded_alias else "") + ("-fault" if reason else "")
            if mode != "seed" and not seeded:
                cases.append({"case": name, "host": "baganator", "state": "blocked by seed",
                              "detected_as_expected": False})
                continue
            stored = digest(save) if mode != "seed" else None
            case_env = {**env, "BBL_FOREVER_RUNTIME_ROOT": package.as_posix(), "BBL_TEST_EXACT_TOC": "1",
                        "BBL_REPLAY_SAVED_ALIAS_BUDGET": "1" if bounded_alias else None}
            record, output = run_once(out, name, [lua, driver, mode, save, scenario],
                {**key, "scenario": scenario, "mode": mode, "seed": stored, "fault": reason, "bounded_alias": bounded_alias},
                extra_env=case_env, files=(save,) if mode == "seed" else ())
            log = output.read_text(encoding="utf-8")
            peak = re.search(r"^first-category-frame\t[^\t]+\t([0-9.]+)$", log, re.MULTILINE)
            alias_checks = re.search(r"^category-saved-alias-budget\t(\d+)$", log, re.MULTILINE)
            detected = (record["exit"] not in (0, 124) and reason in log if reason else
                        record["exit"] == 0 and bool(peak) and (not bounded_alias or bool(alias_checks)))
            cases.append({"case": name, "host": "baganator", "exit": record["exit"], "detected_as_expected": detected,
                          "first_frame_ms": float(peak[1]) if peak else None,
                          "saved_alias_budget_checks": int(alias_checks[1]) if alias_checks else None})
            if mode == "seed":
                seeded = detected and save.is_file()
    return cases


BAG_WORKLOADS = tuple(ROOT / "tests/fixtures" / name for name in (
    "forever_ret59_gear.lua", "forever_level56_gear.lua", "forever_badge_winners.lua", "forever_bag_scenarios.lua",
))


def broad_pinned_badge_cases(out, lua, runtime, evidence, env):
    cases, pending = [], []
    current = evidence["client"]
    clients = [(current, env["BBL_FOREVER_UI_SOURCE"])]
    if current["build"] != "1.60.1.71139":
        previous = os.getenv("BBL_PRIOR_FOREVER_UI_SOURCE")
        if previous:
            clients.append(({"build": "1.60.1.71139", "commit": "d9c22e32cb240afb82bb2ecefbb78ef935333f59"}, previous))
        else:
            pending.append("Broad pinned first draw on 71139 requires its verified client source")
    driver = ROOT / "tests/replay_forever_preparation.lua"
    replay = ROOT / "tests/replay_forever_broad_pinned.lua"
    callers = (
        "Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua", "Blizzard_UIPanels_Game/Mainline/ContainerFrame.xml",
        "Blizzard_ProjectConstants/Camelot/ProjectConstants.lua", "Blizzard_ItemButton/Mainline/ItemButtonTemplate.lua",
        "Blizzard_ObjectAPI/Mainline/ItemLocation.lua", "Blizzard_GameTooltip/Mainline/GameTooltip.lua",
        "Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua",
    )
    draw = "    drawSituation(badge, badge.icon, mark, layout, r, g, b)"
    hidden_glyph = mutation_copy(runtime, out, "broad-badge-hidden-glyph", "AcquisitionHighlights.lua", [
        (draw, draw + '\n    if entry.sourceId == "0:2" then badge.icon:Hide() end'),
    ])
    repeat = mutation_copy(runtime, out, "broad-badge-repeat-score", "AcquisitionHighlights.lua", [(
        "local restored = item.owned and restoreUnavailableStorageAdvice(item, inputs, current, step)",
        "local restored = false",
    )])
    flicker = mutation_copy(runtime, out, "broad-badge-cold-flicker", "BadgeDependencies.lua", [(
        "if not (mark and mark.currentOwnedComparison and type(owned) == \"string\"",
        "if not (false and mark and mark.currentOwnedComparison and type(owned) == \"string\"",
    )])
    late_draw = mutation_copy(runtime, out, "broad-badge-late-first-draw", "AcquisitionHighlights.lua", [(
        "        prepareInputs(true)\n",
        "",
    )])
    repeated_bag_open = mutation_copy(runtime, out, "broad-native-open-rescan", "AcquisitionHighlights.lua", [(
        '        -- Existing panels bind from their own OnShow and UpdateItems hooks.\n'
        '        if watchStoragePanel(panel, "bags") and shown(panel) then highlights:BindWarmStorage(panel, "bags") end',
        '        watchStoragePanel(panel, "bags")\n'
        '        if shown(panel) then highlights:BindWarmStorage(panel, "bags") end',
    )])

    unprepared_bag = mutation_copy(runtime, out, "broad-native-open-unprepared", "AcquisitionHighlights.lua", [(
        '    if kind == "bags" and not checkpoint and not badgeInputs and not storageContext and BigBiSList.isForever then',
        '    if false and kind == "bags" and not checkpoint and not badgeInputs and not storageContext and BigBiSList.isForever then',
    )])

    premature_worn_compare = mutation_copy(runtime, out, "broad-native-before-worn-identity", "AcquisitionHighlights.lua", [(
        "    if entry.owned and hasUnreadableEquipment(inputs.owned) then return record end\n", "",
    )])
    premature_workspace = mutation_copy(runtime, out, "broad-native-warmup-before-worn-identity", "UI.lua", [(
        "        if not self:IsWindowRequested() and next(owned.unreadableEquipmentSlots or {}) then return end\n", "",
    )])

    def scenarios(client, host):
        regular = [("historical", runtime, None), ("seed", runtime, None), ("reload", runtime, None),
                   ("hidden-glyph", hidden_glyph, "The pinned host hid an earned glyph at 0:2")]
        if host == "native":
            regular.extend((("native-open-route", runtime, None), ("native-startup-route", runtime, None),
                            ("native-startup-held", runtime, None)))
            if client == current:
                regular.extend((("native-open-route", repeated_bag_open, "An unchanged OpenBag reread the visible inventory"),
                                ("native-startup-route", unprepared_bag, "Native startup bound the entire inventory before its shared inputs"),
                                ("native-startup-held", premature_worn_compare, "The unreadable worn slot started a storage comparison"),
                                ("native-startup-held-warmup", premature_workspace, "The unreadable worn slot started workspace inventory preparation")))
        if client == current:
            regular.extend((("reload", repeat, "The pinned host repeated scoring through settlement"),
                            ("late-reference", runtime, None),
                            ("late-reference", flicker, "The recorded cold control dropped a current owned badge"),
                            ("late-first-draw", late_draw, "The pinned host missed its first eligible saved draw")))
        return regular

    def case_name(build, host, mode, reason):
        return f"broad-bags-{build}-{host}-{mode}" + ("-fault" if reason else "")

    planned = [case_name(client["build"].rsplit(".", 1)[-1], host, mode, reason)
               for client, _ in clients for host in ("native", "baganator") for mode, _, reason in scenarios(client, host)]

    def checkpoint(case=None):
        if case:
            cases.append(case)
        recorded = {entry["case"] for entry in cases}
        dump(out / "broad-bags-progress.json", {"pending": [name for name in planned if name not in recorded],
                                               "open_obligations": pending, "recorded": cases})

    checkpoint()
    for client, source in clients:
        build = client["build"].rsplit(".", 1)[-1]
        contract = {"client": client}
        members = [pinned_ui_fixture(contract, file, source)[0] for file in callers]
        key = {**evidence, **contract, "native_callers": [digest(member) for member in members], "fps": 60,
               "driver": digest(driver), "model": digest(replay), "inventory": [digest(path) for path in BAG_WORKLOADS]}
        for host in ("native", "baganator"):
            save = out / f"broad-bags-{build}-{host}.lua"
            seeded = False
            for mode, package, reason in scenarios(client, host):
                name = case_name(build, host, mode, reason)
                info = {"case": name, "build": build, "host": host, "mode": mode}
                cold = mode in ("historical", "seed", "late-reference")
                if not cold and not seeded:
                    checkpoint({**info, "status": "blocked by seed", "detected_as_expected": False})
                    continue
                writes_seed = mode == "seed" and reason is None
                cached = "-" if cold else save
                target = save if writes_seed else "-"
                native_open = mode == "native-open-route"
                native_startup = {"native-startup-route": "1", "native-startup-held": "held",
                                  "native-startup-held-warmup": "held"}.get(mode)
                entry = "historical" if mode == "historical" else "seed" if cold else "reload"
                metrics = [lua, driver, "60", "Gear Guide", cached, target, "-", "180", build,
                           "-", "default", entry, package, "-", "bags", "-", "fixed", "-", host]
                record, output = run_once(out, name, metrics, {**key, **info, "fault": reason,
                    "seed": None if cold else digest(save)},
                    extra_env={**env, "BBL_FOREVER_UI_SOURCE": str(source),
                               "BBL_BROAD_LATE_REFERENCE": "1" if mode == "late-reference" else None,
                               "BBL_BROAD_NATIVE_OPEN_ROUTE": "1" if native_open else None,
                               "BBL_BROAD_NATIVE_STARTUP_ROUTE": native_startup},
                    files=(save,) if writes_seed else ())
                text = output.read_text(encoding="utf-8")
                observed = re.search(r"^broad-pinned (.+)$", text, re.MULTILINE)
                measured = dict(pair.split("=", 1) for pair in observed[1].split()) if observed else None
                valid = measured and all(measured[k] == str(v) for k, v in (
                    ("build", build), ("host", host), ("mode", entry), ("fps", 60), ("missing", 0),
                    ("rows", 57), ("hidden", int(mode == "hidden-glyph")),
                    ("expected", 0 if mode == "historical" else 15)))
                if valid and reason is None:
                    case = "historical\t57\t32\t0" if mode == "historical" else "constructed\t57\t32\t15"
                    valid = "bag-workload\t" + case in text and measured["expected"] == measured["present"]
                opening = re.search(rf"^broad-opening-frame\t{build}\t{host}\t{entry}\t([0-9.]+)\t([0-9.]+)$",
                                    text, re.MULTILINE)
                valid = valid and opening
                if valid:
                    measured.update(opening_addon_frame_ms=float(opening[1]), opening_callback_ms=float(opening[2]))
                if native_open:
                    reads = re.search(r"^pinned-native-open\t(\d+)\t(\d+)\t(\d+)$", text, re.MULTILINE)
                    valid = valid and reads and reads[1] == build and int(reads[3]) > 0
                    if valid:
                        measured.update(unchanged_link_reads=int(reads[2]), changed_link_reads=int(reads[3]))
                if native_startup:
                    reads = re.search(r"^pinned-native-startup\t(\d+)\t(\d+)\t(\d+)$", text, re.MULTILINE)
                    recovery = re.search(r"^pinned-native-recovery\t(\d+)\t(\d+)\t(\d+)\t(\d+)\t(\d+)$", text, re.MULTILINE)
                    expected_frame = 60 if native_startup == "held" else 8
                    valid = valid and reads and reads[1] == build and recovery and recovery[1] == build and int(recovery[2]) == expected_frame
                    if valid:
                        measured.update(opening_guid_reads=int(reads[2]), closed_panel_guid_reads=int(reads[3]),
                                        recovery_frame=int(recovery[2]), restricted_comparisons=int(recovery[3]),
                                        restricted_scores=int(recovery[4]), premature_badge_frame=int(recovery[5]))
                passed = (record["exit"] != 0 and reason in text) if reason else record["exit"] == 0
                checkpoint({**info, "exit": record["exit"], "detected_as_expected": bool(valid and passed),
                            "observed": measured})
                if writes_seed:
                    seeded = bool(valid and passed and save.is_file())
    return cases, pending


def baganator_defense_controls(out, lua, runtime, evidence, env, fixtures, *, exhaustive):
    out.mkdir(exist_ok=True)
    pin, build = env["BBL_FOREVER_UI_SOURCE"], env["BBL_REPLAY_BUILD"]
    environment = {**env, "BBL_BAGANATOR_DEFENSE_HOST": env["BBL_HOST_ADDONS"]}
    evidence = {**evidence, "host": "baganator", "driver": digest(NATIVE_DEFENSE),
                "defense_callers": [digest(path) for path in fixtures]}
    retire_badge = "                if self.AcquisitionHighlights then self.AcquisitionHighlights:DefenseChanged() end"
    mutants = {}
    for label, condition in (("confirmed", 'defense == "300/140"'), ("restricted", 'defense == "unavailable"')):
        mutants[label] = mutation_copy(runtime, out, f"retain-{label}-defense-badge", "UI.lua", [(retire_badge,
            "                if self.AcquisitionHighlights then\n"
            f"                    if {condition} then self.AcquisitionHighlights:InvalidateStorage()\n"
            "                    else self.AcquisitionHighlights:DefenseChanged() end\n"
            "                end")])
    seed = out / "baganator-defense-seed.lua"
    plan = (
        ("baganator-defense-seed", runtime, "seed", None),
        ("baganator-defense-reload", runtime, "reload", None),
        ("baganator-defense-delay-saved-advice", delay_defense_recovery(out, runtime), "reload", DEFENSE_RECOVERY_DELAY),
        ("baganator-defense-irrelevant", runtime, "irrelevant", None),
        ("retain-confirmed-defense-badge", mutants["confirmed"], "transition",
         "The Defense event left the prior positive storage badge visible: applied-440"),
        ("retain-restricted-defense-badge", mutants["restricted"], "transition",
         "The Defense event left the prior positive storage badge visible: restricted-from-439"),
    )
    results = []
    seed_hash = None
    for name, package, mode, failure in plan:
        if mode == "reload" and not seed_hash:
            results.append({"case": name, "host": "baganator", "exit": None, "detected_as_expected": False,
                            "status": "blocked by failed seed"})
        else:
            arguments = [lua, NATIVE_DEFENSE, package, pin, build, mode]
            if mode in {"seed", "reload"}:
                arguments.append(seed)
            key = {**evidence, "runtime_ui": digest(package / "UI.lua"),
                   "runtime_highlights": digest(package / "AcquisitionHighlights.lua"),
                   "runtime_tooltip": digest(package / "Tooltip.lua"),
                   "mode": mode, "input_seed": seed_hash if mode == "reload" else None, "fault": failure}
            record, output = run_once(out, name, arguments, key, extra_env=environment, files=(seed,) if mode == "seed" else ())
            trace = output.read_text(encoding="utf-8")
            publication = defense_recovery_publication(trace) if mode == "reload" else None
            detected = (record["exit"] != 0 and failure in trace if failure else
                        record["exit"] == 0 and "defense-verification\t" in trace and (mode != "reload" or bool(publication)))
            if mode == "seed" and detected and seed.is_file():
                seed_hash = digest(seed)
            elif mode == "seed":
                detected = False
            results.append({"case": name, "host": "baganator", "exit": record["exit"], "detected_as_expected": detected,
                            "seed_sha256": seed_hash if mode in {"seed", "reload"} else None,
                            "recovery_publication": publication})
        dump(out / "controls-progress.json", {"recorded": results, "pending": [entry[0] for entry in plan[len(results):]]})

    model = workspace = None
    if exhaustive:
        model_path = out / "transitions"
        model = defense_ledger(model_path, lua, runtime, evidence, pin, build, fixtures, environment=environment)
        results.extend({**case, "host": "baganator"} for case in defense_walk_publication_controls(
            out / "publication-controls", model_path, model, lua, runtime, evidence, pin, build, fixtures))
        workspace = defense_ledger(out / "workspace-transitions", lua, runtime, evidence, pin, build, fixtures,
                                   workspace=True, environment=environment)
    else:
        name, origin = "defense-workspace-close", "sUH"
        record, output = run_once(out, name, [lua, NATIVE_DEFENSE, runtime, pin, build, "workspace-model", origin],
                                  {**evidence, "origin": origin, "driver": digest(NATIVE_DEFENSE)},
                                  extra_env=environment)
        results.append({"case": name, "host": "baganator", "exit": record["exit"],
                        "detected_as_expected": record["exit"] == 0
                        and f"model\tdirect\t{origin}\twindow\t" in output.read_text(encoding="utf-8")})
    results.append({**defense_workspace_close_control(out, lua, runtime, evidence, pin, build, environment), "host": "baganator"})
    return results, model, workspace


def host_controls(out, lua, runtime, inputs, saved_capture, *, exhaustive=True):
    setup = host_replay_inputs(runtime, inputs, "host-controls")
    if isinstance(setup, dict):
        return setup
    driver, fixture, evidence, env, host_versions = setup
    defense_fixtures = native_defense_fixtures(inputs)
    defense_cases, defense_routes, defense_workspace = baganator_defense_controls(
        out / "baganator-defense", lua, runtime, evidence, env, defense_fixtures, exhaustive=exhaustive)
    broad_cases, broad_pending = broad_pinned_badge_cases(out, lua, runtime, evidence, env)
    cases = defense_cases + category_badge_cases(out, lua, runtime, evidence, env) + broad_cases
    settings_routes, tooltip_settings_routes = {}, {}
    connected_settings_routes = {}
    ring_settings_routes = {host: {} for host in ("native", "baganator")}
    def checkpoint_ring_settings():
        dump(out / "ring-settings-progress.json", {
            kind: {sequence: finished.get(sequence, "pending") for sequence in RING_SETTINGS_ORDERS}
            for kind, finished in ring_settings_routes.items()
        })
    checkpoint_ring_settings()
    storage_states = tuple(sorted(page + hover + available for page in "LWGClwgc" for hover in "01" for available in "01"))
    storage_actions = ("open", "close", "hover", "leave", "list", "wishlist", "gear", "compare", "back",
                       "availability", "otherFact", "matchingFact")
    storage_routes = {"native": {}, "baganator": {}}
    def checkpoint_storage():
        dump(out / "storage-route-progress.json", {
            host: {state: finished.get(state, "pending") for state in storage_states}
            for host, finished in storage_routes.items()
        })
    if exhaustive:
        checkpoint_storage()

    capture_env, hashes = captured_files(saved_capture, {
        "BBL_CAPTURE_ACCOUNT": "account.lua", "BBL_CAPTURE_CHARACTER": "character.lua",
        "BBL_CAPTURE_SYNDICATOR": "syndicator.lua",
    }) if fixture and saved_capture else ({}, {})

    def run(name, host, extra_env, *, saved=None, fps=60, fault=None, variant=None, files=(), capture=None,
            witness=None):
        case_env = {**env, "BBL_HOVER_HOST": host, **extra_env}
        if variant:
            case_env["BBL_FOREVER_EXACT_HOST_PACKAGE"] = variant.as_posix()
        key = {**evidence, "host": host, "controls": extra_env, "saved": digest(saved) if saved else None,
               "fps": fps, "fault": fault, "captured_inventory": capture is not None}
        if capture_env.keys() & extra_env.keys():
            key["captured_inputs"] = hashes
        if "BBL_HOVER_SURFACE_START" in extra_env:
            key["model"] = digest(ROOT / "tests/replay_forever_storage_routes.lua")
        result, output = run_once(out, name, [lua, driver, "check", capture or "-", saved or "-", "-", str(fps), "1"],
                                  key, extra_env=case_env, files=files)
        if fault is not None:
            detected = result["exit"] != 0 and fault in output.read_text(encoding="utf-8")
        else:
            detected = result["exit"] == 0 and (witness is None or witness in output.read_text(encoding="utf-8"))
        cases.append({"case": name, "host": host, "exit": result["exit"], "detected_as_expected": detected})
        return detected if witness is not None else result["exit"] == 0

    seed = out / "saved-advice.lua"
    seeded = run("seed", "baganator", {"BBL_HOVER_FIRST_SAVED": "seed", "BBL_HOVER_FIRST_SAVE_PATH": str(seed)}, files=(seed,))
    if seeded:
        for host in ("native", "baganator"):
            for fps in (20, 60, 144):
                run(f"{host}-first-draw-{fps}", host, {"BBL_HOVER_FIRST_SAVED": "reload"}, saved=seed, fps=fps)

    def stage_fault(name, module, edits, *, source=runtime):
        try:
            return mutation_copy(source, out, name, module, edits)
        except ValueError as fault:
            cases.append({"case": name, "status": "blocked", "reason": str(fault), "detected_as_expected": False})

    missing = stage_fault("missing-tooltip", "Tooltip.lua", [(
        '        readable(info.getterName), readable(info.getterArgs)) then return end\n    addTooltipInfoSafely(tooltip)',
        '        readable(info.getterName), readable(info.getterArgs)) then return end',
    )])
    stale = stage_fault("stale-callback", "Tooltip.lua", [(
        '            elseif current and tooltip.__bigBisListState == state then\n                local matches, info',
        '            elseif current then\n                local matches, info',
    )])
    for host in ("native", "baganator"):
        if host == "native":
            before = '            if not managed and previous.mark and overlays[row] then overlays[row]:Show() end'
            after = '            if not managed and previous.mark and overlays[row] then overlays[row]:Hide() end'
        else:
            before = '        local result = bindButton(row, state, details, true)\n        -- Baganator retries'
            after = ('        local priorVisual = widget.visualKey\n        local result = bindButton(row, state, details, true)\n'
                     '        if priorVisual and priorVisual == widget.visualKey then result = false end\n        -- Baganator retries')
        flicker = stage_fault(f"{host}-flicker", "AcquisitionHighlights.lua", [(before, after)])
        for control, flags, variant, fault in (
            ("identity-wake", {"BBL_GUID_ONLY_REPLAY": "1"}, missing, "Matching item events left the stationary bracers tooltip unannotated"),
            ("queued-recycle", {"BBL_HOVER_CONTROL": "stale-callback", "BBL_HOVER_CACHE": "cached"}, stale,
             "A queued tooltip callback cleared the recycled button's current advice"),
            ("badge-stability", {"BBL_HOVER_CONTROL": "badge-stability", "BBL_HOVER_CACHE": "cached"}, flicker,
             "An unchanged settled badge disappeared"),
        ):
            run(f"{host}-{control}", host, flags)
            if variant:
                run(f"{host}-{control}-fault", host, flags, fault=fault, variant=variant)
    backpack_falsely_bank = stage_fault("cached-backpack-treated-as-bank", "AcquisitionHighlights.lua", [(
        "return true, nil, nil, true, bankPanel ~= nil", "return true, nil, nil, true, true",
    )])
    for corner in ("0", "1"):
        name = "cached-backpack-without-corner" if corner == "1" else "cached-backpack-with-corner"
        flags = {"BBL_HOVER_CACHE": "cold", "BBL_HOVER_WINDOW": "open", "BBL_REPLAY_NO_BADGE_CORNER": corner}
        run(name, "baganator-cached", flags)
        if backpack_falsely_bank:
            run(f"{name}-fault", "baganator-cached", flags, variant=backpack_falsely_bank,
                fault="The cached backpack was treated as an unverified personal bank copy")
    redraw = stage_fault("inside-baganator-refresh", "AcquisitionHighlights.lua", [(
        "                redrawCorners(true)\n            end\n            pcall(hooksecurefunc",
        "                requestCornerRedraw()\n            end\n            pcall(hooksecurefunc",
    )])
    redraw_flags = {"BBL_HOVER_CONTROL": "host-redraw-reentrant", "BBL_HOVER_CACHE": "cached"}
    run("baganator-reentrant-redraw", "baganator", redraw_flags)
    if redraw:
        run("baganator-reentrant-redraw-fault", "baganator", redraw_flags, variant=redraw,
            fault="A Baganator rebind inside its queued refresh lost the follow-up layout")
    corner_fault = stage_fault("repeated-corner-redraw", "AcquisitionHighlights.lua", [(
        "                if not mark and redraw and redraw.bag == bag and redraw.slot == slot",
        "                if false and not mark and redraw and redraw.bag == bag and redraw.slot == slot",
    )])
    def corner_model(control, states, actions, *, witnesses, name=None, settled_display=None):
        flags = {"BBL_HOVER_CONTROL": control, "BBL_HOVER_CACHE": "cached"}
        if not exhaustive:
            for start in witnesses:
                run(f"{name or control}-witness-{start}", "baganator",
                    {**flags, "BBL_HOVER_CORNER_START": start}, witness=f"model\tdirect\t{start}\t")
            return None

        def replay(directory, receipt, start, arguments, key):
            replay_env = {**env, **flags, "BBL_HOVER_HOST": "baganator", "BBL_HOVER_CORNER_START": start}
            return run_once(directory, receipt, [lua, driver, *arguments], key, extra_env=replay_env)

        return transition_ledger(out / (name or control), lua, runtime, {**evidence, "inventory": "bundled"},
                                 driver, states, actions, lambda _: ["check", "-", "-", "-", "60", "1"],
                                 model=ROOT / "tests" / f"replay_forever_{control.replace('-', '_')}.lua",
                                 fixtures=(TRANSITION_WALK,) if settled_display else (),
                                 publications_required=True, replay=replay,
                                 walk_pairs=settled_display is not None, settled_display=settled_display)

    corners = corner_model("baganator-corners", ["C00", "C10", "O00", "O01", "O10", "O11"],
                           ("open", "close", "compete", "release", "hover", "leave", "redraw", "matchingFact", "otherFact"),
                           witnesses=("O11",))
    recycled_corner = {"BBL_HOVER_CONTROL": "baganator-corners", "BBL_HOVER_CACHE": "cached",
                       "BBL_HOVER_CORNER_START": "O00", "BBL_HOVER_CORNER_RECYCLE": "1"}
    run("baganator-recycled-competing-corner", "baganator", recycled_corner)
    if corner_fault:
        run("baganator-corner-redraw-fault", "baganator", recycled_corner, variant=corner_fault,
            fault="An unchanged competing corner scheduled a third Baganator layout")
    corner_settings_fault = stage_fault("badge-setting-invalidates-tooltip", "AcquisitionHighlights.lua", [(
        "    return rating:SavedInputKey(addon:GetAccountDB().profile.tooltips, addon:GetEncounterSignature())",
        "    local profile = addon:GetAccountDB().profile\n"
        "    return rating:SavedInputKey(profile.tooltips, profile.gearHighlights.bags, profile.gearHighlights.bank,\n"
        "        addon:GetEncounterSignature())",
    )])
    corner_settings_states = [f"{pane}{flags:03b}" for pane in "LS" for flags in range(8)]
    corner_settings_actions = ("settings", "back", "toggle", "compete", "release", "hover", "leave", "redraw",
                               "matchingFact", "otherFact", "disableAndFact")
    corner_settings = corner_model("baganator-corner-settings", corner_settings_states, corner_settings_actions,
                                   witnesses=("L100",), settled_display=corner_settings_settled_display)
    corner_settings_combat = corner_model(
        "baganator-corner-settings", [f"{source}{combat}" for source in corner_settings_states for combat in "01"],
        (*corner_settings_actions, "enterCombat", "leaveCombat", "enterThenFact", "factThenEnter"),
        witnesses=("L1011", "L1010"), name="baganator-corner-settings-combat",
        settled_display=corner_settings_settled_display)
    missing_combat_corner = stage_fault("hide-verified-combat-corner", "AcquisitionHighlights.lua", [(
        "        state.pendingDraw = nil\n        local result = bindButton(row, state, details, true)",
        "        state.pendingDraw = nil\n        if InCombatLockdown() then return false end\n"
        "        local result = bindButton(row, state, details, true)",
    )])
    if missing_combat_corner:
        run("baganator-corner-settings-combat-fault", "baganator", {"BBL_HOVER_CONTROL": "baganator-corner-settings",
            "BBL_HOVER_CACHE": "cached", "BBL_HOVER_CORNER_START": "L1011"}, variant=missing_combat_corner,
            fault="L1111/release published an unexpected corner or Settings state L1011:last")
    retry_all_after_combat = stage_fault("repeat-storage-advice-after-combat", "AcquisitionHighlights.lua", [(
        "                            storageCache[entry.sourceId] = entry\n                        end",
        "                            storageCache[entry.sourceId] = entry\n"
        "                            if not ready then context.unavailable = true end\n                        end",
    ), (
        "            -- The pending binding retry and deferred advice own combat recovery.\n"
        "            return",
        "            if not storageContext or not storageContext.unavailable then return end\n            self:InvalidateStorage()",
    )])
    if retry_all_after_combat:
        run("baganator-combat-storage-reset-fault", "baganator", {"BBL_HOVER_CONTROL": "baganator-corner-settings",
            "BBL_HOVER_CACHE": "cached", "BBL_HOVER_CORNER_START": "L1010"}, variant=retry_all_after_combat,
            fault="S1101/leaveCombat invalidated unchanged storage")
    # A cached decision can survive a redundant storage invalidation. Keep
    # the original fault above and independently exercise the score counter
    # with a real, unnecessary evaluation of the player's worn gear.
    score_after_combat = stage_fault("repeat-worn-score-after-combat", "AcquisitionHighlights.lua", [(
        "            -- The pending binding retry and deferred advice own combat recovery.\n"
        "            return",
        "            if ui.settingsPanel:IsVisible() and addon:GetAccountDB().profile.gearHighlights.bags then\n"
        "                local player = addon:GetTooltipPlayerContext()\n"
        "                local context = rating:GetContext(player.class, player.spec, player.phase, player.level, ui:GetOwnedSnapshot())\n"
        "                rating:ReferenceLoadout(context, context.equipmentFacts, nil, true)\n"
        "            end\n"
        "            return",
    )])
    if score_after_combat:
        run("baganator-combat-repeated-advice-fault", "baganator", {"BBL_HOVER_CONTROL": "baganator-corner-settings",
            "BBL_HOVER_CACHE": "cached", "BBL_HOVER_CORNER_START": "L1010"}, variant=score_after_combat,
            fault="S1101/leaveCombat repeated saved scoring")
    if corner_settings_fault:
        run("baganator-corner-settings-fault", "baganator", {"BBL_HOVER_CONTROL": "baganator-corner-settings",
            "BBL_HOVER_CACHE": "cached", "BBL_HOVER_CORNER_START": "L100"}, variant=corner_settings_fault,
            fault="The storage checkbox displaced the Bracers tooltip advice")
    bank_driver = cached_bank_replay(out / "cached-bank-driver.lua")
    bank_key = {**evidence, "fixture_driver": digest(bank_driver)}
    def replay_bank_event(directory, receipt, _, arguments, key):
        return run_once(directory, receipt, [lua, bank_driver, *arguments], key, extra_env=env)

    skin_menu, skin_args = baganator_skin_fixtures(inputs, env)
    cached_bank_routes = bank_events = skins = None
    if exhaustive:
        cached_bank_routes = cached_bank_route_matrix(out / "cached-bank-routes", lua, runtime, bank_key, env, bank_driver)
        bank_events = transition_ledger(
            out / "baganator-bank-events", lua, runtime, bank_key, bank_driver,
            ["C0", "C1", "W0", "W1"], ("character", "warband", "confirm", "withhold"),
            lambda start: ["host-events", start], model=BAGANATOR_BANK_EVENTS,
            publications_required=True, replay=replay_bank_event)
        skins = transition_ledger(
            out / "baganator-skin-routes", lua, runtime, evidence, BAGANATOR_SKIN_ROUTES,
            BAGANATOR_SKIN_STATES, BAGANATOR_SKIN_ACTIONS, lambda start: [*skin_args, start],
            fixtures=(skin_menu,), publications_required=True)
    else:
        for name, driver_path, arguments, key, replay_env, witness in (
            ("baganator-cached-bank-witness", bank_driver, ("routes", "witness"),
             {**bank_key, "model": digest(ROOT / "tests/replay_forever_cached_bank_routes.lua")}, env, "publication\t"),
            ("baganator-bank-events-witness", bank_driver, ("host-events", "C1"),
             {**bank_key, "model": digest(BAGANATOR_BANK_EVENTS)}, env, "model\tdirect\tC1\t"),
            ("baganator-skin-witness", BAGANATOR_SKIN_ROUTES, (runtime, *skin_args, "B10", "direct"),
             {**evidence, "skin_menu": digest(skin_menu), "driver": digest(BAGANATOR_SKIN_ROUTES)}, None,
             "model\tdirect\tB10\t"),
        ):
            record, output = run_once(out, name, [lua, driver_path, *arguments], key, extra_env=replay_env)
            cases.append({"case": name, "host": "baganator", "exit": record["exit"],
                          "detected_as_expected": record["exit"] == 0 and witness in output.read_text(encoding="utf-8")})
    missing_skin_listener = stage_fault("baganator-no-skin-listener", "AcquisitionHighlights.lua", [(
        '{"ViewComplete", "BankViewChanged", "FrameGroupSwapped"}', '{"ViewComplete", "BankViewChanged"}',
    )])
    if missing_skin_listener:
        record, output = run_once(out, "baganator-no-skin-listener",
                                  [lua, BAGANATOR_SKIN_ROUTES, missing_skin_listener, *skin_args, "B10", "direct"],
                                  {**evidence, "skin_menu": digest(skin_menu), "driver": digest(BAGANATOR_SKIN_ROUTES),
                                   "fault": digest(missing_skin_listener / "AcquisitionHighlights.lua")})
        cases.append({"case": "baganator-no-skin-listener", "host": "baganator", "exit": record["exit"],
                      "detected_as_expected": bool(record["exit"] and
                          "The packaged observer lost a genuine Baganator frame swap" in output.read_text(encoding="utf-8"))})
    missing_cache_listener = stage_fault("baganator-no-cache-listener", "AcquisitionHighlights.lua", [(
        "        if syndicator and syndicator.RegisterCallback then\n", "        if false then\n",
    )])
    if missing_cache_listener:
        record, output = run_once(out, "baganator-no-cache-listener", [lua, bank_driver, "host-events", "C1"],
                                  {**bank_key, "fault": digest(missing_cache_listener / "AcquisitionHighlights.lua")},
                                  extra_env={**env, "BBL_FOREVER_EXACT_HOST_PACKAGE": missing_cache_listener.as_posix()})
        cases.append({"case": "baganator-no-cache-listener", "host": "baganator", "exit": record["exit"],
                      "detected_as_expected": record["exit"] != 0 and "Unverified bank history retained the previous glyph"
                      in output.read_text(encoding="utf-8")})
    for fault_name, module, before, after, reason in (
        ("cached-bank-no-history-wake", "AcquisitionHighlights.lua",
         "            if addon.IsReadableValue(owner) and owner == row then\n"
         "                addon:ScheduleItemTooltipRefresh(id, true, GameTooltip, function()",
         "            if false and owner == row then\n"
         "                addon:ScheduleItemTooltipRefresh(id, true, GameTooltip, function()",
         "Verified bank history did not restore the stationary personal advice"),
        ("cached-bank-no-missing-facts-notice", "Tooltip.lua",
         "        if unverified then self:ScheduleItemTooltipRefresh(state.itemId, true, tooltip) end\n",
         "", "The cached bank tooltip omitted the unverified copy outcome"),
        ("cached-bank-stale-after-history-event", "AcquisitionHighlights.lua",
         "                        if state and state.cached then addon:CachedTooltipRebound(owner) end\n",
         "", "Unverified bank history left stale personal advice on the stationary tooltip"),
    ):
        fault = stage_fault(fault_name, module, [(before, after)])
        if fault:
            result, output = run_once(out, fault_name, [lua, bank_driver, "routes", "witness"],
                                      {**bank_key, "fault_archive": digest(fault / module)},
                                      extra_env={**env, "BBL_FOREVER_EXACT_HOST_PACKAGE": fault.as_posix()})
            cases.append({"case": fault_name, "host": "baganator-cached", "exit": result["exit"],
                          "detected_as_expected": bool(result["exit"] and reason in output.read_text(encoding="utf-8"))})
    bank_save = out / "cached-bank-saved-advice.lua"
    for mode in ("seed", "reload"):
        if mode == "reload" and not bank_save.is_file():
            break
        name = f"baganator-cached-bank-{mode}"
        saved_key = digest(bank_save) if mode == "reload" else None
        result, _ = run_once(out, name, [lua, bank_driver, mode, bank_save], {**bank_key, "saved": saved_key},
                             extra_env=env, files=(bank_save,) if mode == "seed" else ())
        cases.append({"case": name, "host": "baganator-cached", "exit": result["exit"],
                      "detected_as_expected": result["exit"] == 0})
        if result["exit"]:
            break

    name = "baganator-cached-bank-settings"
    bank_settings, output = run_once(out, name, [lua, bank_driver, "settings", bank_save], bank_key, extra_env=env)
    log = output.read_text(encoding="utf-8")
    settings_routes["baganator-cached"] = storage_settings_transitions(log)
    cases.append({"case": name, "host": "baganator-cached", "exit": bank_settings["exit"],
                  "detected_as_expected": bank_settings["exit"] == 0 and "storage-settings-passed" in log
                  and settings_routes["baganator-cached"]["complete"]})

    open_cases = list(broad_pending)
    if fixture and saved_capture:
        pending_redraw_flags = {**capture_env, "BBL_HOVER_CONTROL": "band-redraw-reentrant", "BBL_HOVER_CACHE": "cached",
                                "BBL_HOVER_WINDOW": "closed", "BBL_HOVER_PENDING_REDRAW_REUSE": "1"}
        run("unchanged-pending-badge-redraw", "baganator", pending_redraw_flags, capture=fixture)
        # The managed binding can absorb every pending redraw before the
        # decision guard runs. Exercise the guard in isolation with a matched
        # pair. The untouched package above and the adaptive binding fault
        # still check reuse of the physical copy.
        without_binding = stage_fault("pending-redraw-without-binding", "AcquisitionHighlights.lua", [(
            "if state.pendingDraw and pendingManagedDraw(details, state.pendingDraw, state.live and not state.cached",
            "if false and state.pendingDraw and pendingManagedDraw(details, state.pendingDraw, state.live and not state.cached",
        )])
        if without_binding:
            run("unchanged-pending-badge-decision", "baganator", pending_redraw_flags, capture=fixture,
                variant=without_binding, witness="stable-pending-badge-redraws")
            recheck_pending = stage_fault("synchronous-pending-badge-lookup", "AcquisitionHighlights.lua", [(
                "previous.mark and mark or previous.pending and not mark) and inputsCurrent(badgeInputs) then",
                "previous.mark and mark) and inputsCurrent(badgeInputs) then",
            )], source=without_binding)
            if recheck_pending:
                run("unchanged-pending-badge-redraw-fault", "baganator", pending_redraw_flags, capture=fixture,
                    variant=recheck_pending, fault="An unchanged pending badge reentered the decision lookup")
        missing_guid_fallback = stage_fault("discard-native-guid-fallback", "UI.lua", [(
            "    if borrowed and not hasGUID then return ownedItemGUID(bag, slot) end\n", "",
        )])
        guid_location_flags = {**capture_env, "BBL_HOVER_CONTROL": "band-redraw-reentrant", "BBL_HOVER_CACHE": "cached",
                               "BBL_HOVER_WINDOW": "closed", "BBL_HOVER_GUID_LOCATION_FALLBACK": "1"}
        run("baganator-guid-location-fallback", "baganator", guid_location_flags, capture=fixture)
        if missing_guid_fallback:
            run("baganator-guid-location-fallback-fault", "baganator", guid_location_flags, capture=fixture,
                variant=missing_guid_fallback, fault="The verified copy lost its glyph after the next layout")
        synchronous_bindings = stage_fault("synchronous-bag-bindings", "AcquisitionHighlights.lua", [(
            "            if not itemEvent then\n                schedulePendingBindingRetry()",
            "            if not itemEvent then\n"
            "                for row, state in pairs(pendingButtons) do retryVisible(row, state) end",
        )])
        redundant_stats = stage_fault("link-requires-stat-load", "AcquisitionHighlights.lua", [(
            "                    requestStorageItemData(pendingId)",
            "                    ui:QueueStatLoads({[pendingId] = true})",
        )])
        redundant_id_read = stage_fault("lookup-known-host-item", "AcquisitionHighlights.lua", [(
            "        if source and not id then\n            if not pendingId then\n",
            "        if source and not id then\n            if true then\n",
        ), (
            '                    pendingId = read(value, "number")\n                    if linkReadable and value == nil then\n',
            '                    pendingId = pendingId or read(value, "number")\n'
            '                    if linkReadable and not pendingId and value == nil then\n',
        )])
        stale_advice = stage_fault("ownership-published-without-advice", "UI.lua", [(
            "        if highlights and highlights.WarmOwnedAdvice and not owned.inventoryIncomplete then\n"
            "            highlights:WarmOwnedAdvice(owned)\n"
            "        end\n"
            "        self.targetRetry = result.retry",
            "        self.targetRetry = result.retry",
        )])
        for window in ("closed", "combat"):
            name = f"baganator-pending-bag-events-{window}"
            flags = {**capture_env, "BBL_HOVER_CONTROL": "band-pending-bag-event", "BBL_HOVER_CACHE": "cached",
                     "BBL_HOVER_WINDOW": window}
            run(name, "baganator", flags, capture=fixture)
            if synchronous_bindings:
                run(f"{name}-fault", "baganator", flags, variant=synchronous_bindings, capture=fixture,
                    fault="A broad bag event rechecked pending storage rows synchronously")
            cached_data = {**flags, "BBL_HOVER_CONTROL": "band-pending-data", "BBL_HOVER_KNOWN_HOST_ITEM": "1"}
            run(f"{name}-cached-facts", "baganator", cached_data, capture=fixture)
            if window == "closed" and redundant_id_read:
                run(f"{name}-id-fault", "baganator", cached_data, variant=redundant_id_read, capture=fixture,
                    fault="A known Baganator item repeated the native ID lookup")
            if redundant_stats:
                run(f"{name}-cached-facts-fault", "baganator", cached_data, variant=redundant_stats, capture=fixture,
                    fault="A missing bag link started an item request despite cached item facts")
            if window == "closed" and stale_advice:
                run(f"{name}-advice-fault", "baganator", cached_data, variant=stale_advice, capture=fixture,
                    fault="Bag event recovery lost the exact Band tooltip advice")
        run("baganator-pending-link-across-combat-exit", "baganator", {**capture_env,
            "BBL_HOVER_CONTROL": "band-pending-data", "BBL_HOVER_CACHE": "cached",
            "BBL_HOVER_WINDOW": "combat", "BBL_HOVER_PENDING_COMBAT_EXIT": "1"}, capture=fixture)
        native_data = {**capture_env, "BBL_HOVER_CONTROL": "band-native-pending-data", "BBL_HOVER_CACHE": "cached",
                       "BBL_HOVER_WINDOW": "closed"}
        run("native-pending-item-data", "native", native_data, capture=fixture)
        if redundant_stats:
            run("native-pending-item-data-fault", "native", native_data, variant=redundant_stats, capture=fixture,
                fault="The unresolved native Band did not request its matching item data")
        band_seed = out / "intact-band-advice.lua"
        band_flags = {**capture_env, "BBL_HOVER_CONTROL": "band-workflow", "BBL_HOVER_CACHE": "cold"}
        disabled_recovery = mutation_copy(runtime, out, "stationary-tooltip-disabled", "UI.lua", [(
            '                    BigBiSList:ScheduleItemTooltipRefresh(nil, key == "enabled" and value)',
            '                    BigBiSList:ScheduleItemTooltipRefresh()',
        )])
        if run("intact-band-seed", "baganator", {**band_flags, "BBL_HOVER_FIRST_SAVED": "seed",
                "BBL_HOVER_FIRST_SAVE_PATH": str(band_seed)}, files=(band_seed,), capture=fixture):
            installed = inherited_prepared_seed("intact-band-seed", band_seed.name, inputs, hashes, "captured_inputs")
            connected_seed, baseline = (repopulated_fixture(
                out, lua, runtime, inputs, *installed, inputs["client"]["build"].rsplit(".", 1)[1])
                if installed else (band_seed, None))
            if baseline and baseline["generation"] == "different-generation":
                # repopulated_fixture already observed the old writer being
                # rejected. The matched positive control needs the actual new
                # writer produced by the preceding connected replay.
                connected_seed = band_seed
                baseline = {**baseline, "warm_control": digest(band_seed)}
            connected_out = out / "storage-settings-workspaces"
            connected_out.mkdir(exist_ok=True)
            connected_states = [f"{pane}{flags:03b}" for pane in "LGCWSTUVlgcwstuv" for flags in range(8)]
            connected_actions = ("open", "close", "list", "gear", "compare", "settings", "back", "tooltip", "hover", "leave",
                                 "matchingFact", "otherFact", "enableAndLeave", "availability", "wishlist", "browseWishlist")
            connected_model = ROOT / "tests/replay_forever_storage_settings_routes.lua"
            stuck_availability = stage_fault("keep-availability-filter", "ForeverBrowse.lua", [(
                '    local availableNow = search == "" and not dungeons and state.availableNow == true',
                '    local availableNow = search == "" and not dungeons',
            )])
            wrong_browse_tab = mutation_copy(runtime, out, "wrong-wishlist-browse-tab", "UI.lua", [(
                'if tab == "Wishlist" then actions[#actions+1] = { "Browse items", function() self:SetTab(self:IsLevelingMode() and "Gear Guide" or "By Slot") end } end',
                'if tab == "Wishlist" then actions[#actions+1] = { "Browse items", function() self:SetTab("Equipped") end } end',
            )])
            lose_hidden_settings = mutation_copy(runtime, out, "lose-hidden-settings", "UI.lua", [(
                '        self.workspaceRequested = nil\n        if self.openingGuide and not self.frame:IsShown() then',
                '        self.workspaceRequested = nil\n        self.settingsSelection = nil\n'
                '        if self.openingGuide and not self.frame:IsShown() then',
            )])
            for host in ("native", "baganator"):
                reload_flags = {**band_flags, "BBL_HOVER_FIRST_SAVED": "reload"}
                run(f"{host}-intact-band-first-draw", host, reload_flags, saved=band_seed, capture=fixture)
                name = f"{host}-tooltip-settings"
                flags = {**reload_flags, "BBL_HOVER_TOOLTIP_SETTINGS": "1"}
                passed = run(name, host, flags, saved=band_seed, capture=fixture)
                tooltip_settings_routes[host] = tooltip_settings_transitions((out / f"{name}.log").read_text(encoding="utf-8"))
                cases[-1]["detected_as_expected"] = passed and (
                    not exhaustive or tooltip_settings_routes[host]["complete"])
                run(f"{name}-fault", host, flags, saved=band_seed, capture=fixture, variant=disabled_recovery,
                    fault="Re-enabling tooltip advice left the stationary native item unannotated")

                def run_connected(directory, receipt, start, arguments, key):
                    replay_env = {**env, **reload_flags, "BBL_HOVER_HOST": host, "BBL_HOVER_STORAGE_SETTINGS_START": start,
                                  "BBL_HOVER_STORAGE_SETTINGS_DIRECT": None}
                    return run_once(directory, receipt, [lua, driver, *arguments], key, extra_env=replay_env)

                if exhaustive:
                    connected_settings_routes[host] = transition_ledger(
                        connected_out / host, lua, runtime,
                        {**evidence, "host": host, "fixtures": hashes, "seed": digest(connected_seed), "prepared_baseline": baseline}, driver,
                        connected_states, connected_actions, lambda _: ["check", str(fixture), str(connected_seed), "-", "60", "1"],
                        model=connected_model, fixtures=(TRANSITION_WALK,),
                        publications_required=True, replay=run_connected, walk_pairs=True,
                        settled_display=storage_settings_settled_display)
                else:
                    for start in ("W111", "S111", "S011", "L111"):
                        run(f"{host}-storage-settings-witness-{start}", host,
                            {**reload_flags, "BBL_HOVER_STORAGE_SETTINGS_START": start,
                             "BBL_HOVER_STORAGE_SETTINGS_DIRECT": "1"}, saved=connected_seed, capture=fixture,
                            witness=f"connected storage Settings passed\t{host}\t{start}\t")
                run(f"{host}-storage-settings-wishlist-fault", host,
                    {**reload_flags, "BBL_HOVER_STORAGE_SETTINGS_START": "W111", "BBL_HOVER_STORAGE_SETTINGS_DIRECT": "1"},
                    saved=connected_seed, capture=fixture, variant=wrong_browse_tab, fault="W111/browseWishlist reached G111 instead of L111")
                run(f"{host}-storage-settings-close-fault", host,
                    {**reload_flags, "BBL_HOVER_STORAGE_SETTINGS_START": "S111", "BBL_HOVER_STORAGE_SETTINGS_DIRECT": "1"},
                    saved=connected_seed, capture=fixture, variant=lose_hidden_settings,
                    fault="S111/close published the wrong remembered workspace")
                run(f"{host}-storage-settings-workspaces-fault", host,
                    {**reload_flags, "BBL_HOVER_STORAGE_SETTINGS_START": "S011"}, saved=connected_seed, capture=fixture,
                    variant=disabled_recovery, fault="A connected Settings publication omitted the selected tooltip advice")
                if stuck_availability:
                    run(f"{host}-storage-settings-availability-fault", host,
                        {**reload_flags, "BBL_HOVER_STORAGE_SETTINGS_START": "L111"}, saved=connected_seed, capture=fixture,
                        variant=stuck_availability, fault="A connected By Slot publication has the wrong ordered rows")
                for state in (storage_states if exhaustive else ("L11", "C11")):
                    name = f"{host}-storage-route-{state.encode().hex()}"
                    passed = run(name, host, {**reload_flags, "BBL_HOVER_SURFACE_START": state},
                                 saved=band_seed, capture=fixture, witness=f"storage routes passed\t{host}\t{state}\t")
                    records = []
                    for line in (out / f"{name}.log").read_text(encoding="utf-8").splitlines():
                        if line.startswith("model\t"):
                            _, kind, source, actions, goal, seen = line.split("\t")
                            if source != state or seen != (source if goal == "unavailable" else goal):
                                raise ValueError(f"Invalid storage transition {line}")
                            records.append({"kind": kind, "start": source, "actions": actions.split(",") if actions else [],
                                            "expected": goal, "observed": seen})
                    direct = {tuple(row["actions"]) for row in records if row["kind"] == "direct"}
                    pairs = {row["expected"] for row in records if row["kind"] == "pair"}
                    complete = (passed and len(records) == len(storage_actions) + len(storage_states)
                                and direct == {(action,) for action in storage_actions} and pairs == set(storage_states))
                    cases[-1]["detected_as_expected"] = complete if exhaustive else passed
                    checked_actions = {action[0] for action in direct if len(action) == 1}
                    storage_routes[host][state] = {"complete": complete, "receipt": f"{name}.json", "records": records,
                                                   "outstanding_actions": sorted(set(storage_actions) - checked_actions),
                                                   "outstanding_destinations": sorted(set(storage_states) - pairs)}
                    if exhaustive:
                        checkpoint_storage()
        wrong_ring_verdict = stage_fault("unverified-ring-compare-upgrade", "ComparisonUI.lua", [(
            ' .. "\\n" .. (swap.delta > 0 and "Upgrade" or "Downgrade")) or "Unavailable"',
            ' .. "\\n" .. (swap.delta > 0 and "Upgrade" or "Downgrade")) or (data.item_id == 22334 and "Upgrade" or "Unavailable")',
        )])
        stranded_timeout = stage_fault("drop-exhausted-hover-dependency", "Tooltip.lua", [(
            '        if failedLoad and failedLoad.exhausted then\n'
            '            unavailable = unavailable or {}\n'
            '            unavailable[invalidated] = true\n'
            '        end\n', '',
        )])
        for host in ("native", "baganator"):
            relevant = {**capture_env, "BBL_HOVER_CONTROL": "band-relevant"}
            run(f"{host}-band-relevant-fact", host, relevant, capture=fixture)
            timeout = {**relevant, "BBL_HOVER_RELEVANT_TIMEOUT": "1"}
            run(f"{host}-band-relevant-timeout", host, timeout, capture=fixture)
            if stranded_timeout:
                run(f"{host}-band-relevant-timeout-first-draw-fault", host, timeout, capture=fixture,
                    variant=stranded_timeout, fault="The stationary worn-ring notice missed its first eligible timeout draw")
            run(f"{host}-band-relevant-workspace-recovery", host,
                {**relevant, "BBL_HOVER_RELEVANT_TIMEOUT": "1", "BBL_HOVER_RELEVANT_WORKSPACE": "1"}, capture=fixture)
            run(f"{host}-band-relevant-rehover", host,
                {**relevant, "BBL_HOVER_RELEVANT_TIMEOUT": "1", "BBL_HOVER_RELEVANT_WORKSPACE": "1",
                 "BBL_HOVER_RELEVANT_REHOVER": "1"}, capture=fixture)
            unresolved = {**capture_env, **UNRESOLVED_RING_COMPARE}
            name = f"{host}-unresolved-ring-compare"
            passed = run(name, host, unresolved, capture=fixture)
            if passed:
                log = (out / f"{name}.log").read_text(encoding="utf-8")
                result = re.search(rf"^unresolved-ring-compare-passed\t{host}\t(\d+)\t(\d+)\t(\d+)\t(\d+)$",
                                   log, re.MULTILINE)
                cases[-1]["detected_as_expected"] = result is not None
                if result:
                    matching, compare, tooltip, publications = map(int, result.groups())
                    cases[-1].update(matching_frame=matching, first_compare_frame=compare,
                                     first_tooltip_frame=tooltip, publications_checked=publications,
                                     detected_as_expected=min(compare, tooltip) >= matching and publications > 0)
            if wrong_ring_verdict:
                run(f"{name}-fault", host, unresolved, capture=fixture, variant=wrong_ring_verdict,
                    fault="Unexpected Band Compare verdict Upgrade")
            for order in RING_SETTINGS_ORDERS:
                name = f"{host}-ring-settings-{order}"
                flags = {**relevant, "BBL_HOVER_RELEVANT_TIMEOUT": "1", "BBL_HOVER_RELEVANT_WORKSPACE": "1",
                         "BBL_HOVER_RELEVANT_SETTINGS_ORDER": order}
                passed = run(name, host, flags, capture=fixture)
                try:
                    route = ring_settings_order((out / f"{name}.log").read_text(encoding="utf-8"), order)
                except ValueError as exception:
                    route = {"complete": False, "problem": str(exception), "log": f"{name}.log"}
                cases[-1]["detected_as_expected"] = passed and route["complete"]
                ring_settings_routes[host][order] = route
                checkpoint_ring_settings()
                target = "settled" if order == "fact-first" else "failed"
                run(f"{name}-fault", host, flags, capture=fixture, variant=disabled_recovery,
                    fault=f"Ring tooltip failed to publish {target}")
        conditioned = out / "conditioned-band-advice.lua"
        conditioned_flags = {**band_flags, "BBL_HOVER_CONDITIONED_PICK": "1"}
        if run("conditioned-band-seed", "baganator", {**conditioned_flags, "BBL_HOVER_FIRST_SAVED": "seed",
                "BBL_HOVER_FIRST_SAVE_PATH": str(conditioned)}, files=(conditioned,), capture=fixture):
            for host in ("native", "baganator"):
                run(f"{host}-conditioned-band-first-draw", host, {**conditioned_flags, "BBL_HOVER_FIRST_SAVED": "reload"},
                    saved=conditioned, capture=fixture)
        repeated_band = stage_fault("band-saved-comparison-miss", "ForeverGuide.lua", [(
            "function rating:ReadSavedOpportunity(context, item, key, missing, shared, link)\n",
            "function rating:ReadSavedOpportunity(context, item, key, missing, shared, link)\n"
            "    if shared and item.id == 22334 then return end\n",
        )])
        for route, flags in (("intact", band_flags), ("conditioned", conditioned_flags)):
            full_seed = out / f"{route}-band-compared.lua"
            repeat_flags = {**flags, "BBL_HOVER_REPEAT_COMPARE_SESSION": "1",
                            "BBL_HOVER_CACHE": "cold", "BBL_HOVER_WINDOW": "closed"}
            seeded = run(f"{route}-band-compare-save", "baganator", {**repeat_flags, "BBL_HOVER_FIRST_SAVED": "seed",
                         "BBL_HOVER_FIRST_SAVE_PATH": str(full_seed)}, files=(full_seed,), capture=fixture)
            reload_flags = {**repeat_flags, "BBL_HOVER_FIRST_SAVED": "reload"}
            for host in ("native", "baganator"):
                case = f"{host}-{route}-band-compare-reload"
                if not seeded:
                    skipped = (case, case + "-fault") if route == "intact" and repeated_band else (case,)
                    cases.extend({"case": name, "host": host, "state": "blocked by seed", "detected_as_expected": False}
                                 for name in skipped)
                    continue
                run(case, host, reload_flags, saved=full_seed, capture=fixture)
                if route == "intact" and repeated_band:
                    run(case + "-fault", host, reload_flags, saved=full_seed, capture=fixture,
                        variant=repeated_band, fault="The same saved Band comparisons repeated scoring after reload")
        stale_settings = mutation_copy(runtime, out, "stale-storage-settings", "UI.lua", [(
            "                highlights:SettingsChanged(key)",
            "                highlights:ScheduleRefresh()",
        )])
        host_scenarios = [("band-of-mending", "baganator", "band-workflow", runtime, None)]
        for host in ("native", "baganator"):
            host_scenarios.append((f"{host}-storage-settings", host, "storage-settings", runtime, None))
            host_scenarios.append((f"{host}-storage-settings-fault", host, "storage-settings", stale_settings,
                                   "Storage badge did not settle on the selected setting"))
            if corner_settings_fault:
                host_scenarios.append((f"{host}-storage-settings-advice-fault", host, "storage-settings", corner_settings_fault,
                                       "The storage checkbox displaced the Band's first eligible tooltip advice"))
        for name, host, control, package, fault in host_scenarios:
            control_env = {**env, **capture_env, "BBL_HOVER_CONTROL": control, "BBL_HOVER_HOST": host,
                           "BBL_HOVER_CACHE": "cached", "BBL_FOREVER_EXACT_HOST_PACKAGE": package.as_posix()}
            result, output = run_once(out, name, [lua, driver, "check", fixture, "-", "-", "60", "1"],
                                      {**evidence, "fixtures": hashes, "host": host, "control": control, "fault": fault},
                                      extra_env=control_env)
            log = output.read_text(encoding="utf-8")
            detected = result["exit"] != 0 and fault in log if fault else (
                result["exit"] == 0 and ("band-workflow-passed" in log or "storage-settings-passed" in log))
            if control == "storage-settings" and not fault:
                settings_routes[host] = storage_settings_transitions(log)
                detected = detected and (not exhaustive or settings_routes[host]["complete"])
            cases.append({"case": name, "host": host, "exit": result["exit"], "detected_as_expected": detected})
    else:
        open_cases.append("Band of Mending and storage Settings require the saved Protection inventory and host fixture")
    if fixture:
        early_personal_diagnostic = stage_fault("premature-tooltip-diagnostic", "Tooltip.lua", [(
            '    local stage = state.identityPending and (state.adviceStage or "waiting for the exact item link")',
            '    local stage = state.identityPending and (state.adviceStage or "personal advice")',
        )])
        diagnostic = {"BBL_HOVER_CONTROL": "tooltip-diagnostic", "BBL_HOVER_CACHE": "cold"}
        for host in ("native", "baganator"):
            run(f"{host}-identity-timeout", host, {"BBL_HOVER_IDENTITY_TIMEOUT": "1"}, capture=fixture)
            run(f"{host}-tooltip-diagnostic", host, diagnostic, capture=fixture)
            if early_personal_diagnostic:
                run(f"{host}-premature-tooltip-diagnostic", host, diagnostic, capture=fixture,
                    variant=early_personal_diagnostic, fault="Wrong tooltip diagnostic at waiting for the exact item link")
        cold = {"BBL_HOVER_CONTROL": "pending-host-binding"}
        for host in ("native", "baganator"):
            timeout = {"BBL_HOVER_IDENTITY_TIMEOUT": "1"} if host == "native" else cold
            for order in ("before", "after"):
                run(f"{host}-timed-out-reuse-{order}", host, {**timeout, "BBL_HOVER_TIMEOUT_REUSE_ORDER": order},
                    capture=fixture)
        for fps in (20, 60, 144):
            run(f"baganator-cold-pending-binding-{fps}", "baganator", cold, fps=fps, capture=fixture)
        lost = mutation_copy(runtime, out, "pending-binding-loss", "Tooltip.lua", [(
            '    return allowPendingBinding and state.managedBinding and state.nativeGUID and state.bag ~= nil and state.bagSlot ~= nil\n'
            '        and readable(call(owner.GetBagID, owner)) == state.bag\n'
            '        and readable(call(owner.GetID, owner)) == state.bagSlot',
            '    return false',
        )])
        run("baganator-cold-pending-binding-fault", "baganator", cold, variant=lost, capture=fixture,
            fault="A temporary host redraw broke the stationary tooltip timeout")
    else:
        open_cases.append("Cold Baganator binding requires the captured host inventory")
    models = (corners, corner_settings, corner_settings_combat, cached_bank_routes, bank_events, skins,
              defense_routes, defense_workspace, *connected_settings_routes.values())
    success = all(case["detected_as_expected"] for case in cases) and (
        not exhaustive or all(graph["complete"] for graph in models))
    storage_counts = {}
    for host, finished in storage_routes.items():
        records = [row for start in finished.values() for row in start["records"]]
        storage_counts[host] = {"states": len(storage_states), "states_completed": sum(
            start["complete"] for start in finished.values()),
            "direct_checked": sum(row["kind"] == "direct" for row in records),
            "direct_total": len(storage_states) * len(storage_actions),
            "ordered_pairs_checked": sum(row["kind"] == "pair" for row in records),
            "ordered_pairs_total": len(storage_states) ** 2}
    return {"status": ("blocked" if open_cases else "passed") if success else "failed",
            "cases": cases, "host_versions": host_versions, "open_obligations": open_cases,
            "host_model_scope": "full" if exhaustive else "focused",
            "storage_route_models": storage_routes, "storage_route_coverage": storage_counts,
            "storage_settings_models": settings_routes, "tooltip_settings_models": tooltip_settings_routes,
            "connected_settings_models": connected_settings_routes,
            "baganator_corner_model": corners, "baganator_corner_settings_model": corner_settings,
            "baganator_corner_settings_combat_model": corner_settings_combat,
            "baganator_cached_bank_routes": cached_bank_routes, "baganator_bank_host_events": bank_events,
            "baganator_skin_routes": skins, "ring_settings_routes": ring_settings_routes,
            "baganator_defense_routes": defense_routes, "baganator_defense_workspace": defense_workspace,
            "player_verification": "The historical missing-tooltip trigger remains open."}


def host_performance(out, lua, runtime, inputs, capture):
    setup = host_replay_inputs(runtime, inputs, "hosts")
    if isinstance(setup, dict):
        return setup
    driver, fixture, evidence, env, hosts = setup
    cases = []
    scenarios = [(host, window, cache, None) for host in ("native", "baganator", "baganator-cached")
                 for window, cache in (("closed", "cached"), ("open", "cold"), ("combat", "invalidated"))]
    capture_env, hashes, open_obligations = {}, {}, []
    if capture:
        capture_env, hashes = captured_files(capture, {
            "BBL_CAPTURE_ACCOUNT": "account.lua", "BBL_CAPTURE_CHARACTER": "character.lua",
            "BBL_CAPTURE_SYNDICATOR": "syndicator.lua",
        })
        scenarios.extend(("baganator", window, "cached", "band-redraw-reentrant") for window in ("closed", "open"))
        scenarios.extend(("baganator", window, "cached", "band-pending-data") for window in ("closed", "combat"))
    else:
        open_obligations.extend((
            "The recycled Band of Mending row timings require the intact Protection capture",
            "The pending bag-binding timings require the intact Protection capture",
        ))
    workload_labels = {None: (None, "stationary-bracers"),
                       "band-redraw-reentrant": ("recycled-row", "baganator-recycled-row-settled"),
                       "band-pending-data": ("pending-bag-event", "baganator-pending-bag-event-settled")}
    for host, window, cache, control in scenarios:
        for fps in (20, 60, 144):
            workload, idle_label = workload_labels[control]
            name = f"{host}-{window}-{workload or cache}-{fps}"
            key = {"host": host, "window": window, "cache": cache, "fps": fps, "idle_seconds": 600, "control": control}
            ledger = out / f"{name}-frames.csv"
            case_env = {**env, "BBL_HOVER_HOST": host, "BBL_HOVER_WINDOW": window, "BBL_HOVER_CACHE": cache,
                        "BBL_HOVER_FRAME_LEDGER": str(ledger), "BBL_HOVER_CONTROL": control}
            if control:
                case_env.update(capture_env)
                key["capture"] = hashes
            result, output = run_once(out, name, [lua, driver, "check", fixture, "-", "-", str(fps), "600"],
                                      {**evidence, **key}, extra_env=case_env, files=(ledger,), timeout=240)
            log = output.read_text(encoding="utf-8")
            frames = []
            if ledger.is_file():
                with ledger.open(newline="", encoding="utf-8") as stream:
                    frames = list(DictReader(stream))
            peak = max((float(row["addon_ms"]) for row in frames), default=None)
            overruns = sum(float(row["addon_ms"]) > float(row["budget_ms"]) for row in frames)
            ordinary_overruns = sum(float(row["ordinary_ms"]) > float(row["ordinary_budget_ms"]) for row in frames)
            extra_allowances = sum(float(row["budget_ms"]) > float(row["ordinary_budget_ms"]) for row in frames)
            idle_passed = f"{idle_label}/{fps}fps" in log and result["exit"] == 0
            contention = "simultaneous hover, filter and inventory publication" in log
            event = re.search(r"^pending-bag-event-frame\t([0-9.]+)$", log, re.MULTILINE)
            binding_wait = re.search(r"^pending-bag-retry-wait-ms\t([0-9.]+)$", log, re.MULTILINE)
            if (result["exit"] or not idle_passed or peak is None or overruns or ordinary_overruns
                    or control == "band-redraw-reentrant" and extra_allowances
                    or control == "band-pending-data" and not (event and binding_wait)):
                status = "failed"
            elif window == "open" and not control and not contention:
                status = "blocked"
            else:
                status = "passed"
            cases.append({**key, "name": name, "status": status, "exit": result["exit"], "peak_ms": peak,
                          "over_budget_samples": overruns, "extra_allowance_samples": extra_allowances,
                          "ordinary_peak_ms": max((float(row["ordinary_ms"]) for row in frames), default=None),
                          "ordinary_over_budget_samples": ordinary_overruns, "frame_ledger": str(ledger),
                          "log": str(output),
                          "broad_event_frame_ms": float(event[1]) if event else None,
                          "bag_binding_retry_wait_ms": float(binding_wait[1]) if binding_wait else None,
                          "measured_active_frames": len(frames), "ten_minute_idle_passed": idle_passed,
                          "contention_exercised": contention})
    status = "failed" if any(case["status"] == "failed" for case in cases) else (
        "blocked" if open_obligations or any(case["status"] == "blocked" for case in cases) else "passed")
    return {"status": status, "host_versions": hosts, "cases": cases,
            "all_measured_frames_within_budget": all(not (case["over_budget_samples"] or case["ordinary_over_budget_samples"])
                                                    for case in cases),
            "qualification": "Behavior and timings are measured in the pinned offline hosts.",
            "open_window_contention_cases": sum(case["contention_exercised"] for case in cases),
            "recycled_row_cases": sum(case["control"] == "band-redraw-reentrant" for case in cases),
            "pending_bag_event_cases": sum(case["control"] == "band-pending-data" for case in cases),
            "open_obligations": open_obligations}


def adaptive_frame_report(rows, window):
    """Independently apply the allowance and ordinary limit to the host timeline."""
    cadence = previous_frame = None
    steady_frames, overloaded = 0, False
    entered_protection = False
    report = {"frames": len(rows), "extended_frames": 0, "spent_extended_frames": 0, "protected_active_frames": {},
              "extended_score_before_input_frames": 0,
              "whole_peak_ms": 0, "ordinary_peak_ms": 0, "allowance_peak_ms": 0, "ordinary_callback_peak_ms": 0,
              "whole_overruns": [], "ordinary_overruns": [], "policy_violations": []}
    tolerance = 0.000001
    for row in rows:
        at, whole, scoring, writing, allowance, eligible = (
            float(row[field]) for field in ("seconds", "addon_ms", "score_ms", "save_ms", "allowance_ms", "eligible_cap")
        )
        ordinary = 0.5 if row["combat"] == "1" or window == "closed" else 2
        if row["signal"] == "input":
            entered_protection = True
        elapsed = at - previous_frame if previous_frame is not None else 0
        previous_frame = at
        cap = ordinary
        protected = []
        if row["combat"] == "1":
            protected.append("combat")
        if row["viewport_pending"] == "1":
            protected.append("saved viewport")
        if row["mouse_held"] == "1" or float(row["input_age"]) < 0.15 - tolerance:
            protected.append("input")
        if float(row["prior_ms"]) >= ordinary - 0.08 - tolerance:
            protected.append("ordinary work already spent")
        if row["dispatch"] == "1":
            if overloaded:
                steady_frames = 0
            if cadence is not None and 0 < elapsed <= 0.040 + tolerance and elapsed <= cadence * 1.25 + tolerance:
                steady_frames += 1
            else:
                steady_frames = 0
            if row["combat"] == "1":
                steady_frames = 0
            if steady_frames < 3:
                protected.append("slow or uncertain cadence")
            if not protected:
                cap = max(ordinary, min(4, 320 * min(elapsed, cadence)))
            if elapsed > 0:
                sample = min(0.05, elapsed)
                cadence = 0.85 * cadence + 0.15 * sample if cadence else sample
            overloaded = whole > allowance + tolerance or whole - scoring - writing > ordinary + tolerance
        else:
            steady_frames = 0
        if row["work_pending"] == "1":
            for condition in protected:
                counts = report["protected_active_frames"]
                counts[condition] = counts.get(condition, 0) + 1
        if allowance > ordinary + tolerance:
            report["extended_frames"] += 1
            if whole > ordinary + tolerance and scoring + writing > tolerance:
                report["spent_extended_frames"] += 1
            if not entered_protection and scoring + writing > ordinary + tolerance:
                report["extended_score_before_input_frames"] += 1
        if allowance > cap + tolerance or eligible > cap + tolerance:
            report["policy_violations"].append({"at": at, "signal": row["signal"], "protected": protected,
                                                "permitted_ms": cap, "selected_ms": allowance, "eligible_ms": eligible})
        prior, dispatched = (float(row[field]) for field in ("prior_ms", "dispatch_frame_ms"))
        callbacks = float(row["ordinary_callback_ms"])
        if (abs(float(row["elapsed"]) - elapsed) > tolerance or float(row["ordinary_cap"]) != ordinary
            or allowance < ordinary - tolerance or min(scoring, writing, prior, dispatched, callbacks) < 0
            or whole + tolerance < max(scoring + writing + callbacks, dispatched)
            or row["dispatch"] == "1" and dispatched + tolerance < prior + scoring + writing + callbacks
            or row["dispatch"] == "0" and max(prior, dispatched, eligible) > tolerance
            or allowance <= ordinary + tolerance and scoring + writing + callbacks > tolerance):
            report["policy_violations"].append({"at": at, "signal": row["signal"], "invalid_accounting": True})
        if whole > allowance + tolerance:
            report["whole_overruns"].append((at, whole, allowance))
        ordinary_spent = whole - scoring - writing
        if ordinary_spent > ordinary + tolerance:
            report["ordinary_overruns"].append((at, ordinary_spent, ordinary))
        report["whole_peak_ms"] = max(report["whole_peak_ms"], whole)
        report["ordinary_peak_ms"] = max(report["ordinary_peak_ms"], ordinary_spent)
        report["allowance_peak_ms"] = max(report["allowance_peak_ms"], allowance)
        report["ordinary_callback_peak_ms"] = max(report["ordinary_callback_peak_ms"], callbacks)
    return report


def adaptive_performance(out, lua, runtime, inputs, capture):
    setup = host_replay_inputs(runtime, inputs, "adaptive")
    if isinstance(setup, dict):
        return setup
    if not capture:
        return {"status": "skipped" if os.getenv("GITHUB_ACTIONS") == "true" else "blocked",
                "open_obligations": ["The intact Protection capture is required for timing and partial restart."]}
    driver, fixture, evidence, env, host_versions = setup
    capture_env, hashes = captured_files(capture, {
        "BBL_CAPTURE_ACCOUNT": "account.lua", "BBL_CAPTURE_CHARACTER": "character.lua",
        "BBL_CAPTURE_SYNDICATOR": "syndicator.lua",
    })
    fixed = mutation_copy(runtime, out, "fixed-allowance", "ForeverGearRating.lua", [(
        "    timing.score, timing.save = 0, 0\n    local slow =",
        "    comparisonCap, timing.eligible = nil, nil\n    timing.score, timing.save = 0, 0\n    local slow =",
    )])
    cases, gains, reloads, viewports, first_advice, hover_priority = [], [], [], [], [], []
    seed_paths, viewport_seeds = {}, {}
    fault_name = "cached-table-in-comparison-allowance"
    badge_fault_name = "lose-visible-cold-badge"
    host_fault_name = "synchronous-saved-viewport-dispatch"
    host_fault = {"status": "blocked", "reason": "No partially completed Baganator seed with a saved viewport"}
    host_control_name = "saved-viewport-contention-control"
    host_control = dict(host_fault)
    witness_name = "baganator-pending-copy-witness"
    witness_failure_name = "recheck-identical-pending-copy"
    copy_witness = {"status": "blocked", "reason": host_fault["reason"]}
    copy_witness_fault = dict(copy_witness)
    planned = dict.fromkeys(
        (fault_name, badge_fault_name, host_control_name, host_fault_name, witness_name, witness_failure_name), "pending")
    for host in ("native", "baganator"):
        for fps in (20, 60, 144):
            for window in ("closed", "open"):
                for variant in ("fixed", "candidate"):
                    planned[f"{host}-{window}-{fps}-cold-{variant}"] = "pending"
            planned[f"{host}-closed-{fps}-protected-candidate"] = "pending"
            planned[f"{host}-{fps}-partial-reload"] = "pending"
        planned[f"{host}-60-partial-viewport"] = "pending"

    def checkpoint():
        dump(out / "progress.json", {"commit": inputs["commit"], "archive_sha256": inputs["package"], "capture": hashes,
                                      "client": inputs["client"], "replays": evidence["replays"], "scenarios": planned})

    for host in ("native", "baganator"):
        for condition in ("active", "left", "unclaimed"):
            planned[f"{host}-storage-hover-priority-{condition}"] = "pending"
    for variant in ("fixed", "candidate"):
        planned[f"baganator-open-60-first-advice-{variant}"] = "pending"
        for host in ("native", "baganator"):
            planned[f"{host}-60-first-advice-{variant}-reload"] = "pending"

    checkpoint()

    def get_advice_evidence(log):
        timing, writes = {}, []
        for line in log.splitlines():
            if line.startswith("adaptive-band visible_ms="):
                timing = dict(part.split("=", 1) for part in line.split()[1:])
            elif line.startswith("adaptive-advice-write "):
                writes.append(dict(part.split("=", 1) for part in line.split()[1:]))
        first = next((row["at_ms"] for row in writes if row["complete"] == "true"), None)
        times = [float(row["at_ms"]) for row in writes]
        valid = (first is not None and first == timing.get("first_complete_advice_ms")
                 and writes[-1]["at_ms"] == timing.get("last_advice_write_ms")
                 and len(writes) == int(timing.get("advice_writes", -1))
                 and times == sorted(times)
                 and times[-1] <= float(timing.get("advice_observed_until_ms", -1)))
        return timing, writes, valid

    def verify_partial_restart(name, host, fps, seed, package):
        if not seed:
            return {"name": name, "host": host, "fps": fps, "status": "blocked", "reason": "No verified seed"}
        case_env = {**env, **capture_env, "BBL_FOREVER_EXACT_HOST_PACKAGE": str(package),
                    "BBL_HOVER_HOST": host, "BBL_HOVER_WINDOW": "closed",
                    "BBL_HOVER_CONTROL": "band-workflow", "BBL_HOVER_FIRST_SAVED": "reload"}
        key = {**evidence, "capture": hashes, "host": host, "fps": fps, "seed": digest(seed),
               "policy_source": digest(package / "ForeverGearRating.lua")}
        result, output = run_once(out, name, [lua, driver, "check", fixture, seed, "-", str(fps), "1"], key,
                                  extra_env=case_env, timeout=240)
        log = output.read_text(encoding="utf-8")
        verified = (result["exit"] == 0 and f"first-draw counters\t{host}\t1\t1\t0\t1" in log
                    and "band-badge-first\tvisible\ttrue" in log and "band-repeated-scores\t0" in log)
        return {"name": name, "host": host, "fps": fps, "status": "passed" if verified else "failed",
                "exit": result["exit"], "seed": key["seed"], "log": str(output)}

    def measure(host, window, fps, mode, package, seed=None):
        variant = "fixed" if package == fixed else "candidate"
        name = f"{host}-{window}-{fps}-{mode}-{variant}"
        ledger = out / f"{name}-frames.csv"
        observe_idle = variant == "candidate" and window == "closed" and mode == "cold"
        case_env = {**env, **capture_env, "BBL_FOREVER_EXACT_HOST_PACKAGE": str(package),
                    "BBL_HOVER_HOST": host, "BBL_HOVER_WINDOW": window, "BBL_HOVER_CONTROL": "adaptive-band",
                    "BBL_HOVER_CACHE": "cold", "BBL_HOVER_TRACE": None, "BBL_HOVER_PAUSE_GC": None,
                    "BBL_ADAPTIVE_CASE": mode, "BBL_HOVER_FRAME_LEDGER": str(ledger), "BBL_ADAPTIVE_PROFILE": None,
                    "BBL_ADAPTIVE_IDLE": None, "BBL_HOVER_FIRST_SAVE_PATH": None, "BBL_ADAPTIVE_FIRST_ADVICE_PATH": None}
        if observe_idle:
            case_env["BBL_ADAPTIVE_IDLE"] = "1"
        if seed:
            case_env["BBL_HOVER_FIRST_SAVE_PATH"] = str(seed)
        key = {**evidence, "capture": hashes, "host": host, "window": window, "fps": fps, "mode": mode,
               "policy": variant, "policy_source": digest(package / "ForeverGearRating.lua"), "idle_check": observe_idle}
        result, output = run_once(out, name, [lua, driver, "check", fixture, "-", "-", str(fps), "600"],
                                  key, extra_env=case_env, files=(ledger, seed) if seed else (ledger,), timeout=240)
        log = output.read_text(encoding="utf-8")
        measurements, writes, complete = get_advice_evidence(log)
        rows = []
        if ledger.is_file():
            with ledger.open(newline="", encoding="utf-8") as stream:
                rows = list(DictReader(stream))
        frame_report = adaptive_frame_report(rows, window)
        case = {"name": name, "host": host, "window": window, "fps": fps, "mode": mode, "variant": variant,
                "exit": result["exit"], "timings": measurements, "advice_writes": writes, "frame_ledger": str(ledger), **frame_report,
                "idle_passed": (result["exit"] == 0 and f"adaptive-band-settled/{fps}fps" in log) if observe_idle else None,
                "signals": sorted({row["signal"] for row in rows if row["work_pending"] == "1"}),
                "dispatched_signals": sorted({row["signal"] for row in rows
                                               if row["work_pending"] == "1" and row["dispatch"] == "1"})}
        failures = []
        if case["exit"] or not case["frames"] or not measurements:
            failures.append("The replay did not record complete measurements")
        if not complete:
            failures.append("The first complete advice or subsequent writes were not independently recorded")
        if measurements and (measurements.get("badge_visual_ms", "-") == "-"
                             or measurements.get("badge_visual_glyph", "-") == "-"
                             or mode == "cold" and measurements.get("badge_visual_lost_frames") != "0"):
            failures.append("The actual badge artwork was missing or disappeared during the replay")
        if case["policy_violations"]:
            failures.append("The measured allowance or attribution disagreed with the frame oracle")
        scorer_wait = measurements.get("scorer_queue_ms", "-")
        if measurements and (scorer_wait == "-" or float(scorer_wait) < 0):
            failures.append("The first exact scorer did not record its worker queue wait")
        if variant == "fixed":
            if case["extended_frames"]:
                failures.append("The fixed comparison used an extended frame")
        else:
            if case["whole_overruns"]:
                failures.append("Whole-addon time exceeded the frame allowance")
            if case["ordinary_overruns"]:
                failures.append("Ordinary addon work exceeded its own limit")
            if case["idle_passed"] is False:
                failures.append("The ten-minute settled idle check did not pass")
            if bool(case["extended_frames"]) != (fps != 20) or (fps != 20 and not case["spent_extended_frames"]):
                failures.append("The cadence did not exercise the expected comparison allowance")
            if mode == "protected":
                if not {"input", "moving", "held", "slow", "combat"}.issubset(case["dispatched_signals"]):
                    failures.append("At least one protected signal missed active dispatch")
                if fps != 20 and not case["extended_score_before_input_frames"]:
                    failures.append("A protected input arrived before fresh scoring or persistence used the extended allowance")
        case["status"] = "failed" if failures else "passed"
        case["failures"] = failures
        cases.append(case)
        planned[name] = case["status"]
        checkpoint()
        return case

    for host in ("native", "baganator"):
        for fps in (20, 60, 144):
            for window in ("closed", "open"):
                seed = None
                if window == "closed":
                    seed = out / f"{host}-{fps}-partial.lua"
                elif fps == 60:
                    seed = out / f"{host}-{fps}-partial-viewport.lua"
                unchanged = measure(host, window, fps, "cold", fixed)
                candidate = measure(host, window, fps, "cold", runtime, seed)
                metrics = ("visible_ms", "badge_visual_ms", "badge_ms", "first_saved_ms", "last_saved_ms", "first_complete_advice_ms",
                           "last_advice_write_ms", "queue_ms", "scorer_queue_ms")
                gain = {metric: float(unchanged["timings"][metric]) - float(candidate["timings"][metric])
                        for metric in metrics if unchanged["timings"].get(metric, "-") != "-"
                        and candidate["timings"].get(metric, "-") != "-"}
                gains.append({"host": host, "fps": fps, "window": window, "fixed_minus_candidate_ms": gain})
                if seed and candidate["exit"] == 0 and candidate["timings"].get("unfinished") == "true" and seed.is_file():
                    if window == "closed":
                        seed_paths[host, fps] = seed
                    else:
                        viewport_seeds[host] = seed
            measure(host, "closed", fps, "protected", runtime)

    for host in ("native", "baganator"):
        for fps in (20, 60, 144):
            name = f"{host}-{fps}-partial-reload"
            seed = seed_paths.get((host, fps))
            reloads.append(verify_partial_restart(name, host, fps, seed, runtime))
            planned[name] = reloads[-1]["status"]
            checkpoint()

        name = f"{host}-60-partial-viewport"
        seed = viewport_seeds.get(host)
        if seed:
            installed = inherited_prepared_seed(f"{host}-open-60-cold-candidate", seed.name, inputs, hashes, "capture")
            baseline = None
            if installed:
                imported, baseline = repopulated_fixture(
                    out, lua, runtime, inputs, *installed, inputs["client"]["build"].rsplit(".", 1)[1])
                if baseline["generation"] == "matching-generation":
                    seed = imported
                else:
                    baseline = {**baseline, "warm_control": digest(seed)}
            case_env = {**env, **capture_env, "BBL_HOVER_HOST": host, "BBL_HOVER_WINDOW": "closed",
                        "BBL_ADAPTIVE_CASE": "partial-viewport", "BBL_HOVER_CONTROL": "adaptive-band",
                        "BBL_HOVER_CACHE": "cold", "BBL_ADAPTIVE_VIEWPORT_REPORT_ONLY": "1"}
            key = {**evidence, "capture": hashes, "host": host, "fps": 60, "seed": digest(seed), "viewport_only": True,
                   "reports_timing_separately": True, "prepared_baseline": baseline}
            result, output = run_once(out, name, [lua, driver, "check", fixture, seed, "-", "60", "1"], key,
                                      extra_env=case_env, timeout=240)
            log = output.read_text(encoding="utf-8")
            metrics = next((dict(part.split("=", 1) for part in line.split()[2:])
                            for line in log.splitlines() if line.startswith(f"adaptive-partial-viewport host={host} ")), {})
            behavior = result["exit"] == 0 and "adaptive-partial-viewport-behavior=passed" in log
            target = metrics.get("viewport_limit_met") == "true"
            ordinary = bool(metrics and int(metrics["over_2ms"]) == 0)
            case = {"host": host, "fps": 60, **metrics, "exit": result["exit"], "seed": digest(seed), "log": str(output),
                    "behavior_passed": behavior, "latency_within_target": target, "ordinary_frames_within_target": ordinary,
                    "status": "passed" if behavior and target and ordinary else "failed"}
            if host == "baganator":
                contention_env = {**case_env, "BBL_ADAPTIVE_CASE": "partial-viewport-contention"}
                contention_key = {**key, "host_open": "after saved viewport request"}
                overlap, overlap_log = run_once(out, host_control_name,
                    [lua, driver, "check", fixture, seed, "-", "60", "1"], contention_key,
                    extra_env=contention_env, timeout=240)
                overlap_ok = overlap["exit"] == 0 and "adaptive-partial-viewport-behavior=passed" in overlap_log.read_text(encoding="utf-8")
                host_control = {"status": "passed" if overlap_ok else "failed", "exit": overlap["exit"], "log": str(overlap_log)}
                nested = mutation_copy(runtime, out, host_fault_name, "AcquisitionHighlights.lua", [(
                    "    if ui:IsWindowRequested() and not ui.hasRenderedContent and rating:HasSavedViews() then return end\n",
                    "",
                )])
                fault_env = {**contention_env, "BBL_FOREVER_EXACT_HOST_PACKAGE": str(nested)}
                fault_key = {**contention_key, "fault": digest(nested / "AcquisitionHighlights.lua")}
                fault, output = run_once(out, host_fault_name, [lua, driver, "check", fixture, seed, "-", "60", "1"],
                                         fault_key, extra_env=fault_env, timeout=240)
                fault_log = output.read_text(encoding="utf-8")
                detected = bool(fault["exit"] and any(reason in fault_log for reason in (
                    "A synchronous host draw dispatched saved viewport work",
                    "A synchronous host draw validated inventory while the saved viewport was pending",
                )))
                host_fault = {"exit": fault["exit"], "detected": detected, "status": "passed" if detected else "failed"}
                witness_env = {**case_env, "BBL_ADAPTIVE_CASE": "partial-viewport-witness"}
                witness_key = {**key, "binding_witness": True}
                result, output = run_once(out, witness_name, [lua, driver, "check", fixture, seed, "-", "60", "1"],
                                          witness_key, extra_env=witness_env, timeout=240)
                match = re.search(r"^pending-band-native-witness\t(\d+)\t(\d+)$", output.read_text(encoding="utf-8"), re.M)
                draws, checks = map(int, match.groups()) if match else (0, 0)
                copy_witness = {"exit": result["exit"], "draws": draws, "native_lookups": checks,
                                "status": "passed" if result["exit"] == 0 and draws and checks == 0 else "failed"}

                reread = mutation_copy(runtime, out, witness_failure_name, "AcquisitionHighlights.lua", [(
                    "        return (expected.details == data or sameCopy) and expected.bag == bag and expected.slot == slot",
                    "        return expected.details == data and expected.bag == bag and expected.slot == slot",
                )])
                fault_env = {**witness_env, "BBL_FOREVER_EXACT_HOST_PACKAGE": str(reread)}
                fault_key = {**witness_key, "fault": digest(reread / "AcquisitionHighlights.lua")}
                record, output = run_once(out, witness_failure_name, [lua, driver, "check", fixture, seed, "-", "60", "1"],
                                          fault_key, extra_env=fault_env, timeout=240)
                observed = bool(record["exit"] and "A verified unchanged Baganator copy repeated its native slot lookup"
                                in output.read_text(encoding="utf-8"))
                copy_witness_fault = {"exit": record["exit"], "detected": observed,
                                      "status": "passed" if observed else "failed"}
        else:
            case = {"host": host, "fps": 60, "status": "blocked", "reason": "No partially completed seed with a saved viewport"}
        viewports.append(case)
        planned[name] = case["status"]
        if host == "baganator":
            planned[host_control_name] = host_control["status"]
            planned[host_fault_name] = host_fault["status"]
            planned[witness_name] = copy_witness["status"]
            planned[witness_failure_name] = copy_witness_fault["status"]
        checkpoint()

    unclaimed = mutation_copy(runtime, out, "unclaimed-storage-hover", "AcquisitionHighlights.lua", [(
        "        if hovered and hovered.itemId == itemId and rating:SameExactItemLink(itemId, link, hovered.link)\n",
        "        if false and hovered and hovered.itemId == itemId and rating:SameExactItemLink(itemId, link, hovered.link)\n",
    )])
    for host in ("native", "baganator"):
        for mode, package, fault in (("active", runtime, None), ("left", runtime, None),
                                      ("active", unclaimed, "The stationary exact hover fell behind other saved advice")):
            condition = "unclaimed" if fault else mode
            name = f"{host}-storage-hover-priority-{condition}"
            case_env = {**env, **capture_env, "BBL_FOREVER_EXACT_HOST_PACKAGE": str(package),
                        "BBL_HOVER_HOST": host, "BBL_HOVER_WINDOW": "open", "BBL_HOVER_CONTROL": "adaptive-band",
                        "BBL_HOVER_CACHE": "cold", "BBL_ADAPTIVE_CASE": f"hover-priority-{mode}"}
            key = {**evidence, "capture": hashes, "host": host, "mode": mode, "fault": fault,
                   "acquisition_source": digest(package / "AcquisitionHighlights.lua")}
            result, output = run_once(out, name, [lua, driver, "check", fixture, "-", "-", "60", "1"], key,
                                      extra_env=case_env, timeout=120)
            log = output.read_text(encoding="utf-8")
            diagnostic = f"hover-priority-first-owned\t{host}\t{mode}\t"
            observed = next((line for line in log.splitlines() if line.startswith(diagnostic)), None)
            verified = observed is not None and (bool(result["exit"]) and fault in log if fault else result["exit"] == 0)
            case = {"name": name, "host": host, "condition": condition, "status": "passed" if verified else "failed",
                    "exit": result["exit"], "fault": fault, "observation": observed, "log": str(output)}
            hover_priority.append(case)
            planned[name] = case["status"]
            checkpoint()

    for variant, package in (("fixed", fixed), ("candidate", runtime)):
        name = f"baganator-open-60-first-advice-{variant}"
        seed = out / f"{name}.lua"
        ledger = out / f"{name}-frames.csv"
        case_env = {**env, **capture_env, "BBL_FOREVER_EXACT_HOST_PACKAGE": str(package),
                    "BBL_HOVER_HOST": "baganator", "BBL_HOVER_WINDOW": "open", "BBL_HOVER_CONTROL": "adaptive-band",
                    "BBL_HOVER_CACHE": "cold", "BBL_ADAPTIVE_CASE": "cold", "BBL_HOVER_FRAME_LEDGER": str(ledger),
                    "BBL_HOVER_TRACE": None, "BBL_HOVER_PAUSE_GC": None, "BBL_ADAPTIVE_IDLE": None, "BBL_ADAPTIVE_PROFILE": None,
                    "BBL_HOVER_FIRST_SAVE_PATH": None, "BBL_ADAPTIVE_FIRST_ADVICE_PATH": str(seed)}
        key = {**evidence, "capture": hashes, "policy_source": digest(package / "ForeverGearRating.lua"),
               "host": "baganator", "fps": 60, "window": "open", "early_advice": True}
        result, output = run_once(out, name, [lua, driver, "check", fixture, "-", "-", "60", "1"], key,
                                  extra_env=case_env, files=(seed, ledger), timeout=240)
        timing, writes, complete = get_advice_evidence(output.read_text(encoding="utf-8"))
        verified = (result["exit"] == 0 and complete and seed.is_file()
                    and timing.get("advice_observed_settled") == "true")
        capture_case = {"name": name, "policy": variant, "status": "passed" if verified else "failed",
                        "exit": result["exit"], "log": str(output), "timings": timing, "writes": writes,
                        "seed": digest(seed) if verified else None}
        first_advice.append(capture_case)
        planned[name] = capture_case["status"]
        checkpoint()
        for host in ("native", "baganator"):
            name = f"{host}-60-first-advice-{variant}-reload"
            result = verify_partial_restart(name, host, 60, seed if verified else None, package)
            first_advice.append(result)
            planned[name] = result["status"]
            checkpoint()

    during_score = mutation_copy(runtime, out, fault_name, "ForeverGearRating.lua", [(
        "    local phaseStart = start and extendedComparison and phase and debugprofilestop()\n",
        "    local phaseStart = start and extendedComparison and phase and debugprofilestop()\n"
        "    if phaseStart and addon.UI.renderModel and not self.replayedSavedTable then\n"
        "        self.replayedSavedTable = true\n"
        "        addon.UI:RenderListModel(addon.UI.renderModel)\n"
        "    end\n",
    )])
    ledger = out / f"{fault_name}-frames.csv"
    fault_env = {**env, **capture_env, "BBL_FOREVER_EXACT_HOST_PACKAGE": str(during_score), "BBL_HOVER_HOST": "native",
                 "BBL_HOVER_WINDOW": "open", "BBL_HOVER_CONTROL": "adaptive-band", "BBL_ADAPTIVE_CASE": "cold",
                 "BBL_HOVER_CACHE": "cold", "BBL_HOVER_TRACE": None, "BBL_HOVER_PAUSE_GC": None,
                 "BBL_HOVER_FRAME_LEDGER": str(ledger), "BBL_ADAPTIVE_PROFILE": None, "BBL_ADAPTIVE_IDLE": None,
                 "BBL_HOVER_FIRST_SAVE_PATH": None, "BBL_ADAPTIVE_FIRST_ADVICE_PATH": None}
    fault_key = {**evidence, "capture": hashes, "fps": 60, "fault": digest(during_score / "ForeverGearRating.lua")}
    fault_run, fault_output = run_once(out, fault_name, [lua, driver, "check", fixture, "-", "-", "60", "1"],
                                       fault_key, extra_env=fault_env, files=(ledger,), timeout=240)
    fault_detected = bool(fault_run["exit"] and "The saved list projected rows inside an extended comparison phase"
                          in fault_output.read_text(encoding="utf-8") and ledger.is_file())
    planned[fault_name] = "passed" if fault_detected else "failed"
    checkpoint()
    hidden_badge = mutation_copy(runtime, out, badge_fault_name, "BadgeDiagnostics.lua", [(
        '        panel.summary.lastBadgeMs = math.max(panel.summary.lastBadgeMs or d.shownMs, d.shownMs)\n',
        '        panel.summary.lastBadgeMs = math.max(panel.summary.lastBadgeMs or d.shownMs, d.shownMs)\n'
        '        if mark.entry.itemId == 22334 and art.icon then\n'
        '            C_Timer.After(.1, function() art.icon:SetAlpha(0) end)\n'
        '        end\n',
    )])
    badge_ledger = out / f"{badge_fault_name}-frames.csv"
    badge_env = {**fault_env, "BBL_FOREVER_EXACT_HOST_PACKAGE": str(hidden_badge), "BBL_HOVER_FRAME_LEDGER": str(badge_ledger)}
    badge_key = {**evidence, "capture": hashes, "fps": 144, "fault": digest(hidden_badge / "BadgeDiagnostics.lua")}
    badge_run, badge_log = run_once(out, badge_fault_name, [lua, driver, "check", fixture, "-", "-", "144", "1"],
                                    badge_key, extra_env=badge_env, files=(badge_ledger,), timeout=240)
    badge_fault_detected = bool(badge_run["exit"] and badge_ledger.is_file() and
        "The visible Band badge disappeared during the unchanged cold replay" in badge_log.read_text(encoding="utf-8"))
    badge_control = {"status": "passed" if badge_fault_detected else "failed", "exit": badge_run["exit"],
                     "detected": badge_fault_detected, "frame_ledger": str(badge_ledger), "log": str(badge_log)}
    planned[badge_fault_name] = badge_control["status"]
    checkpoint()
    restart_checks = [*reloads, *viewports, *first_advice, *hover_priority,
                      host_control, host_fault, copy_witness, copy_witness_fault, badge_control]
    failed = not fault_detected or any(case["status"] == "failed" for case in [*cases, *restart_checks])
    blocked = any(case["status"] == "blocked" for case in restart_checks)
    return {"status": "failed" if failed else "blocked" if blocked else "passed", "host_versions": host_versions,
            "cases": cases, "comparison": gains, "partial_reloads": reloads, "partial_viewports": viewports,
            "first_complete_advice": first_advice, "hover_priority": hover_priority,
            "capture_sha256": hashes, "synchronous_host_control": host_control, "synchronous_host_fault": host_fault,
            "pending_host_copy": copy_witness, "pending_host_copy_fault": copy_witness_fault,
            "badge_visual_fault": badge_control,
            "cached_projection_fault": {"exit": fault_run["exit"], "detected": fault_detected, "frame_ledger": str(ledger)}}


def local_timing_disposition(check, report):
    """Classify separate assertions for the local installation decision."""
    assertions = []

    def record(case, name, category, passed):
        state = "incomplete" if passed is None else "passed" if passed else "failed"
        assertions.append({"case": case, "assertion": name, "category": category, "status": state})

    def complete_cohort(key, count):
        rows = report.get(key, [])
        record(check, f"{key} completed cases present ({len(rows)}/{count})", "evidence",
               True if len(rows) == count else None)
        return rows

    if check == "viewport":
        for row in complete_cohort("cases", 4):
            case = f"{row['spec']}/{row['slot_api']}"
            record(case, "Saved result and matching client storage API", "behavior",
                   None if "exit" not in row else row["exit"] == 0 and row.get("matched_slot_api"))
            record(case, "Measured viewport frame ledger", "evidence", True if row.get("measured_frames") else None)
            latency, peak = row.get("viewport_ms"), row.get("peak_ms")
            record(case, "Viewport within 100 ms", "threshold", None if latency is None else latency <= 100)
            record(case, "Every ordinary frame within 2 ms", "threshold",
                   None if peak is None else row.get("active_frames", 0) > 0 and row["over_budget_frames"] == 0)
        inherited = report.get("inherited", {})
        case = "inherited By Slot save"
        record(case, "Complete installed and candidate viewport and frame evidence", "evidence",
               True if inherited.get("complete") else None)
        for role, row in inherited.get("episodes", {}).items():
            record(case, f"{role.capitalize()} reproduced the matching saved table", "behavior",
                   None if row["exit"] == 124 else row["exit"] == 0)
        record(case, "Saved membership, order and scroll retained", "behavior", inherited.get("matches_saved_viewport"))
        stall = (inherited.get("installed_comparison") or {}).get("stalled")
        record(case, "No demonstrated wait for the useful table against the installed build", "behavior",
               None if stall is None else not stall)
        candidate = inherited.get("episodes", {}).get("candidate", {})
        for name, field, category, maximum in (
            ("Identical saved inputs performed zero repeated scoring", "repeat_scores", "behavior", 0),
            ("Inherited viewport within 100 ms", "viewport_ms", "threshold", 100),
            ("Inherited viewport ordinary frames within 2 ms", "peak_ms", "threshold", 2),
        ):
            value = candidate.get(field)
            record(case, name, category, None if value is None else value <= maximum)
    elif check == "hosts":
        for row in complete_cohort("cases", 39):
            case = row["name"]
            record(case, "Host replay completed and passed its player-path assertions", "behavior", row["exit"] == 0)
            record(case, "Measured frame ledger", "evidence", True if row["measured_active_frames"] else None)
            record(case, "Ten settled minutes with zero work", "behavior", row["ten_minute_idle_passed"])
            if row["window"] == "open" and not row.get("control"):
                record(case, "Hover, filter and inventory contention exercised", "evidence",
                       True if row["contention_exercised"] else None)
            if row.get("control") == "band-redraw-reentrant":
                record(case, "Recycled cached row uses ordinary allowance", "policy", row["extra_allowance_samples"] == 0)
            if row.get("control") == "band-pending-data":
                record(case, "Pending slot recovery and dispatch witnessed", "evidence",
                       True if row["broad_event_frame_ms"] is not None and row["bag_binding_retry_wait_ms"] is not None else None)
            record(case, "Whole-addon frames within selected allowance", "threshold",
                   None if row["peak_ms"] is None else row["over_budget_samples"] == 0)
            record(case, "Ordinary frames within the window or combat allowance", "threshold",
                   None if row["ordinary_peak_ms"] is None else row["ordinary_over_budget_samples"] == 0)
    elif check == "adaptive":
        numerical = ("Whole-addon time exceeded the frame allowance", "Ordinary addon work exceeded its own limit")
        cadence = "The cadence did not exercise the expected comparison allowance"
        cases = complete_cohort("cases", 30)
        extended_witnesses = {(row.get("host"), row.get("fps")) for row in cases
                              if row["variant"] == "candidate" and row.get("window") == "closed" and row["exit"] == 0
                              and row.get("spent_extended_frames") and not row["policy_violations"]}
        for row in cases:
            case, failures = row["name"], row.get("failures", [])
            record(case, "Complete replay and dynamic frame evidence", "evidence",
                   True if row["exit"] == 0 and row["frames"] and row["timings"] else None)
            record(case, "Independent scheduling and attribution oracle", "policy", not row["policy_violations"])
            for reason in failures:
                if reason in numerical:
                    continue
                if (reason == cadence and row.get("window") == "open" and row.get("fps") in (60, 144)
                        and row.get("extended_frames") and not row.get("spent_extended_frames")
                        and (row.get("host"), row.get("fps")) in extended_witnesses):
                    record(case, "The open replay finished without consuming its extension, verified in the closed replay",
                           "threshold", False)
                else:
                    record(case, reason, "required", False)
            if row["variant"] == "candidate":
                record(case, "Whole-addon frames within selected allowance", "threshold",
                       None if not row["frames"] else not row["whole_overruns"])
                record(case, "Ordinary frames within their limit", "threshold",
                       None if not row["frames"] else not row["ordinary_overruns"])
        for row in complete_cohort("partial_viewports", 2):
            case = f"{row['host']}/partial-viewport"
            if "viewport_ms" not in row:
                record(case, "Partial saved viewport replay completed", "evidence", None)
                continue
            record(case, "Matching saved rows and columns completed the replay", "behavior", row.get("behavior_passed"))
            record(case, "A saved viewport was restored", "behavior", row["viewport_ms"] != "-" and int(row.get("restored", 0)) > 0)
            record(case, "No repeated scoring for the saved viewport", "behavior", int(row["repeat_misses"]) == 0)
            record(case, "No synchronous host dispatch of saved work", "policy", int(row["nested_dispatches"]) == 0)
            record(case, "No synchronous host inventory validation while restoring the viewport", "policy",
                   None if "synchronous_inputs" not in row else int(row["synchronous_inputs"]) == 0)
            for name, field, category in (
                ("Partial saved viewport within 100 ms", "latency_within_target", "threshold"),
                ("Partial saved viewport frames within 2 ms", "ordinary_frames_within_target", "threshold"),
            ):
                record(case, name, category, row.get(field))
        for key in ("partial_reloads", "first_complete_advice", "hover_priority"):
            for row in complete_cohort(key, 6):
                record(row.get("name", key), "Expected behavior and fault controls", "required",
                       None if row["status"] == "blocked" else row["status"] == "passed")
        for key in ("synchronous_host_control", "synchronous_host_fault", "pending_host_copy", "pending_host_copy_fault",
                    "cached_projection_fault", "badge_visual_fault"):
            probe = report.get(key, {})
            detected = probe.get("detected") if key == "cached_projection_fault" else probe.get("status")
            record(key, "Required host or scheduling control", "required",
                   None if detected is None or detected == "blocked" else detected in (True, "passed"))
    else:
        raise ValueError(f"No local timing disposition for {check}")

    for obligation in report.get("open_obligations", ()):
        record(check, obligation, "evidence", None)
    blockers = [row for row in assertions if row["status"] == "failed" and row["category"] != "threshold"]
    incomplete = [row for row in assertions if row["status"] == "incomplete"]
    diagnostics = [row for row in assertions if row["status"] == "failed" and row["category"] == "threshold"]
    if report["status"] != "passed" and not (blockers or incomplete or diagnostics):
        record(check, "Strict result has an unexplained failure", "evidence", None)
        incomplete.append(assertions[-1])
    return {"status": "failed" if blockers else "blocked" if incomplete else "diagnostic" if diagnostics else "passed",
            "assertions": assertions, "blocking_assertions": blockers, "incomplete_assertions": incomplete,
            "numerical_diagnostics": diagnostics}


class TimingThresholdMiss(AssertionError):
    """A completed behavioral check exceeded a measured target."""


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("check", choices=("code", "controls", "transitions", "captures", "host-controls", "hosts",
                                          "viewport", "adaptive"))
    parser.add_argument("--lua", required=True)
    parser.add_argument("--lua-source", type=Path, default=os.getenv("BBL_LUA_515_ARCHIVE"))
    parser.add_argument("--archive", type=Path, default=os.getenv("BBL_FOREVER_REGRESSION_ARCHIVE"))
    parser.add_argument("--out", type=Path, default=os.getenv("BBL_FOREVER_REGRESSION_EVIDENCE"))
    parser.add_argument("--capture", type=Path, default=os.getenv("BBL_FOREVER_CAPTURED_WORKFLOWS"))
    parser.add_argument("--host-controls-scope", choices=("full", "focused", "ongoing"), default="full",
                        help="Run focused prerelease controls or publish the full host models separately")
    args = parser.parse_args()
    if args.host_controls_scope != "full" and args.check != "host-controls":
        parser.error("--host-controls-scope applies only to host-controls")
    commit = git("rev-parse", "HEAD").decode().strip()
    out = (args.out or ROOT / "build" / "forever-regression").resolve() / commit
    out.mkdir(parents=True, exist_ok=True)
    runtime, package = verified_package(out, commit, args.archive)
    lane = json.loads((ROOT / "docs/internal/forever-api-builds.json").read_text())["live"]
    inputs = {"commit": commit, "package": package["archive_sha256"], "client": lane,
              "runner_driver": digest(Path(__file__)), "stock_lua": digest(Path(args.lua)),
              "harness": digest(ROOT / "tests/lua_ui_harness.lua"),
              "bundled_fixtures": files_digest(ROOT, (path for path in (ROOT / "tests/fixtures").rglob("*")
                                                       if path.is_file()))}
    check = out / args.check
    check.mkdir(exist_ok=True)
    if args.check == "code":
        result = code(check, runtime, inputs, args.lua_source, package["toc_order"], args.lua, args.capture.resolve() if args.capture else None)
    elif args.check == "controls":
        result = player_controls(check, args.lua, runtime, inputs)
    elif args.check == "transitions":
        result = transitions(check, args.lua, runtime, inputs)
    elif args.check == "captures":
        capture = args.capture.resolve() if args.capture else None
        result = captured_workflows(check, args.lua, runtime, inputs, capture)
    elif args.check == "host-controls":
        result = host_controls(check, args.lua, runtime, inputs, args.capture.resolve() if args.capture else None,
                               exhaustive=args.host_controls_scope != "focused")
    elif args.check == "viewport":
        result = saved_viewport_performance(check, args.lua, runtime, inputs, args.capture.resolve() if args.capture else None)
    elif args.check == "adaptive":
        result = adaptive_performance(check, args.lua, runtime, inputs, args.capture.resolve() if args.capture else None)
    else:
        result = host_performance(check, args.lua, runtime, inputs, args.capture.resolve() if args.capture else None)
    if args.check in {"viewport", "hosts", "adaptive"}:
        result["local_prerelease"] = local_timing_disposition(args.check, result)
    report = check / ("coverage-report.json" if args.host_controls_scope == "ongoing" else "report.json")
    result |= {"inputs": inputs, "report": str(report)}
    dump(report, result)
    print(json.dumps({key: value for key, value in result.items() if key != "modules"}, sort_keys=True))
    return {"passed": 0, "failed": 1, "blocked": 2, "skipped": 3}[result["status"]]


if __name__ == "__main__":
    sys.exit(main())
