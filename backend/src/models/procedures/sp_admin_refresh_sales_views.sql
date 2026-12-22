-- Procedure: sp_admin_refresh_sales_views
-- Database: platform_control_db
-- Category: Platform Super-Admin
-- Purpose: Concurrently refresh mv_monthly_revenue and mv_tenant_spend_summary materialized views.

CREATE OR REPLACE PROCEDURE sp_admin_refresh_sales_views()
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_matviews WHERE matviewname = 'mv_monthly_revenue') THEN
        EXECUTE 'REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_revenue';
    END IF;

    IF EXISTS (SELECT 1 FROM pg_matviews WHERE matviewname = 'mv_tenant_spend_summary') THEN
        EXECUTE 'REFRESH MATERIALIZED VIEW CONCURRENTLY mv_tenant_spend_summary';
    END IF;
END;
$$;
