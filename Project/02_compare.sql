-- Read only. Use the same database and batch for all calls. Empty differences require a nonempty baseline to prove parity.
SELECT current_database(),current_user,pg_is_in_recovery();
SELECT journey_id,name FROM cern.chat_journey ORDER BY 1;
SELECT tablename,indexname,indexdef FROM pg_indexes WHERE schemaname='cern'
 AND tablename IN ('chat_session','chat_node_history','customer_communication_request','chat_node');
-- Report missing, different or extra counts. Compare the eight common counters after combining journey IDs with identical names.
WITH baseline AS (
WITH channels(channel) AS (VALUES ('SMS'), ('EMAIL'), ('WHATSAPP')),
linked AS (
 SELECT s.session_id, s.journey_id, COALESCE(j.name,'UNKNOWN') AS journey,
        s.status, s.first_opened_at, s.verified_at, s.started_at, s.current_node_id,
        s.entry_reason_code, s.conclusion_code,
        CASE UPPER(TRIM(r.channel))
            WHEN 'WA' THEN 'WHATSAPP' WHEN 'WHATSAPP' THEN 'WHATSAPP'
            WHEN 'E-MAIL' THEN 'EMAIL' WHEN 'EMAIL' THEN 'EMAIL'
            WHEN 'SMS' THEN 'SMS'
            ELSE NULLIF(UPPER(TRIM(r.channel)), '') END AS request_channel,
        CASE UPPER(TRIM(s.channel))
            WHEN 'WA' THEN 'WHATSAPP' WHEN 'WHATSAPP' THEN 'WHATSAPP'
            WHEN 'E-MAIL' THEN 'EMAIL' WHEN 'EMAIL' THEN 'EMAIL'
            WHEN 'SMS' THEN 'SMS'
            ELSE NULLIF(UPPER(TRIM(s.channel)), '') END AS session_channel,
        r.id AS matched_request
 FROM cern.chat_session s
 LEFT JOIN cern.chat_journey j ON j.journey_id=s.journey_id
 LEFT JOIN cern.customer_communication_request r
   ON r.ref_batch_id=s.ref_batch_id AND r.id=s.request_id AND r.child_id=s.child_id
 WHERE s.ref_batch_id='1797430309582'
 AND j.name IN ('NOT_MET_AMB')
),
sessions AS (
 SELECT linked.*,
        CASE WHEN request_channel IN ('SMS','EMAIL','WHATSAPP') THEN request_channel
             WHEN session_channel IN ('SMS','EMAIL','WHATSAPP') THEN session_channel
             ELSE 'UNKNOWN' END AS channel
 FROM linked
),
grid AS (
 SELECT DISTINCT journey, c.channel FROM (SELECT DISTINCT journey FROM sessions) j CROSS JOIN channels c
 UNION
 SELECT journey, channel FROM sessions WHERE channel='UNKNOWN'
),
visits AS (
 SELECT s.session_id,n.node_code FROM sessions s
 JOIN cern.chat_node_history h ON h.session_id=s.session_id
 JOIN cern.chat_node n ON n.node_id=h.node_id AND n.journey_id=s.journey_id
 UNION ALL
 SELECT s.session_id,n.node_code FROM sessions s
 JOIN cern.chat_node n ON n.node_id=s.current_node_id AND n.journey_id=s.journey_id
),
flags AS (
 SELECT session_id,
        MAX(CASE WHEN node_code='ADD_MONEY_MENU' THEN 1 ELSE 0 END) AS flag1,
        MAX(CASE WHEN node_code='END_PAY_NOW' THEN 1 ELSE 0 END) AS flag2,
        MAX(CASE WHEN node_code='END_MONEY_COMING' THEN 1 ELSE 0 END) AS flag3,
        MAX(CASE WHEN node_code='END_UNAWARE' THEN 1 ELSE 0 END) AS flag4,
        MAX(CASE WHEN node_code='END_LOW_USE' THEN 1 ELSE 0 END) AS flag5
 FROM visits GROUP BY session_id
),
marked AS (
 SELECT s.*, f.session_id AS visited, f.flag1,f.flag2,f.flag3,f.flag4,f.flag5,
        COALESCE(f.flag2+f.flag3+f.flag4+f.flag5,0) AS choices
 FROM sessions s LEFT JOIN flags f ON f.session_id=s.session_id
),
results AS (
 SELECT journey, channel,
        COUNT(*) AS "Total Sessions",
        COUNT(*) FILTER (WHERE status='NOT_STARTED') AS "Not Started",
        SUM(flag1) AS "Reached Options Menu",
        COUNT(*) FILTER (WHERE choices>0) AS "Chose Any Option",
        SUM(flag2) AS "Add money now",
        SUM(flag3) AS "Money is coming soon",
        SUM(flag4) AS "Unaware of requirement",
        SUM(flag5) AS "Rarely use this account"
 FROM marked GROUP BY journey, channel
)
SELECT g.journey, g.channel,
       COALESCE(r."Total Sessions",0) AS "Total Sessions",
       COALESCE(r."Not Started",0) AS "Not Started",
       COALESCE(r."Reached Options Menu",0) AS "Reached Options Menu",
       COALESCE(r."Chose Any Option",0) AS "Chose Any Option",
       COALESCE(r."Add money now",0) AS "Add money now",
       COALESCE(r."Money is coming soon",0) AS "Money is coming soon",
       COALESCE(r."Unaware of requirement",0) AS "Unaware of requirement",
       COALESCE(r."Rarely use this account",0) AS "Rarely use this account"
FROM grid g LEFT JOIN results r ON r.journey=g.journey AND r.channel=g.channel
ORDER BY g.journey, CASE g.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END
), api AS (
WITH linked AS (
    SELECT s.ref_batch_id, s.journey_id, s.business_dt, s.session_id,
           s.status, s.current_node_id,
           CASE UPPER(TRIM(r.channel))
                       WHEN 'WA' THEN 'WHATSAPP' WHEN 'WHATSAPP' THEN 'WHATSAPP'
                       WHEN 'E-MAIL' THEN 'EMAIL' WHEN 'EMAIL' THEN 'EMAIL'
                       WHEN 'SMS' THEN 'SMS'
                       ELSE NULLIF(UPPER(TRIM(r.channel)), '') END AS request_channel,
                   CASE UPPER(TRIM(s.channel))
                       WHEN 'WA' THEN 'WHATSAPP' WHEN 'WHATSAPP' THEN 'WHATSAPP'
                       WHEN 'E-MAIL' THEN 'EMAIL' WHEN 'EMAIL' THEN 'EMAIL'
                       WHEN 'SMS' THEN 'SMS'
                       ELSE NULLIF(UPPER(TRIM(s.channel)), '') END AS session_channel
    FROM cern.chat_session s
    JOIN cern.chat_journey j ON j.journey_id = s.journey_id
    LEFT JOIN cern.customer_communication_request r
      ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
    WHERE j.name IN ('NOT_MET_AMB') AND s.ref_batch_id IS NOT NULL
       AND s.ref_batch_id = '1797430309582'
), resolved AS (
    SELECT session_id, journey_id, business_dt, ref_batch_id, status, current_node_id,
           CASE WHEN request_channel IN ('SMS','EMAIL','WHATSAPP') THEN request_channel
                WHEN session_channel IN ('SMS','EMAIL','WHATSAPP') THEN session_channel
                ELSE 'UNKNOWN' END AS channel
    FROM linked
), sessions AS (
    SELECT * FROM resolved WHERE TRUE 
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
    SELECT ref_batch_id, journey_id, min(business_dt) AS first_day, max(business_dt) AS last_day, channel,
           count(*) AS total_sessions,
           count(*) FILTER (WHERE status='NOT_STARTED') AS not_started,
           coalesce(sum(menu),0) AS menu_count,
           count(*) FILTER (WHERE choices>0) AS chose_any,
           count(*) FILTER (WHERE visited IS NULL) AS no_node,
           count(*) FILTER (WHERE choices>1) AS multiple,
           coalesce(sum(pay_now),0) AS pay_count, coalesce(sum(soon),0) AS soon_count,
           coalesce(sum(unaware),0) AS unaware_count, coalesce(sum(low_use),0) AS low_count
    FROM marked GROUP BY ref_batch_id, journey_id, channel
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
), measures AS (
 SELECT journey_name AS journey,channel,sum(total_sessions) AS total,sum(not_started) AS ns,
 sum(menu_count) AS menu,sum(chose_any) AS chose,sum(pay_count) AS pay,sum(soon_count) AS soon,
 sum(unaware_count) AS unaware,sum(low_count) AS low
 FROM api WHERE ref_batch_id IS NOT NULL GROUP BY 1,2
)
SELECT * FROM baseline b FULL JOIN measures m USING(journey,channel)
WHERE b.journey IS NULL OR
 (b."Total Sessions",b."Not Started",b."Reached Options Menu",b."Chose Any Option",
 b."Add money now",b."Money is coming soon",b."Unaware of requirement",b."Rarely use this account")
 IS DISTINCT FROM (coalesce(m.total,0),coalesce(m.ns,0),coalesce(m.menu,0),coalesce(m.chose,0),
 coalesce(m.pay,0),coalesce(m.soon,0),coalesce(m.unaware,0),coalesce(m.low,0));
