-- UAT, read only. Includes partitions, index definitions and statistics.
WITH RECURSIVE relations(oid) AS (
 SELECT oid FROM pg_class WHERE relnamespace='cern'::regnamespace
 AND relname IN ('chat_session','chat_node_history','customer_communication_request','outreach_funnel_daily_v2')
 UNION
 SELECT i.inhrelid FROM pg_inherits i JOIN relations r ON i.inhparent=r.oid
)
SELECT c.oid::regclass AS relation,c.relkind,c.reltuples::bigint AS estimated_rows,
       st.last_analyze,st.last_autoanalyze,i.indisvalid,i.indisready,
       pg_get_indexdef(i.indexrelid) AS definition
FROM relations r JOIN pg_class c ON c.oid=r.oid
LEFT JOIN pg_index i ON i.indrelid=c.oid
LEFT JOIN pg_stat_all_tables st ON st.relid=c.oid
ORDER BY 1,7;

-- During a slow request. No query text or customer details returned.
SELECT pid,clock_timestamp()-query_start AS elapsed,wait_event_type,wait_event,
       pg_blocking_pids(pid) AS blockers
FROM pg_stat_activity
WHERE datname=current_database() AND state='active' AND pid<>pg_backend_pid()
AND (query ILIKE '%chat_session%' OR query ILIKE '%outreach_funnel_daily_v2%');
