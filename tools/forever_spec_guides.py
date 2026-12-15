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


# Keep the complete reviewed texts for the guide. Only explicit greater-than
# chains imply an order. A tied group is one entry, even at the cutoff.
def compact_priority(name, purpose, text, caps):
    if purpose == "survival" and name != "Druid/Feral tank":
        last = "Shield stats" if name == "Paladin/Protection" else "Avoidance"
        return {"groups": [text.split(". ", 1)[0].replace("Defense to ", "Defense "), "Stamina", "Armor", last]}
    if purpose == "threat" and name == "Paladin/Protection":
        return {"groups": ["Hit and Expertise", "Spell Power and Crit"]}
    if purpose == "threat" and name == "Warrior/Protection":
        return {"ordered": True, "groups": ["Expertise 6.5% (dodge) and Hit 8%", "Crit, Haste and Attack Power"]}
    if name == "Warlock/Demonology":
        return {"groups": ["Spell Power and school bonuses before Crit for many builds", "Check pet and spell choice"]}
    if " > " not in text:
        return {"groups": [text]}
    chain = text.removeprefix("Raid-buffed attack scale: ").split(". ", 1)[0]
    groups = [group.replace(" = ", " + ") for group in chain.split(" > ")[:3]]
    groups = [group[0].upper() + group[1:] for group in groups]
    # Retain the context of each cap. Include caps below the cutoff separately.
    labels = {
        "skill": "Weapon Skill", "spell": "Spell Hit", "ranged": "Ranged Hit",
        "melee": "Hit", "expertise": "Expertise", "defense": "Defense",
    }
    extra = []
    for kind, target, *scope in caps:
        if scope and purpose not in scope:
            continue
        label = labels[kind]
        value = target.split()[0]
        if kind == "spell" and "poison" in target:
            label = "Poison Hit"
        if "ability" in target:
            label = "Ability Hit"
        if name == "Paladin/Retribution" and kind == "melee":
            label = "Melee Hit"
        compact = f"{label} {value}"
        if kind == "expertise":
            compact += " dodge / 14% front parry" if "parries" in target else " (dodge)"
        elif "Suppression" in target:
            compact += " gear with full Suppression"
        elif "talents" in target:
            compact += " gear with 5–6% talents"
        elif kind == "defense":
            compact += " vs. boss crits"
        for index, group in enumerate(groups):
            stat = group.lower()
            if kind in {"melee", "spell", "ranged"}:
                if "hit" not in stat or ("poison" in target) != ("poison" in stat):
                    continue
                if name == "Paladin/Retribution" and kind == "spell":
                    continue
            elif kind not in stat:
                continue
            groups[index] = compact
            break
        else:
            extra.append(compact)
    if name == "Hunter/Survival":
        extra.append("Weapon value varies with melee use")
    return {"ordered": True, "groups": groups, "extra": extra}


# These are short forms of the reviewed leveling rules above. Keep the
# milestone and talent conditions visible without ranking unrelated stats.
LEVELING_SUMMARIES = {
    "Druid/Balance": "School damage · Intellect and Spirit for recovery",
    "Druid/Feral dps": "Weapon DPS for forms · Bear at 10 · Cat at 20",
    "Druid/Feral tank": "Weapon DPS for Bear threat from 10 · Mana for shifting",
    "Druid/Restoration": "Healing and mana in dungeons · Spell Power for quests",
    "Hunter/Beast mastery": "Ranged weapon and Agility · Pet from 10",
    "Hunter/Marksmanship": "Ranged DPS and Agility · Supporting stats on melee weapons",
    "Hunter/Survival": "Ranged damage · Both weapons for a mixed rotation",
    "Mage/Arcane": "Wand and mana early · School damage as casting takes over",
    "Mage/Fire": "Wand and mana early · Fire damage as casting takes over",
    "Mage/Frost": "Wand and mana early · Frost damage and mana for longer pulls",
    "Paladin/Holy": "Healing and mana in groups · Damage for quests",
    "Paladin/Protection": "Shield for survival · Balance threat and mana",
    "Paladin/Retribution": "Command favors slow weapons · Righteousness can favor speed and Spell Power",
    "Priest/Discipline": "Wand solo · Intellect, Spirit and Healing Power in groups",
    "Priest/Holy": "Wand solo · Healing Power and mana recovery in groups",
    "Priest/Shadow": "Wand DPS early · Shadow damage and mana as casting takes over",
    "Rogue/Assassination": "Weapon damage and talent-compatible weapons",
    "Rogue/Combat": "Weapon DPS and weapon types that match your talents",
    "Rogue/Subtlety": "Weapon damage · Main hand suited to opener and talents",
    "Shaman/Elemental": "Weapon early · Spell damage and mana for casting",
    "Shaman/Restoration": "Healing and mana recovery in groups · Spell Power solo",
    "Warlock/Affliction": "Wand early · Shadow damage, mana and Spirit for Life Tap",
    "Warlock/Demonology": "Match spell damage, health and mana to your pet · Spirit for Life Tap",
    "Warlock/Destruction": "Wand early · School damage, mana and Spirit for Life Tap",
    "Warrior/Arms": "Two-handed weapon damage and Stamina for steady pulls",
    "Warrior/Fury": "Weapon DPS · Recheck weapons and Hit for dual wield at 20",
    "Warrior/Protection": "Weapon damage for rage and threat · Shield and defenses for hard pulls",
}


def leveling_panel(name, key, text, published):
    if key == "default":
        if not published:
            text = LEVELING_SUMMARIES.get(name, text)
        elif text == ("Keep weapon damage current and account for imbue and mana costs. "
                      "The leveling talent path adds damage and mana conversions over time."):
            text = "Weapon damage and imbue costs · Talents add damage and mana conversions"
    return {"groups": [text]}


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
        caps = ROGUE_CAPS if name.startswith("Rogue/") else CAPS.get(name, [])
        milestones = {str(level): text for level, text in LEVELING_MILESTONES.get(name, {}).items()}
        guides[name] = {
            "panel": {
                "leveling": {key: leveling_panel(name, key, text, leveling.get("priority"))
                             for key, text in (level_rules | milestones).items()},
                "pre_raid": {key: compact_priority(name, key, text, caps)
                             for key, text in pre_raid.items() if role != "tank" or key != "default"},
            },
            "leveling": level_rules,
            "pre_raid": pre_raid,
            "caps": [list(cap) for cap in caps],
            "leveling_milestones": milestones,
            "checkpoints": profile["leveling_checkpoints"],
            "leveling_context": review["class_leveling_guides"][name.split("/")[0].lower()]["priority"],
            "leveling_context_source": review["class_leveling_guides"][name.split("/")[0].lower()]["url"],
            "pre_raid_context": purpose["qualification"],
            "leveling_source": {key: leveling[key] for key in ("url", "author", "revision")},
            "pre_raid_source": {key: endgame[key] for key in ("url", "author", "revision")},
        }
    return guides
