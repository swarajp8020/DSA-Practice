PostgreSQL UAT template for a dedicated test environment. No customer data required.
1. Check connection and run 01. Verify UUID-compatible session and request IDs, text child IDs (38 characters), synthetic account values permitted, supported channel/status values, date partitions, history defaults and required columns. Review triggers and foreign keys. If a parent request is mandatory, stop and adapt to actual DDL. Do not disable constraints or create live requests.
2. Run 02 as one script. It reuses the existing journey and nodes. No requests are created, so this tests session fallback only. If an error aborts the transaction, issue ROLLBACK. If successful, repeat with final ROLLBACK changed to COMMIT for API visibility.
3. GET {{local}}/v1/reporting/business-funnel?outreachId=9900122200001
Expect 9 sessions, 3 not started, 6 menu, 5 chose, 3 no node, 1 multiple. Outcomes 2/2/1/1. One current node is repeated in history.
4. GET {{local}}/v1/reporting/business-funnel?outreachId=9900122200002
Expect 6 sessions, 2 not started, 0 menu, 4 chose, 2 no node, 0 multiple. Date null due to two dates. MONEY_COMING_SOON SMS 1 EMAIL 0 WHATSAPP 1 UNKNOWN 2. Add &businessDate=2026-12-16 to get 3 sessions.
5. Run 03 only on unchanged fixture rows. Verify 7 and 15 deletions in dry run before repeating with COMMIT.
