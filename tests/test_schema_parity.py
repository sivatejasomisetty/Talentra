import json
from unittest.mock import MagicMock

import pytest

from benchmarks.schema_parity import MAP, check_catalog


def test_catalog_checks_types_row_security_and_ordered_pairs():
    model = json.loads(MAP.read_text(encoding="utf8"))
    data = {
        name: [name, "v" if name in model["views"] else "r", model["rls"].get(name), columns, []]
        for name, columns in model["tables"].items()
    }
    for child, *link in model["links"]:
        data[child][-1].append(link)
    db = MagicMock()
    db.execute.return_value = data.values()
    version = model["version"]
    ledger = data["public.tal_schema_migration"][3]
    ledger[0][1] = "character varying(20)"
    ledger[-1][1] = "timestamp with time zone"
    check_catalog(db, version)
    if version == "V031":
        check_catalog(db, "V030")
    with pytest.raises(ValueError, match="different migrations"):
        check_catalog(db, "V000")
    table = data["recruitment.application"]
    table[2] = None
    with pytest.raises(ValueError, match="security"):
        check_catalog(db, version)
    table[2] = "enabled"
    fields = next(local for _, _, local, _ in table[-1] if len(local) == 2)
    fields.reverse()
    with pytest.raises(ValueError, match="Foreign keys"):
        check_catalog(db, version)
    fields.reverse()
    table[3][0][2] = True
    with pytest.raises(ValueError, match="Column definitions"):
        check_catalog(db, version)
    table[3][0][2] = False
    del data["profile.candidate_contact"]
    with pytest.raises(ValueError, match="Missing relation"):
        check_catalog(db, version)
