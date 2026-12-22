-- Read only. Check mandatory fields, types, keys, partitioning and user triggers.
SELECT current_database() AS db, c.table_name, c.column_name, c.udt_name,
 c.character_maximum_length, c.is_nullable, c.column_default, c.is_identity,
 c.is_generated, p.relkind, keys.rules, triggers.enabled_triggers
FROM information_schema.columns c
JOIN pg_class p ON p.oid=to_regclass('cern.'||c.table_name)
LEFT JOIN LATERAL (
 SELECT string_agg(pg_get_constraintdef(k.oid), ' / ') AS rules
 FROM pg_constraint k WHERE k.conrelid=p.oid
) keys ON TRUE
LEFT JOIN LATERAL (
 SELECT string_agg(t.tgname, ', ') AS enabled_triggers FROM pg_trigger t
 WHERE t.tgrelid=p.oid AND NOT t.tgisinternal AND t.tgenabled <> 'D'
) triggers ON TRUE
WHERE c.table_schema='cern' AND c.table_name IN ('chat_session','chat_node_history')
ORDER BY c.table_name,c.ordinal_position;
