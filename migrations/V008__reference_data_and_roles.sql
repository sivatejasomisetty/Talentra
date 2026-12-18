INSERT INTO master.lookup_value(lookup_key,domain_code,code,sort_order) VALUES
('account_status.active','account_status','active',1),('account_status.pending','account_status','pending',2),('account_status.suspended','account_status','suspended',3),
('tenant_type.university','tenant_type','university',1),('tenant_type.employer','tenant_type','employer',2),('tenant_type.agency','tenant_type','agency',3),('tenant_type.platform_customer','tenant_type','platform_customer',4),
('tenant_status.active','tenant_status','active',1),('tenant_status.suspended','tenant_status','suspended',2),
('membership_status.active','membership_status','active',1),('membership_status.invited','membership_status','invited',2),('membership_status.suspended','membership_status','suspended',3),
('organisation_type.employer','organisation_type','employer',1),('organisation_type.client','organisation_type','client',2),('organisation_type.agency','organisation_type','agency',3),('organisation_type.university','organisation_type','university',4),
('verification_status.pending','verification_status','pending',1),('verification_status.verified','verification_status','verified',2),('verification_status.rejected','verification_status','rejected',3),
('organisation_role.owner','organisation_role','owner',1),('organisation_role.admin','organisation_role','admin',2),('organisation_role.recruiter','organisation_role','recruiter',3),('organisation_role.billing_admin','organisation_role','billing_admin',4),
('profile_visibility.private','profile_visibility','private',1),('profile_visibility.discoverable','profile_visibility','discoverable',2),('profile_visibility.public','profile_visibility','public',3),
('profile_status.active','profile_status','active',1),('profile_status.inactive','profile_status','inactive',2),
('contact_type.email','contact_type','email',1),('contact_type.phone','contact_type','phone',2),('contact_type.portfolio','contact_type','portfolio',3),
('visibility.private','visibility','private',1),('visibility.granted','visibility','granted',2),
('qualification.high_school','qualification','high_school',1),('qualification.diploma','qualification','diploma',2),('qualification.bachelors','qualification','bachelors',3),('qualification.masters','qualification','masters',4),('qualification.phd','qualification','phd',5),
('employment_type.permanent','employment_type','permanent',1),('employment_type.contract','employment_type','contract',2),('employment_type.internship','employment_type','internship',3),('employment_type.apprenticeship','employment_type','apprenticeship',4),('employment_type.temporary','employment_type','temporary',5),
('proficiency.beginner','proficiency','beginner',1),('proficiency.working','proficiency','working',2),('proficiency.advanced','proficiency','advanced',3),('proficiency.expert','proficiency','expert',4),
('document_status.quarantined','document_status','quarantined',1),('document_status.clean','document_status','clean',2),('document_status.rejected','document_status','rejected',3),
('affiliation_type.student','affiliation_type','student',1),('affiliation_type.alumni','affiliation_type','alumni',2),('affiliation_type.member','affiliation_type','member',3),
('affiliation_status.active','affiliation_status','active',1),('affiliation_status.completed','affiliation_status','completed',2),('affiliation_status.withdrawn','affiliation_status','withdrawn',3),
('grant_purpose.placement_support','grant_purpose','placement_support',1),('grant_purpose.sourcing','grant_purpose','sourcing',2),('grant_purpose.job_application','grant_purpose','job_application',3),('grant_purpose.profile_download','grant_purpose','profile_download',4),
('block_reason.spam','block_reason','spam',1),('block_reason.unwanted_contact','block_reason','unwanted_contact',2),('block_reason.conflict_of_interest','block_reason','conflict_of_interest',3),('block_reason.other','block_reason','other',4),
('job_category.general_staffing','job_category','general_staffing',1),('job_category.professional_staffing','job_category','professional_staffing',2),('job_category.permanent','job_category','permanent',3),('job_category.apprentice','job_category','apprentice',4),('job_category.campus_fresher','job_category','campus_fresher',5),('job_category.managed_remote','job_category','managed_remote',6),
('work_arrangement.onsite','work_arrangement','onsite',1),('work_arrangement.hybrid','work_arrangement','hybrid',2),('work_arrangement.remote','work_arrangement','remote',3),
('job_status.draft','job_status','draft',1),('job_status.published','job_status','published',2),('job_status.paused','job_status','paused',3),('job_status.closed','job_status','closed',4),('job_status.filled','job_status','filled',5),
('seniority.entry','seniority','entry',1),('seniority.junior','seniority','junior',2),('seniority.mid','seniority','mid',3),('seniority.senior','seniority','senior',4),('seniority.lead','seniority','lead',5),
('salary_period.hour','salary_period','hour',1),('salary_period.day','salary_period','day',2),('salary_period.month','salary_period','month',3),('salary_period.year','salary_period','year',4),
('job_member_role.recruiter','job_member_role','recruiter',1),('job_member_role.hiring_manager','job_member_role','hiring_manager',2),('job_member_role.interviewer','job_member_role','interviewer',3),
('application_status.applied','application_status','applied',1),('application_status.screening','application_status','screening',2),('application_status.shortlisted','application_status','shortlisted',3),('application_status.interview','application_status','interview',4),('application_status.offered','application_status','offered',5),('application_status.joined','application_status','joined',6),('application_status.rejected','application_status','rejected',7),('application_status.withdrawn','application_status','withdrawn',8),
('application_source.direct','application_source','direct',1),('application_source.referral','application_source','referral',2),('application_source.recruiter','application_source','recruiter',3),('application_source.consultant','application_source','consultant',4),('application_source.campus','application_source','campus',5),
('question_type.text','question_type','text',1),('question_type.single_choice','question_type','single_choice',2),('question_type.multiple_choice','question_type','multiple_choice',3),('question_type.boolean','question_type','boolean',4),
('sourcing_request_status.open','sourcing_request_status','open',1),('sourcing_request_status.paused','sourcing_request_status','paused',2),('sourcing_request_status.closed','sourcing_request_status','closed',3),
('engagement_status.invited','engagement_status','invited',1),('engagement_status.accepted','engagement_status','accepted',2),('engagement_status.declined','engagement_status','declined',3),('engagement_status.revoked','engagement_status','revoked',4),
('sourced_candidate_status.submitted','sourced_candidate_status','submitted',1),('sourced_candidate_status.reviewing','sourced_candidate_status','reviewing',2),('sourced_candidate_status.accepted','sourced_candidate_status','accepted',3),('sourced_candidate_status.rejected','sourced_candidate_status','rejected',4),
('outreach_channel.email','outreach_channel','email',1),('outreach_channel.phone','outreach_channel','phone',2),('outreach_channel.platform','outreach_channel','platform',3),
('outreach_outcome.sent','outreach_outcome','sent',1),('outreach_outcome.replied','outreach_outcome','replied',2),('outreach_outcome.declined','outreach_outcome','declined',3),('outreach_outcome.bounced','outreach_outcome','bounced',4),
('gig_worker_status.active','gig_worker_status','active',1),('gig_worker_status.inactive','gig_worker_status','inactive',2),
('gig_service_category.software','gig_service_category','software',1),('gig_service_category.design','gig_service_category','design',2),('gig_service_category.operations','gig_service_category','operations',3),('gig_service_category.field_work','gig_service_category','field_work',4),('gig_service_category.other','gig_service_category','other',5),
('gig_rate_unit.hour','gig_rate_unit','hour',1),('gig_rate_unit.day','gig_rate_unit','day',2),('gig_rate_unit.fixed','gig_rate_unit','fixed',3),
('gig_availability_status.available','gig_availability_status','available',1),('gig_availability_status.unavailable','gig_availability_status','unavailable',2),
('gig_request_status.open','gig_request_status','open',1),('gig_request_status.paused','gig_request_status','paused',2),('gig_request_status.filled','gig_request_status','filled',3),('gig_request_status.cancelled','gig_request_status','cancelled',4),
('gig_pricing_type.fixed','gig_pricing_type','fixed',1),('gig_pricing_type.hourly','gig_pricing_type','hourly',2),('gig_pricing_type.daily','gig_pricing_type','daily',3),
('gig_application_status.applied','gig_application_status','applied',1),('gig_application_status.accepted','gig_application_status','accepted',2),('gig_application_status.rejected','gig_application_status','rejected',3),('gig_application_status.withdrawn','gig_application_status','withdrawn',4),
('gig_assignment_status.assigned','gig_assignment_status','assigned',1),('gig_assignment_status.in_progress','gig_assignment_status','in_progress',2),('gig_assignment_status.completed','gig_assignment_status','completed',3),('gig_assignment_status.cancelled','gig_assignment_status','cancelled',4),
('gig_worker_list_type.favourite','gig_worker_list_type','favourite',1),('gig_worker_list_type.blacklist','gig_worker_list_type','blacklist',2),
('wallet_status.active','wallet_status','active',1),('wallet_status.frozen','wallet_status','frozen',2),
('wallet_entry_type.credit','wallet_entry_type','credit',1),('wallet_entry_type.debit','wallet_entry_type','debit',2),('wallet_entry_type.refund','wallet_entry_type','refund',3),('wallet_entry_type.adjustment','wallet_entry_type','adjustment',4),
('payment_status.created','payment_status','created',1),('payment_status.pending','payment_status','pending',2),('payment_status.succeeded','payment_status','succeeded',3),('payment_status.failed','payment_status','failed',4),('payment_status.cancelled','payment_status','cancelled',5),
('invoice_status.issued','invoice_status','issued',1),('invoice_status.paid','invoice_status','paid',2),('invoice_status.void','invoice_status','void',3),
('refund_status.requested','refund_status','requested',1),('refund_status.processed','refund_status','processed',2),('refund_status.failed','refund_status','failed',3),
('licence_status.active','licence_status','active',1),('licence_status.suspended','licence_status','suspended',2),('licence_status.expired','licence_status','expired',3),
('subscription_period_status.active','subscription_period_status','active',1),('subscription_period_status.ended','subscription_period_status','ended',2),('subscription_period_status.cancelled','subscription_period_status','cancelled',3),
('device_type.desktop','device_type','desktop',1),('device_type.mobile','device_type','mobile',2),('device_type.tablet','device_type','tablet',3),('device_type.other','device_type','other',4),
('session_end_reason.logout','session_end_reason','logout',1),('session_end_reason.expired','session_end_reason','expired',2),('session_end_reason.revoked','session_end_reason','revoked',3),('session_end_reason.device_replaced','session_end_reason','device_replaced',4),
('notification_type.application_update','notification_type','application_update',1),('notification_type.job_alert','notification_type','job_alert',2),('notification_type.gig_update','notification_type','gig_update',3),('notification_type.billing','notification_type','billing',4),
('notification_channel.email','notification_channel','email',1),('notification_channel.sms','notification_channel','sms',2),('notification_channel.push','notification_channel','push',3),('notification_channel.in_app','notification_channel','in_app',4),
('notification_delivery_status.queued','notification_delivery_status','queued',1),('notification_delivery_status.sent','notification_delivery_status','sent',2),('notification_delivery_status.delivered','notification_delivery_status','delivered',3),('notification_delivery_status.failed','notification_delivery_status','failed',4),
('outbox_status.pending','outbox_status','pending',1),('outbox_status.retry','outbox_status','retry',2),('outbox_status.processing','outbox_status','processing',3),('outbox_status.processed','outbox_status','processed',4),('outbox_status.dead_letter','outbox_status','dead_letter',5),
('inbox_status.received','inbox_status','received',1),('inbox_status.processing','inbox_status','processing',2),('inbox_status.processed','inbox_status','processed',3),('inbox_status.failed','inbox_status','failed',4),
('ticket_status.open','ticket_status','open',1),('ticket_status.in_progress','ticket_status','in_progress',2),('ticket_status.resolved','ticket_status','resolved',3),('ticket_status.closed','ticket_status','closed',4),
('support_priority.low','support_priority','low',1),('support_priority.normal','support_priority','normal',2),('support_priority.high','support_priority','high',3),('support_priority.urgent','support_priority','urgent',4),
('profile_access_type.view','profile_access_type','view',1),('profile_access_type.download','profile_access_type','download',2)
ON CONFLICT(lookup_key) DO NOTHING;

INSERT INTO master.lookup_translation(lookup_key,language_code,display_name)
SELECT lookup_key,'en',initcap(replace(code,'_',' ')) FROM master.lookup_value
ON CONFLICT(lookup_key,language_code) DO NOTHING;

INSERT INTO master.currency(currency_code,currency_name,minor_unit) VALUES
('INR','Indian Rupee',2),('USD','US Dollar',2),('GBP','Pound Sterling',2),('SGD','Singapore Dollar',2),('CAD','Canadian Dollar',2),('AUD','Australian Dollar',2)
ON CONFLICT(currency_code) DO NOTHING;

INSERT INTO master.country(country_code,country_name,default_currency_code) VALUES
('IN','India','INR'),('US','United States','USD'),('GB','United Kingdom','GBP'),('SG','Singapore','SGD'),('CA','Canada','CAD'),('AU','Australia','AUD')
ON CONFLICT(country_code) DO NOTHING;
INSERT INTO master.skill(skill_code,canonical_name,category_code) VALUES
('python','Python','programming'),('sql','SQL','database'),('postgresql','PostgreSQL','database'),('java','Java','programming'),('cpp','C++','programming'),('communication','Communication','soft_skill'),('machine_learning','Machine Learning','ai_ml'),('react','React','frontend'),('linux','Linux','systems'),('docker','Docker','devops')
ON CONFLICT(skill_code) DO NOTHING;

INSERT INTO security.role_definition(role_code,role_name,scope_code,description) VALUES
('platform_admin','Platform administrator','platform','Cross-tenant platform operations with audited break-glass access.'),
('tenant_admin','Tenant administrator','tenant','Tenant configuration and membership administration.'),
('employer_admin','Employer administrator','tenant','Manage employer workspace, jobs, and assigned team.'),
('recruiter','Recruiter','resource','Operate on explicitly assigned job requirements.'),
('consultant','Consultant','resource','Source candidates only after an accepted engagement.'),
('placement_officer','Placement officer','tenant','University placement workflow with granted candidate/application visibility.'),
('candidate','Candidate','self','Own profile, applications, consent, and blocks.'),
('gig_worker','Gig worker','self','Separate gig profile and gig application workflow.'),
('billing_admin','Billing administrator','tenant','Manage plans, payments, invoices, wallet and seats.')
ON CONFLICT(role_code) DO NOTHING;
