-- DBA review only. Select individual statements in DBeaver Auto mode outside a transaction.
-- Skip equivalent indexes. Verify plan and write cost after each change.
-- For campaign selection, journey and batch lookups
CREATE INDEX CONCURRENTLY IF NOT EXISTS ix_funnel_session_journey_batch_date
 ON cern.chat_session (journey_id,ref_batch_id,business_dt);
-- If date filters are frequent and selective
CREATE INDEX CONCURRENTLY IF NOT EXISTS ix_funnel_session_date_batch_journey
 ON cern.chat_session (business_dt,ref_batch_id,journey_id);
-- If history lookups lack a session-leading index
CREATE INDEX CONCURRENTLY IF NOT EXISTS ix_funnel_history_session_node
 ON cern.chat_node_history (session_id,node_id);
-- Skip if id is already unique or an equivalent key supports the join efficiently
CREATE INDEX CONCURRENTLY IF NOT EXISTS ix_funnel_request_lookup
 ON cern.customer_communication_request (ref_batch_id,id,child_id) INCLUDE (channel);
