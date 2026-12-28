-- Optional. Runs the full SELECT once. Use only in a controlled UAT window.
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF, SUMMARY ON)
WITH history_flags AS (
    SELECT v.session_id, x.journey_id,
           max(CASE WHEN node_code='ADD_MONEY_MENU' THEN 1 ELSE 0 END) AS menu,
           max(CASE WHEN node_code='END_PAY_NOW' THEN 1 ELSE 0 END) AS pay_now,
           max(CASE WHEN node_code='END_MONEY_COMING' THEN 1 ELSE 0 END) AS soon,
           max(CASE WHEN node_code='END_UNAWARE' THEN 1 ELSE 0 END) AS unaware,
           max(CASE WHEN node_code='END_LOW_USE' THEN 1 ELSE 0 END) AS low_use
    FROM cern.chat_node_history v JOIN cern.chat_node x ON x.node_id=v.node_id
    GROUP BY v.session_id, x.journey_id
), linked AS (
    SELECT s.ref_batch_id, s.journey_id, s.business_dt, s.status,
           r.channel AS rc, s.channel AS sc,
           coalesce(h.session_id,CASE WHEN n.node_id IS NOT NULL THEN s.session_id END) AS visited,
           CASE WHEN h.menu=1 OR n.node_code='ADD_MONEY_MENU' THEN 1 ELSE 0 END AS menu,
           CASE WHEN h.pay_now=1 OR n.node_code='END_PAY_NOW' THEN 1 ELSE 0 END AS pay_now,
           CASE WHEN h.soon=1 OR n.node_code='END_MONEY_COMING' THEN 1 ELSE 0 END AS soon,
           CASE WHEN h.unaware=1 OR n.node_code='END_UNAWARE' THEN 1 ELSE 0 END AS unaware,
           CASE WHEN h.low_use=1 OR n.node_code='END_LOW_USE' THEN 1 ELSE 0 END AS low_use
    FROM cern.chat_session s
    JOIN cern.chat_journey j ON j.journey_id=s.journey_id
    LEFT JOIN cern.customer_communication_request r
      ON r.ref_batch_id=s.ref_batch_id AND r.id=s.request_id AND r.child_id=s.child_id
    LEFT JOIN history_flags h ON h.session_id=s.session_id AND h.journey_id=s.journey_id
    LEFT JOIN cern.chat_node n ON n.node_id=s.current_node_id AND n.journey_id=s.journey_id
    WHERE j.name IN ('AMB','NOT_MET_AMB','NOT_MET_AMB_DYNAMIC') AND s.ref_batch_id IS NOT NULL
), compact AS (
    SELECT ref_batch_id, journey_id, min(business_dt) AS first_day, max(business_dt) AS last_day,
           upper(trim(rc)) AS rc, upper(trim(sc)) AS sc, count(*) AS total_sessions,
           count(*) FILTER (WHERE status='NOT_STARTED') AS not_started,
           sum(menu) AS menu_count, count(*) FILTER (WHERE visited IS NULL) AS no_node,
           count(*) FILTER (WHERE pay_now+soon+unaware+low_use>0) AS chose_any,
           count(*) FILTER (WHERE pay_now+soon+unaware+low_use>1) AS multiple,
           sum(pay_now) AS pay_count, sum(soon) AS soon_count,
           sum(unaware) AS unaware_count, sum(low_use) AS low_count
    FROM linked GROUP BY ref_batch_id, journey_id, rc, sc
), resolved AS (
    SELECT l.*,
           CASE WHEN rc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN rc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN rc = 'SMS' THEN 'SMS'
                WHEN sc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN sc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN sc = 'SMS' THEN 'SMS'
                ELSE 'UNKNOWN' END AS channel
    FROM compact l
), results AS (
    SELECT ref_batch_id, journey_id, min(first_day) AS first_day, max(last_day) AS last_day, channel,
           cast(sum(total_sessions) as bigint) AS total_sessions,
           cast(sum(not_started) as bigint) AS not_started,
           cast(sum(menu_count) as bigint) AS menu_count,
           cast(sum(chose_any) as bigint) AS chose_any,
           cast(sum(no_node) as bigint) AS no_node,
           cast(sum(multiple) as bigint) AS multiple,
           cast(sum(pay_count) as bigint) AS pay_count,
           cast(sum(soon_count) as bigint) AS soon_count,
           cast(sum(unaware_count) as bigint) AS unaware_count,
           cast(sum(low_count) as bigint) AS low_count
    FROM resolved WHERE TRUE 
    GROUP BY ref_batch_id, journey_id, channel
), batches AS (
    SELECT ref_batch_id, journey_id,
           CASE WHEN min(first_day)=max(last_day) THEN min(first_day) END AS business_dt
    FROM results GROUP BY ref_batch_id,journey_id
), selected AS (
    SELECT * FROM batches ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, journey_id
    LIMIT 20 OFFSET 0
), page_rows AS (
    SELECT b.business_dt, r.* FROM results r JOIN selected b USING (ref_batch_id,journey_id)
)
-- Preserve the true total even for an out-of-range page.
SELECT t.batch_count, r.ref_batch_id, r.journey_id, r.business_dt, r.channel,
       r.total_sessions, r.not_started, r.menu_count, r.chose_any, r.no_node, r.multiple,
       r.pay_count, r.soon_count, r.unaware_count, r.low_count, j.name AS journey_name
FROM (SELECT count(*) AS batch_count FROM batches) t LEFT JOIN page_rows r ON TRUE
LEFT JOIN cern.chat_journey j ON j.journey_id = r.journey_id
ORDER BY r.business_dt DESC NULLS LAST, r.ref_batch_id DESC, r.journey_id,
         CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END
;
