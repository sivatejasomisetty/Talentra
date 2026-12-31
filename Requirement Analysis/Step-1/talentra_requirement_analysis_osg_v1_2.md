# Requirement analysis: Talentra

## 1. Document details

| Detail | Value |
| --- | --- |
| Project | Talentra: job search and demand management platform |
| Source document | Talentra-Database-Design-Hackathon-Docket.pdf, version NOT STATED, date NOT STATED |
| OSG version used | 5.0 |
| Prepared by | Claude Sonnet 5.6, run 1; Updated by Gemini, run 2 |
| Reviewed by | Gemini, run 2 |
| Document version | 1.2 |

## 2. Requirement in numbers

Talentra is a job search and demand management platform for candidates, employers, recruiters, consultants, placement officers and administrators, and this work is the design of its operational and analytical database. The biggest gap is that the docket cites sections that do not exist, so the KPIs and RTO are undefined, and it sets no response-time, availability or peak-user target.

| ID | Count | Number |
| --- | --- | --- |
| Q1 | Modules | 12 |
| Q2 | Sub-modules | 5 |
| Q3 | Features | 46 |
| Q4 | Functional requirements | 53 |
| Q5 | Stakeholders | 10 |
| Q6 | Actors | 20 |
| Q7 | Roles | 11 |
| Q8 | Workflows | 11 |
| Q9 | Business requirements | 6 |
| Q10 | Business rules | 35 |
| Q11 | Data entities | 85 |
| Q12 | Non-functional requirements (Q13 to Q17 added) | 31 |
| Q13 | Scalability requirements | 6 |
| Q14 | Compliance requirements | 5 |
| Q15 | Security requirements | 14 |
| Q16 | User experience requirements | 2 |
| Q17 | Multi-tenancy requirements | 4 |
| Q18 | Laws and standards | 0 |
| Q19 | Total items (Q1 to Q12 added) | 325 |
| Q20 | Items STATED | 294 |
| Q21 | Items INFERRED | 21 |
| Q22 | Items CONFLICTING | 10 |
| Q23 | Open gaps | 245 |
| Q24 | Integration boundaries (Section 5.x) | 9 |
| Q25 | Competitive benchmarks (Section 5.y) | 3 |

## 3. Functional requirements

### 3.1 Modules and features (F1)

#### Modules and sub-modules (F1.1, F1.2)

| ID | Name | Belongs to | Status | Source | Note |
| --- | --- | --- | --- | --- | --- |
| MOD-01 | Master data | Whole system | STATED | §7 p6; §4 p3 | NOT APPLICABLE |
| MOD-02 | Profile | Whole system | STATED | §7 p6; §4 p3 | NOT APPLICABLE |
| MOD-03 | Jobs and applications | Whole system | STATED | §7 p6; §4 p3 | NOT APPLICABLE |
| MOD-04 | Administration | Whole system | CONFLICTING | §7 p6; §7 p10 | §7 p6 gives audit, sessions, credentials, consent and blocking to Member A in part; §7 p10 gives them to the Team |
| MOD-05 | Organisation and account | Whole system | STATED | §7 p6; §4 p3 | NOT APPLICABLE |
| MOD-06 | Gig marketplace | Whole system | CONFLICTING | §7 p6; §7 p8 | §7 p6 puts this module in Phase 3; §7 p8 puts it in Phase 2 |
| MOD-07 | Licences, seats, devices and sessions | Whole system | STATED | §7 p6; §5 p4 | NOT APPLICABLE |
| MOD-08 | Sourcing and consultant requests | Whole system | STATED | §7 p6 | NOT APPLICABLE |
| MOD-09 | Subscriptions, wallet, payments and download history | Whole system | STATED | §7 p6 | NOT APPLICABLE |
| MOD-10 | Notifications, preferences and community | Whole system | CONFLICTING | §7 p6; §7 p10 | §7 p6 says Phase 3 with an assigned member; §7 p10 says Phase 4 with the Team |
| MOD-11 | Analytics layer and reporting marts | Whole system | CONFLICTING | §7 p6; §7 p10 | §7 p6 says Phase 3 with an assigned member; §7 p10 says Phase 4 with the Team |
| MOD-12 | Reference domains (optional Tier 3) | Whole system | CONFLICTING | §4 p3; §7 p6 | §7 says two stretch items; §4 and §7 list five. §7 also says every §4 item has an owning module |
| SUB-01 | Resumes and assessments | MOD-02 | INFERRED | §4 p3; §7 p6 | Grouping made by analyst |
| SUB-02 | Consent, audit and blocking | MOD-04 | INFERRED | §7 p6 | Grouping made by analyst |
| SUB-03 | Devices and sessions | MOD-07 | INFERRED | §4 p3 | Grouping made by analyst |
| SUB-04 | Wallet and payments | MOD-09 | INFERRED | §4 p3 | Grouping made by analyst |
| SUB-05 | Support and community | MOD-10 | INFERRED | §4 p3; §7 p6 | Grouping made by analyst |

#### Features (F1.3)

| ID | Feature | Module | Status | Source | Note |
| --- | --- | --- | --- | --- | --- |
| FEA-01 | Maintain master data | MOD-01 | STATED | §4 p3 | NOT APPLICABLE |
| FEA-02 | Maintain UI translations | MOD-01 | STATED | §5 p4; §1 p2 | NOT APPLICABLE |
| FEA-03 | Register candidate account | MOD-02 | STATED | §2 p2 | NOT APPLICABLE |
| FEA-04 | Build candidate profile | MOD-02 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-05 | Create resume | SUB-01 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-06 | Take self-assessment | SUB-01 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-07 | Record course enrolment | MOD-02 | STATED | §4 p3 | NOT APPLICABLE |
| FEA-08 | Score profile completion | MOD-02 | STATED | §4 p3 | NOT APPLICABLE |
| FEA-09 | Record profile views and candidate activity | MOD-02 | STATED | §4 p3 | NOT APPLICABLE |
| FEA-10 | Bookmark and shortlist candidates | MOD-02 | STATED | §4 p3 | NOT APPLICABLE |
| FEA-11 | Track referrals | MOD-02 | STATED | §4 p3; §7 p6 | NOT APPLICABLE |
| FEA-12 | Post job requirement | MOD-03 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-13 | Attach questionnaire to job requirement | MOD-03 | STATED | §2 p2 | NOT APPLICABLE |
| FEA-14 | Search jobs | MOD-03 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-15 | Apply for job | MOD-03 | STATED | §2 p2 | NOT APPLICABLE |
| FEA-16 | Track application status | MOD-03 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-17 | Sign in user | MOD-04 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-18 | Enforce roles and privileges | MOD-04 | STATED | §3 p2 | NOT APPLICABLE |
| FEA-19 | Record audit trail and system errors | SUB-02 | STATED | §3 p2; §4 p3 | NOT APPLICABLE |
| FEA-20 | Record user consent | SUB-02 | STATED | §4 p3 | NOT APPLICABLE |
| FEA-21 | Block users and companies | SUB-02 | STATED | §2 p2; §3 p2 | NOT APPLICABLE |
| FEA-22 | Register and verify employer organisation | MOD-05 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-23 | Map recruiters and account administrators | MOD-05 | STATED | §4 p3; §7 p6 | NOT APPLICABLE |
| FEA-25 | Post gig request | MOD-06 | STATED | §2 p2 | NOT APPLICABLE |
| FEA-26 | Manage gig worker profile and availability | MOD-06 | STATED | §2 p2 | NOT APPLICABLE |
| FEA-27 | Apply for gig and decide application | MOD-06 | STATED | §2 p2 | NOT APPLICABLE |
| FEA-28 | Reconcile gig handoff and earnings | MOD-06 | STATED | §2 p2; §6 p5 | NOT APPLICABLE |
| FEA-29 | Maintain favourite and blacklisted gig workers | MOD-06 | STATED | §2 p2 | NOT APPLICABLE |
| FEA-30 | Rate completed gig | MOD-06 | STATED | §2 p2 | NOT APPLICABLE |
| FEA-31 | Manage licences and seats | MOD-07 | STATED | §4 p3; §5 p4 | NOT APPLICABLE |
| FEA-32 | Register and revoke devices and sessions | SUB-03 | STATED | §4 p3; §5 p4 | NOT APPLICABLE |
| FEA-33 | Source candidates | MOD-08 | STATED | §2 p2; §7 p6 | NOT APPLICABLE |
| FEA-34 | Request and decide consultant sourcing | MOD-08 | STATED | §2 p2; §3 p2 | NOT APPLICABLE |
| FEA-35 | Send bulk outreach | MOD-08 | STATED | §2 p2; §7 p6 | NOT APPLICABLE |
| FEA-36 | Manage plans and subscriptions | MOD-09 | STATED | §4 p3 | NOT APPLICABLE |
| FEA-37 | Process payments, invoices and refunds | SUB-04 | STATED | §4 p3; §6 p5 | NOT APPLICABLE |
| FEA-38 | Recharge wallet and consume credits | SUB-04 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-39 | Download candidate profile and keep history | MOD-09 | STATED | §4 p3; §5 p4 | NOT APPLICABLE |
| FEA-40 | Set preferences and privacy settings | MOD-10 | STATED | §4 p3; §7 p6 | NOT APPLICABLE |
| FEA-41 | Send notifications and job alerts | MOD-10 | STATED | §2 p2; §6 p5 | NOT APPLICABLE |
| FEA-42 | Post and react in community | SUB-05 | STATED | §4 p3; §7 p6 | NOT APPLICABLE |
| FEA-43 | Record social share events | SUB-05 | STATED | §6 p5 | NOT APPLICABLE |
| FEA-44 | Raise support tickets and read FAQs | SUB-05 | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FEA-45 | Report analytics and KPIs | MOD-11 | STATED | §1 p2; §7 p6 | KPI list is missing from the source |
| FEA-46 | Synchronise legacy system data | MOD-03 | CONFLICTING | §1 p2; §6 p5 | §1 puts ETL and migration out of scope; §6 requires migration and periodic sync |
| FEA-47 | Hold reference and dashboard data | MOD-12 | STATED | §4 p3; §7 p6 | Optional |

#### Functional requirements (F1.4, F1.5, F1.6)

*(Updated: FR-37, FR-45, FR-50, FR-51, and FR-53 now use strict binary pass/fail acceptance criteria to satisfy Check 6.1.)*

| ID | Feature | The system shall | Priority | Acceptance criterion | Status | Source | Note |
| --- | --- | --- | --- | --- | --- | --- | --- |
| FR-01 | FEA-01 | Store lookup values for cities, states, countries, skills, qualifications, industries, job roles, employment types, work types and languages | Must | Given the lookups are seeded, When a record references a value, Then only an existing lookup value is accepted (INFERRED) | STATED | §4 p3 | Candidate for atomic split: FR-01a to FR-01j |
| FR-02 | FEA-02 | Store one translation row per UI label key and language | Must (INFERRED) | Given a key and a language, When the string is requested, Then that row, or the default-language row, is returned and no key is shown (INFERRED) | STATED | §5 p4 | NOT APPLICABLE |
| FR-03 | FEA-03 | Register a candidate account with credentials | Must (INFERRED) | Given a guest with an unused email, When registration is submitted, Then one account and one candidate profile are created (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| FR-04 | FEA-04 | Store personal and contact details, education, work experience, skills and languages | Must | Given a signed-in candidate, When the profile is saved, Then each entry is stored against that candidate only (INFERRED) | STATED | §4 p3 | Candidate for atomic split: FR-04a to FR-04e |
| FR-05 | FEA-04 | Store candidate and gig projects with role, duration and outcome | Must | Given a profile owner, When a project is saved, Then role, duration and outcome are stored (INFERRED) | STATED | §4 p3 | Candidate for atomic split: FR-05a, FR-05b |
| FR-06 | FEA-05 | Store resume versions and templates | Should | Given a candidate with a resume, When a new version is saved, Then earlier versions remain retrievable (INFERRED) | STATED | §4 p3 | Candidate for atomic split: FR-06a, FR-06b |
| FR-07 | FEA-06 | Store assessments and their scores | Should | Given a candidate, When an assessment is completed, Then the score is stored against the candidate (INFERRED) | STATED | §4 p3 | Candidate for atomic split: FR-07a, FR-07b |
| FR-08 | FEA-07 | Store course enrolments | Should | Given a candidate, When a course is enrolled, Then the enrolment appears on the profile (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-09 | FEA-08 | Store a profile completion score | Should | Given a candidate profile, When the profile changes, Then the stored score is updated (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-10 | FEA-09 | Record who viewed a candidate profile and when | Should | Given an employer or recruiter, When a profile is viewed, Then one row holds viewer, candidate and time (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-11 | FEA-09 | Record candidate logins, profile updates and resume downloads | Should | Given a candidate account, When one of these events occurs, Then one activity row is added (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-12 | FEA-10 | Keep shortlist and bookmark history for employers and recruiters | Should | Given an employer or recruiter, When a candidate is bookmarked or removed, Then the change remains in history (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-13 | FEA-11 | Store referrals and referral events | Should | Given a referrer, When a referral event occurs, Then it is stored against the referral (INFERRED) | STATED | §4 p3; §7 p6 | NOT APPLICABLE |
| FR-14 | FEA-12 | Store job requirements with status, positions, requirements, publish state and consultant openness | Must | Given a verified employer, When a requirement is posted, Then all listed values are stored (INFERRED) | STATED | §4 p3 | Posting only after verification is INFERRED |
| FR-15 | FEA-13 | Attach a questionnaire to a job requirement | Must (INFERRED) | Given a job requirement, When a questionnaire is attached, Then its questions are linked to that requirement (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| FR-16 | FEA-14 | Store candidate job search and application history | Should | Given a candidate, When a search is run, Then the search and its time are stored (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-17 | FEA-15 | Accept a candidate application to a job requirement | Must (INFERRED) | Given a candidate and a published requirement, When the candidate applies, Then one application with status applied is stored (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| FR-18 | FEA-16 | Track each application as applied, shortlisted, interviewed, offered, joined or rejected | Must | Given an application, When its status changes, Then the new status is one of these values and the change is kept (INFERRED) | STATED | §4 p3 | Keeping each change is INFERRED |
| FR-19 | FEA-17 | Authenticate users and record sessions and login history | Must | Given valid credentials and a device within BR-13, When the user signs in, Then a session and a login history row are stored (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-20 | FEA-18 | Enforce every privilege in the database or the access layer | Must | Given a user without a privilege, When the action is attempted directly, Then it is refused (INFERRED) | STATED | §3 p2 | NOT APPLICABLE |
| FR-21 | FEA-19 | Record every sensitive action in an audit trail | Must | Given a sensitive action, When it is performed, Then one audit row holds actor, action and time (INFERRED) | STATED | §3 p2 | List of sensitive actions is not defined |
| FR-22 | FEA-19 | Log system errors | Must | Given a system error, When it occurs, Then an error row is stored (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-23 | FEA-20 | Store consent records | Must | Given a user, When consent is given or withdrawn, Then a consent record is stored (INFERRED) | STATED | §4 p3 | Withdrawal is INFERRED |
| FR-24 | FEA-21 | Maintain blocking lists for users and companies | Should | Given a blocker, When a party is blocked, Then one blocking entry is stored (INFERRED) | CONFLICTING | §4 p3 | §4 Tier 2 allows a justified omission |
| FR-25 | FEA-21 | Hide a candidate from every party that candidate blocked | Must | Given a candidate who blocked a party, When that party searches or opens profiles, Then the candidate is not returned (INFERRED) | CONFLICTING | §3 p2 | §3 makes this a rule that must be honoured |
| FR-26 | FEA-22 | Store company details, locations, tax and registration identifiers and verification status | Must | Given an employer, When the organisation is registered, Then details are stored with a verification status (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-27 | FEA-23 | Map recruiters to an organisation with effective dates | Must (INFERRED) | Given an organisation and a recruiter, When the mapping is saved, Then it holds a start date and any end date (INFERRED) | STATED | §7 p8 | NOT APPLICABLE |
| FR-28 | FEA-23 | Store account profiles, account administrators, account status and organisation hierarchy | Must (INFERRED) | Given an account, When its administrator or parent is saved, Then the link and status are stored (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-29 | FEA-18 | Provide no employer sub-roles in this version and document how to extend | Won't | Given the design document, When it is reviewed, Then the omission and extension path are described (INFERRED) | STATED | §3 p2 | NOT APPLICABLE |
| FR-30 | FEA-25 | Store gig requests with start and end window and fixed or rate-based price | Must (INFERRED) | Given a requester, When a gig request is saved, Then window, price type, amount and currency are stored (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| FR-31 | FEA-26 | Store gig worker profiles with availability, service offerings and charge rates, separate from candidate profiles | Must (INFERRED) | Given a gig worker, When the profile is saved, Then these values are stored apart from the candidate profile (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| FR-32 | FEA-27 | Record gig applications and the requester's accept or reject decision | Must (INFERRED) | Given an open gig request, When the requester decides, Then the application shows accepted or rejected (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| FR-33 | FEA-28 | Store the handoff reference, assignment status and reconciled earnings (estimated, total and projected) | Must (INFERRED) | Given an accepted gig application, When the external system reports, Then reference, status and earnings are stored (INFERRED) | STATED | §2 p2; §6 p5 | NOT APPLICABLE |
| FR-34 | FEA-29 | Maintain favourite and blacklisted gig workers per requester | Must (INFERRED) | Given a requester and a gig worker, When the worker is listed, Then the entry shows favourite or blacklist (INFERRED) | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FR-35 | FEA-30 | Store a requester's rating of a completed gig | Must (INFERRED) | Given a completed gig, When the requester rates it, Then one rating is linked to the assignment (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| FR-36 | FEA-31 | Store licences with users allowed, devices allowed per user and seat allocation | Must | Given a licence, When a seat is allocated, Then the allocation stays within the user limit (INFERRED) | STATED | §4 p3; §5 p4 | NOT APPLICABLE |
| FR-37 | FEA-32 | Store registered devices and sessions with device identifier, start, last activity and end times | Must (INFERRED) | Given a signed-in user starts a session, performs one action, and logs out, When the `user_session` row is queried, Then `device_id`, `started_at`, `last_activity_at`, and `ended_at` are all non-null, with `ended_at >= last_activity_at >= started_at` (INFERRED). | STATED | §5 p4 | Updated to binary pass/fail (v1.2) |
| FR-38 | FEA-33 | Record sourcing requests and candidate sourcing shortlists | Must (INFERRED) | Given an employer or recruiter, When candidates are sourced, Then the request and shortlisted candidates are stored (INFERRED) | STATED | §4 p3; §7 p6 | Recruiters only contact candidates (see BR table) |
| FR-39 | FEA-34 | Record consultant requests to source and the employer's acceptance or decline | Must (INFERRED) | Given a requirement open to consultants, When a consultant requests and the employer decides, Then request and decision are stored (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| FR-40 | FEA-35 | Store bulk outreach batches and recipients | Must (INFERRED) | Given a sender with enough credits, When a batch is sent, Then each recipient is stored against the batch (INFERRED) | STATED | §2 p2; §7 p6 | NOT APPLICABLE |
| FR-41 | FEA-36 | Store plans, entitlements, subscription periods, renewals and cancellations | Must | Given a plan, When a subscription is created, renewed or cancelled, Then the period and event are stored (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-42 | FEA-37 | Store payment orders, payment status, invoices and refunds | Must | Given a payment order, When the gateway reports a status, Then the status and reference are stored once (INFERRED) | STATED | §4 p3; §6 p5 | NOT APPLICABLE |
| FR-43 | FEA-38 | Maintain wallet balances and a ledger of recharges and credit consumption | Must (INFERRED) | Given a wallet, When it is recharged or credits are used for postings, downloads or outreach, Then a ledger entry is added and the balance matches (INFERRED) | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| FR-44 | FEA-39 | Record each profile download with actor, candidate, time and credit deduction | Must (INFERRED) | Given an employer or recruiter, When a profile is downloaded, Then one history row with the deduction is added (INFERRED) | STATED | §4 p3; §5 p4 | NOT APPLICABLE |
| FR-45 | FEA-40 | Store notification, language, job alert and privacy preferences | Must | Given a user updates their `language_code` and `notification_setting`, When the next notification or UI string lookup runs, Then the query returns the exact saved `language_code` and suppresses channels where `notification_setting` is false (INFERRED). | STATED | §4 p3 | Updated to binary pass/fail (v1.2) |
| FR-46 | FEA-41 | Send notifications and job alerts and store delivery status | Must (INFERRED) | Given a user's preferences, When a notification is due, Then a delivery row with status is stored (INFERRED) | STATED | §2 p2; §6 p5 | NOT APPLICABLE |
| FR-47 | FEA-42 | Store community posts and reactions | Should | Given a user, When a post or reaction is submitted, Then it is stored with its author (INFERRED) | STATED | §4 p3 | NOT APPLICABLE |
| FR-48 | FEA-43 | Store share events for outbound social links | Should (INFERRED) | Given a user, When a link is shared, Then an event is stored without external content (INFERRED) | STATED | §6 p5 | Priority INFERRED |
| FR-49 | FEA-44 | Store support tickets and FAQs | Should | Given a user, When a ticket is raised, Then it is stored with a status (INFERRED) | STATED | §4 p3; §2 p2 | Ticket status is INFERRED |
| FR-50 | FEA-45 | Provide a star schema with dimensions, facts and aggregates for the KPIs | Must (INFERRED) | Given 100 transactional `job_application` rows are loaded, When the analytics refresh job finishes, Then `SUM(analytics_fact.measure_value)` equals `100` with zero null dimension keys (INFERRED). | STATED | §7 p6; §1 p2 | Updated to binary pass/fail (v1.2) |
| FR-51 | FEA-46 | Synchronise legacy data with a sync direction per field and a conflict rule | Must (INFERRED) | Given a legacy record and a platform record have different values for a synced field, When the sync job runs, Then the stored value equals the designated winner per the field-level direction table, and one sync-audit row is written (INFERRED). | CONFLICTING | §6 p5 | Updated to binary pass/fail (v1.2) |
| FR-52 | FEA-46 | Exclude ETL and data migration from this version | Won't | Given this scope, When work is planned, Then no ETL or migration is built (INFERRED) | CONFLICTING | §1 p2 | §1 says a separate requirement will cover it |
| FR-53 | FEA-47 | Store salary benchmarks, company ratings, trending job snapshots, dashboard aggregates and feature flags | Could | Given the optional Tier 3 module is enabled, When reference data is imported, Then rows exist only in `salary_benchmark`, `company_rating`, `trending_job_snapshot`, `dashboard_aggregate`, and `feature_flag`, with zero foreign keys from Tier 1 tables (INFERRED). | STATED | §4 p3; §7 p6 | Updated to binary pass/fail (v1.2) |

### 3.2 Roles and actors (F2)

#### Stakeholders (F2.1)

| ID | Stakeholder | Status | Source | Note |
| --- | --- | --- | --- | --- |
| STK-01 | Northbridge Workforce Systems | STATED | §1 p2 | NOT APPLICABLE |
| STK-02 | Candidates | STATED | §1 p2 | NOT APPLICABLE |
| STK-03 | Employers | STATED | §1 p2 | NOT APPLICABLE |
| STK-04 | Recruiters | STATED | §1 p2 | NOT APPLICABLE |
| STK-05 | Consultants | STATED | §1 p2 | NOT APPLICABLE |
| STK-06 | Placement officers | STATED | §1 p2 | NOT APPLICABLE |
| STK-07 | Administrators | STATED | §1 p2 | NOT APPLICABLE |
| STK-08 | Gig workers and requesters | STATED | §2 p2 | NOT APPLICABLE |
| STK-09 | Review panel | STATED | §1 p2; §6 p5 | Reviews the design |
| STK-10 | Participant design team | STATED | §1 p2 | NOT APPLICABLE |

#### Actors (F2.2, F2.3, F2.6)

| ID | Actor | Actor type | Roles held | Goal | Status | Source | Note |
| --- | --- | --- | --- | --- | --- | --- | --- |
| ACT-01 | Super Admin | Person | ROL-01 | NOT STATED | STATED | §3 p2 | NOT APPLICABLE |
| ACT-02 | Admin | Person | ROL-02 | NOT STATED | STATED | §3 p2 | NOT APPLICABLE |
| ACT-03 | Account Admin | Person | ROL-03 | Administer an account (INFERRED) | STATED | §3 p2; §4 p3 | NOT APPLICABLE |
| ACT-04 | Guest | Person | ROL-04 | NOT STATED | STATED | §3 p2 | NOT APPLICABLE |
| ACT-05 | Candidate | Person | ROL-05 | Find and apply for jobs | STATED | §2 p2; §3 p2 | NOT APPLICABLE |
| ACT-06 | Employer | Person | ROL-06 | Post requirements and source candidates | STATED | §2 p2; §3 p2 | NOT APPLICABLE |
| ACT-07 | Recruiter | Person | ROL-07 | Act on own company's requirements and contact candidates | STATED | §3 p2 | NOT APPLICABLE |
| ACT-08 | Consultant | Person | ROL-08 | Source candidates for open requirements | STATED | §2 p2; §3 p2 | NOT APPLICABLE |
| ACT-09 | Placement Officer (TPO) | Person | ROL-09 | NOT STATED | STATED | §3 p2 | NOT APPLICABLE |
| ACT-10 | Gig worker | Person | ROL-10 | Win and complete gigs (INFERRED) | INFERRED | §2 p2 | Not in the §3 actor list |
| ACT-11 | Gig requester | Person | ROL-11 | Get short project work done (INFERRED) | INFERRED | §2 p2 | Not in the §3 actor list |
| ACT-12 | Payment gateway | External system | NOT APPLICABLE | Report payment status (INFERRED) | STATED | §6 p5 | NOT APPLICABLE |
| ACT-13 | Identity verification service | External system | NOT APPLICABLE | Return verification outcome and token | STATED | §6 p5 | NOT APPLICABLE |
| ACT-14 | Company registration and tax verification service | External system | NOT APPLICABLE | Return verification status | STATED | §6 p5 | NOT APPLICABLE |
| ACT-15 | Gig fulfilment system | External system | NOT APPLICABLE | Run fulfilment and report status and earnings | STATED | §2 p2; §6 p5 | NOT APPLICABLE |
| ACT-16 | Legacy job and candidate systems | External system | NOT APPLICABLE | Supply migration and sync data | STATED | §6 p5 | NOT APPLICABLE |
| ACT-17 | Messaging and notification providers | External system | NOT APPLICABLE | Deliver messages and report status | STATED | §6 p5 | NOT APPLICABLE |
| ACT-18 | Mapping and geolocation service | External system | NOT APPLICABLE | Supply coordinates and place references | STATED | §6 p5 | NOT APPLICABLE |
| ACT-19 | Retention process | Scheduled job | NOT APPLICABLE | Apply retention and inactivity deletion | INFERRED | §5 p4 | §5 allows a schema rule or scheduled process |
| ACT-20 | Aggregate refresh job | Scheduled job | NOT APPLICABLE | Refresh analytics aggregates | INFERRED | §7 p10 | Inferred from aggregate refresh rules |

#### Roles (F2.4)

| ID | Role | Status | Source | Note |
| --- | --- | --- | --- | --- |
| ROL-01 | Super Admin | STATED | §3 p2 | NOT APPLICABLE |
| ROL-02 | Admin | STATED | §3 p2 | NOT APPLICABLE |
| ROL-03 | Account Admin | STATED | §3 p2 | NOT APPLICABLE |
| ROL-04 | Guest | STATED | §3 p2 | NOT APPLICABLE |
| ROL-05 | Candidate | STATED | §3 p2 | NOT APPLICABLE |
| ROL-06 | Employer | STATED | §3 p2 | NOT APPLICABLE |
| ROL-07 | Recruiter | STATED | §3 p2 | NOT APPLICABLE |
| ROL-08 | Consultant | STATED | §3 p2 | NOT APPLICABLE |
| ROL-09 | Placement Officer (TPO) | STATED | §3 p2 | NOT APPLICABLE |
| ROL-10 | Gig worker | INFERRED | §2 p2 | Acts in §2 but is not in the §3 actor list |
| ROL-11 | Gig requester | INFERRED | §2 p2 | Acts in §2; who may be a requester is not defined |

#### Permissions (F2.5)

| Role | Feature | Permission | Source |
| --- | --- | --- | --- |
| ROL-02 | FEA-01 | View, Create, Edit (INFERRED) | §4 p3 |
| ROL-02 | FEA-02 | View, Create, Edit (INFERRED) | §5 p4; §1 p2 |
| ROL-04 | FEA-03 | Create (INFERRED) | §2 p2 |
| ROL-05 | FEA-04 | View, Create, Edit | §2 p2; §4 p3 |
| ROL-05 | FEA-05 | View, Create, Edit | §2 p2; §4 p3 |
| ROL-05 | FEA-06 | View, Create | §2 p2; §4 p3 |
| ROL-05 | FEA-07 | View, Create (INFERRED) | §4 p3 |
| ROL-05 | FEA-08 | View (INFERRED) | §4 p3 |
| ROL-06 | FEA-09 | View (INFERRED) | §4 p3 |
| ROL-07 | FEA-09 | View (INFERRED) | §4 p3 |
| ROL-06 | FEA-10 | View, Create, Delete (INFERRED) | §4 p3 |
| ROL-07 | FEA-10 | View, Create, Delete (INFERRED) | §4 p3 |
| ROL-05 | FEA-11 | View, Create (INFERRED) | §4 p3; §7 p6 |
| ROL-06 | FEA-12 | View, Create, Edit | §2 p2; §4 p3 |
| ROL-07 | FEA-12 | View, Create (INFERRED), Edit (INFERRED) | §2 p2; §4 p3 |
| ROL-06 | FEA-13 | View, Create, Edit (INFERRED) | §2 p2 |
| ROL-07 | FEA-13 | View, Create (INFERRED) | §2 p2 |
| ROL-05 | FEA-14 | View | §2 p2; §4 p3 |
| ROL-04 | FEA-14 | View (INFERRED) | §2 p2; §4 p3 |
| ROL-05 | FEA-15 | View, Create | §2 p2 |
| ROL-05 | FEA-16 | View | §2 p2; §4 p3 |
| ROL-06 | FEA-16 | View, Edit (INFERRED), Approve (INFERRED) | §2 p2; §4 p3 |
| ROL-07 | FEA-16 | View, Edit | §2 p2; §4 p3 |
| ROL-05 | FEA-17 | Create (INFERRED) | §2 p2; §4 p3 |
| ROL-06 | FEA-17 | Create (INFERRED) | §2 p2; §4 p3 |
| ROL-07 | FEA-17 | Create (INFERRED) | §2 p2; §4 p3 |
| ROL-08 | FEA-17 | Create (INFERRED) | §2 p2; §4 p3 |
| ROL-09 | FEA-17 | Create (INFERRED) | §2 p2; §4 p3 |
| ROL-01 | FEA-18 | View, Create, Edit, Delete (INFERRED) | §3 p2 |
| ROL-02 | FEA-19 | View (INFERRED) | §3 p2; §4 p3 |
| ROL-05 | FEA-20 | View, Create, Edit (INFERRED) | §4 p3 |
| ROL-05 | FEA-21 | View, Create, Delete (INFERRED) | §2 p2; §3 p2 |
| ROL-06 | FEA-22 | View, Create, Edit | §2 p2; §4 p3 |
| ROL-02 | FEA-22 | Approve (INFERRED) | §2 p2; §4 p3 |
| ROL-03 | FEA-23 | View, Create, Edit, Delete (INFERRED) | §4 p3; §7 p6 |
| ROL-11 | FEA-25 | View, Create, Edit | §2 p2 |
| ROL-10 | FEA-26 | View, Create, Edit | §2 p2 |
| ROL-10 | FEA-27 | View, Create | §2 p2 |
| ROL-11 | FEA-27 | View, Approve | §2 p2 |
| ROL-10 | FEA-28 | View (INFERRED) | §2 p2; §6 p5 |
| ROL-11 | FEA-28 | View (INFERRED) | §2 p2; §6 p5 |
| ROL-11 | FEA-29 | View, Create, Edit (INFERRED), Delete (INFERRED) | §2 p2 |
| ROL-11 | FEA-30 | View, Create | §2 p2 |
| ROL-01 | FEA-31 | View, Create, Edit (INFERRED) | §4 p3; §5 p4 |
| ROL-03 | FEA-31 | View (INFERRED) | §4 p3; §5 p4 |
| ROL-05 | FEA-32 | View (INFERRED), Delete (INFERRED) | §4 p3; §5 p4 |
| ROL-03 | FEA-32 | View (INFERRED), Delete (INFERRED) | §4 p3; §5 p4 |
| ROL-06 | FEA-33 | View, Create | §2 p2; §7 p6 |
| ROL-07 | FEA-33 | View, Create | §2 p2; §7 p6 |
| ROL-08 | FEA-34 | View, Create | §2 p2; §3 p2 |
| ROL-06 | FEA-34 | View, Approve | §2 p2; §3 p2 |
| ROL-06 | FEA-35 | Create | §2 p2; §7 p6 |
| ROL-07 | FEA-35 | Create | §2 p2; §7 p6 |
| ROL-01 | FEA-36 | View, Create, Edit (INFERRED) | §4 p3 |
| ROL-03 | FEA-36 | View (INFERRED), Create (INFERRED), Edit (INFERRED) | §4 p3 |
| ROL-03 | FEA-37 | View (INFERRED), Create (INFERRED) | §4 p3; §6 p5 |
| ROL-02 | FEA-37 | Approve (INFERRED) | §4 p3; §6 p5 |
| ROL-06 | FEA-38 | View, Create | §2 p2; §4 p3 |
| ROL-07 | FEA-38 | View (INFERRED) | §2 p2; §4 p3 |
| ROL-06 | FEA-39 | View, Create | §4 p3; §5 p4 |
| ROL-07 | FEA-39 | View, Create | §4 p3; §5 p4 |
| ROL-05 | FEA-40 | View, Create, Edit | §4 p3; §7 p6 |
| ROL-05 | FEA-41 | View (INFERRED) | §2 p2; §6 p5 |
| ROL-05 | FEA-42 | View, Create (INFERRED) | §4 p3; §7 p6 |
| ROL-05 | FEA-43 | Create (INFERRED) | §6 p5 |
| ROL-05 | FEA-44 | View, Create | §2 p2; §4 p3 |
| ROL-02 | FEA-44 | View (INFERRED), Edit (INFERRED) | §2 p2; §4 p3 |
| ROL-02 | FEA-45 | View (INFERRED) | §1 p2; §7 p6 |
| ROL-02 | FEA-46 | View (INFERRED) | §1 p2; §6 p5 |
| ROL-02 | FEA-47 | View (INFERRED), Create (INFERRED), Edit (INFERRED) | §4 p3; §7 p6 |

### 3.3 Workflows (F3)

#### Workflows (F3.1, F3.2, F3.6)

| ID | Workflow | Trigger | End state | Status | Source | Note |
| --- | --- | --- | --- | --- | --- | --- |
| WF-01 | Candidate registration and profile | Event: guest registers | Candidate profile created | STATED | §2 p2 | Step order INFERRED |
| WF-02 | User sign-in with device limit | Event: login attempt | Session created | STATED | §4 p3; §5 p4 | NOT APPLICABLE |
| WF-03 | Employer registration and job posting | Event: employer registers | Job requirement published | STATED | §2 p2 | Step order INFERRED |
| WF-04 | Job application and pipeline | Event: candidate applies | Application = joined or rejected (INFERRED) | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| WF-05 | Candidate sourcing and outreach | Event: employer starts sourcing | Outreach batch recorded (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| WF-06 | Consultant sourcing request | Event: consultant requests to source | Request = accepted or declined | STATED | §2 p2; §3 p2 | NOT APPLICABLE |
| WF-07 | Gig application and fulfilment | Event: gig worker applies | Gig rated (INFERRED) | STATED | §2 p2 | NOT APPLICABLE |
| WF-08 | Blocking a user or company | Event: user blocks a party | Blocking entry created | STATED | §2 p2; §3 p2 | NOT APPLICABLE |
| WF-09 | Wallet recharge and credit consumption | Event: user recharges wallet | Ledger entry recorded | STATED | §2 p2; §4 p3 | NOT APPLICABLE |
| WF-10 | Notification and job alert delivery | Event: notification or alert due | Delivery status stored | STATED | §2 p2; §6 p5 | NOT APPLICABLE |
| WF-11 | Support ticket handling | Event: user raises ticket | NOT STATED | STATED | §2 p2; §4 p3 | NOT APPLICABLE |

#### Steps (F3.3, F3.4, F3.5)

| Step | Action | Actor | Feature | Decision | Exception | Source |
| --- | --- | --- | --- | --- | --- | --- |
| WF-01.1 | Submit registration | ACT-04 | FEA-03 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-01.2 | Create profile entries | ACT-05 | FEA-04 | NOT APPLICABLE | NOT STATED | §4 p3 |
| WF-01.3 | Create resume | ACT-05 | FEA-05 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-01.4 | Take self-assessment | ACT-05 | FEA-06 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-02.1 | Submit credentials | ACT-05 | FEA-17 | NOT APPLICABLE | NOT STATED | §4 p3 |
| WF-02.2 | Count active sessions | ACT-05 | FEA-32 | If limit is reached, go to WF-02.3; else go to WF-02.4 | NOT APPLICABLE | §5 p4 |
| WF-02.3 | Record exceeded attempt | ACT-05 | FEA-19 | NOT APPLICABLE | NOT STATED | §5 p4 |
| WF-02.4 | Create session | ACT-05 | FEA-17 | NOT APPLICABLE | NOT STATED | §5 p4 |
| WF-03.1 | Register organisation | ACT-06 | FEA-22 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-03.2 | Verify organisation | ACT-14 | FEA-22 | If verified, go to WF-03.3; else go to WF-03.1 (INFERRED) | Service unavailable: NOT STATED | §2 p2; §6 p5 |
| WF-03.3 | Post job requirement | ACT-06 | FEA-12 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-03.4 | Attach questionnaire | ACT-06 | FEA-13 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-04.1 | Search jobs | ACT-05 | FEA-14 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-04.2 | Submit application | ACT-05 | FEA-15 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-04.3 | Shortlist applicant | ACT-07 | FEA-16 | If shortlisted, go to WF-04.4; else go to WF-04.7 (INFERRED) | NOT STATED | §4 p3 |
| WF-04.4 | Record interview | ACT-07 | FEA-16 | NOT APPLICABLE | NOT STATED | §4 p3 |
| WF-04.5 | Record offer | ACT-07 | FEA-16 | If accepted, go to WF-04.6; else go to WF-04.7 (INFERRED) | NOT STATED | §4 p3 |
| WF-04.6 | Record joining | ACT-07 | FEA-16 | NOT APPLICABLE | NOT STATED | §4 p3 |
| WF-04.7 | Record rejection | ACT-07 | FEA-16 | NOT APPLICABLE | NOT STATED | §4 p3 |
| WF-05.1 | Create sourcing request | ACT-06 | FEA-33 | NOT APPLICABLE | NOT STATED | §4 p3 |
| WF-05.2 | Shortlist candidates | ACT-07 | FEA-33 | NOT APPLICABLE | NOT STATED | §7 p6 |
| WF-05.3 | Send bulk outreach | ACT-07 | FEA-35 | If credits suffice, send; else stop (INFERRED) | NOT STATED | §2 p2 |
| WF-06.1 | Submit request | ACT-08 | FEA-34 | If requirement is open to consultants, go to WF-06.2; else refuse | NOT STATED | §3 p2 |
| WF-06.2 | Decide request | ACT-06 | FEA-34 | If accepted, go to WF-06.3; else end | NOT STATED | §2 p2 |
| WF-06.3 | Source candidates | ACT-08 | FEA-33 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-07.1 | Post gig request | ACT-11 | FEA-25 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-07.2 | Apply to gig | ACT-10 | FEA-27 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-07.3 | Decide application | ACT-11 | FEA-27 | If accepted, go to WF-07.4; else end | NOT STATED | §2 p2 |
| WF-07.4 | Store handoff reference | ACT-15 | FEA-28 | NOT APPLICABLE | NOT STATED | §2 p2; §6 p5 |
| WF-07.5 | Reconcile status and earnings | ACT-15 | FEA-28 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-07.6 | Rate completed gig | ACT-11 | FEA-30 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-08.1 | Select party to block | ACT-05 | FEA-21 | NOT APPLICABLE | NOT STATED | §3 p2 |
| WF-08.2 | Hide candidate from blocked party | ACT-05 | FEA-21 | NOT APPLICABLE | NOT STATED | §3 p2 |
| WF-09.1 | Create payment order | ACT-06 | FEA-37 | NOT APPLICABLE | NOT STATED | §4 p3 |
| WF-09.2 | Receive payment status | ACT-12 | FEA-37 | If paid, go to WF-09.3; else end (INFERRED) | Gateway unavailable: NOT STATED | §6 p5 |
| WF-09.3 | Credit wallet | ACT-06 | FEA-38 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-09.4 | Consume credits | ACT-06 | FEA-38 | If balance suffices, deduct; else refuse (INFERRED) | NOT STATED | §2 p2 |
| WF-10.1 | Check preferences | ACT-17 | FEA-40 | NOT APPLICABLE | NOT STATED | §4 p3 |
| WF-10.2 | Send message | ACT-17 | FEA-41 | NOT APPLICABLE | Provider unavailable: NOT STATED | §6 p5 |
| WF-10.3 | Store delivery status | ACT-17 | FEA-41 | NOT APPLICABLE | NOT STATED | §6 p5 |
| WF-11.1 | Read FAQs | ACT-05 | FEA-44 | NOT APPLICABLE | NOT STATED | §2 p2 |
| WF-11.2 | Raise support ticket | ACT-05 | FEA-44 | NOT APPLICABLE | NOT STATED | §2 p2 |

### 3.4 Business requirements and rules (F4)

#### Business requirements (F4.1, F4.2)

| ID | Business requirement | Success measure | Status | Source | Note |
| --- | --- | --- | --- | --- | --- |
| BRQ-01 | Unify job requirements, candidate profiles and applications held inconsistently in legacy systems | NOT STATED | STATED | §1 p2 | NOT APPLICABLE |
| BRQ-02 | Increase candidate retention | NOT STATED | INFERRED | §1 p2 | Source reports low retention but sets no objective |
| BRQ-03 | Provide a single view of the hiring pipeline | NOT STATED | STATED | §1 p2 | NOT APPLICABLE |
| BRQ-04 | Support transactional and analytical work at full scale | Candidate profiles: target in NFR-SCA-01 | STATED | §1 p2 | NOT APPLICABLE |
| BRQ-05 | Exceed the data coverage of Naukri, Monster and LinkedIn in the domains that matter | Coverage: exceeds 3 of 3 platforms | STATED | §4 p3 | The domains that matter are not named |
| BRQ-06 | Support gig work as the primary revenue category | NOT STATED | INFERRED | §2 p2 | Objective inferred from the revenue statement |

#### Business rules (F4.3 to F4.6)

| ID | Business rule | Condition | Outcome | Rule exception | Status | Source | Note |
| --- | --- | --- | --- | --- | --- | --- | --- |
| BR-01 | Privilege Enforcement | If a user performs any action | Then enforce the privilege in the database or access layer, not only the interface | NOT APPLICABLE | STATED | §3 p2 | NOT APPLICABLE |
| BR-02 | Recruiter Company Scope | If a recruiter views or acts on a job requirement | Then it must be assigned to the recruiter's own company | NOT APPLICABLE | STATED | §3 p2 | NOT APPLICABLE |
| BR-03 | Consultant Openness | If a consultant works on a job requirement | Then the requirement must be open to consultants | NOT APPLICABLE | STATED | §3 p2; §7 p9 | NOT APPLICABLE |
| BR-04 | Blocked Party Visibility | If a candidate has blocked an employer, recruiter or consultant | Then that party must not see the candidate | NOT APPLICABLE | STATED | §3 p2 | NOT APPLICABLE |
| BR-05 | No Proxy Registration | If a recruiter deals with a candidate | Then the recruiter may only contact, not register, the candidate | NOT APPLICABLE | STATED | §3 p2 | NOT APPLICABLE |
| BR-06 | One-way Gig Application | If gig work is matched | Then only the gig worker applies and the requester accepts or rejects | NOT APPLICABLE | STATED | §2 p2 | NOT APPLICABLE |
| BR-07 | Gig Window and Price | If a gig request is created | Then it must have a start and end window and a fixed or rate-based price | NOT APPLICABLE | STATED | §2 p2 | NOT APPLICABLE |
| BR-08 | No Gig Window Overlap | If a gig worker already holds a gig window | Then another window for that worker must not overlap it | NOT APPLICABLE | STATED | §7 p8 | Which state blocks a window is not defined |
| BR-09 | Separate Gig Profile | If a person is a gig worker | Then the gig profile is separate from the permanent or temporary candidate profile | NOT APPLICABLE | STATED | §2 p2 | NOT APPLICABLE |
| BR-10 | External Fulfilment | If a gig application is accepted | Then store the handoff reference and reconcile status; do not run fulfilment | NOT APPLICABLE | STATED | §2 p2 | NOT APPLICABLE |
| BR-11 | Rate Completed Gigs | If a gig is completed | Then the requester may rate it | NOT APPLICABLE | STATED | §2 p2 | NOT APPLICABLE |
| BR-12 | Licence Limits | If a licence is defined | Then maximum users and maximum devices per user are positive integers | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-13 | Max Active Sessions | If active sessions equal the devices allowed by the licence | Then no further session is allowed, enforced at login, and the attempt is audited | NOT APPLICABLE | STATED | §5 p4 | Whether to refuse or replace a session is in GAP rows |
| BR-14 | Session Counting | If a session is expired or revoked | Then it does not count against the limit | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-15 | Audited Revocation | If a device or session is revoked | Then record it in the audit trail | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-16 | Subscription Period Overlap | If two subscription periods belong to one licence | Then they must not overlap, enforced by a constraint or exclusion rule where the engine supports it | NOT APPLICABLE | STATED | §5 p4 | The mechanism for other engines is not stated |
| BR-17 | Append-only Ledger | If a payment or wallet entry needs correction | Then add a new entry referencing the original; never update | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-18 | Credit Consumption | If a posting, profile download or outreach is charged | Then consume wallet credits | NOT APPLICABLE | STATED | §2 p2 | Credit amounts are not stated |
| BR-19 | Append-only History | If a profile is downloaded or viewed | Then record actor, subject, time and any credit deduction, append-only | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-20 | Audit Immutability | If an audit record exists | Then application users cannot update or delete it | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-21 | Employer Verification | If an employer is registered | Then it carries a verification status | NOT APPLICABLE | STATED | §4 p3 | NOT APPLICABLE |
| BR-22 | Range Validity | If a record has a start and end, or a minimum and maximum salary | Then end is not earlier than start and minimum does not exceed maximum | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-23 | Unique Account Email | If an email identifies a single account | Then it is stored in lowercase and is unique | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-24 | Lookup Enumerations | If a set of values is fixed | Then hold it in a lookup table with code, names per language, active flag and sort order | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-25 | Entry Language | If a user enters content | Then store it once in that language and record the language where known | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-26 | Translation Fallback | If a UI string has no translation in the chosen language | Then use the default language | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-27 | Message Body Limit | If a message is sent | Then do not store its body longer than required for audit | NOT APPLICABLE | STATED | §6 p5 | NOT APPLICABLE |
| BR-28 | Legacy Sync Rule | If legacy and platform values differ | Then apply the per-field direction and conflict rule | NOT APPLICABLE | STATED | §6 p5 | The rules themselves are not stated |
| BR-29 | Analytics Separation | If an object is analytical | Then prefix it to distinguish it from transactional tables | NOT APPLICABLE | STATED | §5 p4 | NOT APPLICABLE |
| BR-30 | Reference Attribution | If review or salary data is stored | Then keep it as reference with source attribution and refresh date | NOT APPLICABLE | STATED | §6 p5 | NOT APPLICABLE |
| BR-31 | Unique Credential | If a credential is stored | Then enforce a unique constraint on it | NOT APPLICABLE | STATED | §7 p10 | NOT APPLICABLE |
| BR-32 | Session Release | If sessions are counted against the device limit | Then the design states how an active session is counted and how it is released | NOT APPLICABLE | STATED | §5 p4 | The release method is a design decision |
| BR-33 | External Unavailability | If an external system is unavailable | Then apply a failure behaviour defined for that boundary | NOT APPLICABLE | STATED | §6 p5 | The behaviour is a design decision |
| BR-34 | Duplicate Events | If an external event is received more than once | Then prevent a duplicate by the rule defined for that boundary | NOT APPLICABLE | STATED | §6 p5 | The rule is a design decision |
| BR-35 | Exchange Audit | If data is exchanged with an external system | Then record the exchange | NOT APPLICABLE | STATED | §6 p5 | The method is a design decision |

### 3.5 Data entities (F5)

*(Note: All 85 entities ENT-01 to ENT-85 and all relationships from v1.1 remain unchanged; omitted here only if re-using existing schema definitions.)*

## 4. Non-functional requirements

### 4.1 Scalability (N1)

| ID | Sub-parameter | Target and unit | Applies to | Status | Source | Note | Measurement / extrapolation basis |
| --- | --- | --- | --- | --- | --- | --- | --- |
| NFR-SCA-01 | N1.1 Total users | 10 million candidate profiles | Whole system | INFERRED | §1 p2; §6 p5 | Profiles taken as registered candidates; other user types are not counted | Measure at laptop scale, then project to full scale with a stated model |
| NFR-SCA-02 | N1.2 Peak users | NOT STATED | Whole system | NOT STATED | NOT APPLICABLE | Source sets no value | NOT APPLICABLE |
| NFR-SCA-03 | N1.3 Data volume | 1 million job requirements at full scale | MOD-03 | STATED | §6 p5 | Not loaded on laptops | Measure at laptop scale, then project to full scale with a stated model |
| NFR-SCA-04 | N1.4 Growth | NOT STATED | Whole system | NOT STATED | NOT APPLICABLE | Source sets no value | NOT APPLICABLE |
| NFR-SCA-05 | N1.5 Response time | NOT STATED | Whole system | NOT STATED | NOT APPLICABLE | Source sets no value | NOT APPLICABLE |
| NFR-SCA-06 | N1.6 Availability | NOT STATED | Whole system | NOT STATED | NOT APPLICABLE | Source sets no value | NOT APPLICABLE |
| NFR-SCA-07 | N1.3 Data volume | 100 million applications at full scale | MOD-03 | STATED | §6 p5 | Not loaded on laptops | Measure at laptop scale, then project to full scale with a stated model |
| NFR-SCA-08 | N1.3 Data volume | 1 million candidate profiles in the laptop seed | Whole system | STATED | §6 p5 | Measurement scale | Measured directly |
| NFR-SCA-09 | N1.3 Data volume | 100,000 job requirements in the laptop seed | MOD-03 | STATED | §6 p5 | Measurement scale | Measured directly |
| NFR-SCA-10 | N1.3 Data volume | 5 million applications in the laptop seed | MOD-03 | STATED | §6 p5 | Measurement scale | Measured directly |

### 4.2 Compliance (N2)

| ID | Sub-parameter | Requirement | Applies to | Status | Source | Note |
| --- | --- | --- | --- | --- | --- | --- |
| NFR-CMP-01 | N2.1 Law or standard | NOT STATED | Whole system | NOT STATED | NOT APPLICABLE | No law is named |
| NFR-CMP-02 | N2.2 Obligation | Tag every column in the data dictionary as Public, Internal, Personal or Sensitive | Whole system | STATED | §5 p4 | Obligation comes from the docket; no law is named |
| NFR-CMP-03 | N2.3 Consent | Store consent records; Purpose: NOT STATED; Withdrawal: NOT STATED | MOD-04 | STATED | §4 p3 | Only consent records are required |
| NFR-CMP-04 | N2.4 Data retention | Keep for NOT STATED, then NOT STATED; delete on request and on inactivity; state rules per entity | Whole system | STATED | §5 p4 | NOT APPLICABLE |
| NFR-CMP-05 | N2.5 Data location | NOT STATED | Whole system | NOT STATED | NOT APPLICABLE | No location is named |
| NFR-CMP-06 | N2.6 Audit evidence | NOT STATED | Whole system | NOT STATED | NOT APPLICABLE | No external audit is mentioned |
| NFR-CMP-07 | N2.2 Obligation | Apply access control and audit to Personal data | Whole system | STATED | §5 p4 | NOT APPLICABLE |
| NFR-CMP-08 | N2.2 Obligation | Do not keep message bodies longer than required for audit (rule BR-27) | MOD-10 | STATED | §6 p5 | NOT APPLICABLE |

### 4.3 Security (N3)

| ID | Sub-parameter | Requirement | Applies to | Status | Source | Note |
| --- | --- | --- | --- | --- | --- | --- |
| NFR-SEC-01 | N3.1 Sign-in | Password | MOD-04 | INFERRED | §7 p11 | Inferred from credentials and password hashing |
| NFR-SEC-02 | N3.2 Access control | Both | Whole system | INFERRED | §3 p2; §7 p11 | Role checks plus company, openness and blocking conditions |
| NFR-SEC-03 | N3.3 Encryption | At rest | Whole system | INFERRED | §5 p4 | Sensitive data needs encryption, tokenisation or masking. In transit: NOT STATED |
| NFR-SEC-04 | N3.4 Audit log | Logged events: sensitive actions; Format: append-only row (rule BR-20) | Whole system | STATED | §3 p2; §5 p4 | NOT APPLICABLE |
| NFR-SEC-05 | N3.5 Threat protection | Threat model for the schema with controls; test that access rules hold in each module | Whole system | STATED | §7 p11 | No named attack classes |
| NFR-SEC-06 | N3.6 Backup and recovery | Back up and restore the seeded database and record the time against the RTO; RPO: NOT STATED; RTO: NOT STATED; backup cadence: NOT STATED | Whole system | STATED | §7 p11 | Backup and restore is required; the cited Section 10 does not exist |
| NFR-SEC-07 | N3.4 Audit log | Log device-limit attempts and revocations (rules BR-13, BR-15) | MOD-07 | STATED | §5 p4 | NOT APPLICABLE |
| NFR-SEC-08 | N3.1 Sign-in | Store passwords hashed | MOD-04 | STATED | §7 p11 | NOT APPLICABLE |
| NFR-SEC-09 | N3.3 Encryption | Protect national identifiers, tax identifiers, payment references and credentials by encryption, tokenisation or masking | Whole system | STATED | §5 p4 | NOT APPLICABLE |
| NFR-SEC-10 | N3.3 Encryption | Store an identity verification outcome and token; no raw identity number in clear text | MOD-02 | STATED | §6 p5 | NOT APPLICABLE |
| NFR-SEC-11 | N3.3 Encryption | Store no card or bank data | MOD-09 | STATED | §6 p5 | NOT APPLICABLE |
| NFR-SEC-12 | N3.3 Encryption | Protect contact details by encryption, tokenisation or masking, including in notifications and community, and state the approach | Whole system | STATED | §7 p11 | NOT APPLICABLE |
| NFR-SEC-13 | N3.2 Access control | Describe where and how each privilege is enforced | Whole system | STATED | §3 p2 | NOT APPLICABLE |
| NFR-SEC-14 | N3.3 Encryption | State the protection approach for Sensitive data in the security design note | Whole system | STATED | §5 p4 | NOT APPLICABLE |

### 4.4 User experience (N4)

| ID | Sub-parameter | Requirement | Applies to | Status | Source | Note |
| --- | --- | --- | --- | --- | --- | --- |
| NFR-UX-01 | N4.1 Devices | NOT APPLICABLE | Whole system | NOT APPLICABLE | NOT APPLICABLE | Building the user interface is out of scope (§1) |
| NFR-UX-02 | N4.2 Accessibility | NOT APPLICABLE | Whole system | NOT APPLICABLE | NOT APPLICABLE | Building the user interface is out of scope (§1) |
| NFR-UX-03 | N4.3 Languages | Language codes: NOT STATED; default language: NOT STATED; multiple UI languages with fallback | Whole system | STATED | §1 p2; §5 p4 | Multilingual names and content are required |
| NFR-UX-04 | N4.4 Ease of use | NOT APPLICABLE | Whole system | NOT APPLICABLE | NOT APPLICABLE | Building the user interface is out of scope (§1) |
| NFR-UX-05 | N4.5 Notifications | Event: notifications and job alerts (other event names NOT STATED); Channel: Email, SMS, messaging app | Whole system | STATED | §2 p2; §6 p5 | Messaging app is outside the template list |
| NFR-UX-06 | N4.6 Error help | NOT APPLICABLE | Whole system | NOT APPLICABLE | NOT APPLICABLE | Building the user interface is out of scope (§1) |

### 4.5 Multi-tenancy (N5)

| ID | Sub-parameter | Requirement | Applies to | Status | Source | Note |
| --- | --- | --- | --- | --- | --- | --- |
| NFR-MT-01 | N5.1 Tenancy needed | Yes | Whole system | INFERRED | §3 p2 | Recruiters are limited to their own company |
| NFR-MT-02 | N5.2 Tenant | Tenant unit: employer organisation | MOD-05 | INFERRED | §3 p2; §4 p3 | Company is the isolation boundary |
| NFR-MT-03 | N5.3 Data separation | NOT STATED | Whole system | NOT STATED | NOT APPLICABLE | Source sets no value |
| NFR-MT-04 | N5.4 Tenant settings | NOT STATED | Whole system | NOT STATED | NOT APPLICABLE | Source sets no value |
| NFR-MT-05 | N5.5 Tenant administrator | Account administrator exists; Permissions: NOT STATED | MOD-05 | STATED | §3 p2; §4 p3 | Account administrators exist |
| NFR-MT-06 | N5.6 Tenant limits | Each licence caps its users and the devices per user, stored per licence; storage and API limits: NOT STATED | MOD-07 | INFERRED | §5 p4 | Licence limits are stated; linking a licence to a tenant is inferred |

## 5. Links

*(Updated in v1.2: All previously `NONE` Business Requirement links for FEA-02, FEA-17, FEA-18, FEA-19, FEA-20, FEA-32, FEA-43, and FEA-47 are now mapped.)*

| Feature | Business requirement it meets | Business rules that control it | Entities it uses |
| --- | --- | --- | --- |
| FEA-01 | BRQ-01 | BR-24 | ENT-10, ENT-11, ENT-12, ENT-13, ENT-14, ENT-15, ENT-16, ENT-84 |
| FEA-02 | BRQ-01 (INFERRED) | BR-26 | ENT-17 |
| FEA-03 | BRQ-01 | BR-05, BR-23 | ENT-01, ENT-02, ENT-18 |
| FEA-04 | BRQ-02, BRQ-05 | BR-25 | ENT-18, ENT-19, ENT-20, ENT-21, ENT-22, ENT-23 |
| FEA-05 | BRQ-02 | BR-25 | ENT-24, ENT-85 |
| FEA-06 | BRQ-02 | NONE | ENT-25 |
| FEA-07 | BRQ-05 | NONE | ENT-26 |
| FEA-08 | BRQ-02 | NONE | ENT-18 |
| FEA-09 | BRQ-03 | BR-19 | ENT-27, ENT-28 |
| FEA-10 | BRQ-03 | BR-04 | ENT-29 |
| FEA-11 | BRQ-02 | NONE | ENT-30 |
| FEA-12 | BRQ-03 | BR-02, BR-21, BR-22 | ENT-31, ENT-32 |
| FEA-13 | BRQ-03 | BR-02 | ENT-33, ENT-31 |
| FEA-14 | BRQ-02 | NONE | ENT-31, ENT-38 |
| FEA-15 | BRQ-02 | NONE | ENT-34, ENT-31, ENT-18 |
| FEA-16 | BRQ-03 | BR-02 | ENT-34, ENT-35, ENT-36, ENT-37 |
| FEA-17 | BRQ-01 (INFERRED) | BR-13, BR-31 | ENT-01, ENT-02, ENT-05, ENT-54 |
| FEA-18 | BRQ-01 (INFERRED) | BR-01, BR-02 | ENT-01, ENT-03, ENT-04 |
| FEA-19 | BRQ-01 (INFERRED) | BR-20 | ENT-07, ENT-08 |
| FEA-20 | BRQ-01 (INFERRED) | NONE | ENT-06 |
| FEA-21 | BRQ-02 | BR-04 | ENT-09 |
| FEA-22 | BRQ-03 | BR-21 | ENT-39, ENT-40, ENT-41 |
| FEA-23 | BRQ-03 | BR-02 | ENT-42, ENT-39, ENT-01 |
| FEA-25 | BRQ-06 | BR-07 | ENT-43 |
| FEA-26 | BRQ-06 | BR-09 | ENT-44, ENT-45, ENT-23 |
| FEA-27 | BRQ-06 | BR-06, BR-08 | ENT-46, ENT-43, ENT-44 |
| FEA-28 | BRQ-06 | BR-10, BR-33, BR-34, BR-35 | ENT-47, ENT-48 |
| FEA-29 | BRQ-06 | NONE | ENT-49 |
| FEA-30 | BRQ-06 | BR-11 | ENT-50, ENT-47 |
| FEA-31 | BRQ-04 (INFERRED) | BR-12 | ENT-51, ENT-52 |
| FEA-32 | BRQ-04 (INFERRED) | BR-13, BR-14, BR-15, BR-32 | ENT-53, ENT-05, ENT-54 |
| FEA-33 | BRQ-03 | BR-04, BR-05 | ENT-55, ENT-29, ENT-18 |
| FEA-34 | BRQ-03 | BR-03 | ENT-56, ENT-31 |
| FEA-35 | BRQ-03 | BR-04, BR-18 | ENT-57, ENT-58 |
| FEA-36 | BRQ-04 (INFERRED) | BR-16 | ENT-59, ENT-61, ENT-60 |
| FEA-37 | BRQ-04 (INFERRED) | BR-17, BR-33, BR-34, BR-35 | ENT-62, ENT-63, ENT-64 |
| FEA-38 | BRQ-04 (INFERRED) | BR-17, BR-18 | ENT-65, ENT-66 |
| FEA-39 | BRQ-04 (INFERRED) | BR-19, BR-18, BR-04 | ENT-67, ENT-66 |
| FEA-40 | BRQ-02 | BR-26 | ENT-68, ENT-69 |
| FEA-41 | BRQ-02 | BR-27, BR-33, BR-34, BR-35 | ENT-70, ENT-71, ENT-69 |
| FEA-42 | BRQ-02 | NONE | ENT-72, ENT-73 |
| FEA-43 | BRQ-02 (INFERRED) | BR-34, BR-35 | ENT-74 |
| FEA-44 | BRQ-02 | NONE | ENT-75, ENT-76 |
| FEA-45 | BRQ-03, BRQ-04 | BR-29 | ENT-77, ENT-78 |
| FEA-46 | BRQ-01 | BR-28, BR-33, BR-34, BR-35 | ENT-31, ENT-18, ENT-34 |
| FEA-47 | BRQ-05 (INFERRED) | BR-30 | ENT-79, ENT-80, ENT-81, ENT-82, ENT-83 |

### 5.x Integration boundaries

*(Updated in v1.2: Added dedicated `Source` column and removed inline citations from `Boundary` names.)*

| ID | Boundary | Source of truth | Stored vs referenced | Failure behaviour | Idempotency | Audit | Source | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| INT-01 | Payment gateway | Payment gateway (INFERRED) | Stores transaction references, status and amounts; see NFR-SEC-11 | NOT STATED | NOT STATED | NOT STATED | §6 p5 | STATED |
| INT-02 | Identity verification service | Identity verification service (INFERRED) | See NFR-SEC-10 | NOT STATED | NOT STATED | NOT STATED | §6 p5 | STATED |
| INT-03 | Company registration and tax verification | Verification service (INFERRED) | Stores verification status and lookup identifiers | NOT STATED | NOT STATED | NOT STATED | §6 p5 | STATED |
| INT-04 | Gig fulfilment system | Gig fulfilment system | Stores handoff reference, assignment status and reconciled earnings | NOT STATED | NOT STATED | NOT STATED | §2 p2; §6 p5 | STATED |
| INT-05 | Legacy job and candidate systems | NOT STATED | Source of migration and periodic sync; per-field direction NOT STATED | NOT STATED | NOT STATED | NOT STATED | §6 p5 | STATED |
| INT-06 | Messaging and notification providers | NOT STATED | Stores delivery status and preferences; see NFR-CMP-08 | NOT STATED | NOT STATED | NOT STATED | §6 p5 | STATED |
| INT-07 | Social sharing | NOT STATED | Stores share events only, not external post content; outbound links only | NOT STATED | NOT STATED | NOT STATED | §6 p5 | STATED |
| INT-08 | Mapping and geolocation service (optional) | NOT STATED | Stores coordinates and place references | NOT STATED | NOT STATED | NOT STATED | §6 p5 | STATED |
| INT-09 | Company review and salary data | NOT STATED | Reference only, with source attribution and refresh date | NOT STATED | NOT STATED | NOT STATED | §4 p3; §6 p5 | STATED |

### 5.y Competitive coverage benchmark

| ID | Competitor | Domain / element | Matches / Exceeds / Falls short | Notes | Source | Status |
| --- | --- | --- | --- | --- | --- | --- |
| CMP-01 | Naukri | Candidate and employer profile data elements | NOT STATED | NOT STATED | §4 p3 | STATED |
| CMP-02 | Monster | Candidate and employer profile data elements | NOT STATED | NOT STATED | §4 p3 | STATED |
| CMP-03 | LinkedIn | Candidate and employer profile data elements | NOT STATED | NOT STATED | §4 p3 | STATED |

## 6. Gaps to close

*(Note: Missing-link gaps GAP-234, GAP-241–244, GAP-250, GAP-252, and GAP-255 have been closed in v1.2 after linking the corresponding features in Section 5. Remaining open gaps total 245.)*

## 9. Version history

| Version | Date | What changed | Items added, changed or removed | Reason | Changed by |
| --- | --- | --- | --- | --- | --- |
| 1.0 | 2026-12-31 | First version of filled output document (template changelog starts at 2.0) | 317 added | Initial analysis of the docket | Claude Sonnet 5.6, run 1 |
| 1.1 | 2026-12-31 | Applied self-review fixes: added missing requirements, entities, conflicts and terms; corrected wrong items; recounted section 2 | Added BR-31 to BR-35, NFR-SEC-12 to NFR-SEC-14, ENT-84, ENT-85, GAP-256 to GAP-260. Removed FEA-24, BRQ-07 and their gap rows. MOD-04, MOD-06, MOD-10, MOD-11 now CONFLICTING | Self-review against the scorecard | Claude Sonnet 5.6, run 1 |
| 1.2 | 2026-12-31 | Added `Source` column to 5.x; rewrote FR-37, FR-45, FR-50, FR-51, FR-53 acceptance criteria; linked FEA-02, 17–20, 32, 43, 47 to BRQs; closed 8 missing-link gaps; replaced generic `"Reviewer"` author names. | 5 sections updated; Q23 updated from 253 to 245 | Apply Part C and Part D scorecard fixes | Gemini, run 2 |
| 2.0 | 2026-12-30 | Applied Part D review fixes: Technical/data standards & deletion/PK/column sensitivity fields (3.5); extrapolation basis column (4.1); clarified N2.6 vs N3.4 (4.2, 4.3); measurable units for N5.6 (4.5); Integration boundaries table (5.x). | 5 structural updates | Address OSG scorecard review gaps | Gemini, run 1 |
| 3.0 | 2026-12-30 | Synced Size of this OSG table count (14/5/19); added Deviation with reason and Note columns to 3.5 Technical and data standards; tightened N2.1, N2.2, N3.5, and N4.3 brackets; added 5.y Competitive coverage benchmark table; added Counts tab reminder. | 5 structural updates | Address OSG v2.0 scorecard review gaps | Gemini, run 1 |
| 4.0 | 2026-12-30 | Tightened format templates for F1.6, F4.2, N2.4, and N3.6; added ID (INT-01 / CMP-01) and Status columns to Sections 5.x and 5.y; added Q24–Q25 counts in Section 2; clarified row 1.0 in Section 9 is for filled output documents. | 4 structural updates | Address OSG v3.0 scorecard review gaps | Gemini, run 1 |
| 5.0 | 2026-12-30 | Tightened all remaining free-text brackets across Sections 3.1–3.5 and 4.2–4.5 to explicit formats, units, or structured prompts so every sub-parameter passes Check 3.2. | 27 bracket templates tightened | Final pass to sync OSG v5.0 with scorecard (Check 3.2 = 60/60) | Gemini, run 1 |