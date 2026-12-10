"""Compile player-facing guidance from the reviewed Forever stat records."""
from tools.project import dataset_json


# These rules summarize the reviewed leveling playstyles and checkpoints.
# The leveling ratings do not establish a published total order of stats.
LEVELING_RULES = {
    "Druid/Balance": "Fit spell damage to the spells you cast and keep enough Intellect and Spirit for recovery.",
    "Druid/Feral dps": "Keep weapon DPS current for form damage. Bear becomes available at 10 and Cat at 20.",
    "Druid/Feral tank": "Keep weapon DPS current for Bear threat from Level 10 and retain mana for shifting.",
    "Druid/Restoration": "Use healing power and mana stats in dungeons. Spell power also helps while questing.",
    "Hunter/Beast mastery": "Keep your ranged weapon current and favor Agility. Your pet changes the solo rotation from Level 10.",
    "Hunter/Marksmanship": "Favor ranged weapon DPS and Agility. Use melee slots for supporting stats.",
    "Hunter/Survival": "Keep ranged damage viable and consider both weapons when your rotation includes melee attacks.",
    "Mage/Arcane": "Favor wand damage and mana recovery early. Add spell damage for your active schools as casting takes over.",
    "Mage/Fire": "Favor wand damage and mana recovery early. Add Fire damage as Fire spells take over.",
    "Mage/Frost": "Favor wand damage and mana recovery early. Choose Frost damage for sustained casting and mana for longer pulls.",
    "Paladin/Holy": "Use healing power and mana for dungeon healing. Keep a damage setup for questing.",
    "Paladin/Protection": "Use a shield for survival and keep threat and mana in balance for the pulls you take.",
    "Paladin/Retribution": "Keep weapon damage current. Command benefits from a slow weapon. Righteousness can favor a fast weapon and Spell Power.",
    "Priest/Discipline": "Keep your wand current while soloing. Use Intellect and Spirit with healing power in groups.",
    "Priest/Holy": "Use a wand to conserve mana while soloing. In groups, match healing power and mana recovery to the pull.",
    "Priest/Shadow": "Keep wand DPS current early, then favor Shadow damage and mana as the rotation shifts toward spells.",
    "Rogue/Assassination": "Choose weapons that fit your active talents and keep their damage current.",
    "Rogue/Combat": "Keep weapon DPS current and match weapon types to your talents.",
    "Rogue/Subtlety": "Keep weapon damage current and fit the main hand to your opener and active talents.",
    "Shaman/Elemental": "Use a current weapon early. Value spell damage and mana when the rotation relies on spells.",
    "Shaman/Enhancement": "Keep weapon damage current and account for imbue and mana costs.",
    "Shaman/Restoration": "Build around healing power and mana recovery in groups. Spell power also helps soloing.",
    "Warlock/Affliction": "Keep a wand current early. Balance Shadow damage and mana with Spirit for Life Tap.",
    "Warlock/Demonology": "Balance spell damage, health and mana around your pet and chosen spells. Spirit supports Life Tap.",
    "Warlock/Destruction": "Keep a wand current early and match school damage to your casts. Balance mana with Spirit for Life Tap.",
    "Warrior/Arms": "Keep two-handed weapon damage current and retain enough Stamina for continuous pulls.",
    "Warrior/Fury": "Keep weapon DPS current. Reassess weapon and hit needs when dual wield becomes available at 20.",
    "Warrior/Protection": "Keep weapon damage current for rage and threat. Use a shield and defensive gear for hard pulls.",
}


# Caps are the targets named in each published stat review or the reviewed
# tanking reference. The display distinguishes gear requirements from the
# general totals exposed by the client's character panel.
CAPS = {
    "Druid/Balance": [("spell", "17% spell hit against raid bosses")],
    "Druid/Feral dps": [("melee", "8% melee hit"), ("expertise", "6.5% Expertise against dodges")],
    "Druid/Feral tank": [("defense", "440 Defense against boss crits", "survival")],
    "Hunter/Beast mastery": [("ranged", "8% ranged hit")],
    "Hunter/Marksmanship": [("ranged", "8% ranged hit")],
    "Mage/Arcane": [("spell", "17% spell hit against raid bosses")],
    "Mage/Fire": [("spell", "17% spell hit against raid bosses")],
    "Mage/Frost": [("spell", "11–12% spell hit from gear with 5–6% from talents")],
    "Paladin/Protection": [("defense", "440 Defense against level 63 boss crits", "survival")],
    "Paladin/Retribution": [("melee", "8% melee hit"), ("spell", "17% spell hit"),
                          ("expertise", "6.5% Expertise against dodges or 14% against front parries")],
    "Priest/Shadow": [("spell", "17% spell hit against raid bosses")],
    "Shaman/Elemental": [("spell", "17% spell hit against raid bosses")],
    "Shaman/Enhancement": [("melee", "8% melee ability hit"), ("expertise", "6.5% Expertise against dodges")],
    "Warlock/Affliction": [("spell", "12% spell hit from gear with full Suppression")],
    "Warlock/Destruction": [("spell", "12% spell hit from gear with full Suppression")],
    "Warrior/Arms": [("melee", "8% melee hit"), ("expertise", "6.5% Expertise against dodges")],
    "Warrior/Fury": [("melee", "9% melee hit in the published Fury setup"), ("skill", "305 weapon skill")],
    "Warrior/Protection": [("defense", "440 Defense against level 63 boss crits", "survival"),
                           ("melee", "8% melee hit", "threat"),
                           ("expertise", "6.5% Expertise against dodges", "threat")],
}

ROGUE_CAPS = [("melee", "8% melee ability hit"), ("expertise", "6.5% Expertise against dodges"),
              ("skill", "308 weapon skill"), ("spell", "17% poison hit")]

LEVELING_MILESTONES = {
    "Druid/Feral dps": {1: "Keep your weapon current before Bear. Form gear becomes applicable with Bear at 10 and Cat at 20.",
                       10: "Use weapon DPS for Bear damage and retain mana to shift. Cat becomes available at 20."},
    "Druid/Feral tank": {1: "Keep your weapon current. Bear form becomes available at 10."},
    "Hunter/Beast mastery": {1: "Keep your ranged weapon current before the pet quest at Level 10."},
    "Warrior/Fury": {1: "Keep weapon damage current until dual wield at 20.",
                     10: "Keep weapon damage current until dual wield at 20."},
}


def compile_spec_guides() -> dict:
    review = dataset_json("forever", "stat_advice_review")
    purposes = dataset_json("forever", "purpose_review")["profiles"]
    if LEVELING_RULES.keys() != review["profiles"].keys() or purposes.keys() != LEVELING_RULES.keys():
        raise ValueError("The stat guidance must cover the reviewed Forever roster")
    guides = {}
    for name, profile in review["profiles"].items():
        leveling, endgame = profile["leveling_priority"]["wowhead"], profile["priority"]["wowhead"]
        purpose = purposes[name]
        role = purpose["role"]
        rule = leveling.get("priority") or LEVELING_RULES[name]
        pre_raid = {"default": endgame["priority"]}
        level_rules = {"default": rule}
        if role == "tank":
            cap = purpose.get("defense_reference", {}).get("skill")
            pre_raid.update({
                "survival": {
                    "Druid/Feral tank": "Stamina > Defense to 440 > Armor > Agility > avoidance > excess Defense",
                    "Paladin/Protection": f"Defense to {cap} for raid crit protection. Stamina, Armor and shield stats for mitigation",
                    "Warrior/Protection": f"Defense to {cap} for raid crit protection. Stamina, Armor and avoidance for mitigation",
                }[name],
                "threat": {
                    "Druid/Feral tank": "Expertise > Hit > Crit > Haste > Feral skill > Weapon DPS",
                    "Paladin/Protection": "Hit and Expertise for reliable attacks. Spell Power and Crit for threat",
                    "Warrior/Protection": "Expertise to 6.5% and Hit to 8%, then Crit, Haste and Attack Power",
                }[name],
            })
            level_rules.update({
                "survival": "Use Stamina, Armor and Agility for Bear survival." if name == "Druid/Feral tank"
                else "Use a shield. Favor Stamina and Armor for hard physical pulls.",
                "threat": {
                    "Druid/Feral tank": "Keep weapon DPS current for Bear threat once Bear form is available at 10.",
                    "Paladin/Protection": "Use Strength and weapon damage for melee threat. Spell Power helps spell-heavy pulls.",
                    "Warrior/Protection": "Keep weapon damage current for rage and threat. Reliable hits matter against higher-level enemies.",
                }[name],
            })
        elif role == "healer":
            level_rules.update({"sustained": "Use Intellect and mana recovery for sustained healing.",
                                "throughput": "Use healing power for stronger casts during short, demanding pulls."})
        guides[name] = {
            "leveling": level_rules,
            "pre_raid": pre_raid,
            "caps": [list(cap) for cap in (ROGUE_CAPS if name.startswith("Rogue/") else CAPS.get(name, []))],
            "leveling_milestones": {str(level): text for level, text in LEVELING_MILESTONES.get(name, {}).items()},
            "checkpoints": profile["leveling_checkpoints"],
            "leveling_context": review["class_leveling_guides"][name.split("/")[0].lower()]["priority"],
            "leveling_context_source": review["class_leveling_guides"][name.split("/")[0].lower()]["url"],
            "pre_raid_context": purpose["qualification"],
            "leveling_source": {key: leveling[key] for key in ("url", "author", "revision")},
            "pre_raid_source": {key: endgame[key] for key in ("url", "author", "revision")},
        }
    return guides
