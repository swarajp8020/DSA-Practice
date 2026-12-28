-- Run each SELECT separately. The first shows exactly which request channels match.
SELECT s.channel AS session_channel, r.channel AS request_channel,
       count(*) AS joined_rows, count(DISTINCT s.session_id) AS sessions,
       count(*) FILTER (WHERE r.id IS NULL) AS unmatched
FROM cern.chat_session s
JOIN cern.chat_journey j ON j.journey_id=s.journey_id
LEFT JOIN cern.customer_communication_request r
 ON r.ref_batch_id=s.ref_batch_id AND r.id=s.request_id AND r.child_id=s.child_id
WHERE s.ref_batch_id='1788764663895' AND s.business_dt=DATE '2026-12-23'
 AND j.name='NOT_MET_AMB_DYNAMIC'
GROUP BY 1,2 ORDER BY 1,2;

-- Check dynamic journey codes before interpreting outcomes.
SELECT j.name,n.node_id,n.node_code FROM cern.chat_journey j
LEFT JOIN cern.chat_node n ON n.journey_id=j.journey_id
WHERE j.name='NOT_MET_AMB_DYNAMIC' ORDER BY 2;

-- Exact live repository result, per resolved channel. Sum total_sessions across rows.

WITH eligible AS (
    SELECT s.ref_batch_id, CAST('NOT_MET_AMB' AS text) AS use_case, s.business_dt
    FROM cern.chat_session s
    JOIN cern.chat_journey j ON j.journey_id = s.journey_id
    WHERE j.name IN ('NOT_MET_AMB','NOT_MET_AMB_DYNAMIC') AND s.ref_batch_id IS NOT NULL AND s.ref_batch_id='1788764663895' AND s.business_dt=DATE '2026-12-23'
), batches AS (
    SELECT ref_batch_id, use_case,
           CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
    FROM eligible GROUP BY ref_batch_id, use_case
), selected AS (
    SELECT * FROM batches
    ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, use_case
    LIMIT 20 OFFSET 0
), linked AS (
    SELECT b.ref_batch_id, b.use_case, b.business_dt, s.session_id,
           s.journey_id, s.status, s.current_node_id,
           upper(trim(r.channel)) AS rc, upper(trim(s.channel)) AS sc
    FROM selected b JOIN cern.chat_session s ON s.ref_batch_id = b.ref_batch_id
    JOIN cern.chat_journey j ON j.journey_id = s.journey_id AND j.name IN ('NOT_MET_AMB','NOT_MET_AMB_DYNAMIC')
    LEFT JOIN cern.customer_communication_request r
      ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
    WHERE 1=1 AND s.ref_batch_id='1788764663895' AND s.business_dt=DATE '2026-12-23'
), sessions AS (
    SELECT l.*,
           CASE WHEN rc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN rc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN rc = 'SMS' THEN 'SMS'
                WHEN sc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN sc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN sc = 'SMS' THEN 'SMS'
                ELSE 'UNKNOWN' END AS channel
    FROM linked l

), visits AS (
    SELECT s.session_id, n.node_code FROM sessions s
    JOIN cern.chat_node_history h ON h.session_id = s.session_id
    JOIN cern.chat_node n ON n.node_id = h.node_id AND n.journey_id = s.journey_id
    UNION ALL
    SELECT s.session_id, n.node_code FROM sessions s
    JOIN cern.chat_node n ON n.node_id = s.current_node_id AND n.journey_id = s.journey_id
), flags AS (
    SELECT session_id,
           max(CASE WHEN node_code='ADD_MONEY_MENU' THEN 1 ELSE 0 END) AS menu,
           max(CASE WHEN node_code='END_PAY_NOW' THEN 1 ELSE 0 END) AS pay_now,
           max(CASE WHEN node_code='END_MONEY_COMING' THEN 1 ELSE 0 END) AS soon,
           max(CASE WHEN node_code='END_UNAWARE' THEN 1 ELSE 0 END) AS unaware,
           max(CASE WHEN node_code='END_LOW_USE' THEN 1 ELSE 0 END) AS low_use
    FROM visits GROUP BY session_id
), marked AS (
    SELECT s.*, f.session_id AS visited, f.menu, f.pay_now, f.soon, f.unaware, f.low_use,
           coalesce(f.pay_now + f.soon + f.unaware + f.low_use, 0) AS choices
    FROM sessions s LEFT JOIN flags f ON f.session_id = s.session_id
), results AS (
    SELECT ref_batch_id, use_case, business_dt, channel,
           count(*) AS total_sessions,
           count(*) FILTER (WHERE status='NOT_STARTED') AS not_started,
           coalesce(sum(menu),0) AS menu_count,
           count(*) FILTER (WHERE choices>0) AS chose_any,
           count(*) FILTER (WHERE visited IS NULL) AS no_node,
           count(*) FILTER (WHERE choices>1) AS multiple,
           coalesce(sum(pay_now),0) AS pay_count, coalesce(sum(soon),0) AS soon_count,
           coalesce(sum(unaware),0) AS unaware_count, coalesce(sum(low_use),0) AS low_count
    FROM marked GROUP BY ref_batch_id, use_case, business_dt, channel

)
-- Preserve the true total even for an out-of-range page.
SELECT t.batch_count, r.ref_batch_id, r.use_case, r.business_dt, r.channel,
       r.total_sessions, r.not_started, r.menu_count, r.chose_any, r.no_node, r.multiple,
       r.pay_count, r.soon_count, r.unaware_count, r.low_count
FROM (SELECT count(*) AS batch_count FROM batches) t LEFT JOIN results r ON TRUE
ORDER BY r.business_dt DESC NULLS LAST, r.ref_batch_id DESC, r.use_case,
         CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END
;
