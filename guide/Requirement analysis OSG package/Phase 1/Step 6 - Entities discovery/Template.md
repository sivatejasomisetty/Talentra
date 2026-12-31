# Step 6 — Entities Discovery

## The graph
| Requirements, features and workflows | Entity catalogue | Attributes | Relationships | Lifecycle/source/sensitivity | Gaps |
|---|---|---|---|---|---|
| FR/FEA/WF IDs | ENT IDs + definition/owner | ATT IDs + meaning | REL IDs + evidence | entity evidence | GAP IDs |

## How to fill it
Extract business nouns from requirements, features and workflows. Merge synonyms and separate entities from attributes. Include history, audit trail, configuration and reference data when supported. Do not invent keys, cardinality or physical schema design. Every workflow step must read or write a named entity, or be recorded as a gap.

## 1. Document details
| Field | Value |
|---|---|
| Project | [Name] |
| Source requirement document | [File/version/date] |
| Supporting inputs | [Steps 1–5 outputs] |
| Prepared by | [Name/model and run] |
| Reviewed by | [Name/date or NOT REVIEWED] |
| Version | [Version/date] |

## 2. Entity catalogue
| Entity ID | Entity | Business definition | Owner | Data source | Sensitivity | Lifecycle/states | Evidence | Status | Gap |
|---|---|---|---|---|---|---|---|---|---|
| ENT-01 | [Name] | [Meaning] | [Owner/NOT STATED] | [Source] | [Level/NOT STATED] | [States/NOT STATED] | [Location] | [Status] | [Question/NONE] |

## 3. Attributes
| Entity ID | Attribute ID | Attribute | Meaning | Type/format | Required? | Allowed values/example | Evidence |
|---|---|---|---|---|---|---|---|
| ENT-01 | ATT-01 | [Name] | [Meaning] | [Only if stated] | [Only if stated] | [Only if stated] | [Location] |

## 4. Relationships
| Relationship ID | From entity | Relationship | To entity | Cardinality/optionality | Evidence | Status | Gap |
|---|---|---|---|---|---|---|---|
| REL-01 | [ENT-01] | [Meaning] | [ENT-02] | [Only if stated] | [Location] | [Status] | [Question/NONE] |

## 5. Workflow and feature traceability
| Entity ID | Feature IDs | Workflow IDs | Rule IDs | Source/lifecycle evidence |
|---|---|---|---|---|
| [ENT-01] | [FEA IDs] | [WF IDs] | [BR IDs/NONE] | [Evidence/NOT STATED] |

## 6. Gaps and version history
| Gap ID | Affected item | Missing/conflicting detail | Question | Owner/status |
|---|---|---|---|---|
| GAP-01 | [ID] | [Issue] | [Question] | [Owner/OPEN] |

| Version | Date | Change | Items affected | Changed by |
|---|---|---|---|---|
| 1.0 | [Date] | First version | [IDs/count] | [Name] |

