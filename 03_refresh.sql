-- Schedule externally under the view owner, after source commits.
-- Run once before retesting new data. This recomputes the entire summary.
REFRESH MATERIALIZED VIEW CONCURRENTLY cern.outreach_funnel_daily_v2;
