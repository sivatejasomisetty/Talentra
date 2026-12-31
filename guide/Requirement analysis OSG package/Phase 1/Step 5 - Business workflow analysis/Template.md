# Step 5 — Business workflow analysis

## The graph
| Business goal | Trigger | Actor-owned steps | Decisions/exceptions | Output/end state | Feature coverage | Gaps |
|---|---|---|---|---|---|---|
| BRQ ID | start event | ordered WF steps | branches/failures | result | must-have FEA IDs | GAP IDs |

## How to fill it
Record one action per ordered step. Include cancellation, refund, retry and timeout paths when they apply. Link each must-have feature to a workflow or record the missing coverage as a gap.

## 1. Document details
| Field | Value |
|---|---|
| Project | [Name] |
| Source requirement document | [File/version/date] |
| Supporting inputs | [Steps 1–4 versions] |
| Prepared by | [Name/model and run] |
| Reviewed by | [Name/date or NOT REVIEWED] |
| Version | [Version/date] |

## 2. Workflow register
| Workflow ID | Name | Business goal | Trigger | Start condition | End state | Primary actor | Evidence/source | Status | Open question |
|---|---|---|---|---|---|---|---|---|---|
| WF-01 | [Name] | [Outcome] | [Event] | [Condition] | [Result] | [ACT/PER ID] | [Location] | [Status] | [Question/NONE] |

## 3. Must-have feature coverage
| Must-have feature ID | Workflow ID(s) | Step ID(s) | Evidence/source | Gap if not covered |
|---|---|---|---|---|
| [FEA-01] | [WF-01/NONE] | [WF-01.1/NONE] | [Location] | [GAP ID/question/NONE] |

## 4. Workflow steps
| Workflow ID | Step/order | Actor | One action | Feature/support | Input/data | Decision and branches | Exception/recovery | Result/state | Evidence |
|---|---|---|---|---|---|---|---|---|---|
| WF-01 | WF-01.1 | [ACT/PER ID] | [One action] | [FEA ID/Manual/NOT STATED] | [Input] | [Condition/paths] | [Failure path/NOT STATED] | [Result] | [Location] |

## 5. State and hand-off register
| Workflow ID | Business object | From state | Event/actor | To state | Rule/condition | Evidence | Gap |
|---|---|---|---|---|---|---|---|
| [WF-01] | [Object/ENT ID] | [State] | [Event/actor] | [State] | [BR ID/condition] | [Location] | [GAP/NONE] |

## 6. Gaps and version history
| Gap ID | Workflow/step | Missing decision or exception | Question | Owner/status |
|---|---|---|---|---|
| GAP-01 | [WF-01/WF-01.1] | [Issue] | [Question] | [Owner/OPEN] |

| Version | Date | Change | Items affected | Changed by |
|---|---|---|---|---|
| 1.0 | [Date] | First version | [IDs/count] | [Name] |

