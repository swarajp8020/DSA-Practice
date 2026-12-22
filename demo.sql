SELECT
    table_name,
    column_name,
    data_type,
    character_maximum_length,
    is_nullable,
    column_default
FROM information_schema.columns
WHERE table_schema = 'cern'
AND table_name IN (
    'chat_session',
    'chat_node_history'
)
AND is_nullable = 'NO'
ORDER BY table_name, ordinal_position;

-- UAT only. DBeaver Auto mode. Select this entire file and Execute SQL Statement.
-- Run ROLLBACK separately first if an earlier transaction is aborted.
-- Set dry_run to false only after reviewing a successful preview. Auto mode saves immediately.
-- Batch 1: 9 sessions, 3 not started, 5 chose, 1 multiple. INTRO is not an options menu.
-- Batch 2: 6 sessions, 4 chose money coming soon, 2 unresolved channels, two dates.
-- No request, journey or node definitions are written. Uses session channel fallback.
DO $seed$
DECLARE
 dry_run CONSTANT boolean := true;
 stage text := 'checking batch IDs';
 inserted_sessions integer;
 inserted_history integer;
 missing_fields text;
BEGIN
 stage := 'checking required columns on both tables';
 SELECT string_agg(c.table_name || '.' || c.column_name || ' (' || c.udt_name || ')',
                   ', ' ORDER BY c.table_name, c.ordinal_position)
 INTO missing_fields
 FROM information_schema.columns c
 WHERE c.table_schema='cern'
   AND c.is_nullable='NO' AND c.column_default IS NULL
   AND c.is_identity='NO' AND c.is_generated='NEVER'
   AND ((c.table_name='chat_session' AND c.column_name NOT IN
         ('session_id','ref_batch_id','business_dt','journey_id','status',
          'channel','request_id','child_id','customer_account_no','phone_number','current_node_id'))
     OR (c.table_name='chat_node_history' AND c.column_name NOT IN ('session_id','node_id')));
 IF missing_fields IS NOT NULL THEN
   RAISE EXCEPTION 'Missing required columns in seed: %',missing_fields;
 END IF;
 stage := 'checking batch IDs';
 IF EXISTS(SELECT FROM cern.chat_session WHERE ref_batch_id IN ('9900122200001','9900122200002'))
 OR EXISTS(SELECT FROM cern.customer_communication_request WHERE ref_batch_id IN ('9900122200001','9900122200002'))
 THEN RAISE EXCEPTION 'Fixture batch already in use'; END IF;
 IF EXISTS(SELECT FROM cern.chat_session WHERE session_id IN ('a1222026-0000-4000-8000-000000000001','a1222026-0000-4000-8000-000000000002','a1222026-0000-4000-8000-000000000003','a1222026-0000-4000-8000-000000000004','a1222026-0000-4000-8000-000000000005','a1222026-0000-4000-8000-000000000006','a1222026-0000-4000-8000-000000000007','a1222026-0000-4000-8000-000000000008','a1222026-0000-4000-8000-000000000009','a1222026-0000-4000-8000-000000000010','a1222026-0000-4000-8000-000000000011','a1222026-0000-4000-8000-000000000012','a1222026-0000-4000-8000-000000000013','a1222026-0000-4000-8000-000000000014','a1222026-0000-4000-8000-000000000015'))
 THEN RAISE EXCEPTION 'Fixture session IDs already exist'; END IF;

 stage := 'checking UAT journey 1 and its four node IDs';
 IF NOT EXISTS (SELECT 1 FROM cern.chat_journey WHERE journey_id=1 AND name='NOT_MET_AMB')
 OR EXISTS (
   SELECT 1 FROM (VALUES (100,'INTRO'),(110,'END_MONEY_COMING'),
                         (120,'END_UNAWARE'),(130,'END_LOW_USE')) AS expected(id,code)
   WHERE NOT EXISTS (SELECT 1 FROM cern.chat_node n
                     WHERE n.journey_id=1 AND n.node_id=expected.id AND n.node_code=expected.code)
 ) THEN
   RAISE EXCEPTION 'Expected NOT_MET_AMB journey 1 with nodes 100, 110, 120, 130. Verify UAT connection.';
 END IF;
 stage := 'inserting chat_session';
INSERT INTO cern.chat_session (session_id,ref_batch_id,business_dt,journey_id,status,current_node_id,channel,request_id,child_id,customer_account_no,phone_number) VALUES
('a1222026-0000-4000-8000-000000000001','9900122200001','2026-12-15',1,'COMPLETED',110,'SMS','b1222026-0000-4000-8000-000000000001','b1222026-0000-4000-8000-000000000001-1','00000992200001','0000000001'),
('a1222026-0000-4000-8000-000000000002','9900122200001','2026-12-15',1,'COMPLETED',110,'SMS','b1222026-0000-4000-8000-000000000002','b1222026-0000-4000-8000-000000000002-1','00000992200002','0000000002'),
('a1222026-0000-4000-8000-000000000003','9900122200001','2026-12-15',1,'NOT_STARTED',NULL,'SMS','b1222026-0000-4000-8000-000000000003','b1222026-0000-4000-8000-000000000003-1','00000992200003','0000000003'),
('a1222026-0000-4000-8000-000000000004','9900122200001','2026-12-15',1,'COMPLETED',120,'EMAIL','b1222026-0000-4000-8000-000000000004','b1222026-0000-4000-8000-000000000004-1','00000992200004','0000000004'),
('a1222026-0000-4000-8000-000000000005','9900122200001','2026-12-15',1,'IN_PROGRESS',100,'EMAIL','b1222026-0000-4000-8000-000000000005','b1222026-0000-4000-8000-000000000005-1','00000992200005','0000000005'),
('a1222026-0000-4000-8000-000000000006','9900122200001','2026-12-15',1,'NOT_STARTED',NULL,'EMAIL','b1222026-0000-4000-8000-000000000006','b1222026-0000-4000-8000-000000000006-1','00000992200006','0000000006'),
('a1222026-0000-4000-8000-000000000007','9900122200001','2026-12-15',1,'COMPLETED',130,'WHATSAPP','b1222026-0000-4000-8000-000000000007','b1222026-0000-4000-8000-000000000007-1','00000992200007','0000000007'),
('a1222026-0000-4000-8000-000000000008','9900122200001','2026-12-15',1,'COMPLETED',120,'WHATSAPP','b1222026-0000-4000-8000-000000000008','b1222026-0000-4000-8000-000000000008-1','00000992200008','0000000008'),
('a1222026-0000-4000-8000-000000000009','9900122200001','2026-12-15',1,'NOT_STARTED',NULL,'WHATSAPP','b1222026-0000-4000-8000-000000000009','b1222026-0000-4000-8000-000000000009-1','00000992200009','0000000009'),
('a1222026-0000-4000-8000-000000000010','9900122200002','2026-12-16',1,'COMPLETED',110,'SMS','b1222026-0000-4000-8000-000000000010','b1222026-0000-4000-8000-000000000010-1','00000992200010','0000000010'),
('a1222026-0000-4000-8000-000000000011','9900122200002','2026-12-16',1,'COMPLETED',110,'WHATSAPP','b1222026-0000-4000-8000-000000000011','b1222026-0000-4000-8000-000000000011-1','00000992200011','0000000011'),
('a1222026-0000-4000-8000-000000000012','9900122200002','2026-12-16',1,'COMPLETED',110,'ALL_CHANNELS','b1222026-0000-4000-8000-000000000012','b1222026-0000-4000-8000-000000000012-1','00000992200012','0000000012'),
('a1222026-0000-4000-8000-000000000013','9900122200002','2026-12-17',1,'COMPLETED',110,'ALL_CHANNELS','b1222026-0000-4000-8000-000000000013','b1222026-0000-4000-8000-000000000013-1','00000992200013','0000000013'),
('a1222026-0000-4000-8000-000000000014','9900122200002','2026-12-17',1,'NOT_STARTED',NULL,'EMAIL','b1222026-0000-4000-8000-000000000014','b1222026-0000-4000-8000-000000000014-1','00000992200014','0000000014'),
('a1222026-0000-4000-8000-000000000015','9900122200002','2026-12-17',1,'NOT_STARTED',NULL,'SMS','b1222026-0000-4000-8000-000000000015','b1222026-0000-4000-8000-000000000015-1','00000992200015','0000000015');
GET DIAGNOSTICS inserted_sessions = ROW_COUNT;
stage := 'inserting chat_node_history';
INSERT INTO cern.chat_node_history (session_id,node_id) VALUES
('a1222026-0000-4000-8000-000000000001',100),
('a1222026-0000-4000-8000-000000000001',110),
('a1222026-0000-4000-8000-000000000002',100),
('a1222026-0000-4000-8000-000000000004',100),
('a1222026-0000-4000-8000-000000000007',100),
('a1222026-0000-4000-8000-000000000008',100),
('a1222026-0000-4000-8000-000000000008',110);

GET DIAGNOSTICS inserted_history = ROW_COUNT;
stage := 'checking row counts';
IF inserted_sessions <> 15 OR inserted_history <> 7 THEN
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
