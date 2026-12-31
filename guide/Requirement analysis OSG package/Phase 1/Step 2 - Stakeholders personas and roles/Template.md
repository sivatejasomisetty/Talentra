# Step 2 — Stakeholders, personas and roles

## The graph
| Source requirement | Stakeholders | Actors | Personas | Roles and permissions | Requirement coverage | Gaps |
|---|---|---|---|---|---|---|
| Requirement IDs | STK IDs | ACT IDs | PER IDs | ROL IDs + permission rows | requirement → ACT ID | GAP IDs |

## How to fill it
Use the source requirement document. Replace every bracket, cite each item, assign the next ID, and mark STATED, INFERRED or CONFLICTING. Record NOT STATED values as gaps; do not invent access rights or persona traits.

## 1. Document details
| Field | Value |
|---|---|
| Project | [Project name] |
| Source requirement document | [File, version/date] |
| Supporting inputs | [Step 1 output/version] |
| Prepared by | [Name/model and run] |
| Reviewed by | [Name/date or NOT REVIEWED] |
| Version | [Version/date] |

## 2. Stakeholder register
| ID | Stakeholder/group | Interest/outcome | Influence/decision responsibility | Evidence/source | Status | Open question |
|---|---|---|---|---|---|---|
| STK-01 | [Name/group] | [Outcome] | [Decision/influence] | [Location] | [Status] | [Question/NONE] |

## 3. Actor and user register
| ID | Actor | Actor type | Stakeholder link | Goal | Context and frequency | Evidence/source | Status | Open question |
|---|---|---|---|---|---|---|---|---|
| ACT-01 | [Actor] | [Person/External system/Scheduled job] | [STK-01/NOT STATED] | [Goal] | [Context/frequency] | [Location] | [Status] | [Question/NONE] |

## 4. Persona cards
Create one card per distinct human user type; do not create personas for systems or jobs.
| Field | Detail |
|---|---|
| Persona ID and name | [PER-01 — label] |
| Actor/stakeholder links | [ACT-01; STK-01] |
| Responsibilities and tasks | [Source-backed details] |
| Goals | [What they need to accomplish] |
| Context and frequency | [Stated details or NOT STATED] |
| Needs/pain points | [Source-backed or NOT STATED] |
| Evidence/source | [Locations] |
| Status and inference note | [STATED/INFERRED/CONFLICTING; explain] |

## 5. Role and permission matrix
| Role ID | Role | Actor/persona | Feature/capability | Permission | Evidence/source | Status | Open question |
|---|---|---|---|---|---|---|---|
| ROL-01 | [Role] | [ACT/PER ID] | [FEA ID/capability] | [Stated permission] | [Location] | [Status] | [Question/NONE] |

## 6. Requirement-to-actor coverage
| Requirement ID | Requirement summary | Actor ID(s) | Source evidence | Gap/question if no actor |
|---|---|---|---|---|
| [REQ-01] | [Requirement] | [ACT-01/NOT STATED] | [Location] | [Question/NONE] |

## 7. Gaps and version history
| Gap ID | Missing/conflicting decision | Affected IDs | Question | Owner/status |
|---|---|---|---|---|
| GAP-01 | [Issue] | [IDs] | [Question] | [Owner/OPEN] |

| Version | Date | Change | Items affected | Changed by |
|---|---|---|---|---|
| 1.0 | [Date] | First version | [IDs/count] | [Name] |

