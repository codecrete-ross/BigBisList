"""Compare authored sections only after source intake, keeping the exact reviewed item universe."""
from collections import Counter, defaultdict
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import sys

from tools import forever_raid_guides as raid
from tools import forever_guide_sources as guides
from tools import forever_enhancement_catalog as enhancements
from tools.forever_discovery import save
from tools.forever_published_bis import source_errors
from tools.forever_published_gear import digest
from tools.project import load_json

# These keys also name Git objects and must survive cross-platform replay.
RAID, PRE, ENHANCE = (path.as_posix() for path in (raid.SNAPSHOT, guides.SNAPSHOT, enhancements.SNAPSHOT))
NOTES = {
    PRE: "Updated Pre-Raid guide recommendations and their sources.",
    RAID: "Updated Tier 1 guide rankings, outfits or acquisition details.",
    ENHANCE: "Updated enchant and consumable recommendations.",
}


def supporting_link(link):
    # Profession and reputation IDs support the source audit. Neither type
    # supplies a grant. Requirements, names, costs and actual grant links
    # remain part of the published comparison.
    if isinstance(link, dict):
        return link.get("kind") in ("skill", "faction")
    return isinstance(link, list) and len(link) == 3 and link[0] in ("skill", "faction")


def normalized(value):
    if isinstance(value, list):
        return [normalized(v) for v in value]
    if isinstance(value, dict):
        result = {}
        for k, v in value.items():
            if k in {"digest", "article_digest", "text_digest", "acquisition_digest",
                     "revision", "review", "capture", "body", "source_content_digest"}:
                continue
            if k == "links" and isinstance(v, list):
                v = [link for link in v if not supporting_link(link)]
                if not v:
                    continue
            result[k] = normalized(v)
        return result
    return " ".join(value.split()) if isinstance(value, str) else value


def visible(page):
    # Preserve authored list order. Section checksums and capture dates do not
    # describe a recommendation. Enhancement sections contain actual rows.
    keys = ("claims", "outfits", "gap") if "claims" in page else ("sections",)
    return normalized({k: page.get(k) for k in keys})


def pages(path, doc):
    if path == RAID:
        for publishers in doc["profiles"].values():
            yield from publishers.values()
    else:
        yield from doc["guides" if path == ENHANCE else "sources"]


def semantic(path, doc):
    return {(p["profile"], p["publisher"]): visible(p) for p in pages(path, doc)}


def hold(page, reason, section=None):
    return dict(profile=page["profile"], publisher=page["publisher"], section=section,
                reason=reason, retry="next collection after a complete matching observation")


def key(row):
    return row.get("section", ""), row["kind"], row["slot"], row.get("outfit")


def identity(row):
    # A rank, condition or order may change without changing this identity.
    return digest([row.get(k) for k in ("item", "identity", "link", "item_url", "url", "bonuses",
                  "suffix", "suffix_name", "phase", "slot", "token", "publisher", "name")])


def group(rows):
    grouped = defaultdict(list)
    for row in rows:
        grouped[key(row)].append(row)
    return grouped


def candidate_page(prior, observed, held):
    if (not observed or observed.get("unavailable") or not observed.get("revision")
            or any(prior.get(k) != observed.get(k) for k in ("profile", "publisher", "url"))):
        held.append(hold(prior, "missing or mismatched publisher capture"))
        return False
    if visible(prior) == visible(observed):
        return False
    if observed.get("gap") or prior.get("gap") or not observed.get("claims"):
        held.append(hold(prior, "publisher gap or removal requires review"))
        return False
    return True


# Source dates are English even on non-English qualification hosts.
MONTHS = {name: i for i, name in enumerate("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split(), 1)}


def revision_time(page, section=None):
    """Compare only revisions from the same publisher, at its own precision."""
    stamp = page.get("revision")
    if section is not None:
        stamp = page.get("section_revisions", {}).get(section_name(section), stamp)
    if not isinstance(stamp, str):
        return None
    try:
        if page["publisher"] == "Wowhead":
            value = datetime.fromisoformat(stamp)
            return value.astimezone(timezone.utc) if value.tzinfo else None
        if page["publisher"] == "Icy Veins":
            parts = re.fullmatch(r"([A-Z][a-z]{2}) (\d{1,2}), (\d{4}) - (\d{1,2}):(\d{2}) (AM|PM)", stamp)
            if parts and 1 <= int(parts[4]) <= 12:
                hour = int(parts[4]) % 12 + (12 if parts[6] == "PM" else 0)
                return datetime(int(parts[3]), MONTHS[parts[1]], int(parts[2]), hour, int(parts[5]))
        if page["publisher"] == "Method":
            parts = re.fullmatch(r"(\d{1,2})(?:st|nd|rd|th)? ([A-Z][a-z]{2}), (\d{4})", stamp)
            if parts:
                return datetime(int(parts[3]), MONTHS[parts[2]], int(parts[1]))
    except (KeyError, ValueError, OverflowError):
        return None
    return None


def section_name(section):
    return "/".join("" if part is None else str(part) for part in section)


def revision_problem(prior, observed, section=None):
    before = revision_time(prior, section)
    if before is None:
        return "unrecognized baseline revision"
    current = revision_time(observed, section)
    if current is None:
        return "unrecognized publisher revision"
    if current < before:
        return "older publisher revision"
    return None


def merged_revisions(prior, observed, accepted):
    """Carry the actual capture of each edit, including a previously merged edit."""
    revisions = dict(prior.get("section_revisions", {}))
    incoming = observed.get("section_revisions", {})
    for section in accepted:
        name = section_name(section)
        revision = incoming.get(name, observed["revision"])
        if revision == prior["revision"]:
            revisions.pop(name, None)
        else:
            revisions[name] = revision
    return revisions


def merge_sections(prior, observed, held, *, tier):
    previous, incoming = group(prior["claims"]), group(observed["claims"])
    old_sets, new_sets = prior.get("outfits",[]), observed.get("outfits",[])
    changed_sets = normalized(old_sets) != normalized(new_sets)
    # Number is the foreign key on each physical slot. Renames or reordering
    # are independent of grades, but cannot orphan or reassign a claim.
    valid_sets = not changed_sets or tier and (sorted(o["number"] for o in old_sets) == sorted(o["number"] for o in new_sets)
                  and len(set(o["number"] for o in new_sets)) == len(new_sets)
                  and all(isinstance(o.get("name"),str) and o["name"].strip()
                          and not set("|\r\n") & set(o["name"]) for o in new_sets)
                  and all({k:v for k,v in o.items() if k!="name"} in
                          [{k:v for k,v in old.items() if k!="name"} for old in old_sets] for o in new_sets))
    if changed_sets and not valid_sets:
        held.append(hold(prior, "ambiguous outfit references or planner change"))
    accepted = {}
    problems = {s: revision_problem(prior, observed, s) for s in set(previous) | set(incoming)}
    if changed_sets and (issue := revision_problem(prior, observed)):
        held.append(hold(prior, issue + " for outfit names"))
        valid_sets = False
    for section in dict.fromkeys([*previous, *incoming]):
        before, after = previous[section], incoming[section]
        if normalized(before) == normalized(after):
            continue
        if section[-1] is not None and changed_sets and not valid_sets:
            continue
        # Slots can be rearranged within an outfit (not across classes,
        # publishers, phases, variants, or named sets).
        if (Counter(map(identity, before)) != Counter(map(identity, after))
                or Counter(tuple(r["positions"]) for r in before) != Counter(tuple(r["positions"]) for r in after)):
            held.append(hold(prior, "changed identity, missing piece or ambiguous removal", section))
            continue
        if not all(type(r.get("order")) is int and r["order"] > 0 and isinstance(r.get("grade"), str) and r["grade"].strip()
                   and not any(ch in r["grade"] for ch in "|\r\n") for r in after):
            held.append(hold(prior, "invalid rank or order", section))
            continue
        if problems[section]:
            held.append(hold(prior, problems[section], section))
            continue
        if tier and observed.get("sections", {}).get("/".join(str(v or "") for v in section)) != digest(after):
            held.append(hold(prior, "section does not match intake", section))
            continue
        if not tier:
            # Pre-Raid claim IDs include the page-wide ordinal. Place the
            # newly ordered claims in the old section's slots so partial
            # updates cannot collide with a retained section or outfit.
            after = [dict(row, order=slot["order"]) for slot, row in zip(before, after, strict=True)]
            if normalized(before) == normalized(after):
                continue
        accepted[section] = iter(after)
    blocked = {s[-1] for s in problems if s[-1] is not None and s not in accepted
               and normalized(previous[s]) != normalized(incoming[s])}
    if blocked:
        # A numbered outfit can remain linked even if its name did not change.
        accepted = {s: rows for s, rows in accepted.items() if s[-1] not in blocked}
    if changed_sets and blocked:
        # An outfit number belongs to this capture. Never relabel the old
        # pieces when only part of the numbered collection passed intake.
        valid_sets = False
        accepted = {s: rows for s, rows in accepted.items() if s[-1] is None}
    rows = [next(accepted[key(r)]) if key(r) in accepted else r for r in prior["claims"]]
    if not accepted and not (changed_sets and valid_sets):
        return prior
    page = {**prior, "claims": rows}
    if changed_sets and valid_sets:
        page["outfits"] = new_sets
    # Preserve the provenance of held sections. Never replace the original
    # page with a partial capture or attach a new revision to a stale claim.
    if (rows == observed["claims"] and page.get("outfits",[]) == new_sets
            and not any(problems.values()) and not revision_problem(prior, observed)):
        revisions = dict(observed.get("section_revisions", {}))
        for field in ("author", "revision", "body", "capture", "article_digest", "sections"):
            if field in observed:
                page[field] = observed[field]
    else:
        revisions = merged_revisions(prior, observed, accepted)
    if revisions:
        page["section_revisions"] = revisions
    else:
        page.pop("section_revisions", None)
    return page


def merge_raid(before, observed, root):
    held, profiles = [], {}
    for profile, publishers in before["profiles"].items():
        profiles[profile] = dict(publishers)
        for publisher, page in publishers.items():
            candidate = observed["profiles"].get(profile, {}).get(publisher)
            if not candidate_page(page, candidate, held):
                continue
            # Intake includes raw names and some ambiguous links removed by
            # the pinned client projection. Do not manufacture another export.
            rows = []
            for raw in candidate["claims"]:
                item = before["items"].get(str(raw["item"]))
                row = dict(raw)
                name = row.pop("name", None)
                if name and (not item or name.casefold().replace("’", "'") != item["name"].casefold().replace("’", "'")):
                    held.append(hold(page, "client identity mismatch", row["section"]))
                    continue
                if item and item["slot"] == "Two Hand" and row["slot"] == "Main Hand":
                    row["slot"] = "Two Hand"
                rows.append(row)
            # Check the raw source manifest before removing the display name.
            raw_sections = raid.section_manifest(candidate)
            if any(candidate.get("sections", {}).get(k) != v for k, v in raw_sections.items()):
                held.append(hold(page, "stale section manifest"))
                continue
            current = dict(candidate, claims=rows)
            current["sections"] = raid.section_manifest(current)
            merged = merge_sections(page, current, held, tier=True)
            if merged is page:
                continue
            merged["sections"] = {**page["sections"], **raid.section_manifest(merged)}
            merged["review"] = digest({k: v for k, v in merged.items() if k != "review"})
            profiles[profile][publisher] = merged
    result = dict(before, profiles=profiles)
    raid.compile_guides(result, root)
    return result, held


def merge_pre(before, observed, root):
    candidates = {(p["profile"], p["publisher"]): p for p in observed["sources"]}
    sources, held = [], []
    for page in before["sources"]:
        current = candidates.get((page["profile"], page["publisher"]))
        if candidate_page(page, current, held):
            if page["publisher"] != guides.PUBLISHED_GUIDE:
                held.append(hold(page, "publisher has no independent Pre-Raid projection"))
            else:
                page = merge_sections(page, current, held, tier=False)
        sources.append(page)
    result = dict(before, sources=sources)
    errors = source_errors(result, load_json(root / guides.REVIEW), root)
    if errors:
        raise ValueError(errors[0])
    return result, held


def merge_enhancements(before, observed, root):
    candidates = {(p["profile"], p["publisher"]): p for p in observed["guides"]}
    held, result = [], dict(before, guides=list(before["guides"]))
    catalog = load_json(root / enhancements.CANONICAL)
    review = load_json(root / enhancements.REVIEW)
    facts = load_json(root / enhancements.FACTS)
    roster = load_json(root / enhancements.MANIFEST)["enhancement_guide_sources"]
    for i, page in enumerate(before["guides"]):
        current = candidates.get((page["profile"], page["publisher"]))
        if not current or current.get("url") != page["url"] or not current.get("source_content_digest"):
            held.append(hold(page, "missing enhancement capture"))
            continue
        if visible(page) == visible(current):
            continue
        if issue := revision_problem(page, current):
            held.append(hold(page, issue))
            continue
        result["guides"][i] = current
        try:
            after = enhancements.compile_catalog(result, facts, review, roster)
            if enhancements.verify_catalog(after, roster) or any(after[k] != catalog[k] for k in (
                    "unresolved_claims", "unresolved_routes", "enchants", "consumables", "rules")):
                raise ValueError("unknown enhancement, route or effect")
            for kind in ("enchants", "consumables"):
                for profile, rows in catalog["profiles"].items():
                    if Counter(r["id"] for r in rows[kind]) != Counter(r["id"] for r in after["profiles"][profile][kind]):
                        raise ValueError("ambiguous enhancement addition or removal")
            if after["profiles"] == catalog["profiles"]:
                result["guides"][i] = page
            else:
                catalog = after
        except (TypeError, KeyError, ValueError, IndexError) as exc:
            result["guides"][i] = page
            held.append(hold(page, str(exc)))
    return result, held


def publication_input(path, current, before, after, held):
    """Reapply the qualified delta. Development-only pages cannot replace published sections."""
    def indexed(document):
        return {(p["profile"],p["publisher"]):p for p in pages(path, document)}
    old, new = indexed(before), indexed(after)
    for page_key, page in indexed(current).items():
        prior, target = old.get(page_key), new.get(page_key)
        if not prior or not target or visible(prior) == visible(target) or visible(target) == visible(page):
            continue
        if not page.get("url") or not (page["url"] == prior["url"] == target["url"]):
            held.append(hold(page,"changed source URL on main"))
            continue
        if path == ENHANCE:
            if issue := revision_problem(page, target):
                held.append(hold(page, issue))
                continue
            if visible(page) != visible(prior):
                held.append(hold(page,"enhancement section advanced on main"))
                continue
            page.clear()
            page.update(target)
            continue
        old_groups, new_groups, live_groups = (group(p["claims"]) for p in (prior,target,page))
        edits = {}
        for section in set(old_groups) | set(new_groups):
            first, last = normalized(old_groups[section]), normalized(new_groups[section])
            if first == last or normalized(live_groups[section]) == last:
                continue
            if normalized(live_groups[section]) != first or len(first) != len(last):
                held.append(hold(page,"section advanced on main",section))
                continue
            edits[section] = iter(new_groups[section])
        sets = page.get("outfits", [])
        renamed = normalized(prior.get("outfits", [])) != normalized(target.get("outfits", []))
        blocked = {s[-1] for s in set(live_groups) | set(new_groups)
                   if s[-1] is not None and s not in edits and normalized(live_groups[s]) != normalized(new_groups[s])}
        if any(s[-1] in blocked for s in edits):
            held.append(hold(page, "linked outfit piece advanced on main"))
            edits = {s: values for s, values in edits.items() if s[-1] not in blocked}
        linked = any(s[-1] is not None for s in edits)
        if renamed or linked:
            other_names = normalized(sets) not in (normalized(prior.get("outfits", [])),
                                                  normalized(target.get("outfits", [])))
            other_pieces = renamed and any(
                s[-1] is not None and s not in edits and normalized(live_groups[s]) != normalized(new_groups[s])
                for s in set(live_groups) | set(new_groups))
            if other_names or other_pieces:
                held.append(hold(page, "outfit references advanced on main"))
                edits = {s: values for s, values in edits.items() if s[-1] is None}
            elif renamed:
                sets = target["outfits"]
        rows = [next(edits[key(r)]) if key(r) in edits else r for r in page["claims"]]
        if not edits and sets == page.get("outfits",[]):
            continue
        incoming = dict(target,claims=rows,outfits=sets)
        if rows != target["claims"] or sets != target.get("outfits",[]):
            # Resolve provenance before the section validator. Its held rows
            # must keep their main revision, even if another edit passes.
            incoming = dict(page,claims=rows,outfits=sets,
                            section_revisions=merged_revisions(page,target,edits))
        if path == RAID:
            incoming["sections"] = raid.section_manifest(incoming)
        merged = merge_sections(page,incoming,held,tier=path==RAID)
        if merged is page:
            continue
        if path == RAID:
            merged["sections"] = {**page["sections"], **raid.section_manifest(merged)}
            merged["review"] = digest({k:v for k,v in merged.items() if k!="review"})
        page.clear()
        page.update(merged)
    return current


def stage(root, state, run, stages, base):
    """Freeze this attempt's observed inputs before the collector checks the destination."""
    changes, retained = {}, {}
    for path, name, source, merge in (
        (PRE, "guides", state / "guide-candidate.json", merge_pre),
        (RAID, "raid_guides", run / "raid-candidate.json", merge_raid),
        (ENHANCE, "enhancements", state / "cache/enhancements/enhancement-candidate.json", merge_enhancements),
    ):
        report = stages.get(name)
        if not report or report.get("failed") or not report.get("changed"):
            continue
        if path == PRE and (report.get("source_commit") != base or report.get("coverage_error")):
            retained[path] = ["guide coverage or base mismatch"]
            continue
        try:
            before = load_json(root / path)
            after, retained[path] = merge(before, load_json(source), root)
            if semantic(path, before) != semantic(path, after):
                changes[path] = after
        except (OSError, TypeError, ValueError, KeyError, IndexError) as exc:
            retained[path] = [{"reason": str(exc), "retry": "next collection"}]
    # A repeated projection in the same attempt must invalidate the
    # prior delta even if this pass has no qualified changes.
    path = run / "guide-delta.json"
    replacement = {"base": base, "inputs": changes}
    if path.exists():
        previous = load_json(path)
        if previous != replacement:
            save(run / "superseded" / (digest(previous) + ".json"), previous)
    if changes or path.exists():
        save(path, replacement)
    return {"inputs": sorted(changes), "held": retained}


def read_delta(run, base):
    path = run / "guide-delta.json"
    if not path.exists():
        return {}
    doc = load_json(path)
    if doc["base"] != base or doc["inputs"].keys() - NOTES.keys():
        raise ValueError("Guide candidate needs a repin")
    return doc["inputs"]


def apply(worktree, changes, log):
    from tools import forever_weekly as weekly
    for name, value in changes.items():
        if name not in NOTES:
            raise ValueError("Unexpected guide input")
        if name == RAID:
            body = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
            (worktree / name).write_text(body.replace('},{"','},\n{"') + "\n",encoding="utf8")
        else:
            save(worktree / name, value)
    if ENHANCE in changes:
        for args in ((), ("--check",)):
            weekly.command(worktree, sys.executable, "-B", "-m", "tools.forever_enhancement_catalog", *args, log=log)
    if PRE in changes:
        weekly.command(worktree, sys.executable, "-B", "-m", "tools.forever_guide_routes", "--write", log=log)
