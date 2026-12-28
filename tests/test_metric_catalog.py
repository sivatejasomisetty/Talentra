from copy import deepcopy

import pytest

from scripts.scorecard import compare_catalog


def test_compare_catalog_distinguishes_proxy_and_scope_differences():
    plan = dict(id="11", roles="Recruiter; Company", name="Old open jobs", formula="Older / open",
                section="Hiring", group="Operational", priority="First", state="Model",
                source="Jobs", rule="Age over 30 days")
    sample = dict(plan, id=11, roles=["Recruiter", "Company"])
    assert compare_catalog([plan], [sample]) == []
    for key in ("name", "formula"):
        proxy = dict(sample, **{key: "New definition"})
        assert compare_catalog([plan], [proxy]) == [(plan, proxy)]
    for key in ("roles", "rule", "source", "id", "state", "priority", "group", "section"):
        changed = deepcopy(sample)
        changed[key] = "Unexpected"
        with pytest.raises(ValueError, match="metric 11"):
            compare_catalog([plan], [changed])
    with pytest.raises(ValueError, match="count"):
        compare_catalog([plan], [])
