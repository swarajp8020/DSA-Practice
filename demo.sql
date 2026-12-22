SELECT
    j.journey_id,
    j.name AS journey_name,
    n.node_id,
    n.node_code
FROM cern.chat_journey j
LEFT JOIN cern.chat_node n
    ON n.journey_id = j.journey_id
WHERE j.name = 'NOT_MET_AMB'
ORDER BY n.node_code;


---
-- UAT only. DBeaver Auto mode. Select this entire file and Execute SQL Statement.
-- Run ROLLBACK separately first if an earlier transaction is aborted.
-- Set dry_run to false only after reviewing a successful preview. Auto mode saves immediately.
DO $seed$
DECLARE
 dry_run CONSTANT boolean := true;
 stage text := 'checking batch IDs';
 inserted_sessions integer;
 inserted_history integer := 0;
 expected_history integer := 2;
 invalid_codes text;
 outcome_rows integer;
 v_journey cern.chat_journey.journey_id%TYPE;
 v_add_money_menu cern.chat_node.node_id%TYPE;
 v_end_pay_now cern.chat_node.node_id%TYPE;
 v_end_money_coming cern.chat_node.node_id%TYPE;
 v_end_unaware cern.chat_node.node_id%TYPE;
 v_end_low_use cern.chat_node.node_id%TYPE;
BEGIN
 IF EXISTS(SELECT FROM cern.chat_session WHERE ref_batch_id IN ('9900122200001','9900122200002'))
 OR EXISTS(SELECT FROM cern.customer_communication_request WHERE ref_batch_id IN ('9900122200001','9900122200002'))
 THEN RAISE EXCEPTION 'Fixture batch already in use'; END IF;
 IF EXISTS(SELECT FROM cern.chat_session WHERE session_id IN ('a1222026-0000-4000-8000-000000000001','a1222026-0000-4000-8000-000000000002','a1222026-0000-4000-8000-000000000003','a1222026-0000-4000-8000-000000000004','a1222026-0000-4000-8000-000000000005','a1222026-0000-4000-8000-000000000006','a1222026-0000-4000-8000-000000000007','a1222026-0000-4000-8000-000000000008','a1222026-0000-4000-8000-000000000009','a1222026-0000-4000-8000-000000000010','a1222026-0000-4000-8000-000000000011','a1222026-0000-4000-8000-000000000012','a1222026-0000-4000-8000-000000000013','a1222026-0000-4000-8000-000000000014','a1222026-0000-4000-8000-000000000015'))
 THEN RAISE EXCEPTION 'Fixture session IDs already exist'; END IF;

 stage := 'expected exactly one NOT_MET_AMB journey';
 SELECT j.journey_id INTO STRICT v_journey FROM cern.chat_journey j WHERE j.name='NOT_MET_AMB';
 stage := 'checking UAT node codes';
 SELECT string_agg(x.code || ' matches=' || x.matches, ', ' ORDER BY x.code)
 INTO invalid_codes
 FROM (
   SELECT e.code, count(n.node_id) AS matches
   FROM (VALUES ('ADD_MONEY_MENU'),('END_PAY_NOW'),('END_MONEY_COMING'),
                ('END_UNAWARE'),('END_LOW_USE')) e(code)
   LEFT JOIN cern.chat_node n ON n.journey_id=v_journey AND n.node_code=e.code
   GROUP BY e.code
 ) x WHERE x.matches > 1 OR (x.matches=0 AND x.code <> 'ADD_MONEY_MENU');
 IF invalid_codes IS NOT NULL THEN
   RAISE EXCEPTION 'Check NOT_MET_AMB node codes: %',invalid_codes;
 END IF;
 SELECT n.node_id INTO v_add_money_menu FROM cern.chat_node n
 WHERE n.journey_id=v_journey AND n.node_code='ADD_MONEY_MENU';
 IF v_add_money_menu IS NULL THEN
   RAISE NOTICE 'No ADD_MONEY_MENU. Skipping 5 menu visits. In-progress session has no current node.';
 ELSE
   expected_history := 7;
 END IF;
 stage := 'expected exactly one END_PAY_NOW node';
 SELECT n.node_id INTO STRICT v_end_pay_now FROM cern.chat_node n
 WHERE n.journey_id=v_journey AND n.node_code='END_PAY_NOW';
 stage := 'expected exactly one END_MONEY_COMING node';
 SELECT n.node_id INTO STRICT v_end_money_coming FROM cern.chat_node n
 WHERE n.journey_id=v_journey AND n.node_code='END_MONEY_COMING';
 stage := 'expected exactly one END_UNAWARE node';
 SELECT n.node_id INTO STRICT v_end_unaware FROM cern.chat_node n
 WHERE n.journey_id=v_journey AND n.node_code='END_UNAWARE';
 stage := 'expected exactly one END_LOW_USE node';
 SELECT n.node_id INTO STRICT v_end_low_use FROM cern.chat_node n
 WHERE n.journey_id=v_journey AND n.node_code='END_LOW_USE';

 stage := 'inserting chat_session';
INSERT INTO cern.chat_session (session_id,ref_batch_id,business_dt,journey_id,status,current_node_id,channel,request_id,child_id,customer_account_no) VALUES
('a1222026-0000-4000-8000-000000000001','9900122200001','2026-12-15',v_journey,'COMPLETED',v_end_pay_now,'SMS','b1222026-0000-4000-8000-000000000001','b1222026-0000-4000-8000-000000000001-1','00000992200001'),
('a1222026-0000-4000-8000-000000000002','9900122200001','2026-12-15',v_journey,'COMPLETED',v_end_money_coming,'SMS','b1222026-0000-4000-8000-000000000002','b1222026-0000-4000-8000-000000000002-1','00000992200002'),
('a1222026-0000-4000-8000-000000000003','9900122200001','2026-12-15',v_journey,'NOT_STARTED',NULL,'SMS','b1222026-0000-4000-8000-000000000003','b1222026-0000-4000-8000-000000000003-1','00000992200003'),
('a1222026-0000-4000-8000-000000000004','9900122200001','2026-12-15',v_journey,'COMPLETED',v_end_unaware,'EMAIL','b1222026-0000-4000-8000-000000000004','b1222026-0000-4000-8000-000000000004-1','00000992200004'),
('a1222026-0000-4000-8000-000000000005','9900122200001','2026-12-15',v_journey,'IN_PROGRESS',v_add_money_menu,'EMAIL','b1222026-0000-4000-8000-000000000005','b1222026-0000-4000-8000-000000000005-1','00000992200005'),
('a1222026-0000-4000-8000-000000000006','9900122200001','2026-12-15',v_journey,'NOT_STARTED',NULL,'EMAIL','b1222026-0000-4000-8000-000000000006','b1222026-0000-4000-8000-000000000006-1','00000992200006'),
('a1222026-0000-4000-8000-000000000007','9900122200001','2026-12-15',v_journey,'COMPLETED',v_end_low_use,'WHATSAPP','b1222026-0000-4000-8000-000000000007','b1222026-0000-4000-8000-000000000007-1','00000992200007'),
('a1222026-0000-4000-8000-000000000008','9900122200001','2026-12-15',v_journey,'COMPLETED',v_end_pay_now,'WHATSAPP','b1222026-0000-4000-8000-000000000008','b1222026-0000-4000-8000-000000000008-1','00000992200008'),
('a1222026-0000-4000-8000-000000000009','9900122200001','2026-12-15',v_journey,'NOT_STARTED',NULL,'WHATSAPP','b1222026-0000-4000-8000-000000000009','b1222026-0000-4000-8000-000000000009-1','00000992200009'),
('a1222026-0000-4000-8000-000000000010','9900122200002','2026-12-16',v_journey,'COMPLETED',v_end_money_coming,'SMS','b1222026-0000-4000-8000-000000000010','b1222026-0000-4000-8000-000000000010-1','00000992200010'),
('a1222026-0000-4000-8000-000000000011','9900122200002','2026-12-16',v_journey,'COMPLETED',v_end_money_coming,'WHATSAPP','b1222026-0000-4000-8000-000000000011','b1222026-0000-4000-8000-000000000011-1','00000992200011'),
('a1222026-0000-4000-8000-000000000012','9900122200002','2026-12-16',v_journey,'COMPLETED',v_end_money_coming,'ALL_CHANNELS','b1222026-0000-4000-8000-000000000012','b1222026-0000-4000-8000-000000000012-1','00000992200012'),
('a1222026-0000-4000-8000-000000000013','9900122200002','2026-12-17',v_journey,'COMPLETED',v_end_money_coming,'ALL_CHANNELS','b1222026-0000-4000-8000-000000000013','b1222026-0000-4000-8000-000000000013-1','00000992200013'),
('a1222026-0000-4000-8000-000000000014','9900122200002','2026-12-17',v_journey,'NOT_STARTED',NULL,'EMAIL','b1222026-0000-4000-8000-000000000014','b1222026-0000-4000-8000-000000000014-1','00000992200014'),
('a1222026-0000-4000-8000-000000000015','9900122200002','2026-12-17',v_journey,'NOT_STARTED',NULL,'SMS','b1222026-0000-4000-8000-000000000015','b1222026-0000-4000-8000-000000000015-1','00000992200015');
GET DIAGNOSTICS inserted_sessions = ROW_COUNT;
stage := 'inserting chat_node_history';
IF v_add_money_menu IS NOT NULL THEN
INSERT INTO cern.chat_node_history (session_id,node_id) VALUES
('a1222026-0000-4000-8000-000000000001',v_add_money_menu),
('a1222026-0000-4000-8000-000000000002',v_add_money_menu),
('a1222026-0000-4000-8000-000000000004',v_add_money_menu),
('a1222026-0000-4000-8000-000000000007',v_add_money_menu),
('a1222026-0000-4000-8000-000000000008',v_add_money_menu);
GET DIAGNOSTICS inserted_history = ROW_COUNT;
END IF;
INSERT INTO cern.chat_node_history (session_id,node_id) VALUES
('a1222026-0000-4000-8000-000000000001',v_end_pay_now),
('a1222026-0000-4000-8000-000000000008',v_end_money_coming);
GET DIAGNOSTICS outcome_rows = ROW_COUNT;
inserted_history := inserted_history + outcome_rows;
stage := 'checking row counts';
IF inserted_sessions <> 15 OR inserted_history <> expected_history THEN
 RAISE EXCEPTION 'Unexpected rows: % sessions, % history', inserted_sessions, inserted_history;
END IF;
stage := 'checking deferred constraints';
SET CONSTRAINTS ALL IMMEDIATE;
IF dry_run THEN
 stage := 'preview complete';
 RAISE EXCEPTION USING ERRCODE='Z9991', MESSAGE='Undo preview';
END IF;
RAISE NOTICE 'Inserted % sessions and % history rows', inserted_sessions, inserted_history;
EXCEPTION
 WHEN SQLSTATE 'Z9991' THEN
   IF stage <> 'preview complete' THEN RAISE; END IF;
   RAISE NOTICE 'Dry run passed: % sessions and % history rows rolled back', inserted_sessions, inserted_history;
 WHEN OTHERS THEN
   RAISE NOTICE 'Failed at % [%]: %', stage, SQLSTATE, SQLERRM;
   RAISE;
END;
$seed$;
