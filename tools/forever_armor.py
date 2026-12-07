"""Body armor recommendations are separate from equipment proficiency."""

TANK_ARMOR = {
    "slots": ["Head", "Shoulder", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet"],
    "specs": {
        "Druid/Feral tank": [[1, "Leather"]],
        "Paladin/Protection": [[1, "Mail"], [40, "Plate"]],
        "Warrior/Protection": [[1, "Mail"], [40, "Plate"]],
    },
}


def recommended_armor(class_name: str, spec: str, level: int, slot: str) -> str | None:
    if slot in TANK_ARMOR["slots"]:
        for minimum, armor in reversed(TANK_ARMOR["specs"].get(f"{class_name}/{spec}", ())):
            if level >= minimum:
                return armor
    return None


def armor_recommended(item: dict, class_name: str, spec: str, level: int, slot: str) -> bool:
    armor = recommended_armor(class_name, spec, level, slot)
    return armor is None or item.get("armor_type") == armor
