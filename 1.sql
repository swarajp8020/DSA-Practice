-- 01. Response codes and progress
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
results AS (
 SELECT s.journey, s.channel, s.status, s.entry_reason_code, s.conclusion_code,
        n.node_code, n.conclusion_code AS node_conclusion,
        CASE
          WHEN s.conclusion_code IS NOT NULL THEN 'Conclusion recorded'
          WHEN s.entry_reason_code IS NOT NULL THEN 'Choice recorded without conclusion'
          WHEN s.status='COMPLETED' THEN 'Completed without a choice code'
          WHEN s.started_at IS NOT NULL OR s.status='IN_PROGRESS' THEN 'Started without a choice'
          WHEN s.verified_at IS NOT NULL THEN 'Verified without starting'
          WHEN s.first_opened_at IS NOT NULL THEN 'Opened without verification'
          ELSE 'No link open recorded'
        END AS progress, COUNT(*) AS "Sessions"
 FROM sessions s LEFT JOIN cern.chat_node n
   ON n.node_id=s.current_node_id AND n.journey_id=s.journey_id
 GROUP BY 1,2,3,4,5,6,7,8
)
SELECT g.journey, g.channel,
       r.status,
       r.progress,
       r.entry_reason_code,
       r.conclusion_code,
       r.node_code,
       r.node_conclusion,
       COALESCE(r."Sessions",0) AS "Sessions"
FROM grid g LEFT JOIN results r ON r.journey=g.journey AND r.channel=g.channel
ORDER BY g.journey, CASE g.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END, r."Sessions" DESC;


-- 02. Session status and channel checks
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
results AS (
 SELECT journey, channel,
        COUNT(*) AS "Sessions",
        COUNT(*) FILTER (WHERE status='NOT_STARTED') AS "Not started",
        COUNT(*) FILTER (WHERE status='IN_PROGRESS') AS "In progress",
        COUNT(*) FILTER (WHERE status='COMPLETED') AS "Completed",
        COUNT(*) FILTER (WHERE status IS NULL OR status NOT IN ('NOT_STARTED','IN_PROGRESS','COMPLETED')) AS "Other status",
        COUNT(first_opened_at) AS "Opened link",
        COUNT(verified_at) AS "Mobile verified",
        COUNT(started_at) AS "Started chat",
        ROUND(100.0 * COUNT(*) FILTER (WHERE status='COMPLETED' AND started_at IS NOT NULL) / NULLIF(COUNT(started_at),0),2) AS "Completed among started (%)",
        COUNT(*) FILTER (WHERE request_channel IN ('SMS','EMAIL','WHATSAPP')) AS "Request channel used",
        COUNT(*) FILTER (WHERE COALESCE(request_channel,'') NOT IN ('SMS','EMAIL','WHATSAPP') AND channel<>'UNKNOWN') AS "Session fallback",
        COUNT(*) FILTER (WHERE matched_request IS NULL) AS "No request match",
        COUNT(*) FILTER (WHERE session_channel IN ('SMS','EMAIL','WHATSAPP') AND request_channel IN ('SMS','EMAIL','WHATSAPP') AND session_channel<>request_channel) AS "Channel conflict",
        COUNT(*) FILTER (WHERE session_channel IS NULL) AS "Missing session channel"
 FROM sessions GROUP BY journey, channel
)
SELECT g.journey, g.channel,
       COALESCE(r."Sessions",0) AS "Sessions",
       COALESCE(r."Not started",0) AS "Not started",
       COALESCE(r."In progress",0) AS "In progress",
       COALESCE(r."Completed",0) AS "Completed",
       COALESCE(r."Other status",0) AS "Other status",
       COALESCE(r."Opened link",0) AS "Opened link",
       COALESCE(r."Mobile verified",0) AS "Mobile verified",
       COALESCE(r."Started chat",0) AS "Started chat",
       r."Completed among started (%)",
       COALESCE(r."Request channel used",0) AS "Request channel used",
       COALESCE(r."Session fallback",0) AS "Session fallback",
       COALESCE(r."No request match",0) AS "No request match",
       COALESCE(r."Channel conflict",0) AS "Channel conflict",
       COALESCE(r."Missing session channel",0) AS "Missing session channel"
FROM grid g LEFT JOIN results r ON r.journey=g.journey AND r.channel=g.channel
ORDER BY g.journey, CASE g.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END;


-- 03. Event counts and distinct sessions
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
results AS (
 SELECT s.journey,s.channel,s.status,e.event_type,
        COUNT(e.session_id) AS "Event records", COUNT(DISTINCT s.session_id) AS "Sessions"
 FROM sessions s LEFT JOIN cern.chat_event e ON e.session_id=s.session_id
 GROUP BY 1,2,3,4
)
SELECT g.journey, g.channel,
       r.status,
       r.event_type,
       COALESCE(r."Event records",0) AS "Event records",
       COALESCE(r."Sessions",0) AS "Sessions"
FROM grid g LEFT JOIN results r ON r.journey=g.journey AND r.channel=g.channel
ORDER BY g.journey, CASE g.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END, r.status, r.event_type;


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
        MAX(CASE WHEN node_code='INTRO' THEN 1 ELSE 0 END) AS flag0,
        MAX(CASE WHEN node_code='ADD_MONEY_MENU' THEN 1 ELSE 0 END) AS flag1,
        MAX(CASE WHEN node_code='END_PAY_NOW' THEN 1 ELSE 0 END) AS flag2,
        MAX(CASE WHEN node_code='END_MONEY_COMING' THEN 1 ELSE 0 END) AS flag3,
        MAX(CASE WHEN node_code='END_UNAWARE' THEN 1 ELSE 0 END) AS flag4,
        MAX(CASE WHEN node_code='END_LOW_USE' THEN 1 ELSE 0 END) AS flag5
 FROM visits GROUP BY session_id
),
marked AS (
 SELECT s.*, f.session_id AS visited, f.flag0,f.flag1,f.flag2,f.flag3,f.flag4,f.flag5,
        COALESCE(f.flag2+f.flag3+f.flag4+f.flag5,0) AS choices
 FROM sessions s LEFT JOIN flags f ON f.session_id=s.session_id
),
results AS (
 SELECT journey, channel,
        COUNT(*) AS "Total Sessions",
        COUNT(*) FILTER (WHERE status='NOT_STARTED') AS "Not Started",
        SUM(flag0) AS "Introduction Viewed",
        SUM(flag1) AS "Reached Options Menu",
        COUNT(*) FILTER (WHERE choices>0) AS "Chose Any Option",
        SUM(flag2) AS "Add money now",
        SUM(flag3) AS "Money is coming soon",
        SUM(flag4) AS "Unaware of requirement",
        SUM(flag5) AS "Rarely use this account",
        COUNT(*) FILTER (WHERE started_at IS NOT NULL AND choices=0) AS "Started Without Selection",
        COUNT(*) FILTER (WHERE visited IS NULL) AS "No Journey Node Recorded",
        ROUND(100.0 * COUNT(*) FILTER (WHERE started_at IS NOT NULL AND choices>0) / NULLIF(COUNT(started_at),0),2) AS "Option Selection Rate (%)",
        COUNT(*) FILTER (WHERE choices>1) AS "Multiple outcomes"
 FROM marked GROUP BY journey, channel
)
SELECT g.journey, g.channel,
       COALESCE(r."Total Sessions",0) AS "Total Sessions",
       COALESCE(r."Not Started",0) AS "Not Started",
       COALESCE(r."Introduction Viewed",0) AS "Introduction Viewed",
       COALESCE(r."Reached Options Menu",0) AS "Reached Options Menu",
       COALESCE(r."Chose Any Option",0) AS "Chose Any Option",
       COALESCE(r."Add money now",0) AS "Add money now",
       COALESCE(r."Money is coming soon",0) AS "Money is coming soon",
       COALESCE(r."Unaware of requirement",0) AS "Unaware of requirement",
       COALESCE(r."Rarely use this account",0) AS "Rarely use this account",
       COALESCE(r."Started Without Selection",0) AS "Started Without Selection",
       COALESCE(r."No Journey Node Recorded",0) AS "No Journey Node Recorded",
       r."Option Selection Rate (%)",
       COALESCE(r."Multiple outcomes",0) AS "Multiple outcomes"
FROM grid g LEFT JOIN results r ON r.journey=g.journey AND r.channel=g.channel
ORDER BY g.journey, CASE g.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END;


-- 05. Communication success by request channel
-- One Metabase Table question. Required Text variable ref_batch_id.
WITH channels(channel) AS (VALUES ('SMS'), ('EMAIL'), ('WHATSAPP')),
requests AS (
 SELECT COALESCE(CASE UPPER(TRIM(channel))
            WHEN 'WA' THEN 'WHATSAPP' WHEN 'WHATSAPP' THEN 'WHATSAPP'
            WHEN 'E-MAIL' THEN 'EMAIL' WHEN 'EMAIL' THEN 'EMAIL'
            WHEN 'SMS' THEN 'SMS'
            ELSE NULLIF(UPPER(TRIM(channel)), '') END,'UNKNOWN') AS channel, status,customer_account_no
 FROM cern.customer_communication_request WHERE ref_batch_id={{ref_batch_id}}
)
SELECT channel, COUNT(r.channel) AS "Requests",
 COUNT(*) FILTER (WHERE status='SENT') AS "Messages sent",
 COUNT(DISTINCT customer_account_no) FILTER (WHERE status='SENT') AS "Accounts sent",
 ROUND(100.0 * COUNT(*) FILTER (WHERE status='SENT') / NULLIF(COUNT(r.channel),0),2) AS "Send success (%)"
FROM channels FULL JOIN requests r USING(channel)
GROUP BY 1 ORDER BY 1;



-- 06. NM AMB journey and final responses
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
results AS (
 SELECT journey, channel,
        COUNT(*) AS "Total Sessions",
        COUNT(first_opened_at) AS "Link Clicked",
        COUNT(verified_at) AS "Mobile Number Verified",
        COUNT(started_at) AS "Journey Started",
        COUNT(*) FILTER (WHERE status='NOT_STARTED') AS "Not Started",
        COUNT(*) FILTER (WHERE status='IN_PROGRESS') AS "In Progress",
        COUNT(*) FILTER (WHERE status='COMPLETED') AS "Journey Completed",
        COUNT(*) FILTER (WHERE UPPER(TRIM(conclusion_code)) IN ('PAY_NOW', 'MONEY_COMING_SOON', 'UNAWARE_OF_REQUIREMENT', 'LOW_ACCOUNT_USE')) AS "Chose Any Option",
        COUNT(*) FILTER (WHERE UPPER(TRIM(conclusion_code))='PAY_NOW') AS "Add money now",
        COUNT(*) FILTER (WHERE UPPER(TRIM(conclusion_code))='MONEY_COMING_SOON') AS "Money is coming soon",
        COUNT(*) FILTER (WHERE UPPER(TRIM(conclusion_code))='UNAWARE_OF_REQUIREMENT') AS "Unaware of requirement",
        COUNT(*) FILTER (WHERE UPPER(TRIM(conclusion_code))='LOW_ACCOUNT_USE') AS "Rarely use this account",
        ROUND(100.0 * COUNT(first_opened_at) / NULLIF(COUNT(*),0),2) AS "Link Open Rate (%)",
        ROUND(100.0 * COUNT(*) FILTER (WHERE first_opened_at IS NOT NULL AND verified_at IS NOT NULL) / NULLIF(COUNT(first_opened_at),0),2) AS "Verification Rate (%)",
        ROUND(100.0 * COUNT(*) FILTER (WHERE status='COMPLETED' AND started_at IS NOT NULL) / NULLIF(COUNT(started_at),0),2) AS "Journey Completion Rate (%)"
 FROM sessions GROUP BY journey, channel
)
SELECT g.journey, g.channel,
       COALESCE(r."Total Sessions",0) AS "Total Sessions",
       COALESCE(r."Link Clicked",0) AS "Link Clicked",
       COALESCE(r."Mobile Number Verified",0) AS "Mobile Number Verified",
       COALESCE(r."Journey Started",0) AS "Journey Started",
       COALESCE(r."Not Started",0) AS "Not Started",
       COALESCE(r."In Progress",0) AS "In Progress",
       COALESCE(r."Journey Completed",0) AS "Journey Completed",
       COALESCE(r."Chose Any Option",0) AS "Chose Any Option",
       COALESCE(r."Add money now",0) AS "Add money now",
       COALESCE(r."Money is coming soon",0) AS "Money is coming soon",
       COALESCE(r."Unaware of requirement",0) AS "Unaware of requirement",
       COALESCE(r."Rarely use this account",0) AS "Rarely use this account",
       r."Link Open Rate (%)",
       r."Verification Rate (%)",
       r."Journey Completion Rate (%)"
FROM grid g LEFT JOIN results r ON r.journey=g.journey AND r.channel=g.channel
ORDER BY g.journey, CASE g.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END;


