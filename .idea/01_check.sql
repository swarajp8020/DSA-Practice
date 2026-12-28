-- Catalog only. Parent estimates can be zero for partitioned tables.
WITH RECURSIVE tree(rel) AS (
  VALUES ('cern.customer_communication_request'::regclass),
         ('cern.chat_node_history'::regclass), ('cern.chat_session'::regclass)
  UNION
  SELECT i.inhrelid::regclass FROM tree t JOIN pg_inherits i ON i.inhparent=t.rel
)
SELECT t.rel, c.relkind, c.reltuples AS estimated_rows,
       i.indisvalid, i.indisready, pg_get_indexdef(i.indexrelid) AS definition
FROM tree t JOIN pg_class c ON c.oid=t.rel
LEFT JOIN pg_index i ON i.indrelid=t.rel
ORDER BY t.rel::text, definition;
