--tep 1. Validate inserted sessions

SELECT
    ref_batch_id,
    COUNT(*) AS total_sessions,
    COUNT(DISTINCT session_id) AS unique_sessions,
    MIN(business_dt) AS min_business_date,
    MAX(business_dt) AS max_business_date
FROM cern.chat_session
WHERE ref_batch_id IN (
    '9900122200001',
    '9900122200002'
)
GROUP BY ref_batch_id
ORDER BY ref_batch_id;


--2.

SELECT
    s.ref_batch_id,
    n.node_code,
    COUNT(*) AS history_count
FROM cern.chat_node_history h
JOIN cern.chat_session s
    ON s.session_id = h.session_id
JOIN cern.chat_node n
    ON n.node_id = h.node_id
   AND n.journey_id = s.journey_id
WHERE s.ref_batch_id IN (
    '9900122200001',
    '9900122200002'
)
GROUP BY
    s.ref_batch_id,
    n.node_code
ORDER BY
    s.ref_batch_id,
    n.node_code;



