-- Demonstrates that one worker cannot hold overlapping active gig assignments.
-- Requires demo_seed.sql. Run as database owner on a disposable branch; changes are rolled back.
BEGIN;
SELECT security.set_request_context('00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000102');
INSERT INTO gig.gig_request(id,tenant_id,requester_organisation_id,public_id,title,description,service_category_key,start_at,end_at,capacity,pricing_type_key,price_amount,currency_code)
VALUES
('00000000-0000-4000-8000-000000000711','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000202','TEST-GIG-A','Overlap test A','Integrity test','gig_service_category.design',now()+interval '40 days',now()+interval '42 days',1,'gig_pricing_type.fixed',100,'INR'),
('00000000-0000-4000-8000-000000000712','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000202','TEST-GIG-B','Overlap test B','Integrity test','gig_service_category.design',now()+interval '41 days',now()+interval '43 days',1,'gig_pricing_type.fixed',100,'INR')
ON CONFLICT(id) DO NOTHING;
INSERT INTO gig.gig_application(id,tenant_id,gig_request_id,gig_worker_profile_id)
VALUES
('00000000-0000-4000-8000-000000000713','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000711','00000000-0000-4000-8000-000000000701'),
('00000000-0000-4000-8000-000000000714','00000000-0000-4000-8000-000000000102','00000000-0000-4000-8000-000000000712','00000000-0000-4000-8000-000000000701')
ON CONFLICT(id) DO NOTHING;
DO $$
DECLARE v_assignment uuid;
BEGIN
 v_assignment:=gig.accept_gig_application('00000000-0000-4000-8000-000000000713','00000000-0000-4000-8000-000000000004');
 BEGIN
  PERFORM gig.accept_gig_application('00000000-0000-4000-8000-000000000714','00000000-0000-4000-8000-000000000004');
  RAISE EXCEPTION 'Expected overlapping assignment to fail';
 EXCEPTION WHEN exclusion_violation THEN NULL;
 END;
 IF (SELECT accepted_count FROM gig.gig_request WHERE id='00000000-0000-4000-8000-000000000712')<>0 THEN
  RAISE EXCEPTION 'Capacity increment was not rolled back after overlap violation';
 END IF;
END $$;
ROLLBACK;
