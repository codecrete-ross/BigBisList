# Forever Pre-Raid shortlist gaps

At level 60, 310 of 3,279 legal slot views had no qualifying item across 213 race, faction, specialization and purpose combinations. The replay uses all 28 supported specializations, the existing acquisition eligibility rules, and the displayed Modest-or-better floor (`tier.quality >= 1`). It applies no search, access, source or ownership filters.

Each row names every empty shortlist for that specialization and purpose. The third column applies to every eligible race and faction. The final column adds gaps for the indicated personas. An empty shortlist still has a Compare Slot view.

| Specialization | Purpose | Gaps for all personas | Additional gaps |
| --- | --- | --- | --- |
| Druid / Balance | Damage | Shoulder, Trinket, Idol | None |
| Druid / Feral dps | Damage | Idol | None |
| Druid / Feral tank | Survivability | Idol | None |
| Druid / Feral tank | Threat | Trinket, Idol | Waist (Night Elf/Alliance, Skyborne/Alliance) |
| Druid / Restoration | Sustain | Trinket, Idol | None |
| Druid / Restoration | Throughput | Trinket, Main Hand, Idol | None |
| Hunter / Beast mastery | Damage | Main Hand, Off Hand | None |
| Hunter / Marksmanship | Damage | Main Hand, Off Hand | None |
| Hunter / Survival | Damage | Main Hand, Off Hand | None |
| Mage / Arcane | Damage | Trinket | None |
| Mage / Fire | Damage | Trinket | None |
| Mage / Frost | Damage | Trinket | None |
| Paladin / Holy | Sustain | Trinket, Libram | None |
| Paladin / Holy | Throughput | Shoulder, Legs, Feet, Libram | Head (Undead/Horde) |
| Paladin / Protection | Survivability | Libram | Trinket (Dwarf/Alliance, Human/Alliance) |
| Paladin / Protection | Threat | Trinket, Libram | Head (Undead/Horde) |
| Paladin / Retribution | Damage | Libram | None |
| Priest / Discipline | Sustain | Trinket | None |
| Priest / Discipline | Throughput | Head, Trinket, Main Hand | None |
| Priest / Holy | Sustain | Trinket | None |
| Priest / Holy | Throughput | Trinket, Main Hand | None |
| Priest / Shadow | Damage | None | None |
| Rogue / Assassination | Damage | Off Hand | None |
| Rogue / Combat | Damage | Off Hand | None |
| Rogue / Subtlety | Damage | Off Hand | None |
| Shaman / Elemental | Damage | Trinket, Totem | None |
| Shaman / Enhancement | Damage | Totem | None |
| Shaman / Restoration | Sustain | Trinket, Totem | None |
| Shaman / Restoration | Throughput | Trinket, Main Hand, Totem | Head (Dwarf/Alliance) |
| Warlock / Affliction | Damage | Trinket | None |
| Warlock / Demonology | Damage | Trinket | None |
| Warlock / Destruction | Damage | Shoulder, Trinket | None |
| Warrior / Arms | Damage | None | None |
| Warrior / Fury | Damage | Off Hand | None |
| Warrior / Protection | Survivability | None | Trinket (Dwarf/Alliance, Gnome/Alliance, Human/Alliance, Night Elf/Alliance, Skyborne/Alliance) |
| Warrior / Protection | Threat | Trinket | Ring (Orc/Horde, Skyborne/Horde, Tauren/Horde, Troll/Horde, Undead/Horde) |

Run `lua tests/replay_forever_shortlist.lua` with Lua 5.1 from the repository root to reproduce the individual persona results and the totals. The same replay compares packed Head scores with the scorer for both purpose fill orders on Protection Paladin and Holy Priest.
