# Step 4 — Non-functional requirement discovery

## The graph
| Source and volumes | Quality areas | Metric + numeric target | Test method | Scope | Gaps |
|---|---|---|---|---|---|
| evidence | performance/security/etc. | value + unit | measurement | module/feature/system | GAP IDs |

## How to fill it
Preserve exact values, units and conditions. Derive targets only from supplied evidence and mark derivations INFERRED. Give every NFR a test method; if target or method is missing, write NOT STATED and add a gap.

## 1. Document details
| Field | Value |
|---|---|
| Project | [Name] |
| Source requirement document | [File/version/date] |
| Supporting inputs | [Steps 1–3 versions] |
| Prepared by | [Name/model and run] |
| Reviewed by | [Name/date or NOT REVIEWED] |
| Version | [Version/date] |

## 2. NFR register
| NFR ID | Quality area | Requirement | Metric | Numeric target/unit | How measured/test method | Conditions/load | Applies to | Evidence/source | Status | Open question |
|---|---|---|---|---|---|---|---|---|---|---|
| NFR-01 | [Area] | [The system shall…] | [Metric] | [Exact target/unit/NOT STATED] | [Method] | [Conditions/NOT STATED] | [Module/feature/system] | [Location] | [Status] | [Question/NONE] |

## 3. Coverage review
| Area | Questions reviewed | Source evidence | Missing decisions/gaps |
|---|---|---|---|
| Performance and capacity | [Latency, concurrency, volume, growth] | [Locations/items] | [GAP IDs/NONE] |
| Availability and recovery | [Uptime, backup, restore, recovery] | [Locations/items] | [GAP IDs/NONE] |
| Security and privacy | [Identity, access, encryption, audit, threats] | [Locations/items] | [GAP IDs/NONE] |
| Compliance and residency | [Laws, retention, consent, location] | [Locations/items] | [GAP IDs/NONE] |
| Usability and accessibility | [Devices, accessibility, languages, errors] | [Locations/items] | [GAP IDs/NONE] |
| Integration and operations | [Interfaces, support, monitoring] | [Locations/items] | [GAP IDs/NONE] |

## 4. Conflicts and verification
| NFR ID | Conflict/assumption | Evidence | Verification method | Gap/question |
|---|---|---|---|---|
| [NFR-01] | [Issue/none] | [Location] | [Test/inspection/analysis] | [Question/NONE] |

## 5. Version history
| Version | Date | Change | Items affected | Changed by |
|---|---|---|---|---|
| 1.0 | [Date] | First version | [IDs/count] | [Name] |

