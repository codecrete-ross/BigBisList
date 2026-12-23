"""Verify an outgoing plan brief offline. Delivery does not imply design approval."""

import argparse
import hashlib
import json
from pathlib import Path
import re

from tools.forever_handoffs import owner


def _digest(content):
    return hashlib.sha256(content).hexdigest()


def _check_pages(path, approved):
    # The private Pages export keeps linked specifications in approval order.
    pages = json.loads(path.read_bytes())
    sections = []
    identifiers = set()
    count = 0
    for page in pages:
        if page["page_id"] in identifiers or not page["blocks"]:
            raise ValueError("Duplicate or empty page in approval snapshot")
        identifiers.add(page["page_id"])
        blocks = [block["markdown"] for block in page["blocks"]]
        sections.append("\n\n".join(["# " + page["title"], *blocks]))
        count += len(blocks)
    if set(re.findall(r"\]\(page:(page_[a-zA-Z0-9_-]+)\)", approved)) - identifiers:
        raise ValueError("A linked specification is missing from the approval snapshot")
    if "\n\n".join(sections) + "\n" != approved:
        raise ValueError("First approved document differs from the complete Pages snapshot")
    return count


def check(request, documents, *, pages=None, references=(), plan=None, delivered_to=None):
    """Check exact bytes before dispatch. After registration also verify the returned chat."""
    prompt = request.read_bytes()
    if not documents:
        raise ValueError("Supply the complete approved brief")
    record = {"prompt_sha256": _digest(prompt), "documents": [], "references": [],
              "plan": plan, "recipient": delivered_to}
    for index, path in enumerate(documents):
        data = path.read_bytes()
        if not data.strip() or data not in prompt:
            raise ValueError(f"Missing verbatim document {index + 1}")
        if index == 0 and pages is not None:
            record["blocks"] = _check_pages(pages, data.decode("utf-8"))
        record["documents"].append(_digest(data))
    for path in references:
        path = path.absolute()
        if not path.is_file():
            raise FileNotFoundError(path)
        data = path.read_bytes()
        if not data or str(path.parent).encode() not in prompt or path.name.encode() not in prompt:
            raise ValueError("Every reference needs readable content and a location in the brief")
        record["references"].append(_digest(data))
    if (plan is None) != (delivered_to is None) or (plan is not None and owner(plan) != delivered_to):
        raise ValueError("Provide the plan and its registered recipient together")
    return record


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("request", type=Path, help="Private exact prompt text, including the instructions")
    parser.add_argument("documents", type=Path, nargs="+", help="Verbatim archive followed by any addenda")
    parser.add_argument("--pages", type=Path, help="Original Pages snapshot for the first document")
    parser.add_argument("--reference", type=Path, action="append", default=[], dest="references")
    parser.add_argument("--plan", help="After registration, plan number in the approved-plan index")
    parser.add_argument("--delivered-to", help="Actual threadId returned by the dispatch tool")
    try:
        receipt = check(**vars(parser.parse_args()))
    except (KeyError, OSError, TypeError, ValueError) as exc:
        parser.error(str(exc))
    print(json.dumps(receipt, sort_keys=True))


if __name__ == "__main__":
    main()
