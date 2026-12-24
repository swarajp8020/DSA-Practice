-- Read only. Replace the date and batch in each statement. Run separately.
SELECT current_database(), current_user, current_schema(), pg_is_in_recovery();

-- Look up the batch WITHOUT a date restriction to catch a different business date.
SELECT s.ref_batch_id, s.business_dt, s.journey_id, j.name AS journey_name,
       s.channel AS session_channel, r.channel AS request_channel,
       count(*) AS joined_rows, count(DISTINCT s.session_id) AS sessions,
       count(*) FILTER (WHERE r.id IS NULL) AS unmatched_requests
FROM cern.chat_session s
LEFT JOIN cern.chat_journey j ON j.journey_id = s.journey_id
LEFT JOIN cern.customer_communication_request r
  ON r.ref_batch_id=s.ref_batch_id AND r.id=s.request_id AND r.child_id=s.child_id
WHERE s.ref_batch_id='9900122200001'
GROUP BY 1,2,3,4,5,6 ORDER BY 2,3,5;

-- Check the requested date independently, including missing or unsupported journeys.
SELECT s.ref_batch_id, j.name, s.channel, count(*) AS sessions
FROM cern.chat_session s LEFT JOIN cern.chat_journey j ON j.journey_id=s.journey_id
WHERE s.business_dt=DATE '2026-12-15'
GROUP BY 1,2,3 ORDER BY 1,2,3;

-- Requests alone do not establish a session.
SELECT r.channel, count(*) AS requests
FROM cern.customer_communication_request r WHERE r.ref_batch_id='9900122200001'
GROUP BY 1;

-- Expect zero rows. Multiple matches can inflate old and new totals.
SELECT count(*) AS copies, count(*) OVER () AS duplicated_keys
FROM cern.customer_communication_request
WHERE ref_batch_id='9900122200001'
GROUP BY ref_batch_id,id,child_id HAVING count(*)>1 LIMIT 10;

SELECT tablename,indexname,indexdef FROM pg_indexes
WHERE schemaname='cern' AND tablename IN
('chat_session','customer_communication_request','chat_node_history')
ORDER BY 1,2;
