-- UAT only, run each statement separately. EXPLAIN ANALYZE actually runs each SELECT.
-- After refreshing and with stable input, zero rows means parity for this filtered page.
WITH source_page AS (
WITH linked AS (
    SELECT s.ref_batch_id, j.name AS use_case, s.business_dt, s.session_id,
           s.journey_id, s.status, s.current_node_id,
           upper(trim(r.channel)) AS rc, upper(trim(s.channel)) AS sc
    FROM cern.chat_session s
    JOIN cern.chat_journey j ON j.journey_id = s.journey_id
    LEFT JOIN cern.customer_communication_request r
      ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
    WHERE j.name = 'NOT_MET_AMB' AND s.ref_batch_id IS NOT NULL
       AND s.business_dt = DATE '2026-12-15'
), resolved AS (
    SELECT l.*,
           CASE WHEN rc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN rc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN rc = 'SMS' THEN 'SMS'
                WHEN sc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN sc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN sc = 'SMS' THEN 'SMS'
                ELSE 'UNKNOWN' END AS channel
    FROM linked l
), eligible AS (
    SELECT * FROM resolved WHERE 1=1 AND channel IN ('SMS','EMAIL')
), batches AS (
    SELECT ref_batch_id, use_case,
           CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
    FROM eligible GROUP BY ref_batch_id, use_case
), selected AS (
    SELECT * FROM batches
    ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, use_case
    LIMIT 20 OFFSET 0
), sessions AS (
    SELECT e.session_id, e.journey_id, e.current_node_id, e.status, e.channel,
           b.ref_batch_id, b.use_case, b.business_dt
    FROM selected b JOIN eligible e
      ON e.ref_batch_id = b.ref_batch_id AND e.use_case = b.use_case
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
         CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END), summary_page AS (
WITH eligible AS (
    SELECT * FROM cern.outreach_funnel_daily_v1 s
    WHERE 1=1  AND s.business_dt = DATE '2026-12-15' AND channel IN ('SMS','EMAIL')
), batches AS (
    SELECT ref_batch_id, use_case,
           CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
    FROM eligible GROUP BY ref_batch_id, use_case
), selected AS (
    SELECT * FROM batches
    ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, use_case
    LIMIT 20 OFFSET 0
), results AS (
    SELECT b.ref_batch_id, b.use_case, b.business_dt, e.channel,
           CAST(sum(e.total_sessions) AS bigint) AS total_sessions,
           CAST(sum(e.not_started) AS bigint) AS not_started,
           CAST(sum(e.menu_count) AS bigint) AS menu_count,
           CAST(sum(e.chose_any) AS bigint) AS chose_any,
           CAST(sum(e.no_node) AS bigint) AS no_node,
           CAST(sum(e.multiple) AS bigint) AS multiple,
           CAST(sum(e.pay_count) AS bigint) AS pay_count,
           CAST(sum(e.soon_count) AS bigint) AS soon_count,
           CAST(sum(e.unaware_count) AS bigint) AS unaware_count,
           CAST(sum(e.low_count) AS bigint) AS low_count
    FROM selected b JOIN eligible e USING (ref_batch_id, use_case)
    GROUP BY b.ref_batch_id, b.use_case, b.business_dt, e.channel
)
-- Preserve the true total even for an out-of-range page.
SELECT t.batch_count, r.ref_batch_id, r.use_case, r.business_dt, r.channel,
       r.total_sessions, r.not_started, r.menu_count, r.chose_any, r.no_node, r.multiple,
       r.pay_count, r.soon_count, r.unaware_count, r.low_count
FROM (SELECT count(*) AS batch_count FROM batches) t LEFT JOIN results r ON TRUE
ORDER BY r.business_dt DESC NULLS LAST, r.ref_batch_id DESC, r.use_case,
         CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END)
(SELECT * FROM source_page EXCEPT ALL SELECT * FROM summary_page)
UNION ALL
(SELECT * FROM summary_page EXCEPT ALL SELECT * FROM source_page);

-- Original, live page-first, then summary. Same unfiltered page.
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
WITH linked AS (
    SELECT s.ref_batch_id, j.name AS use_case, s.business_dt, s.session_id,
           s.journey_id, s.status, s.current_node_id,
           upper(trim(r.channel)) AS rc, upper(trim(s.channel)) AS sc
    FROM cern.chat_session s
    JOIN cern.chat_journey j ON j.journey_id = s.journey_id
    LEFT JOIN cern.customer_communication_request r
      ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
    WHERE j.name = 'NOT_MET_AMB' AND s.ref_batch_id IS NOT NULL
      
), resolved AS (
    SELECT l.*,
           CASE WHEN rc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN rc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN rc = 'SMS' THEN 'SMS'
                WHEN sc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN sc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN sc = 'SMS' THEN 'SMS'
                ELSE 'UNKNOWN' END AS channel
    FROM linked l
), eligible AS (
    SELECT * FROM resolved WHERE 1=1 
), batches AS (
    SELECT ref_batch_id, use_case,
           CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
    FROM eligible GROUP BY ref_batch_id, use_case
), selected AS (
    SELECT * FROM batches
    ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, use_case
    LIMIT 20 OFFSET 0
), sessions AS (
    SELECT e.session_id, e.journey_id, e.current_node_id, e.status, e.channel,
           b.ref_batch_id, b.use_case, b.business_dt
    FROM selected b JOIN eligible e
      ON e.ref_batch_id = b.ref_batch_id AND e.use_case = b.use_case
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
         CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END;

EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
WITH eligible AS (
    SELECT s.ref_batch_id, j.name AS use_case, s.business_dt
    FROM cern.chat_session s
    JOIN cern.chat_journey j ON j.journey_id = s.journey_id
    WHERE j.name = 'NOT_MET_AMB' AND s.ref_batch_id IS NOT NULL 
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
    JOIN cern.chat_journey j ON j.journey_id = s.journey_id AND j.name = b.use_case
    LEFT JOIN cern.customer_communication_request r
      ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
    WHERE 1=1 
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
         CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END;

EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
WITH eligible AS (
    SELECT * FROM cern.outreach_funnel_daily_v1 s
    WHERE 1=1  
), batches AS (
    SELECT ref_batch_id, use_case,
           CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
    FROM eligible GROUP BY ref_batch_id, use_case
), selected AS (
    SELECT * FROM batches
    ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, use_case
    LIMIT 20 OFFSET 0
), results AS (
    SELECT b.ref_batch_id, b.use_case, b.business_dt, e.channel,
           CAST(sum(e.total_sessions) AS bigint) AS total_sessions,
           CAST(sum(e.not_started) AS bigint) AS not_started,
           CAST(sum(e.menu_count) AS bigint) AS menu_count,
           CAST(sum(e.chose_any) AS bigint) AS chose_any,
           CAST(sum(e.no_node) AS bigint) AS no_node,
           CAST(sum(e.multiple) AS bigint) AS multiple,
           CAST(sum(e.pay_count) AS bigint) AS pay_count,
           CAST(sum(e.soon_count) AS bigint) AS soon_count,
           CAST(sum(e.unaware_count) AS bigint) AS unaware_count,
           CAST(sum(e.low_count) AS bigint) AS low_count
    FROM selected b JOIN eligible e USING (ref_batch_id, use_case)
    GROUP BY b.ref_batch_id, b.use_case, b.business_dt, e.channel
)
-- Preserve the true total even for an out-of-range page.
SELECT t.batch_count, r.ref_batch_id, r.use_case, r.business_dt, r.channel,
       r.total_sessions, r.not_started, r.menu_count, r.chose_any, r.no_node, r.multiple,
       r.pay_count, r.soon_count, r.unaware_count, r.low_count
FROM (SELECT count(*) AS batch_count FROM batches) t LEFT JOIN results r ON TRUE
ORDER BY r.business_dt DESC NULLS LAST, r.ref_batch_id DESC, r.use_case,
         CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END;

-- Date and channel filter, summary
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
WITH eligible AS (
    SELECT * FROM cern.outreach_funnel_daily_v1 s
    WHERE 1=1  AND s.business_dt = DATE '2026-12-15' AND channel IN ('SMS','EMAIL')
), batches AS (
    SELECT ref_batch_id, use_case,
           CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
    FROM eligible GROUP BY ref_batch_id, use_case
), selected AS (
    SELECT * FROM batches
    ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, use_case
    LIMIT 20 OFFSET 0
), results AS (
    SELECT b.ref_batch_id, b.use_case, b.business_dt, e.channel,
           CAST(sum(e.total_sessions) AS bigint) AS total_sessions,
           CAST(sum(e.not_started) AS bigint) AS not_started,
           CAST(sum(e.menu_count) AS bigint) AS menu_count,
           CAST(sum(e.chose_any) AS bigint) AS chose_any,
           CAST(sum(e.no_node) AS bigint) AS no_node,
           CAST(sum(e.multiple) AS bigint) AS multiple,
           CAST(sum(e.pay_count) AS bigint) AS pay_count,
           CAST(sum(e.soon_count) AS bigint) AS soon_count,
           CAST(sum(e.unaware_count) AS bigint) AS unaware_count,
           CAST(sum(e.low_count) AS bigint) AS low_count
    FROM selected b JOIN eligible e USING (ref_batch_id, use_case)
    GROUP BY b.ref_batch_id, b.use_case, b.business_dt, e.channel
)
-- Preserve the true total even for an out-of-range page.
SELECT t.batch_count, r.ref_batch_id, r.use_case, r.business_dt, r.channel,
       r.total_sessions, r.not_started, r.menu_count, r.chose_any, r.no_node, r.multiple,
       r.pay_count, r.soon_count, r.unaware_count, r.low_count
FROM (SELECT count(*) AS batch_count FROM batches) t LEFT JOIN results r ON TRUE
ORDER BY r.business_dt DESC NULLS LAST, r.ref_batch_id DESC, r.use_case,
         CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END;
