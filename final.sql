-- 04. Journey node drop-off and choices
-- One Metabase Table question. Required Text variable ref_batch_id.
WITH channels(channel) AS (VALUES ('SMS'), ('EMAIL'), ('WHATSAPP')),
-- The composite request key keeps each session at one row.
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
 WHERE s.ref_batch_id={{ref_batch_id}}
 AND j.name IN ('NOT_MET_AMB','NOT_MET_AMB_DYNAMIC')
),
sessions AS (
 SELECT linked.*,
        CASE WHEN request_channel IN ('SMS','EMAIL','WHATSAPP') THEN request_channel
             WHEN session_channel IN ('SMS','EMAIL','WHATSAPP') THEN session_channel
             ELSE 'UNKNOWN' END AS channel
 FROM linked
),
-- Include inactive channels for every journey present. Preserve unresolved sessions.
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
-- A repeat visit cannot increase a session flag.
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
        SUM(flag5) AS "Rarely use this account",
        COUNT(*) FILTER (WHERE visited IS NULL) AS "No Journey Node Recorded",
        ROUND(100.0 * COUNT(*) FILTER (WHERE started_at IS NOT NULL AND choices>0) / NULLIF(COUNT(started_at),0),2) AS "Option Selection Rate (%)",
        COUNT(*) FILTER (WHERE choices>1) AS "Multiple outcomes"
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
       COALESCE(r."Rarely use this account",0) AS "Rarely use this account",
       COALESCE(r."No Journey Node Recorded",0) AS "No Journey Node Recorded",
       r."Option Selection Rate (%)",
       COALESCE(r."Multiple outcomes",0) AS "Multiple outcomes"
FROM grid g LEFT JOIN results r ON r.journey=g.journey AND r.channel=g.channel
ORDER BY g.journey, CASE g.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END;

--Q1
--validate business date

SELECT
    s.ref_batch_id,
    j.name AS use_case,
    s.business_dt,
    s.status,
    COUNT(*) AS total_sessions
FROM cern.chat_session s
JOIN cern.chat_journey j
    ON j.journey_id = s.journey_id
WHERE s.ref_batch_id = '1788764663895'
  AND j.name = 'NOT_MET_AMB'
GROUP BY
    s.ref_batch_id,
    j.name,
    s.business_dt,
    s.status
ORDER BY s.business_dt, s.status;

--q2
SELECT
    s.channel AS session_channel,
    r.channel AS request_channel,
    CASE
        WHEN r.id IS NULL THEN 'REQUEST NOT FOUND'
        ELSE 'REQUEST FOUND'
    END AS request_mapping,
    COUNT(*) AS total_sessions
FROM cern.chat_session s
JOIN cern.chat_journey j
    ON j.journey_id = s.journey_id
LEFT JOIN cern.customer_communication_request r
    ON r.ref_batch_id = s.ref_batch_id
   AND r.id = s.request_id
   AND r.child_id = s.child_id
WHERE s.ref_batch_id = '1788764663895'
  AND j.name = 'NOT_MET_AMB'
GROUP BY
    s.channel,
    r.channel,
    CASE
        WHEN r.id IS NULL THEN 'REQUEST NOT FOUND'
        ELSE 'REQUEST FOUND'
    END
ORDER BY total_sessions DESC;


--q3
WITH sessions AS (
    SELECT
        s.session_id,
        s.journey_id,
        s.current_node_id
    FROM cern.chat_session s
    JOIN cern.chat_journey j
        ON j.journey_id = s.journey_id
    WHERE s.ref_batch_id = '1788764663895'
      AND j.name = 'NOT_MET_AMB'
),
visits AS (
    SELECT
        s.session_id,
        n.node_code
    FROM sessions s
    JOIN cern.chat_node_history h
        ON h.session_id = s.session_id
    JOIN cern.chat_node n
        ON n.node_id = h.node_id
       AND n.journey_id = s.journey_id

    UNION

    SELECT
        s.session_id,
        n.node_code
    FROM sessions s
    JOIN cern.chat_node n
        ON n.node_id = s.current_node_id
       AND n.journey_id = s.journey_id
)
SELECT
    node_code,
    COUNT(DISTINCT session_id) AS sessions
FROM visits
GROUP BY node_code
ORDER BY sessions DESC;

--q4


